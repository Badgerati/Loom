function Resolve-LoomActionByType {
    param(
        [Parameter(Mandatory = $true)]
        [string]
        $Name,

        [Parameter()]
        [object]
        $Value,

        # the generic action's arguments, already evaluated - so they aren't evaluated again
        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]]
        $ArgumentValues = @(),

        [Parameter()]
        [hashtable]
        $Context,

        [Parameter()]
        [object]
        $Default
    )

    $params = @{
        Name           = $Name
        Value          = $Value
        ArgumentValues = $ArgumentValues
        Context        = $Context
        InPipeline     = $true
        Internal       = $true
    }

    # strings and dictionaries first, because they're also IEnumerable
    if ($Value -is [string]) {
        return Invoke-LoomResolverAction -Namespace 'string' @params
    }

    if ($Value -is [System.Collections.IDictionary]) {
        return Invoke-LoomResolverAction -Namespace 'dict' @params
    }

    if ($Value -is [System.Collections.IEnumerable]) {
        return Invoke-LoomResolverAction -Namespace 'array' @params
    }

    # return raw value, or default if provided
    if ($PSBoundParameters.ContainsKey('Default')) {
        return , $Default
    }

    return , $Value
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

function Register-LoomActionInbuilt {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    Register-LoomActionLoom -Context $Context
    Register-LoomActionEach -Context $Context
    Register-LoomActionVar -Context $Context
    Register-LoomActionEnv -Context $Context
    Register-LoomActionTemplate -Context $Context

    Register-LoomActionString -Context $Context
    Register-LoomActionInt -Context $Context
    Register-LoomActionDouble -Context $Context
    Register-LoomActionBool -Context $Context
    Register-LoomActionArray -Context $Context
    Register-LoomActionDict -Context $Context

    Register-LoomActionAs -Context $Context
    Register-LoomActionIs -Context $Context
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
