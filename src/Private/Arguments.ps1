# Type rules: the types a value can be, and whether it can be null.
#
# - New-LoomArgumentType, New-LoomValueType and New-LoomOutputType each take only the options that apply to them, and all
#   build the same table with New-LoomTypeRule. Its Kind is what it's for, and ArgumentType, ValueType and OutputType only
#   accept their own kind (Assert-LoomTypeRuleKind), so an option that doesn't apply can't be used by mistake.
# - Values are checked with Resolve-LoomTypeRule, which returns the value to use. No rule at all means any type; for an
#   argument it also means not null.
# - Nothing is converted, except between number types: [int] accepts a [long] that fits, [long] an [int], and [decimal]
#   either of them - and the action gets the type it asked for. A type that matches exactly comes first.
# - [decimal], [double] and [single] are all "decimal" to a template. Values from PowerShell are usually doubles, so an
#   action asking for a [decimal] gets them converted (ConvertTo-LoomDecimal), and a custom one can ask for a [double].
# - Output has to match exactly, apart from those three counting as the same type.
# - A count, length or position, such as string:repeat's, takes ([int]), ([decimal]), and drops the remainder with
#   ConvertTo-LoomCount.

function New-LoomTypeRule {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Only creates a hashtable')]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('Argument', 'Value', 'Output')]
        [string]
        $Kind,

        [Parameter()]
        [type[]]
        $Type = @(),

        [Parameter()]
        [object]
        $Default,

        [switch]
        $AllowNull,

        [switch]
        $Lazy
    )

    $rule = @{
        IsLoomTypeRule = $true
        Kind           = $Kind
        Type           = $Type
        AllowNull      = $AllowNull.IsPresent
        Lazy           = $Lazy.IsPresent
        HasDefault     = $PSBoundParameters.ContainsKey('Default')
        Default        = $Default
    }

    # the default has to follow the same rules as a supplied value
    if ($rule.HasDefault) {
        $rule.Default = Resolve-LoomTypeRule -Rule $rule -Value $Default -Description 'The default value'
    }

    return $rule
}

function Assert-LoomTypeRuleKind {
    param(
        [Parameter()]
        [hashtable]
        $Rule,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Argument', 'Value', 'Output')]
        [string]
        $Kind,

        # what the rule was passed as, for error messages - such as "ArgumentType entry 1"
        [Parameter(Mandatory = $true)]
        [string]
        $Name
    )

    if (($null -eq $Rule) -or ($Rule.IsLoomTypeRule -ne $true)) {
        throw "$($Name) was not created with New-Loom$($Kind)Type."
    }

    if ($Rule.Kind -ine $Kind) {
        throw "$($Name) must be created with New-Loom$($Kind)Type, but got one from New-Loom$($Rule.Kind)Type."
    }
}

function Get-LoomTypeDisplayName {
    param(
        [Parameter(Mandatory = $true)]
        [type]
        $Type
    )

    # the name of a type as Loom sees it - matching Get-LoomTypeName for values
    if ($Type -eq [string]) {
        return 'string'
    }

    if ($Type -eq [int]) {
        return 'int'
    }

    if ($Type -eq [long]) {
        return 'long'
    }

    if (($Type -eq [decimal]) -or ($Type -eq [double]) -or ($Type -eq [single])) {
        return 'decimal'
    }

    if ($Type -eq [bool]) {
        return 'bool'
    }

    # anything with an order, such as numbers, strings and dates
    if ($Type -eq [System.IComparable]) {
        return 'comparable'
    }

    if ([System.Collections.IDictionary].IsAssignableFrom($Type)) {
        return 'dict'
    }

    if ([System.Collections.IEnumerable].IsAssignableFrom($Type)) {
        return 'array'
    }

    return $Type.FullName
}

function Test-LoomTypeMatch {
    param(
        [Parameter()]
        [object]
        $Value,

        [Parameter(Mandatory = $true)]
        [type]
        $Type
    )

    # array types match any collection, but not strings or dictionaries, which are also IEnumerable
    if (($Type -eq [array]) -or ($Type -eq [object[]]) -or ($Type -eq [System.Collections.IEnumerable])) {
        return (Test-LoomArray -Value $Value)
    }

    return ($Value -is $Type)
}

function Get-LoomArgumentTypeAt {
    param(
        [Parameter()]
        [hashtable[]]
        $ArgumentType,

        [Parameter(Mandatory = $true)]
        [int]
        $Index
    )

    # no entries, so the argument has no rules
    if (($null -eq $ArgumentType) -or ($ArgumentType.Length -eq 0)) {
        return $null
    }

    # the last entry applies to every argument after it
    if ($Index -ge $ArgumentType.Length) {
        return $ArgumentType[$ArgumentType.Length - 1]
    }

    return $ArgumentType[$Index]
}

