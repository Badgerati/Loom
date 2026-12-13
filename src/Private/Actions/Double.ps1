function Register-LoomActionDouble {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $params = @{
        Namespace  = 'double'
        Context    = $Context
        NoPassThru = $true
    }

    Register-LoomNamespace @params -Alias 'dbl'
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

    Register-LoomAction @Parameters -Name 'random' -ScriptBlock {
        if ($Loom.Arguments.Count -gt 2) {
            throw "The 'double:random' action only accepts 1 or 2 arguments."
        }

        # default constraints
        $min = 0.0
        $max = 100.0

        # 2 args means we have arg=min and arg=max supplied
        if ($Loom.Arguments.Count -eq 2) {
            $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (![double]::TryParse($result, [ref]$min)) {
                throw "The 'double:random' action argument must evaluate to a valid double: $($result)"
            }

            $result = Invoke-LoomAst -Ast $Loom.Arguments[1].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (![double]::TryParse($result, [ref]$max)) {
                throw "The 'double:random' action argument must evaluate to a valid double: $($result)"
            }
        }

        # 1 arg means we only have arg=max supplied
        elseif ($Loom.Arguments.Count -eq 1) {
            $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (![double]::TryParse($result, [ref]$max)) {
                throw "The 'double:random' action argument must evaluate to a valid double: $($result)"
            }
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

    Register-LoomAction @Parameters -Name 'range' -ScriptBlock {
        if ($Loom.Arguments.Count -lt 1) {
            throw "The 'double:range' action requires at least 1 argument."
        }

        if ($Loom.Arguments.Count -gt 2) {
            throw "The 'double:range' action requires at most 2 arguments."
        }

        # default start
        $start = 1.0
        $end = 0.0

        # if 2 args, we have a start and end supplied
        if ($Loom.Arguments.Count -eq 2) {
            $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (![double]::TryParse($result, [ref]$start)) {
                throw "The 'double:range' action argument must evaluate to a valid double: $($result)"
            }

            $result = Invoke-LoomAst -Ast $Loom.Arguments[1].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (![double]::TryParse($result, [ref]$end)) {
                throw "The 'double:range' action argument must evaluate to a valid double: $($result)"
            }
        }

        # if 1 arg, we only have an end supplied
        elseif ($Loom.Arguments.Count -eq 1) {
            $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (![double]::TryParse($result, [ref]$end)) {
                throw "The 'double:range' action argument must evaluate to a valid double: $($result)"
            }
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
    $Parameters.ValueType = ([double])

    Register-LoomAction @Parameters -Name 'negate' -ScriptBlock {
        return - $Loom.Value
    }

    Register-LoomAction @Parameters -Name 'add' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'double:add' action requires exactly one argument."
        }

        $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if (($result -isnot [double]) -and ($result -isnot [int])) {
            throw "The 'double:add' action argument must evaluate to a valid double."
        }

        return $Loom.Value + $result
    }

    Register-LoomAction @Parameters -Name 'subtract' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'double:subtract' action requires exactly one argument."
        }

        $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if (($result -isnot [double]) -and ($result -isnot [int])) {
            throw "The 'double:subtract' action argument must evaluate to a valid double."
        }

        return $Loom.Value - $result
    }

    Register-LoomAction @Parameters -Name 'multiply' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'double:multiply' action requires exactly one argument."
        }

        $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if (($result -isnot [double]) -and ($result -isnot [int])) {
            throw "The 'double:multiply' action argument must evaluate to a valid double."
        }

        return $Loom.Value * $result
    }

    Register-LoomAction @Parameters -Name 'divide' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'double:divide' action requires exactly one argument."
        }

        $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if (($result -isnot [double]) -and ($result -isnot [int])) {
            throw "The 'double:divide' action argument must evaluate to a valid double."
        }

        if ($result -eq 0) {
            throw "The 'double:divide' action argument cannot be zero."
        }

        return [double]($Loom.Value / [double]$result)
    }

    Register-LoomAction @Parameters -Name 'round' -ScriptBlock {
        if ($Loom.Arguments.Count -gt 1) {
            throw "The 'double:round' action accepts at most one argument."
        }

        $digits = 0
        if ($Loom.Arguments.Count -eq 1) {
            $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (![int]::TryParse($result, [ref]$digits)) {
                throw "The 'double:round' action argument must evaluate to a valid integer."
            }
        }

        return [math]::Round($Loom.Value, $digits)
    }
}