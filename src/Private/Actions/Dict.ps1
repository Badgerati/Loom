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
    $Parameters.ValueType = ([System.Collections.IDictionary])

    Register-LoomAction @Parameters -Name 'keys' -ScriptBlock {
        return , @($Loom.Value.Keys)
    }

    Register-LoomAction @Parameters -Name 'values' -ScriptBlock {
        return , @($Loom.Value.Values)
    }

    Register-LoomAction @Parameters -Name 'contains' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'dict:contains' action requires exactly one argument."
        }

        $key = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if ($key -isnot [string]) {
            throw "The 'dict:contains' action argument must evaluate to a string."
        }

        return $Loom.Value.Contains($key)
    }

    Register-LoomAction @Parameters -Name 'length' -ScriptBlock {
        return $Loom.Value.Count
    }

    Register-LoomAction @Parameters -Name 'isempty' -ScriptBlock {
        return ($Loom.Value.Count -eq 0)
    }

    Register-LoomAction @Parameters -Name 'get' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'dict:get' action requires exactly one argument."
        }

        $key = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if ($key -isnot [string]) {
            throw "The 'dict:get' action argument must evaluate to a string."
        }

        if (!$Loom.Value.Contains($key)) {
            return $null
        }

        return , $Loom.Value[$key]
    }
}