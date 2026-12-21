function Register-LoomActionInt {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'int')
    }

    Register-LoomActionIntFunction -Parameters $params
    Register-LoomActionIntFilter -Parameters $params
}

function Register-LoomActionIntFunction {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Function'

    $intOutput = New-LoomOutputType -Type ([int])
    $arrayOutput = New-LoomOutputType -Type ([array])

    $intArgument = New-LoomArgumentType -Type ([int])

    Add-LoomAction @Parameters -Name 'random' -OutputType $intOutput -MaxArguments 2 -ArgumentType $intArgument -ScriptBlock {
        # default constraints
        $min = 0
        $max = 100

        # 2 args means we have arg=min and arg=max supplied, and 1 arg means we only have arg=max supplied
        if ($Loom.Arguments.Count -eq 2) {
            $min = $Loom.Arguments[0]
            $max = $Loom.Arguments[1]
        }
        elseif ($Loom.Arguments.Count -eq 1) {
            $max = $Loom.Arguments[0]
        }

        if ($min -gt $max) {
            throw "The 'int:random' action min value must be less than or equal to the max value."
        }

        # the max is inclusive here, but not for Get-Random - and as an [int], one more than the biggest would overflow
        return [int](Get-Random -Minimum ([long]$min) -Maximum ([long]$max + 1))
    }

    Add-LoomAction @Parameters -Name 'range' -OutputType $arrayOutput -MinArguments 1 -MaxArguments 3 -ArgumentType $intArgument -ScriptBlock {
        return , (Get-LoomRange -Arguments $Loom.Arguments -Type ([int]) -Context $Loom.Context -ActionName $Loom.Action)
    }
}

function Register-LoomActionIntFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'
    $Parameters.ValueType = (New-LoomValueType -Type ([int]))

    $intOutput = New-LoomOutputType -Type ([int])

    $intArgument = @{
        MinArguments = 1
        MaxArguments = 1
        ArgumentType = (New-LoomArgumentType -Type ([int]))
    }

    Add-LoomAction @Parameters -Name 'negate' -OutputType $intOutput -ScriptBlock {
        return ConvertTo-LoomInt -Value (- $Loom.Value) -ActionName $Loom.Action
    }

    Add-LoomAction @Parameters @intArgument -Name 'add' -OutputType $intOutput -ScriptBlock {
        return ConvertTo-LoomInt -Value ($Loom.Value + $Loom.Arguments[0]) -ActionName $Loom.Action
    }

    Add-LoomAction @Parameters @intArgument -Name 'subtract' -OutputType $intOutput -ScriptBlock {
        return ConvertTo-LoomInt -Value ($Loom.Value - $Loom.Arguments[0]) -ActionName $Loom.Action
    }

    Add-LoomAction @Parameters @intArgument -Name 'multiply' -OutputType $intOutput -ScriptBlock {
        return ConvertTo-LoomInt -Value ($Loom.Value * $Loom.Arguments[0]) -ActionName $Loom.Action
    }

    Add-LoomAction @Parameters @intArgument -Name 'divide' -OutputType $intOutput -ScriptBlock {
        if ($Loom.Arguments[0] -eq 0) {
            throw "The 'int:divide' action argument cannot be zero."
        }

        # the remainder is dropped, to agree with "mod" - as a [long], as the smallest [int] divided by -1 overflows
        $value = [long]$Loom.Value
        return ConvertTo-LoomInt -Value (($value - ($value % $Loom.Arguments[0])) / $Loom.Arguments[0]) -ActionName $Loom.Action
    }

    Add-LoomAction @Parameters @intArgument -Name 'mod' -OutputType $intOutput -ScriptBlock {
        if ($Loom.Arguments[0] -eq 0) {
            throw "The 'int:mod' action argument cannot be zero."
        }

        return [int]([long]$Loom.Value % $Loom.Arguments[0])
    }
}
