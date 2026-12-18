function Register-LoomActionVar {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $params = @{
        Namespace  = 'var'
        Context    = $Context
        NoPassThru = $true
    }

    Register-LoomNamespace @params -Alias 'v'
    Register-LoomActionVarProperty -Parameters $params
}

function Register-LoomActionVarProperty {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Property'

    Register-LoomAction @Parameters -Name '*' -ScriptBlock {
        return Read-LoomVariable -Context $Loom.Context -Name $Loom.Name
    }
}