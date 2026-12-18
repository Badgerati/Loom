# Access rules. $context.Access holds approve/deny lists for namespaces and, per namespace, action names, set with the
# public Approve-/Deny-LoomNamespace and Approve-/Deny-LoomAction; there are no Invoke-Loom parameters for them.
# Invoke-LoomResolverAction calls Assert-LoomAccess after resolving aliases and before running the action. Deny wins;
# an empty approve list allows everything; names use -like wildcards; for env and var the name is the variable name.
# Internal routing (Resolve-LoomActionByType) passes -Internal to skip the check. New dispatch paths must be checked,
# or pass -Internal only when routing. Anything else that reads variables by name, such as loom:vars, must check them
# as "var" names (Test-LoomAccess).

function Resolve-LoomNamespace {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $Namespace
    )

    # a namespace's own name wins over an alias with the same name
    if ($Context.Actions.ContainsKey($Namespace)) {
        return $Namespace
    }

    if ($Context.Aliases.ContainsKey($Namespace)) {
        return $Context.Aliases[$Namespace]
    }

    throw "Unknown namespace: '$($Namespace)'"
}

function New-LoomAccessRule {
    return @{
        Approve = @()
        Deny    = @()
    }
}

function Initialize-LoomAccess {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    # a context built by hand may not have access rules yet
    if ($null -eq $Context.Access) {
        $Context.Access = @{
            Namespaces = New-LoomAccessRule
            Actions    = @{}
        }
    }

    return $Context.Access
}

function Add-LoomAccessNamespace {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string[]]
        $Namespace,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Approve', 'Deny')]
        [string]
        $Rule
    )

    # resolve every namespace first, so an unknown one leaves the context untouched
    $resolved = @(foreach ($ns in $Namespace) {
            Resolve-LoomNamespace -Context $Context -Namespace $ns
        })

    $access = Initialize-LoomAccess -Context $Context

    foreach ($ns in $resolved) {
        if ($access.Namespaces[$Rule] -notcontains $ns) {
            $access.Namespaces[$Rule] += $ns
        }
    }
}

function Add-LoomAccessAction {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $Namespace,

        [Parameter(Mandatory = $true)]
        [string[]]
        $Name,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Approve', 'Deny')]
        [string]
        $Rule
    )

    $Namespace = Resolve-LoomNamespace -Context $Context -Namespace $Namespace
    $access = Initialize-LoomAccess -Context $Context

    if (!$access.Actions.ContainsKey($Namespace)) {
        $access.Actions[$Namespace] = New-LoomAccessRule
    }

    foreach ($n in $Name) {
        if ($access.Actions[$Namespace][$Rule] -notcontains $n) {
            $access.Actions[$Namespace][$Rule] += $n
        }
    }
}

function Test-LoomAccessRule {
    param(
        [Parameter(Mandatory = $true)]
        [string]
        $Value,

        [Parameter(Mandatory = $true)]
        [hashtable]
        $Rule,

        [switch]
        $Wildcard
    )

    # deny always wins
    foreach ($pattern in $Rule.Deny) {
        if (($Wildcard -and ($Value -like $pattern)) -or (!$Wildcard -and ($Value -ieq $pattern))) {
            return $false
        }
    }

    # an empty approve list allows everything
    if ($Rule.Approve.Count -eq 0) {
        return $true
    }

    foreach ($pattern in $Rule.Approve) {
        if (($Wildcard -and ($Value -like $pattern)) -or (!$Wildcard -and ($Value -ieq $pattern))) {
            return $true
        }
    }

    return $false
}

function Test-LoomAccess {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $Namespace,

        [Parameter(Mandatory = $true)]
        [string]
        $Name
    )

    # a context built by hand, without access rules, allows everything
    $access = $Context.Access
    if ($null -eq $access) {
        return $true
    }

    # the namespace must be allowed, and then the action within it - action names can use wildcards
    $allowed = Test-LoomAccessRule -Value $Namespace -Rule $access.Namespaces

    if ($allowed -and $access.Actions.ContainsKey($Namespace)) {
        $allowed = Test-LoomAccessRule -Value $Name -Rule $access.Actions[$Namespace] -Wildcard
    }

    return $allowed
}

function Assert-LoomAccess {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $Namespace,

        [Parameter(Mandatory = $true)]
        [string]
        $Name
    )

    if (!(Test-LoomAccess -Context $Context -Namespace $Namespace -Name $Name)) {
        throw "Access to '$($Namespace):$($Name)' is not allowed."
    }
}