function Resolve-LoomTypeRule {
    param(
        [Parameter()]
        [hashtable]
        $Rule,

        [Parameter()]
        [object]
        $Value,

        # what the value is, for error messages - such as "The 'int:add' action argument 1"
        [Parameter(Mandatory = $true)]
        [string]
        $Description
    )

    # an argument without an entry can be any type, but not null
    $allowNull = (($null -ne $Rule) -and $Rule.AllowNull)
    $types = @()
    if ($null -ne $Rule) {
        $types = @($Rule.Type)
    }

    if ($null -eq $Value) {
        if ($allowNull) {
            return $null
        }

        throw "$($Description) can't be null.$(Get-LoomOutputHint -Rule $Rule)"
    }

    # no types means any type
    if ($types.Length -eq 0) {
        return , $Value
    }

    foreach ($type in $types) {
        if (Test-LoomTypeMatch -Value $Value -Type $type) {
            return , $Value
        }
    }

    # numbers can be used as another number type, as long as they fit - except as output, where a script block can still
    # give a double for a decimal, as they're the same type to a template
    $hint = Get-LoomOutputHint -Rule $Rule
    $isWhole = (($Value -is [int]) -or ($Value -is [long]))
    $isDecimal = Test-LoomDecimal -Value $Value

    if ($Rule.Kind -ieq 'Output') {
        if ($isDecimal -and (($types -contains [decimal]) -or ($types -contains [double]) -or ($types -contains [single]))) {
            return $Value
        }
    }
    elseif ($isWhole -or $isDecimal) {
        foreach ($type in $types) {
            if ($type -eq [decimal]) {
                $number = ConvertTo-LoomDecimal -Value $Value
                if ($null -eq $number) {
                    throw "$($Description) doesn't fit in a [decimal]: $($Value)."
                }

                return $number
            }

            # only a custom action asks for these, and gets the nearest one
            if (($type -eq [double]) -or ($type -eq [single])) {
                return ($Value -as $type)
            }

            if (!$isWhole) {
                continue
            }

            if ($type -eq [long]) {
                return [long]$Value
            }

            if ($type -eq [int]) {
                if (($Value -ge [int]::MinValue) -and ($Value -le [int]::MaxValue)) {
                    return [int]$Value
                }

                $hint = " $($Value) doesn't fit in an [int]."
            }
        }
    }

    $expected = ($types | ForEach-Object { "[$(Get-LoomTypeDisplayName -Type $_)]" }) -join ' or '
    throw "$($Description) must be $($expected), but got [$(Get-LoomTypeName -Value $Value)].$($hint)"
}

function Assert-LoomArgumentCount {
    param(
        [Parameter(Mandatory = $true)]
        [string]
        $Action,

        [Parameter(Mandatory = $true)]
        [int]
        $Count,

        [Parameter(Mandatory = $true)]
        [int]
        $Minimum,

        [Parameter(Mandatory = $true)]
        [int]
        $Maximum
    )

    if (($Count -ge $Minimum) -and ($Count -le $Maximum)) {
        return
    }

    $noun = 'arguments'
    if ((($Minimum -eq $Maximum) -or ($Maximum -eq [int]::MaxValue)) -and ($Minimum -eq 1)) {
        $noun = 'argument'
    }
    elseif (($Minimum -eq 0) -and ($Maximum -eq 1)) {
        $noun = 'argument'
    }

    $expected = if ($Maximum -eq 0) {
        'no arguments'
    }
    elseif ($Minimum -eq $Maximum) {
        "exactly $($Minimum) $($noun)"
    }
    elseif ($Maximum -eq [int]::MaxValue) {
        "at least $($Minimum) $($noun)"
    }
    elseif ($Minimum -eq 0) {
        "at most $($Maximum) $($noun)"
    }
    else {
        "$($Minimum) to $($Maximum) $($noun)"
    }

    throw "The '$($Action)' action requires $($expected), but got $($Count)."
}

function Get-LoomOutputHint {
    param(
        [Parameter()]
        [hashtable]
        $Rule
    )

    # an action that should output an array, but doesn't, has most likely had it unrolled by PowerShell
    if (($null -eq $Rule) -or ($Rule.Kind -ine 'Output')) {
        return ''
    }

    foreach ($type in $Rule.Type) {
        if ((Get-LoomTypeDisplayName -Type $type) -ieq 'array') {
            return ' To return an array, use "return , $array", so that it isn''t unrolled.'
        }
    }

    return ''
}
