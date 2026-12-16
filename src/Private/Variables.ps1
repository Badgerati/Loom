function Find-LoomVariableScope {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $Name
    )

    # the innermost scope holding the variable, then the context's own variables - or $null, if none hold it
    if ($null -ne $Context.Scopes) {
        for ($i = $Context.Scopes.Count - 1; $i -ge 0; $i--) {
            if ($Context.Scopes[$i].ContainsKey($Name)) {
                return , $Context.Scopes[$i]
            }
        }
    }

    if (($null -ne $Context.Variables) -and $Context.Variables.ContainsKey($Name)) {
        return , $Context.Variables
    }

    return $null
}

function Get-LoomCurrentScope {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    # the innermost scope, where new variables are created - the context's own variables when no scope is open
    if (($null -ne $Context.Scopes) -and ($Context.Scopes.Count -gt 0)) {
        return , $Context.Scopes[$Context.Scopes.Count - 1]
    }

    if ($null -eq $Context.Variables) {
        $Context.Variables = @{}
    }

    return , $Context.Variables
}

function Push-LoomScope {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    if ($null -eq $Context.Scopes) {
        $Context.Scopes = [System.Collections.Generic.List[hashtable]]::new()
    }

    $Context.Scopes.Add(@{})
}

function Pop-LoomScope {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    if (($null -ne $Context.Scopes) -and ($Context.Scopes.Count -gt 0)) {
        $Context.Scopes.RemoveAt($Context.Scopes.Count - 1)
    }
}
