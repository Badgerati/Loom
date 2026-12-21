function Register-LoomActionAs {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'as')
    }

    Register-LoomActionAsFilter -Parameters $params
}

function Register-LoomActionAsFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'

    $stringOutput = New-LoomOutputType -Type ([string])
    $boolOutput = New-LoomOutputType -Type ([bool])
    $intOutput = New-LoomOutputType -Type ([int])
    $doubleOutput = New-LoomOutputType -Type ([double])
    $arrayOutput = New-LoomOutputType -Type ([array])

    Add-LoomAction @Parameters -Name 'string' -OutputType $stringOutput -ScriptBlock {
        return ConvertTo-LoomString -Value $Loom.Value
    }

    Add-LoomAction @Parameters -Name 'bool' -OutputType $boolOutput -ScriptBlock {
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

    Add-LoomAction @Parameters -Name 'int' -OutputType $intOutput -ScriptBlock {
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

    Add-LoomAction @Parameters -Name 'double' -OutputType $doubleOutput -ScriptBlock {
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

    Add-LoomAction @Parameters -Name 'array' -OutputType $arrayOutput -ScriptBlock {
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