# Access rules. $context.Access holds approve/deny lists for collections, for namespaces and, per namespace, for action
# names, set with the public Approve-/Deny- functions; there are no Invoke-Loom parameters for them. Namespaces are
# kept by full name, such as "string" or "acme.date" (src/Private/Collections.ps1).
#
# Invoke-LoomResolverAction calls Assert-LoomAccess after resolving aliases and before running the action, unless every
# rule list is empty - so a new kind of rule has to be added to that check too. Deny wins at
# every level. Once a collection or namespace is approved, a namespace needs its collection or itself to be. Action
# names use -like wildcards; for env and var the name is the variable name. Actions
# never run other actions, so what a template writes is all there is to check. Anything else that reads variables by name, such as core:vars, must check them as "var" names (Test-LoomAccess).
#
# Control statements are checked by collection, in Invoke-LoomStatement (Test-LoomStatementAccess). A denied collection blocks
# its statements, including "loom". Once anything is approved, a custom statement needs its whole collection approved.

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

    # a context built by hand may not have access rules yet, or only some of them
    if ($null -eq $Context.Access) {
        $Context.Access = @{}
    }

    foreach ($key in @('Collections', 'Namespaces')) {
        if ($null -eq $Context.Access[$key]) {
            $Context.Access[$key] = New-LoomAccessRule
        }
    }

    if ($null -eq $Context.Access.Actions) {
        $Context.Access.Actions = @{}
    }

    return $Context.Access
}

function Add-LoomAccessRule {
    param(
        # the approve and deny lists to add to
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Table,

        [Parameter(Mandatory = $true)]
        [string[]]
        $Name,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Approve', 'Deny')]
        [string]
        $Rule
    )

    foreach ($n in $Name) {
        if ($Table[$Rule] -notcontains $n) {
            $Table[$Rule] += $n
        }
    }
}

function Add-LoomAccessCollection {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string[]]
        $Name,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Approve', 'Deny')]
        [string]
        $Rule
    )

    Assert-LoomTable -Value $Context -Type Context

    # find every collection first, so an unknown one leaves the context untouched
    $resolved = @(foreach ($n in $Name) {
            (Find-LoomCollection -Context $Context -Name $n).Name
        })

    $access = Initialize-LoomAccess -Context $Context
    Add-LoomAccessRule -Table $access.Collections -Name $resolved -Rule $Rule
}

function Add-LoomAccessNamespace {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $Collection,

        [Parameter(Mandatory = $true)]
        [string[]]
        $Namespace,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Approve', 'Deny')]
        [string]
        $Rule
    )

    Assert-LoomTable -Value $Context -Type Context

    # find every namespace first, so an unknown one leaves the context untouched
    $resolved = @(foreach ($ns in $Namespace) {
            (Find-LoomNamespace -Context $Context -Namespace "$($Collection).$($ns)").FullName
        })

    $access = Initialize-LoomAccess -Context $Context
    Add-LoomAccessRule -Table $access.Namespaces -Name $resolved -Rule $Rule
}

function Add-LoomAccessAction {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $Collection,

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

    Assert-LoomTable -Value $Context -Type Context

    $fullName = (Find-LoomNamespace -Context $Context -Namespace "$($Collection).$($Namespace)").FullName
    $access = Initialize-LoomAccess -Context $Context

    if (!$access.Actions.ContainsKey($fullName)) {
        $access.Actions[$fullName] = New-LoomAccessRule
    }

    Add-LoomAccessRule -Table $access.Actions[$fullName] -Name $Name -Rule $Rule
}

function Test-LoomAccessRule {
    param(
        [Parameter(Mandatory = $true)]
        [string]
        $Value,

        [Parameter(Mandatory = $true)]
        [hashtable]
        $Rule
    )

    # deny always wins
    foreach ($pattern in $Rule.Deny) {
        if ($Value -like $pattern) {
            return $false
        }
    }

    # an empty approve list allows everything
    if ($Rule.Approve.Count -eq 0) {
        return $true
    }

    foreach ($pattern in $Rule.Approve) {
        if ($Value -like $pattern) {
            return $true
        }
    }

    return $false
}

function Test-LoomStatementAccess {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $Collection
    )

    # are the collection's control statements allowed? they aren't in a namespace, so it's the whole collection that counts
    $access = $Context.Access
    if ($null -eq $access) {
        return $true
    }

    if ($access.Collections.Deny -contains $Collection) {
        return $false
    }

    # the built-in ones don't need approving, or using "@if" would mean approving every built-in namespace too
    if ($Collection -ieq 'loom') {
        return $true
    }

    if (($access.Collections.Approve.Count -eq 0) -and ($access.Namespaces.Approve.Count -eq 0)) {
        return $true
    }

    return ($access.Collections.Approve -contains $Collection)
}

function Test-LoomNamespaceAccess {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        # the full name
        [Parameter(Mandatory = $true)]
        [string]
        $Namespace
    )

    # a context built by hand, without access rules, allows everything
    $access = $Context.Access
    if ($null -eq $access) {
        return $true
    }

    $collection = 'loom'
    $index = $Namespace.IndexOf('.')
    if ($index -ge 0) {
        $collection = $Namespace.Substring(0, $index)
    }

    # deny always wins, for the collection or the namespace
    if (($access.Collections.Deny -contains $collection) -or ($access.Namespaces.Deny -contains $Namespace)) {
        return $false
    }

    # with nothing approved, everything is allowed - otherwise, the collection or the namespace must be
    if (($access.Collections.Approve.Count -eq 0) -and ($access.Namespaces.Approve.Count -eq 0)) {
        return $true
    }

    return (($access.Collections.Approve -contains $collection) -or ($access.Namespaces.Approve -contains $Namespace))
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

    # the namespace must be allowed, and then the action within it - action names can use wildcards
    if (!(Test-LoomNamespaceAccess -Context $Context -Namespace $Namespace)) {
        return $false
    }

    $rules = $Context.Access.Actions
    if (($null -ne $rules) -and $rules.ContainsKey($Namespace)) {
        return (Test-LoomAccessRule -Value $Name -Rule $rules[$Namespace])
    }

    return $true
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
