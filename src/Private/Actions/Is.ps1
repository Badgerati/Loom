function Register-LoomActionIs {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'is')
    }

    Register-LoomActionIsFilter -Parameters $params
}

function Register-LoomActionIsFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'

    $boolOutput = New-LoomOutputType -Type ([bool])

    Add-LoomAction @Parameters -Name 'string' -OutputType $boolOutput -ScriptBlock {
        return $Loom.Value -is [string]
    }

    Add-LoomAction @Parameters -Name 'bool' -OutputType $boolOutput -ScriptBlock {
        return $Loom.Value -is [bool]
    }

    Add-LoomAction @Parameters -Name 'int' -OutputType $boolOutput -ScriptBlock {
        return $Loom.Value -is [int]
    }

    Add-LoomAction @Parameters -Name 'long' -OutputType $boolOutput -ScriptBlock {
        return $Loom.Value -is [long]
    }

    Add-LoomAction @Parameters -Name 'decimal' -OutputType $boolOutput -ScriptBlock {
        return Test-LoomDecimal -Value $Loom.Value
    }

    Add-LoomAction @Parameters -Name 'array' -OutputType $boolOutput -ScriptBlock {
        return Test-LoomArray -Value $Loom.Value
    }

    Add-LoomAction @Parameters -Name 'dict' -OutputType $boolOutput -ScriptBlock {
        return $Loom.Value -is [System.Collections.IDictionary]
    }
}