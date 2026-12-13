function Register-LoomActionLoom {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $params = @{
        Namespace  = 'loom'
        Context    = $Context
        NoPassThru = $true
    }

    Register-LoomNamespace @params -Alias 'l'
    Register-LoomActionLoomFilter -Parameters $params
}

function Register-LoomActionLoomFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'

    Register-LoomAction @Parameters -Name 'var' -ScriptBlock {
        if ($Loom.Arguments.Count -lt 1) {
            throw "The 'loom:var' action requires at least one argument."
        }

        if ($Loom.Arguments.Count -gt 2) {
            throw "The 'loom:var' action requires at most two arguments."
        }

        # 1st arg is variable name
        $varName = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if ($varName -isnot [string]) {
            throw "The 'loom:var' action argument must evaluate to a string."
        }

        # set variable in context
        $Loom.Context.Variables[$varName] = $Loom.Value

        # 2nd arg is if we want to passthru the value after setting the variable
        $passthru = $false
        if ($Loom.Arguments.Count -eq 2) {
            $passthru = Invoke-LoomAst -Ast $Loom.Arguments[1].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if ($passthru -isnot [bool]) {
                throw "The 'loom:var' action second argument must evaluate to a boolean."
            }
        }

        if (!$passthru) {
            return $null
        }

        return , $Loom.Value
    }

    Register-LoomAction @Parameters -Name 'default' -ScriptBlock {
        if ($null -ne $Loom.Value) {
            return , $Loom.Value
        }

        if ($Loom.Arguments.Count -gt 1) {
            throw "The 'loom:default' action only accepts a single argument."
        }

        return Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
    }

    Register-LoomAction @Parameters -Name 'coalesce' -ScriptBlock {
        if ($null -ne $Loom.Value) {
            return , $Loom.Value
        }

        foreach ($arg in $Loom.Arguments) {
            $result = Invoke-LoomAst -Ast $arg.Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if ($null -ne $result) {
                return , $result
            }
        }

        return $null
    }

    Register-LoomAction @Parameters -Name 'ternary' -ValueType ([bool]) -ScriptBlock {
        if ($Loom.Arguments.Count -ne 2) {
            throw "The 'loom:ternary' action requires exactly two arguments."
        }

        # true case
        if ($Loom.Value) {
            return Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        }

        # false case
        return Invoke-LoomAst -Ast $Loom.Arguments[1].Ast -Context $Loom.Context -Metadata $Loom.Metadata
    }

    Register-LoomAction @Parameters -Name 'debug' -ScriptBlock {
        $debugValue = if ($null -ne $Loom.Value) { $Loom.Value } else { '(null)' }
        Write-Debug "Loom Debug: $($debugValue)"
        return , $Loom.Value
    }

    Register-LoomAction @Parameters -Name 'isempty' -ScriptBlock {
        if ($null -eq $Loom.Value) {
            return $true
        }

        if ($Loom.Value -is [bool]) {
            return $false
        }

        $result = Resolve-LoomActionByType -Name 'isempty' -Value $Loom.Value -Arguments $Loom.Arguments -Context $Loom.Context
        if ($result -is [bool]) {
            return $result
        }

        return $false
    }

    Register-LoomAction @Parameters -Name 'isnull' -ScriptBlock {
        return ($null -eq $Loom.Value)
    }

    Register-LoomAction @Parameters -Name 'foreach' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'loom:foreach' action requires exactly one argument."
        }

        $index = 0
        $results = [System.Collections.Generic.List[object]]::new()

        foreach ($value in $Loom.Value) {
            $Loom.Metadata.Value = $value
            $Loom.Metadata.Index = $index

            $results.Add((Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata))
            $index++
        }

        return , $results.ToArray()
    }

    Register-LoomAction @Parameters -Name 'where' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'loom:where' action requires exactly one argument."
        }

        $index = 0
        $results = [System.Collections.Generic.List[object]]::new()

        foreach ($value in $Loom.Value) {
            $Loom.Metadata.Value = $value
            $Loom.Metadata.Index = $index

            $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (($result -is [bool]) -and $result) {
                $results.Add($value)
            }

            $index++
        }

        return , $results.ToArray()
    }

    Register-LoomAction @Parameters -Name 'and' -ScriptBlock {
        # check value first, as left-hand operand
        if (!([bool]$Loom.Value)) {
            return $false
        }

        # then check all arguments, as right-hand operands - if any are false, return false
        foreach ($arg in $Loom.Arguments) {
            $result = Invoke-LoomAst -Ast $arg.Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (!([bool]$result)) {
                return $false
            }
        }

        # otherwise, they're all true
        return $true
    }

    Register-LoomAction @Parameters -Name 'or' -ScriptBlock {
        # check value first, as left-hand operand
        if ([bool]$Loom.Value) {
            return $true
        }

        # then check all arguments, as right-hand operands - if any are true, return true
        foreach ($arg in $Loom.Arguments) {
            $result = Invoke-LoomAst -Ast $arg.Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if ([bool]$result) {
                return $true
            }
        }

        # otherwise, they're all false
        return $false
    }

    Register-LoomAction @Parameters -Name 'not' -ScriptBlock {
        # we only need to check the value, as the single operand
        return !([bool]$Loom.Value)
    }

    #TODO: ValueType of System.IComparable ?
    Register-LoomAction @Parameters -Name 'eq' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'loom:eq' action requires exactly one argument."
        }

        $compareTo = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        return $Loom.Value -eq $compareTo
    }

    Register-LoomAction @Parameters -Name 'ne' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'loom:ne' action requires exactly one argument."
        }

        $compareTo = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        return $Loom.Value -ne $compareTo
    }

    Register-LoomAction @Parameters -Name 'gt' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'loom:gt' action requires exactly one argument."
        }

        $compareTo = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        return $Loom.Value -gt $compareTo
    }

    Register-LoomAction @Parameters -Name 'lt' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'loom:lt' action requires exactly one argument."
        }

        $compareTo = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        return $Loom.Value -lt $compareTo
    }

    Register-LoomAction @Parameters -Name 'ge' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'loom:ge' action requires exactly one argument."
        }

        $compareTo = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        return $Loom.Value -ge $compareTo
    }

    Register-LoomAction @Parameters -Name 'le' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'loom:le' action requires exactly one argument."
        }

        $compareTo = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        return $Loom.Value -le $compareTo
    }

    Register-LoomAction @Parameters -Name 'between' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 2) {
            throw "The 'loom:between' action requires exactly two arguments."
        }

        $lowerBound = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        $upperBound = Invoke-LoomAst -Ast $Loom.Arguments[1].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        return ($Loom.Value -ge $lowerBound) -and ($Loom.Value -le $upperBound)
    }

    Register-LoomAction @Parameters -Name 'split' -ScriptBlock {
        if ($Loom.Value -isnot [string]) {
            return , $Loom.Value
        }

        return Resolve-LoomActionByType -Name 'split' -Value $Loom.Value -Arguments $Loom.Arguments -Context $Loom.Context
    }

    Register-LoomAction @Parameters -Name 'join' -ScriptBlock {
        if (!(Test-LoomArray -Value $Loom.Value)) {
            return , $Loom.Value
        }

        return Resolve-LoomActionByType -Name 'join' -Value $Loom.Value -Arguments $Loom.Arguments -Context $Loom.Context
    }

    Register-LoomAction @Parameters -Name 'contains' -ScriptBlock {
        $result = Resolve-LoomActionByType -Name 'contains' -Value $Loom.Value -Arguments $Loom.Arguments -Context $Loom.Context
        return (($result -is [bool]) -and $result)
    }

    Register-LoomAction @Parameters -Name 'matches' -ScriptBlock {
        $result = Resolve-LoomActionByType -Name 'matches' -Value $Loom.Value -Arguments $Loom.Arguments -Context $Loom.Context
        return (($result -is [bool]) -and $result)
    }

    Register-LoomAction @Parameters -Name 'upper' -ScriptBlock {
        return Resolve-LoomActionByType -Name 'upper' -Value $Loom.Value -Arguments $Loom.Arguments -Context $Loom.Context
    }

    Register-LoomAction @Parameters -Name 'lower' -ScriptBlock {
        return Resolve-LoomActionByType -Name 'lower' -Value $Loom.Value -Arguments $Loom.Arguments -Context $Loom.Context
    }

    Register-LoomAction @Parameters -Name 'length' -ScriptBlock {
        $result = Resolve-LoomActionByType -Name 'length' -Value $Loom.Value -Arguments $Loom.Arguments -Context $Loom.Context
        if ($result -is [int]) {
            return $result
        }

        return 0
    }

    Register-LoomAction @Parameters -Name 'trim' -ScriptBlock {
        if ($Loom.Value -isnot [string]) {
            return , $Loom.Value
        }

        return Resolve-LoomActionByType -Name 'trim' -Value $Loom.Value -Arguments $Loom.Arguments -Context $Loom.Context
    }

    Register-LoomAction @Parameters -Name 'get' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'loom:get' action requires exactly one argument."
        }

        # strings use string:get, so a character is returned as a string
        if ($Loom.Value -is [string]) {
            return Resolve-LoomActionByType -Name 'get' -Value $Loom.Value -Arguments $Loom.Arguments -Context $Loom.Context
        }

        $index = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if ($index -isnot [int]) {
            throw "The 'loom:get' action argument must evaluate to an integer."
        }

        if (($index -ge $Loom.Value.Length) -or ($index -lt - $Loom.Value.Length)) {
            return $null
        }

        return , $Loom.Value[$index]
    }
}