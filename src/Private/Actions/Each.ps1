function Register-LoomActionEach {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $params = @{
        Namespace  = 'each'
        Context    = $Context
        NoPassThru = $true
    }

    Register-LoomNamespace @params
    Register-LoomActionEachProperty -Parameters $params
}

function Register-LoomActionEachProperty {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Property'

    Register-LoomAction @Parameters -Name 'value' -ScriptBlock {
        return , $Loom.Metadata.Value
    }

    Register-LoomAction @Parameters -Name 'index' -ScriptBlock {
        return [int]$Loom.Metadata.Index
    }

    #TODO: each:key for dictionaries and hashtables
}