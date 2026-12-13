function Register-LoomActionEnv {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $params = @{
        Namespace  = 'env'
        Context    = $Context
        NoPassThru = $true
    }

    Register-LoomNamespace @params
    Register-LoomActionEnvProperty -Parameters $params
}

function Register-LoomActionEnvProperty {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Property'

    Register-LoomAction @Parameters -ScriptBlock {
        $result = [System.Environment]::GetEnvironmentVariable($Loom.Name)
        if ([string]::IsNullOrEmpty($result)) {
            return $null
        }

        return $result
    }
}