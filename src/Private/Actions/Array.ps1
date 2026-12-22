function Register-LoomActionArray {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'array' -Alias 'arr')
    }

    Register-LoomActionArrayFilter -Parameters $params
}

function Register-LoomActionArrayFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'
    $Parameters.ValueType = (New-LoomValueType -Type ([array]))

    $arrayOutput = New-LoomOutputType -Type ([array])
    $boolOutput = New-LoomOutputType -Type ([bool])
    $stringOutput = New-LoomOutputType -Type ([string])
    $intOutput = New-LoomOutputType -Type ([int])

    Add-LoomAction @Parameters -Name 'upper' -OutputType $arrayOutput -ScriptBlock {
        Assert-LoomStringItem -Value $Loom.Value -ActionName $Loom.Action
        return , @(foreach ($item in $Loom.Value) { $item.ToUpperInvariant() })
    }

    Add-LoomAction @Parameters -Name 'lower' -OutputType $arrayOutput -ScriptBlock {
        Assert-LoomStringItem -Value $Loom.Value -ActionName $Loom.Action
        return , @(foreach ($item in $Loom.Value) { $item.ToLowerInvariant() })
    }

    Add-LoomAction @Parameters -Name 'contains' -OutputType $boolOutput -MinArguments 1 -MaxArguments 1 -ArgumentType @(
        New-LoomArgumentType -AllowNull
    ) -ScriptBlock {
        return Test-LoomArrayItem -Items $Loom.Value -Value $Loom.Arguments[0]
    }

    Add-LoomAction @Parameters -Name 'ccontains' -OutputType $boolOutput -MinArguments 1 -MaxArguments 1 -ArgumentType @(
        New-LoomArgumentType -AllowNull
    ) -ScriptBlock {
        return Test-LoomArrayItem -Items $Loom.Value -Value $Loom.Arguments[0] -CaseSensitive
    }

    Add-LoomAction @Parameters -Name 'matches' -OutputType $boolOutput -MinArguments 1 -MaxArguments 1 -ArgumentType @(
        New-LoomArgumentType -Type ([string])
    ) -ScriptBlock {
        return Test-LoomRegexMatch -Value @($Loom.Value) -Pattern $Loom.Arguments[0] -Context $Loom.Context -ActionName 'array:matches'
    }

    Add-LoomAction @Parameters -Name 'join' -OutputType $stringOutput -MaxArguments 1 -ArgumentType @(
        New-LoomArgumentType -Type ([string]) -Default ' '
    ) -ScriptBlock {
        return ($Loom.Value | ForEach-Object { ConvertTo-LoomString -Value $_ }) -join $Loom.Arguments[0]
    }

    Add-LoomAction @Parameters -Name 'length' -OutputType $intOutput -ScriptBlock {
        return $Loom.Value.Count
    }

    # null counts as empty
    $emptyParameters = $Parameters.Clone()
    $emptyParameters.ValueType = New-LoomValueType -Type ([array]) -AllowNull

    Add-LoomAction @emptyParameters -Name 'isempty' -OutputType $boolOutput -ScriptBlock {
        return (($null -eq $Loom.Value) -or ($Loom.Value.Count -eq 0))
    }

    Add-LoomAction @Parameters -Name 'get' -MinArguments 1 -MaxArguments 2 -ArgumentType @(
        New-LoomArgumentType -Type ([int]), ([decimal])
        New-LoomArgumentType -Lazy -AllowNull
    ) -ScriptBlock {
        $index = ConvertTo-LoomCount -Value $Loom.Arguments[0] -ActionName $Loom.Action
        if (($index -ge $Loom.Value.Count) -or ($index -lt - $Loom.Value.Count) -or ($null -eq $Loom.Value[$index])) {
            # the default, or null without one
            return Invoke-LoomArgument -Loom $Loom -Index 1
        }

        return , $Loom.Value[$index]
    }
}
