function Register-LoomActionLong {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'long')
    }

    Register-LoomActionLongFunction -Parameters $params
    Register-LoomActionLongFilter -Parameters $params
}

function Register-LoomActionLongFunction {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Function'

    $longOutput = New-LoomOutputType -Type ([long])
    $arrayOutput = New-LoomOutputType -Type ([array])

    $longArgument = New-LoomArgumentType -Type ([long])

    Add-LoomAction @Parameters -Name 'random' -OutputType $longOutput -MaxArguments 2 -ArgumentType $longArgument -ScriptBlock {
        # default constraints
        $min = [long]0
        $max = [long]100

        # 2 args means we have arg=min and arg=max supplied, and 1 arg means we only have arg=max supplied
        if ($Loom.Arguments.Count -eq 2) {
            $min = $Loom.Arguments[0]
            $max = $Loom.Arguments[1]
        }
        elseif ($Loom.Arguments.Count -eq 1) {
            $max = $Loom.Arguments[0]
        }

        if ($min -gt $max) {
            throw "The 'long:random' action min value must be less than or equal to the max value."
        }

        # the max is inclusive here, but not for Get-Random, and one more than the biggest [long] would overflow - so
        # move that range down by one, and the result back up
        if ($max -lt [long]::MaxValue) {
            return [long](Get-Random -Minimum $min -Maximum ($max + 1))
        }

        if ($min -gt [long]::MinValue) {
            return [long]((Get-Random -Minimum ($min - 1) -Maximum $max) + 1)
        }

        # every [long]
        $bytes = [byte[]]::new(8)
        [System.Random]::new().NextBytes($bytes)
        return [System.BitConverter]::ToInt64($bytes, 0)
    }

    Add-LoomAction @Parameters -Name 'range' -OutputType $arrayOutput -MinArguments 1 -MaxArguments 3 -ArgumentType $longArgument -ScriptBlock {
        return , (Get-LoomRange -Arguments $Loom.Arguments -Type ([long]) -Context $Loom.Context -ActionName $Loom.Action)
    }
}

function Register-LoomActionLongFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'
    $Parameters.ValueType = (New-LoomValueType -Type ([long]))

    $longOutput = New-LoomOutputType -Type ([long])

    $longArgument = @{
        MinArguments = 1
        MaxArguments = 1
        ArgumentType = (New-LoomArgumentType -Type ([long]))
    }

    Add-LoomAction @Parameters -Name 'negate' -OutputType $longOutput -ScriptBlock {
        return ConvertTo-LoomLong -Value ([bigint]::Negate($Loom.Value)) -ActionName $Loom.Action
    }

    Add-LoomAction @Parameters @longArgument -Name 'add' -OutputType $longOutput -ScriptBlock {
        return ConvertTo-LoomLong -Value ([bigint]::Add($Loom.Value, $Loom.Arguments[0])) -ActionName $Loom.Action
    }

    Add-LoomAction @Parameters @longArgument -Name 'subtract' -OutputType $longOutput -ScriptBlock {
        return ConvertTo-LoomLong -Value ([bigint]::Subtract($Loom.Value, $Loom.Arguments[0])) -ActionName $Loom.Action
    }

    Add-LoomAction @Parameters @longArgument -Name 'multiply' -OutputType $longOutput -ScriptBlock {
        return ConvertTo-LoomLong -Value ([bigint]::Multiply($Loom.Value, $Loom.Arguments[0])) -ActionName $Loom.Action
    }

    Add-LoomAction @Parameters @longArgument -Name 'divide' -OutputType $longOutput -ScriptBlock {
        if ($Loom.Arguments[0] -eq 0) {
            throw "The 'long:divide' action argument cannot be zero."
        }

        # the remainder is dropped, to agree with "mod"
        return ConvertTo-LoomLong -Value ([bigint]::Divide($Loom.Value, $Loom.Arguments[0])) -ActionName $Loom.Action
    }

    Add-LoomAction @Parameters @longArgument -Name 'mod' -OutputType $longOutput -ScriptBlock {
        if ($Loom.Arguments[0] -eq 0) {
            throw "The 'long:mod' action argument cannot be zero."
        }

        return ConvertTo-LoomLong -Value ([bigint]::Remainder($Loom.Value, $Loom.Arguments[0])) -ActionName $Loom.Action
    }
}
