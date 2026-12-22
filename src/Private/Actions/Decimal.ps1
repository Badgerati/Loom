function Register-LoomActionDecimal {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'decimal' -Alias 'dec')
    }

    Register-LoomActionDecimalFunction -Parameters $params
    Register-LoomActionDecimalFilter -Parameters $params
}

function Register-LoomActionDecimalFunction {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Function'

    $decimalOutput = New-LoomOutputType -Type ([decimal])
    $arrayOutput = New-LoomOutputType -Type ([array])

    $numberArgument = New-LoomArgumentType -Type ([decimal])

    Add-LoomAction @Parameters -Name 'random' -OutputType $decimalOutput -MaxArguments 2 -ArgumentType $numberArgument -ScriptBlock {
        # default constraints
        $min = [decimal]0
        $max = [decimal]100

        # 2 args means we have arg=min and arg=max supplied, and 1 arg means we only have arg=max supplied
        if ($Loom.Arguments.Count -eq 2) {
            $min = $Loom.Arguments[0]
            $max = $Loom.Arguments[1]
        }
        elseif ($Loom.Arguments.Count -eq 1) {
            $max = $Loom.Arguments[0]
        }

        if ($min -gt $max) {
            throw "The 'decimal:random' action min value must be less than or equal to the max value."
        }

        # a fraction of the way from min to max, as Get-Random only gives doubles. the max is exclusive, but rounding could
        # still reach it
        $size = Invoke-LoomDecimalOperation -Left $max -Right $min -Operation Subtract -ActionName $Loom.Action
        $fraction = ConvertTo-LoomDecimal -Value (Get-Random -Minimum 0.0 -Maximum 1.0)
        $result = $min + ($size * $fraction)
        if (($null -eq $fraction) -or ($result -ge $max)) {
            return $min
        }

        return $result
    }

    Add-LoomAction @Parameters -Name 'range' -OutputType $arrayOutput -MinArguments 1 -MaxArguments 3 -ArgumentType $numberArgument -ScriptBlock {
        return , (Get-LoomRange -Arguments $Loom.Arguments -Type ([decimal]) -Context $Loom.Context -ActionName $Loom.Action)
    }
}

function Register-LoomActionDecimalFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'
    $Parameters.ValueType = (New-LoomValueType -Type ([decimal]))

    $decimalOutput = New-LoomOutputType -Type ([decimal])

    $numberArgument = @{
        MinArguments = 1
        MaxArguments = 1
        ArgumentType = (New-LoomArgumentType -Type ([decimal]))
    }

    Add-LoomAction @Parameters -Name 'negate' -OutputType $decimalOutput -ScriptBlock {
        return - $Loom.Value
    }

    Add-LoomAction @Parameters @numberArgument -Name 'add' -OutputType $decimalOutput -ScriptBlock {
        return Invoke-LoomDecimalOperation -Left $Loom.Value -Right $Loom.Arguments[0] -Operation Add -ActionName $Loom.Action
    }

    Add-LoomAction @Parameters @numberArgument -Name 'subtract' -OutputType $decimalOutput -ScriptBlock {
        return Invoke-LoomDecimalOperation -Left $Loom.Value -Right $Loom.Arguments[0] -Operation Subtract -ActionName $Loom.Action
    }

    Add-LoomAction @Parameters @numberArgument -Name 'multiply' -OutputType $decimalOutput -ScriptBlock {
        return Invoke-LoomDecimalOperation -Left $Loom.Value -Right $Loom.Arguments[0] -Operation Multiply -ActionName $Loom.Action
    }

    Add-LoomAction @Parameters @numberArgument -Name 'divide' -OutputType $decimalOutput -ScriptBlock {
        if ($Loom.Arguments[0] -eq 0) {
            throw "The 'decimal:divide' action argument cannot be zero."
        }

        return Invoke-LoomDecimalOperation -Left $Loom.Value -Right $Loom.Arguments[0] -Operation Divide -ActionName $Loom.Action
    }

    Add-LoomAction @Parameters -Name 'round' -OutputType $decimalOutput -MaxArguments 1 -ArgumentType @(
        New-LoomArgumentType -Type ([int]), ([decimal]) -Default 0
    ) -ScriptBlock {
        $digits = ConvertTo-LoomCount -Value $Loom.Arguments[0] -ActionName $Loom.Action
        if (($digits -lt 0) -or ($digits -gt 28)) {
            throw "The 'decimal:round' action digits must be between 0 and 28."
        }

        return [math]::Round($Loom.Value, $digits)
    }
}
