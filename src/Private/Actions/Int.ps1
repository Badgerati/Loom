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

    Register-LoomAction @Parameters -Name 'random' -ScriptBlock {
        if ($Loom.Arguments.Count -gt 2) {
            throw "The 'int:random' action only accepts 1 or 2 arguments."
        }

        # default constraints
        $min = 0
        $max = 100

        # 2 args means we have arg=min and arg=max supplied
        if ($Loom.Arguments.Count -eq 2) {
            $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (![int]::TryParse($result, [ref]$min)) {
                throw "The 'int:random' action argument must evaluate to a valid integer: $($result)"
            }

            $result = Invoke-LoomAst -Ast $Loom.Arguments[1].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (![int]::TryParse($result, [ref]$max)) {
                throw "The 'int:random' action argument must evaluate to a valid integer: $($result)"
            }
        }

        # 1 arg means we only have arg=max supplied
        elseif ($Loom.Arguments.Count -eq 1) {
            $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (![int]::TryParse($result, [ref]$max)) {
                throw "The 'int:random' action argument must evaluate to a valid integer: $($result)"
            }
        }

        if ($min -gt $max) {
            throw "The 'int:random' action min value must be less than or equal to the max value."
        }

        return Get-Random -Minimum $min -Maximum ($max + 1)
    }

    Register-LoomAction @Parameters -Name 'range' -ScriptBlock {
        if ($Loom.Arguments.Count -lt 1) {
            throw "The 'int:range' action requires at least 1 argument."
        }

        if ($Loom.Arguments.Count -gt 2) {
            throw "The 'int:range' action requires at most 2 arguments."
        }

        # default start
        $start = 1
        $end = 0

        # if 2 args, we have a start and end supplied
        if ($Loom.Arguments.Count -eq 2) {
            $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (![int]::TryParse($result, [ref]$start)) {
                throw "The 'int:range' action argument must evaluate to a valid integer: $($result)"
            }

            $result = Invoke-LoomAst -Ast $Loom.Arguments[1].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (![int]::TryParse($result, [ref]$end)) {
                throw "The 'int:range' action argument must evaluate to a valid integer: $($result)"
            }
        }

        # if 1 arg, we only have an end supplied
        elseif ($Loom.Arguments.Count -eq 1) {
            $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (![int]::TryParse($result, [ref]$end)) {
                throw "The 'int:range' action argument must evaluate to a valid integer: $($result)"
            }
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
    $Parameters.ValueType = ([int])

    Register-LoomAction @Parameters -Name 'negate' -ScriptBlock {
        return - $Loom.Value
    }

    Register-LoomAction @Parameters -Name 'add' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'int:add' action requires exactly one argument."
        }

        $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if ($result -isnot [int]) {
            throw "The 'int:add' action argument must evaluate to a valid integer."
        }

        return $Loom.Value + $result
    }

    Register-LoomAction @Parameters -Name 'subtract' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'int:subtract' action requires exactly one argument."
        }

        $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if ($result -isnot [int]) {
            throw "The 'int:subtract' action argument must evaluate to a valid integer."
        }

        return $Loom.Value - $result
    }

    Register-LoomAction @Parameters -Name 'multiply' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'int:multiply' action requires exactly one argument."
        }

        $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if ($result -isnot [int]) {
            throw "The 'int:multiply' action argument must evaluate to a valid integer."
        }

        return $Loom.Value * $result
    }

    Register-LoomAction @Parameters -Name 'divide' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'int:divide' action requires exactly one argument."
        }

        $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if ($result -isnot [int]) {
            throw "The 'int:divide' action argument must evaluate to a valid integer."
        }

        if ($result -eq 0) {
            throw "The 'int:divide' action argument cannot be zero."
        }

        return [int]($Loom.Value / $result)
    }

    Register-LoomAction @Parameters -Name 'mod' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'int:mod' action requires exactly one argument."
        }

        $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if ($result -isnot [int]) {
            throw "The 'int:mod' action argument must evaluate to a valid integer."
        }

        if ($result -eq 0) {
            throw "The 'int:mod' action argument cannot be zero."
        }

        return $Loom.Value % $result
    }
}