function Register-LoomActionEnv {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'env')
    }

    Register-LoomActionEnvProperty -Parameters $params
}

function Register-LoomActionEnvProperty {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Property'

    Add-LoomAction @Parameters -OutputType (New-LoomOutputType -Type ([string]) -AllowNull) -ScriptBlock {
        $result = [System.Environment]::GetEnvironmentVariable($Loom.Name)
        if ([string]::IsNullOrEmpty($result)) {
            return $null
        }

        return $result
    }
}