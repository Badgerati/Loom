function Register-LoomActionBool {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $params = @{
        Namespace  = 'bool'
        Context    = $Context
        NoPassThru = $true
    }

    Register-LoomNamespace @params -Alias 'bl'
    Register-LoomActionBoolFunction -Parameters $params
}

function Register-LoomActionBoolFunction {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Function'

    Register-LoomAction @Parameters -Name 'random' -ScriptBlock {
        return [bool](Get-Random -Minimum 0 -Maximum 2)
    }
}