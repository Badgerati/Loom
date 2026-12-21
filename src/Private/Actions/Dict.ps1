function Register-LoomActionDict {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'dict' -Alias 'dct')
    }

    Register-LoomActionDictFilter -Parameters $params
}

function Register-LoomActionDictFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'
    $Parameters.ValueType = (New-LoomValueType -Type ([System.Collections.IDictionary]))

    $arrayOutput = New-LoomOutputType -Type ([array])
    $boolOutput = New-LoomOutputType -Type ([bool])
    $intOutput = New-LoomOutputType -Type ([int])

    $keyArgument = @{
        MinArguments = 1
        MaxArguments = 1
        ArgumentType = (New-LoomArgumentType -Type ([string]))
    }

    Add-LoomAction @Parameters -Name 'keys' -OutputType $arrayOutput -ScriptBlock {
        return , @($Loom.Value.Keys)
    }

    Add-LoomAction @Parameters -Name 'values' -OutputType $arrayOutput -ScriptBlock {
        return , @($Loom.Value.Values)
    }

    Add-LoomAction @Parameters @keyArgument -Name 'contains' -OutputType $boolOutput -ScriptBlock {
        return $Loom.Value.Contains($Loom.Arguments[0])
    }

    # the dictionary's own lookup usually ignores case, so check each key
    Add-LoomAction @Parameters @keyArgument -Name 'ccontains' -OutputType $boolOutput -ScriptBlock {
        return Test-LoomArrayItem -Items @($Loom.Value.Keys) -Value $Loom.Arguments[0] -CaseSensitive
    }

    Add-LoomAction @Parameters -Name 'length' -OutputType $intOutput -ScriptBlock {
        return $Loom.Value.Count
    }

    # null counts as empty
    $emptyParameters = $Parameters.Clone()
    $emptyParameters.ValueType = New-LoomValueType -Type ([System.Collections.IDictionary]) -AllowNull

    Add-LoomAction @emptyParameters -Name 'isempty' -OutputType $boolOutput -ScriptBlock {
        return (($null -eq $Loom.Value) -or ($Loom.Value.Count -eq 0))
    }

    Add-LoomAction @Parameters -Name 'get' -MinArguments 1 -MaxArguments 2 -ArgumentType @(
        New-LoomArgumentType -Type ([string])
        New-LoomArgumentType -Lazy -AllowNull
    ) -ScriptBlock {
        $key = $Loom.Arguments[0]
        if (!$Loom.Value.Contains($key) -or ($null -eq $Loom.Value[$key])) {
            # the default, or null without one
            return Invoke-LoomArgument -Loom $Loom -Index 1
        }

        return , $Loom.Value[$key]
    }
}
