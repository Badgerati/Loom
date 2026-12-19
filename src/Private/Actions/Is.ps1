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

    Add-LoomAction @Parameters -Name 'string' -ScriptBlock {
        return $Loom.Value -is [string]
    }

    Add-LoomAction @Parameters -Name 'bool' -ScriptBlock {
        return $Loom.Value -is [bool]
    }

    Add-LoomAction @Parameters -Name 'int' -ScriptBlock {
        return $Loom.Value -is [int]
    }

    Add-LoomAction @Parameters -Name 'double' -ScriptBlock {
        return $Loom.Value -is [double]
    }

    Add-LoomAction @Parameters -Name 'array' -ScriptBlock {
        return Test-LoomArray -Value $Loom.Value
    }

    Add-LoomAction @Parameters -Name 'dict' -ScriptBlock {
        return $Loom.Value -is [System.Collections.IDictionary]
    }
}