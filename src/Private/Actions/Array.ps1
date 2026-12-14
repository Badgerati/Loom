function Register-LoomActionArray {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $params = @{
        Namespace  = 'array'
        Context    = $Context
        NoPassThru = $true
    }

    Register-LoomNamespace @params -Alias 'arr'
    Register-LoomActionArrayFilter -Parameters $params
}

function Register-LoomActionArrayFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'
    $Parameters.ValueType = (New-LoomArgumentType -Type ([array]))

    Register-LoomAction @Parameters -Name 'upper' -ScriptBlock {
        $results = foreach ($item in $Loom.Value) {
            , (Resolve-LoomActionByType -Name 'upper' -Value $item -Context $Loom.Context)
        }

        return , @($results)
    }

    Register-LoomAction @Parameters -Name 'lower' -ScriptBlock {
        $results = foreach ($item in $Loom.Value) {
            , (Resolve-LoomActionByType -Name 'lower' -Value $item -Context $Loom.Context)
        }

        return , @($results)
    }

    Register-LoomAction @Parameters -Name 'contains' -MinArguments 1 -MaxArguments 1 -ArgumentType @(
        New-LoomArgumentType -AllowNull
    ) -ScriptBlock {
        return $Loom.Value -ccontains $Loom.Arguments[0]
    }

    Register-LoomAction @Parameters -Name 'matches' -MinArguments 1 -MaxArguments 1 -ArgumentType @(
        New-LoomArgumentType -Type ([string])
    ) -ScriptBlock {
        return Test-LoomRegexMatch -Value @($Loom.Value) -Pattern $Loom.Arguments[0] -Context $Loom.Context -ActionName 'array:matches'
    }

    Register-LoomAction @Parameters -Name 'join' -MaxArguments 1 -ArgumentType @(
        New-LoomArgumentType -Type ([string]) -Default ' '
    ) -ScriptBlock {
        return ($Loom.Value | ForEach-Object { ConvertTo-LoomString -Value $_ }) -join $Loom.Arguments[0]
    }

    Register-LoomAction @Parameters -Name 'length' -ScriptBlock {
        return $Loom.Value.Count
    }

    Register-LoomAction @Parameters -Name 'isempty' -ScriptBlock {
        return ($Loom.Value.Count -eq 0)
    }

    Register-LoomAction @Parameters -Name 'get' -MinArguments 1 -MaxArguments 1 -ArgumentType @(
        New-LoomArgumentType -Type ([int])
    ) -ScriptBlock {
        $index = $Loom.Arguments[0]
        if (($index -ge $Loom.Value.Count) -or ($index -lt - $Loom.Value.Count)) {
            return $null
        }

        return , $Loom.Value[$index]
    }
}
