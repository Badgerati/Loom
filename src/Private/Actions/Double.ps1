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

    # whole numbers are accepted too, as doubles
    $numberArgument = New-LoomArgumentType -Type ([double]), ([int])

    Add-LoomAction @Parameters -Name 'random' -OutputType $doubleOutput -MaxArguments 2 -ArgumentType $numberArgument -ScriptBlock {
        # default constraints
        $min = 0.0
        $max = 100.0

        # 2 args means we have arg=min and arg=max supplied, and 1 arg means we only have arg=max supplied
        if ($Loom.Arguments.Count -eq 2) {
            $min = [double]$Loom.Arguments[0]
            $max = [double]$Loom.Arguments[1]
        }
        elseif ($Loom.Arguments.Count -eq 1) {
            $max = [double]$Loom.Arguments[0]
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

    Add-LoomAction @Parameters -Name 'range' -OutputType $arrayOutput -MinArguments 1 -MaxArguments 2 -ArgumentType $numberArgument -ScriptBlock {
        # if 2 args, we have a start and end supplied, and if 1 arg, we only have an end supplied
        $start = 1.0
        $end = [double]$Loom.Arguments[0]

        if ($Loom.Arguments.Count -eq 2) {
            $start = [double]$Loom.Arguments[0]
            $end = [double]$Loom.Arguments[1]
        }

        if ($start -gt $end) {
            throw "The 'double:range' action start value must be less than or equal to the end value."
        }

        # the range operator rounds both ends to whole numbers (to even), so count the items the same way
        Assert-LoomSizeLimit -Size ([math]::Round($end) - [math]::Round($start) + 1) -Context $Loom.Context -Kind Range -ActionName 'double:range'

        # the range operator only produces whole numbers, as integers - convert them to doubles
        return , @($start..$end | ForEach-Object { [double]$_ })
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

    # whole numbers are accepted too, as doubles
    $numberArgument = @{
        MinArguments = 1
        MaxArguments = 1
        ArgumentType = (New-LoomArgumentType -Type ([double]), ([int]))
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

        return [double]($Loom.Value / [double]$Loom.Arguments[0])
    }

    Add-LoomAction @Parameters -Name 'round' -OutputType $doubleOutput -MaxArguments 1 -ArgumentType @(
        New-LoomArgumentType -Type ([int]) -Default 0
    ) -ScriptBlock {
        return [math]::Round($Loom.Value, $Loom.Arguments[0])
    }
}
