function Register-LoomActionBool {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'bool' -Alias 'bl')
    }

    Register-LoomActionBoolFunction -Parameters $params
}

function Register-LoomActionBoolFunction {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Function'

    $boolOutput = New-LoomOutputType -Type ([bool])

    Add-LoomAction @Parameters -Name 'random' -OutputType $boolOutput -ScriptBlock {
        return [bool](Get-Random -Minimum 0 -Maximum 2)
    }
}