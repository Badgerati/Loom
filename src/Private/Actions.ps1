function ConvertTo-LoomNumber {
    param(
        [Parameter()]
        [object]
        $Value
    )

    # any number, or text holding one, as a decimal - or null if it isn't one, or doesn't fit. bools are 1 or 0
    if (($Value -is [bool]) -or ($Value -is [enum]) -or (Test-LoomNumber -Value $Value)) {
        return ConvertTo-LoomDecimal -Value $Value
    }

    if ($Value -isnot [string]) {
        return $null
    }

    # digits, with an optional sign, decimals and exponent. a cast also takes "1kb" in PowerShell 7, and "1,5" as 15
    $number = [decimal]0
    if (![decimal]::TryParse($Value, [System.Globalization.NumberStyles]::Float, [cultureinfo]::InvariantCulture, [ref]$number)) {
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

    if ($Value -is [long]) {
        return 'long'
    }

    # one type to a template, as values from PowerShell are usually doubles
    if (Test-LoomDecimal -Value $Value) {
        return 'decimal'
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

function Get-LoomWiderNumberType {
    param(
        [Parameter(Mandatory = $true)]
        [string]
        $Left,

        [Parameter(Mandatory = $true)]
        [string]
        $Right
    )

    # the type that can hold both, by the names from Get-LoomTypeName - or null if either isn't a number type
    $types = @('int', 'long', 'decimal')
    $leftIndex = $types.IndexOf($Left)
    $rightIndex = $types.IndexOf($Right)

    if (($leftIndex -lt 0) -or ($rightIndex -lt 0)) {
        return $null
    }

    return $types[[math]::Max($leftIndex, $rightIndex)]
}

function Test-LoomDecimal {
    param(
        [Parameter()]
        [object]
        $Value
    )

    # is it a number that can have decimals? to a template these are all "decimal", though its own are always [decimal]
    return (($Value -is [decimal]) -or ($Value -is [double]) -or ($Value -is [single]))
}

function ConvertTo-LoomDecimal {
    param(
        # any number
        [Parameter(Mandatory = $true)]
        [object]
        $Value
    )

    # null if it doesn't fit: too big, too close to zero, NaN or infinity
    if ($Value -is [decimal]) {
        return $Value
    }

    $isDouble = $Value -is [double]
    if (!$isDouble -and ($Value -isnot [single])) {
        return [System.Convert]::ToDecimal($Value)
    }

    if ([double]::IsNaN($Value) -or [double]::IsInfinity($Value)) {
        return $null
    }

    # a double holds every whole number up to 2^53
    if ($isDouble -and ([math]::Abs($Value) -le 9007199254740992) -and ([math]::Truncate($Value) -eq $Value)) {
        return [decimal][long]$Value
    }

    # otherwise, only its first 15 digits are reliable, or 7 for a single. go through text to drop the rest, as a cast
    # keeps them in PowerShell 7, so 0.1 would be 0.1000000000000000055511151231
    $format = if ($isDouble) { 'G15' } else { 'G7' }
    $invariant = [cultureinfo]::InvariantCulture
    $number = [decimal]0
    if (![decimal]::TryParse($Value.ToString($format, $invariant), [System.Globalization.NumberStyles]::Float, $invariant, [ref]$number)) {
        return $null
    }

    if (($number -eq 0) -and ($Value -ne 0)) {
        return $null
    }

    return $number
}

function Invoke-LoomDecimalOperation {
    param(
        [Parameter(Mandatory = $true)]
        [decimal]
        $Left,

        [Parameter(Mandatory = $true)]
        [decimal]
        $Right,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Add', 'Subtract', 'Multiply', 'Divide')]
        [string]
        $Operation,

        [Parameter(Mandatory = $true)]
        [string]
        $ActionName
    )

    try {
        return [decimal]::$Operation($Left, $Right)
    }
    catch {
        if ($null -eq (Get-LoomInnerException -Exception $_.Exception -Type ([System.OverflowException]))) {
            throw
        }

        throw "The '$($ActionName)' action result doesn't fit in a [decimal]."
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
        throw "The '$($ActionName)' action result is too big for an [int]: $($Value). Use '$($ActionName -replace '^int:', 'long:')' for bigger numbers."
    }

    if ($Value -lt [int]::MinValue) {
        throw "The '$($ActionName)' action result is too small for an [int]: $($Value). Use '$($ActionName -replace '^int:', 'long:')' for bigger numbers."
    }

    return [int]$Value
}

function ConvertTo-LoomLong {
    param(
        [Parameter(Mandatory = $true)]
        [bigint]
        $Value,

        [Parameter(Mandatory = $true)]
        [string]
        $ActionName
    )

    # the maths is done with [bigint], as PowerShell turns a [long] that overflows into a double, which loses digits
    if ($Value -gt [long]::MaxValue) {
        throw "The '$($ActionName)' action result is too big for a [long]: $($Value)."
    }

    if ($Value -lt [long]::MinValue) {
        throw "The '$($ActionName)' action result is too small for a [long]: $($Value)."
    }

    return [long]$Value
}

function ConvertTo-LoomCount {
    param(
        [Parameter(Mandatory = $true)]
        [object]
        $Value,

        [Parameter(Mandatory = $true)]
        [string]
        $ActionName
    )

    # a count, length or position given as an [int] or [decimal] - any remainder is dropped, as in int:divide
    if ($Value -is [int]) {
        return $Value
    }

    $count = [math]::Truncate($Value)
    if (($count -gt [int]::MaxValue) -or ($count -lt [int]::MinValue)) {
        throw "The '$($ActionName)' action argument doesn't fit in an [int]: $($Value)."
    }

    return [int]$count
}

function Get-LoomRange {
    param(
        # the start, end and step - or the start and end, or only the end
        [Parameter(Mandatory = $true)]
        [object[]]
        $Arguments,

        # the type of each item
        [Parameter(Mandatory = $true)]
        [type]
        $Type,

        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $ActionName
    )

    # worked out as decimals, which hold every [long]
    $values = [decimal[]]$Arguments
    $start = [decimal]1
    $end = $values[0]
    $step = [decimal]1

    if ($values.Count -ge 2) {
        $start = $values[0]
        $end = $values[1]
    }

    if ($values.Count -ge 3) {
        $step = $values[2]
    }

    if ($step -eq 0) {
        throw "The '$($ActionName)' action step can't be zero."
    }

    if (($step -gt 0) -and ($start -gt $end)) {
        throw "The '$($ActionName)' action start value must be less than or equal to the end value."
    }

    if (($step -lt 0) -and ($start -lt $end)) {
        throw "The '$($ActionName)' action start value must be greater than or equal to the end value, as the step is negative."
    }

    # check the size as a double first, as a huge range can be too many items for a decimal
    $size = [math]::Floor(([double]$end - [double]$start) / [double]$step) + 1
    if ($size -lt [int]::MaxValue) {
        try {
            $size = [double]([math]::Floor(($end - $start) / $step) + 1)
        }
        catch {
            throw "The '$($ActionName)' action arguments are too far apart for a range."
        }
    }

    Assert-LoomSizeLimit -Size $size -Context $Context -Kind Range -ActionName $ActionName

    $items = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $size; $i++) {
        $items.Add([System.Convert]::ChangeType($start + ($i * $step), $Type))
    }

    return , $items.ToArray()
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
