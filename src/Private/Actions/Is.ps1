function Register-LoomActionIs {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $params = @{
        Namespace  = 'is'
        Context    = $Context
        NoPassThru = $true
    }

    Register-LoomNamespace @params
    Register-LoomActionIsFilter -Parameters $params
}

function Register-LoomActionIsFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'

    Register-LoomAction @Parameters -Name 'string' -ScriptBlock {
        return $Loom.Value -is [string]
    }

    Register-LoomAction @Parameters -Name 'bool' -ScriptBlock {
        return $Loom.Value -is [bool]
    }

    Register-LoomAction @Parameters -Name 'int' -ScriptBlock {
        return $Loom.Value -is [int]
    }

    Register-LoomAction @Parameters -Name 'double' -ScriptBlock {
        return $Loom.Value -is [double]
    }

    Register-LoomAction @Parameters -Name 'array' -ScriptBlock {
        return Test-LoomArray -Value $Loom.Value
    }

    Register-LoomAction @Parameters -Name 'dict' -ScriptBlock {
        return $Loom.Value -is [System.Collections.IDictionary]
    }
}