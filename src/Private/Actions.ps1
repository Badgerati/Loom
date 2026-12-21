function ConvertTo-LoomNumber {
    param(
        [Parameter()]
        [object]
        $Value
    )

    # any number, or text holding one, as a double - or null if it isn't one. bools are 1 or 0
    if (($Value -is [bool]) -or ($Value -is [enum]) -or (Test-LoomNumber -Value $Value)) {
        return [System.Convert]::ToDouble($Value)
    }

    if ($Value -isnot [string]) {
        return $null
    }

    # digits, with an optional sign, decimals and exponent. a cast also takes "1kb" in PowerShell 7, and "1,5" as 15
    $number = 0.0
    $style = [System.Globalization.NumberStyles]::Float
    if (![double]::TryParse($Value, $style, [cultureinfo]::InvariantCulture, [ref]$number)) {
        return $null
    }

    # PowerShell 7 parses numbers too big for a double as infinity, where 5.1 doesn't parse them
    if ([double]::IsNaN($number) -or [double]::IsInfinity($number)) {
        return $null
    }

    return $number
}

function Get-LoomConvertDefault {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Loom,

        # the type it's converting to, as Loom names it
        [Parameter(Mandatory = $true)]
        [string]
        $Type,

        # an example default, for the error
        [Parameter(Mandatory = $true)]
        [string]
        $Example
    )

    # the value can't be converted, so use the default - which is lazy, so it's only evaluated now
    if ($Loom.Arguments.Count -gt 0) {
        return Invoke-LoomArgument -Loom $Loom -Index 0
    }

    $description = 'null'
    if ($null -ne $Loom.Value) {
        $description = "[$(Get-LoomTypeName -Value $Loom.Value)]"

        # short values are shown, as they're what's wrong
        if (($Loom.Value -is [string]) -and ($Loom.Value.Length -le 50)) {
            $description = "'$($Loom.Value)'"
        }
        elseif (Test-LoomNumber -Value $Loom.Value) {
            $description = ConvertTo-LoomString -Value $Loom.Value
        }
    }

    throw "The '$($Loom.Action)' action can't convert $($description) to [$($Type)]. Give it a default, such as '$($Loom.Action)($($Example))', to avoid this error."
}

function Test-LoomArray {
    param(
        [Parameter()]
        [object]
        $Value
    )

    # an array is any collection, except strings and dictionaries - which are also IEnumerable
    return (($Value -is [System.Collections.IEnumerable]) -and
        ($Value -isnot [string]) -and
        ($Value -isnot [System.Collections.IDictionary]))
}

function Test-LoomRegexMatch {
    param(
        [Parameter()]
        [object[]]
        $Value,

        [Parameter(Mandatory = $true)]
        [string]
        $Pattern,

        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $ActionName
    )

    # a context built by hand may not have a timeout
    $timeout = $Context.Defaults.RegexTimeout
    if ($null -eq $timeout) {
        $timeout = 1000
    }

    $options = [System.Text.RegularExpressions.RegexOptions]::Singleline

    # check the pattern is valid before matching anything
    try {
        $null = [regex]::new($Pattern, $options)
    }
    catch {
        $exception = Get-LoomInnerException -Exception $_.Exception -Type ([System.ArgumentException])
        if ($null -eq $exception) {
            throw
        }

        throw "The '$($ActionName)' action pattern is not a valid regex: $($exception.Message)"
    }

    # the timeout covers all values together, so a long array can't take the timeout once per item
    $timer = [System.Diagnostics.Stopwatch]::StartNew()

    foreach ($item in $Value) {
        $remaining = $timeout - $timer.ElapsedMilliseconds
        if ($remaining -le 0) {
            throw "The '$($ActionName)' action timed out after $($timeout)ms."
        }

        try {
            if ([regex]::IsMatch([string]$item, $Pattern, $options, [timespan]::FromMilliseconds($remaining))) {
                return $true
            }
        }
        catch {
            if ($null -eq (Get-LoomInnerException -Exception $_.Exception -Type ([System.Text.RegularExpressions.RegexMatchTimeoutException]))) {
                throw
            }

            throw "The '$($ActionName)' action timed out after $($timeout)ms."
        }
    }

    return $false
}

function Get-LoomTypeName {
    param(
        [Parameter()]
        [object]
        $Value
    )

    # the type as Loom sees it - matching its namespaces, so any dictionary is "dict" and any collection is "array"
    if ($Value -is [string]) {
        return 'string'
    }

    if ($Value -is [int]) {
        return 'int'
    }

    if ($Value -is [double]) {
        return 'double'
    }

    if ($Value -is [bool]) {
        return 'bool'
    }

    if ($Value -is [System.Collections.IDictionary]) {
        return 'dict'
    }

    if (Test-LoomArray -Value $Value) {
        return 'array'
    }

    return $Value.GetType().FullName
}

