function Register-LoomActionVar {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'var' -Alias 'v')
    }

    Register-LoomActionVarProperty -Parameters $params
}

function Register-LoomActionVarProperty {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Property'

    Add-LoomAction @Parameters -Name '*' -ScriptBlock {
        return Read-LoomVariable -Context $Loom.Context -Name $Loom.Name
    }
}