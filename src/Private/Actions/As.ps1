function Register-LoomActionAs {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $params = @{
        Namespace  = 'as'
        Context    = $Context
        NoPassThru = $true
    }

    Register-LoomNamespace @params
    Register-LoomActionAsFilter -Parameters $params
}

function Register-LoomActionAsFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'

    Register-LoomAction @Parameters -Name 'string' -ScriptBlock {
        return ConvertTo-LoomString -Value $Loom.Value
    }

    Register-LoomAction @Parameters -Name 'bool' -ScriptBlock {
        if ($Loom.Value -is [bool]) {
            return $Loom.Value
        }

        if (($Loom.Value -ieq 'true') -or ($Loom.Value -eq 1)) {
            return $true
        }

        if (($Loom.Value -ieq 'false') -or ($Loom.Value -eq 0)) {
            return $false
        }

        throw "Cannot convert value of type '$($Loom.Value.GetType().FullName)' to boolean."
    }

    Register-LoomAction @Parameters -Name 'int' -ScriptBlock {
        if ($Loom.Value -is [int]) {
            return $Loom.Value
        }

        try {
            return [int]$Loom.Value
        }
        catch {
            return 0
        }
    }

    Register-LoomAction @Parameters -Name 'double' -ScriptBlock {
        if ($Loom.Value -is [double]) {
            return $Loom.Value
        }

        try {
            return [double]$Loom.Value
        }
        catch {
            return 0.0
        }
    }

    Register-LoomAction @Parameters -Name 'array' -ScriptBlock {
        # null becomes an empty array
        if ($null -eq $Loom.Value) {
            return , @()
        }

        # collections become arrays of their items
        if (Test-LoomArray -Value $Loom.Value) {
            return , @($Loom.Value)
        }

        # anything else, including strings and dictionaries, becomes a single-item array
        return , @(, $Loom.Value)
    }
}