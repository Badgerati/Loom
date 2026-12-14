function Register-LoomActionInt {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $params = @{
        Namespace  = 'int'
        Context    = $Context
        NoPassThru = $true
    }

    Register-LoomNamespace @params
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

    $intArgument = New-LoomArgumentType -Type ([int])

    Register-LoomAction @Parameters -Name 'random' -MaxArguments 2 -ArgumentType $intArgument -ScriptBlock {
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

        return Get-Random -Minimum $min -Maximum ($max + 1)
    }

    Register-LoomAction @Parameters -Name 'range' -MinArguments 1 -MaxArguments 2 -ArgumentType $intArgument -ScriptBlock {
        # if 2 args, we have a start and end supplied, and if 1 arg, we only have an end supplied
        $start = 1
        $end = $Loom.Arguments[0]

        if ($Loom.Arguments.Count -eq 2) {
            $start = $Loom.Arguments[0]
            $end = $Loom.Arguments[1]
        }

        if ($start -gt $end) {
            throw "The 'int:range' action start value must be less than or equal to the end value."
        }

        Assert-LoomSizeLimit -Size ([double]$end - $start + 1) -Context $Loom.Context -Kind Range -ActionName 'int:range'

        return , @($start..$end)
    }
}

function Register-LoomActionIntFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'
    $Parameters.ValueType = (New-LoomArgumentType -Type ([int]))

    $intArgument = @{
        MinArguments = 1
        MaxArguments = 1
        ArgumentType = (New-LoomArgumentType -Type ([int]))
    }

    Register-LoomAction @Parameters -Name 'negate' -ScriptBlock {
        return - $Loom.Value
    }

    Register-LoomAction @Parameters @intArgument -Name 'add' -ScriptBlock {
        return $Loom.Value + $Loom.Arguments[0]
    }

    Register-LoomAction @Parameters @intArgument -Name 'subtract' -ScriptBlock {
        return $Loom.Value - $Loom.Arguments[0]
    }

    Register-LoomAction @Parameters @intArgument -Name 'multiply' -ScriptBlock {
        return $Loom.Value * $Loom.Arguments[0]
    }

    Register-LoomAction @Parameters @intArgument -Name 'divide' -ScriptBlock {
        if ($Loom.Arguments[0] -eq 0) {
            throw "The 'int:divide' action argument cannot be zero."
        }

        return [int]($Loom.Value / $Loom.Arguments[0])
    }

    Register-LoomAction @Parameters @intArgument -Name 'mod' -ScriptBlock {
        if ($Loom.Arguments[0] -eq 0) {
            throw "The 'int:mod' action argument cannot be zero."
        }

        return $Loom.Value % $Loom.Arguments[0]
    }
}
