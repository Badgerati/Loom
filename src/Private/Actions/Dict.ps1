function Register-LoomActionDict {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $params = @{
        Namespace  = 'dict'
        Context    = $Context
        NoPassThru = $true
    }

    Register-LoomNamespace @params -Alias 'dct'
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

    Register-LoomAction @Parameters -Name 'keys' -ScriptBlock {
        return , @($Loom.Value.Keys)
    }

    Register-LoomAction @Parameters -Name 'values' -ScriptBlock {
        return , @($Loom.Value.Values)
    }

    Register-LoomAction @Parameters @keyArgument -Name 'contains' -ScriptBlock {
        return $Loom.Value.Contains($Loom.Arguments[0])
    }

    Register-LoomAction @Parameters -Name 'length' -ScriptBlock {
        return $Loom.Value.Count
    }

    Register-LoomAction @Parameters -Name 'isempty' -ScriptBlock {
        return ($Loom.Value.Count -eq 0)
    }

    Register-LoomAction @Parameters @keyArgument -Name 'get' -ScriptBlock {
        $key = $Loom.Arguments[0]
        if (!$Loom.Value.Contains($key)) {
            return $null
        }

        return , $Loom.Value[$key]
    }
}
