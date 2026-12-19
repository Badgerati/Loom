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
    $Parameters.ValueType = (New-LoomArgumentType -Type ([System.Collections.IDictionary]))

    $keyArgument = @{
        MinArguments = 1
        MaxArguments = 1
        ArgumentType = (New-LoomArgumentType -Type ([string]))
    }

    Add-LoomAction @Parameters -Name 'keys' -ScriptBlock {
        return , @($Loom.Value.Keys)
    }

    Add-LoomAction @Parameters -Name 'values' -ScriptBlock {
        return , @($Loom.Value.Values)
    }

    Add-LoomAction @Parameters @keyArgument -Name 'contains' -ScriptBlock {
        return $Loom.Value.Contains($Loom.Arguments[0])
    }

    Add-LoomAction @Parameters -Name 'length' -ScriptBlock {
        return $Loom.Value.Count
    }

    Add-LoomAction @Parameters -Name 'isempty' -ScriptBlock {
        return ($Loom.Value.Count -eq 0)
    }

    Add-LoomAction @Parameters @keyArgument -Name 'get' -ScriptBlock {
        $key = $Loom.Arguments[0]
        if (!$Loom.Value.Contains($key)) {
            return $null
        }

        return , $Loom.Value[$key]
    }
}
