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

    if ($Type -eq [double]) {
        return 'double'
    }

    if ($Type -eq [bool]) {
        return 'bool'
    }

    if ([System.Collections.IDictionary].IsAssignableFrom($Type)) {
        return 'dict'
    }

    if ([System.Collections.IEnumerable].IsAssignableFrom($Type)) {
        return 'array'
    }

    return $Type.FullName
}

function Test-LoomArgumentTypeMatch {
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

function Assert-LoomArgumentValue {
    param(
        [Parameter()]
        [hashtable]
        $ArgumentType,

        [Parameter()]
        [object]
        $Value,

        # what the value is, for error messages - such as "The 'int:add' action argument 1"
        [Parameter(Mandatory = $true)]
        [string]
        $Description
    )

    # an argument without an entry can be any type, but not null
    $allowNull = (($null -ne $ArgumentType) -and $ArgumentType.AllowNull)
    $types = @()
    if ($null -ne $ArgumentType) {
        $types = @($ArgumentType.Type)
    }

    if ($null -eq $Value) {
        if ($allowNull) {
            return
        }

        throw "$($Description) can't be null."
    }

    # no types means any type
    if ($types.Length -eq 0) {
        return
    }

    foreach ($type in $types) {
        if (Test-LoomArgumentTypeMatch -Value $Value -Type $type) {
            return
        }
    }

    $expected = ($types | ForEach-Object { "[$(Get-LoomTypeDisplayName -Type $_)]" }) -join ' or '
    throw "$($Description) must be $($expected), but got [$(Get-LoomTypeName -Value $Value)]."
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

function Test-LoomArgumentTypeEntry {
    param(
        [Parameter()]
        [hashtable]
        $ArgumentType
    )

    # is this an entry built by New-LoomArgumentType
    return (($null -ne $ArgumentType) -and ($ArgumentType.IsLoomArgumentType -eq $true))
}
