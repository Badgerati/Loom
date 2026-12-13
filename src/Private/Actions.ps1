function Resolve-LoomActionByType {
    param(
        [Parameter(Mandatory = $true)]
        [string]
        $Name,

        [Parameter()]
        [object]
        $Value,

        [Parameter()]
        [hashtable[]]
        $Arguments,

        [Parameter()]
        [hashtable]
        $Context,

        [Parameter()]
        [object]
        $Default
    )

    $params = @{
        Name       = $Name
        Value      = $Value
        Arguments  = $Arguments
        Context    = $Context
        InPipeline = $true
        Internal   = $true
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

    Register-LoomActionString -Context $Context
    Register-LoomActionInt -Context $Context
    Register-LoomActionDouble -Context $Context
    Register-LoomActionBool -Context $Context
    Register-LoomActionArray -Context $Context
    Register-LoomActionDict -Context $Context

    Register-LoomActionAs -Context $Context
    Register-LoomActionIs -Context $Context
}