function Assert-LoomStringItem {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object]
        $Value,

        [Parameter(Mandatory = $true)]
        [string]
        $ActionName
    )

    $index = 0
    foreach ($item in $Value) {
        $index++
        if ($item -isnot [string]) {
            $type = if ($null -eq $item) { 'null' } else { "[$(Get-LoomTypeName -Value $item)]" }
            throw "The '$($ActionName)' action value must only have [string] items, but item $($index) is $($type)."
        }
    }
}

function Assert-LoomArrayType {
    param(
        [Parameter()]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]
        $Items
    )

    # items can't be null, and must all be the same type - values are never converted implicitly
    $firstType = $null

    for ($i = 0; $i -lt $Items.Count; $i++) {
        if ($null -eq $Items[$i]) {
            throw "Array item $($i + 1) is null, but array items can't be null."
        }

        $type = Get-LoomTypeName -Value $Items[$i]

        if ($null -eq $firstType) {
            $firstType = $type
        }
        elseif ($type -ne $firstType) {
            throw "Array items must all be the same type: item $($i + 1) is [$($type)], but item 1 is [$($firstType)]."
        }
    }
}

function ConvertTo-LoomInt {
    param(
        [Parameter(Mandatory = $true)]
        [object]
        $Value,

        [Parameter(Mandatory = $true)]
        [string]
        $ActionName
    )

    # PowerShell turns whole number maths that overflows into a double, so check it still fits before converting it back
    if ($Value -gt [int]::MaxValue) {
        throw "The '$($ActionName)' action result is too big for an [int]: $($Value)."
    }

    if ($Value -lt [int]::MinValue) {
        throw "The '$($ActionName)' action result is too small for an [int]: $($Value)."
    }

    return [int]$Value
}

function Assert-LoomSizeLimit {
    param(
        [Parameter(Mandatory = $true)]
        [double]
        $Size,

        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [ValidateSet('String', 'Range')]
        [string]
        $Kind,

        [Parameter(Mandatory = $true)]
        [string]
        $ActionName
    )

    # a context built by hand may not have the limits
    if ($Kind -ieq 'String') {
        $limit = $Context.Defaults.MaxStringLength
        $default = 500000
        $unit = 'characters'
    }
    else {
        $limit = $Context.Defaults.MaxRangeSize
        $default = 5000
        $unit = 'items'
    }

    if ($null -eq $limit) {
        $limit = $default
    }

    # the size is a double, so a large calculated size can't overflow before it's checked
    if ($Size -gt $limit) {
        throw "The '$($ActionName)' action result would be $($Size) $($unit), over the limit of $($limit)."
    }
}

function Add-LoomIteration {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    # counts one more loop pass, and throws past Defaults.MaxIterations. it's one budget for every loop in a call -
    # statements and actions - so nested loops can't multiply past it. Invoke-Loom resets it for each call
    $max = $Context.Defaults.MaxIterations
    if ($null -eq $max) {
        $max = 100000
    }

    if ($null -eq $Context.Iterations) {
        $Context.Iterations = 0
    }

    $Context.Iterations++
    if ($Context.Iterations -gt $max) {
        throw "The template ran more than $($max) loop iterations (MaxIterations)."
    }
}

function Get-LoomInnerException {
    param(
        [Parameter()]
        [System.Exception]
        $Exception,

        [Parameter(Mandatory = $true)]
        [type]
        $Type
    )

    # .NET errors are often wrapped, for example in a MethodInvocationException, so check each inner exception
    while ($null -ne $Exception) {
        if ($Exception -is $Type) {
            return $Exception
        }

        $Exception = $Exception.InnerException
    }

    return $null
}

function Invoke-LoomThrow {
    param(
        [Parameter()]
        [string]
        $Message
    )

    # a template's own error, from "throw" or "assert" - with its own error ID, so callers can tell it apart from
    # Loom's errors, such as a syntax or type error
    if ([string]::IsNullOrWhiteSpace($Message)) {
        $Message = 'The template threw an error.'
    }

    $exception = [System.Exception]::new($Message)
    $record = [System.Management.Automation.ErrorRecord]::new($exception, 'LoomTemplateThrow', [System.Management.Automation.ErrorCategory]::OperationStopped, $null)
    throw $record
}
