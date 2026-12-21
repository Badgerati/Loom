function Register-LoomActionDouble {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'double' -Alias 'dbl')
    }

    Register-LoomActionDoubleFunction -Parameters $params
    Register-LoomActionDoubleFilter -Parameters $params
}

function Register-LoomActionDoubleFunction {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Function'

    $doubleOutput = New-LoomOutputType -Type ([double])
    $arrayOutput = New-LoomOutputType -Type ([array])

    $numberArgument = New-LoomArgumentType -Type ([double])

    Add-LoomAction @Parameters -Name 'random' -OutputType $doubleOutput -MaxArguments 2 -ArgumentType $numberArgument -ScriptBlock {
        # default constraints
        $min = 0.0
        $max = 100.0

        # 2 args means we have arg=min and arg=max supplied, and 1 arg means we only have arg=max supplied
        if ($Loom.Arguments.Count -eq 2) {
            $min = $Loom.Arguments[0]
            $max = $Loom.Arguments[1]
        }
        elseif ($Loom.Arguments.Count -eq 1) {
            $max = $Loom.Arguments[0]
        }

        if ($min -gt $max) {
            throw "The 'double:random' action min value must be less than or equal to the max value."
        }

        # Get-Random needs min to be less than max
        if ($min -eq $max) {
            return $min
        }

        # the max is exclusive, so the result is at least min, and less than max
        return Get-Random -Minimum $min -Maximum $max
    }

    Add-LoomAction @Parameters -Name 'range' -OutputType $arrayOutput -MinArguments 1 -MaxArguments 3 -ArgumentType $numberArgument -ScriptBlock {
        return , (Get-LoomRange -Arguments $Loom.Arguments -Type ([double]) -Context $Loom.Context -ActionName $Loom.Action)
    }
}

function Register-LoomActionDoubleFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'
    $Parameters.ValueType = (New-LoomValueType -Type ([double]))

    $doubleOutput = New-LoomOutputType -Type ([double])

    $numberArgument = @{
        MinArguments = 1
        MaxArguments = 1
        ArgumentType = (New-LoomArgumentType -Type ([double]))
    }

    Add-LoomAction @Parameters -Name 'negate' -OutputType $doubleOutput -ScriptBlock {
        return - $Loom.Value
    }

    Add-LoomAction @Parameters @numberArgument -Name 'add' -OutputType $doubleOutput -ScriptBlock {
        return $Loom.Value + $Loom.Arguments[0]
    }

    Add-LoomAction @Parameters @numberArgument -Name 'subtract' -OutputType $doubleOutput -ScriptBlock {
        return $Loom.Value - $Loom.Arguments[0]
    }

    Add-LoomAction @Parameters @numberArgument -Name 'multiply' -OutputType $doubleOutput -ScriptBlock {
        return $Loom.Value * $Loom.Arguments[0]
    }

    Add-LoomAction @Parameters @numberArgument -Name 'divide' -OutputType $doubleOutput -ScriptBlock {
        if ($Loom.Arguments[0] -eq 0) {
            throw "The 'double:divide' action argument cannot be zero."
        }

        return [double]($Loom.Value / $Loom.Arguments[0])
    }

    Add-LoomAction @Parameters -Name 'round' -OutputType $doubleOutput -MaxArguments 1 -ArgumentType @(
        New-LoomArgumentType -Type ([int]), ([double]) -Default 0
    ) -ScriptBlock {
        return [math]::Round($Loom.Value, (ConvertTo-LoomCount -Value $Loom.Arguments[0] -ActionName $Loom.Action))
    }
}
