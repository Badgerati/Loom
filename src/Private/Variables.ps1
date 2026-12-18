# Variable names are letters, digits and "_" - exactly what "var:name" can read. Everything that creates a variable
# checks this: Set-LoomVariable, and ConvertTo-LoomVariableTable for -Variables and the values passed to an include.
# Dictionary keys without quotes follow the same rule (Test-LoomName).
#
# Reading a variable that doesn't exist throws, unless Defaults.MissingVariable is 'Null' (Read-LoomVariable, for
# var:name and loom:vars). One set to $null exists. loom:default and loom:coalesce accept a missing variable, but only a
# "var:name" given to them directly: Test-LoomMissingVariable checks for that before it's read, so nothing has to catch
# an error. It's used for a piped value (Invoke-LoomAst), a first argument (Invoke-LoomResolverAction), and coalesce's
# other arguments. A blocked variable is never reported as missing, so it's read, and throws the access error.

function Test-LoomName {
    param(
        [Parameter()]
        [string]
        $Name
    )

    return ($Name -match '^\w+\z')
}

function Assert-LoomVariableName {
    param(
        [Parameter()]
        [string]
        $Name
    )

    if (!(Test-LoomName -Name $Name)) {
        throw "Invalid variable name: '$($Name)'. Names can only have letters, digits and '_'."
    }
}

function ConvertTo-LoomVariableTable {
    param(
        [Parameter()]
        [System.Collections.IDictionary]
        $Values
    )

    # a copy of the values as variables, so templates can't change the original - keys are strings, as "var:name" only
    # finds those
    $table = @{}
    if ($null -ne $Values) {
        foreach ($key in $Values.Keys) {
            Assert-LoomVariableName -Name ([string]$key)
            $table[[string]$key] = $Values[$key]
        }
    }

    return $table
}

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

function Read-LoomVariable {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $Name
    )

    $scope = Find-LoomVariableScope -Context $Context -Name $Name
    if ($null -ne $scope) {
        return , $scope[$Name]
    }

    # a context built by hand may not have the setting, which then throws
    if ($Context.Defaults.MissingVariable -ieq 'Null') {
        return $null
    }

    throw "Variable '$($Name)' doesn't exist. Use 'default' for a fallback, or 'hasvar' to check for it."
}

function Test-LoomMissingVariable {
    param(
        [Parameter()]
        [object]
        $Ast,

        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    # is the AST only "var:name", for a variable that doesn't exist? false for anything else, which is then evaluated
    # as normal, along with its own errors
    $stages = @($Ast)
    if (($stages.Count -ne 1) -or ($stages[0].Type -ine 'Resolver') -or ($stages[0].Arguments.Count -gt 0)) {
        return $false
    }

    $name = $stages[0].Name
    $namespace = $stages[0].Namespace
    if ([string]::IsNullOrEmpty($namespace)) {
        $namespace = $Context.Defaults.Namespace
    }

    if ((Resolve-LoomNamespace -Context $Context -Namespace $namespace) -ine 'var') {
        return $false
    }

    # a custom action in the var namespace isn't a variable
    if ($Context.Actions['var'].ContainsKey($name)) {
        return $false
    }

    return ((Test-LoomAccess -Context $Context -Namespace 'var' -Name $name) -and
        ($null -eq (Find-LoomVariableScope -Context $Context -Name $name)))
}

function Test-LoomFallbackAction {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Resolver,

        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    # is this one of the actions that accepts a missing variable?
    if (($Resolver.Type -ine 'Resolver') -or (@('default', 'coalesce') -notcontains $Resolver.Name)) {
        return $false
    }

    $namespace = $Resolver.Namespace
    if ([string]::IsNullOrEmpty($namespace)) {
        $namespace = $Context.Defaults.Namespace
    }

    return ((Resolve-LoomNamespace -Context $Context -Namespace $namespace) -ieq 'loom')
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

function Get-LoomVisibleVariable {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    # a copy of every variable that "var:name" could read, sorted by name. the outermost scope goes first, so an inner
    # scope's variable replaces an outer one with the same name
    $scopes = @($Context.Variables) + @($Context.Scopes)
    $values = @{}

    foreach ($scope in $scopes) {
        if ($null -eq $scope) {
            continue
        }

        foreach ($key in $scope.Keys) {
            # a custom action may have written to $Context.Variables directly, with a name "var:name" can't find
            if (($key -isnot [string]) -or !(Test-LoomName -Name $key)) {
                continue
            }

            # leave out any the access rules block - without an error, which would give away their names
            if (Test-LoomAccess -Context $Context -Namespace 'var' -Name $key) {
                $values[$key] = $scope[$key]
            }
        }
    }

    $names = [string[]]@($values.Keys)
    [array]::Sort($names, [System.StringComparer]::OrdinalIgnoreCase)

    $result = [ordered]@{}
    foreach ($name in $names) {
        $result[$name] = $values[$name]
    }

    return $result
}
