function Register-LoomActionCore {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'core' -Alias 'c')
    }

    Register-LoomActionCoreFilter -Parameters $params
    Register-LoomActionCoreFunction -Parameters $params
}

function Register-LoomActionCoreFunction {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Function'

    $dictOutput = New-LoomOutputType -Type ([System.Collections.IDictionary])
    $boolOutput = New-LoomOutputType -Type ([bool])

    # ends the template with the message as an error - use it in a lazy argument, such as ternary's, so it only runs
    # when that branch is taken
    Add-LoomAction @Parameters -Name 'throw' -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([string])) -ScriptBlock {
        Invoke-LoomThrow -Message $Loom.Arguments[0]
    }

    # leave the innermost loop, or move on to its next pass, if the condition is true - which it is without one. otherwise
    # gives the value, which is lazy, so the condition can guard it: "each:value | isnull | continue(each:value | string:upper)"
    $loopArguments = @(
        New-LoomArgumentType -Type ([bool]) -AllowNull -Default $true
        New-LoomArgumentType -AllowNull -Default $null -Lazy
    )

    Add-LoomAction @Parameters -Name 'break' -MaxArguments 2 -ArgumentType $loopArguments -ScriptBlock {
        if ($Loom.Arguments[0]) {
            return Exit-LoomLoop -Loom $Loom
        }

        return Invoke-LoomArgument -Loom $Loom -Index 1
    }

    Add-LoomAction @Parameters -Name 'continue' -MaxArguments 2 -ArgumentType $loopArguments -ScriptBlock {
        if ($Loom.Arguments[0]) {
            return Step-LoomLoop -Loom $Loom
        }

        return Invoke-LoomArgument -Loom $Loom -Index 1
    }

    # a dictionary of every variable the template can see, or of only the named ones. reading variables here must follow
    # the access rules for "var", as "var:name" does
    Add-LoomAction @Parameters -Name 'vars' -OutputType $dictOutput -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([array])) -ScriptBlock {
        # when all of "var" is blocked, say so, rather than returning nothing
        if (!(Test-LoomNamespaceAccess -Context $Loom.Context -Namespace 'var')) {
            throw "Access to 'var:*' is not allowed."
        }

        if ($Loom.Arguments.Count -eq 0) {
            return Get-LoomVisibleVariable -Context $Loom.Context
        }

        # named variables, in the order given - with an error for one that's missing or blocked, as for "var:name"
        $result = [ordered]@{}
        $index = 0

        foreach ($name in $Loom.Arguments[0]) {
            $index++

            if (($name -isnot [string]) -or ($name.Length -eq 0)) {
                throw "The 'core:vars' action argument 1 must be an array of variable names, but item $($index) isn't a name."
            }

            Assert-LoomVariableName -Name $name
            Assert-LoomAccess -Context $Loom.Context -Namespace 'var' -Name $name

            # a name given twice keeps its first spelling
            if (!$result.Contains($name)) {
                $result[$name] = Read-LoomVariable -Context $Loom.Context -Name $name
            }
        }

        return $result
    }

    # does a variable exist? one set to null does
    Add-LoomAction @Parameters -Name 'hasvar' -OutputType $boolOutput -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([string])) -ScriptBlock {
        $name = $Loom.Arguments[0]
        Assert-LoomVariableName -Name $name
        Assert-LoomAccess -Context $Loom.Context -Namespace 'var' -Name $name

        return (Test-LoomVariable -Context $Loom.Context -Name $name)
    }
}

function Register-LoomActionCoreFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'

    $boolOutput = New-LoomOutputType -Type ([bool])
    $arrayOutput = New-LoomOutputType -Type ([array])

    $anyArgument = New-LoomArgumentType -AllowNull
    $lazyArgument = New-LoomArgumentType -Lazy -AllowNull

    # conditions are bools, and null counts as false
    $condition = New-LoomValueType -Type ([bool]) -AllowNull
    $lazyCondition = New-LoomArgumentType -Type ([bool]) -Lazy -AllowNull

    Add-LoomAction @Parameters -Name 'var' -MinArguments 1 -MaxArguments 2 -ArgumentType @(
        New-LoomArgumentType -Type ([string])
        New-LoomArgumentType -Type ([bool]) -Default $false
    ) -ScriptBlock {
        # 1st arg is variable name - updated in the scope that holds it, else created in the current scope
        Set-LoomVariable -Context $Loom.Context -Name $Loom.Arguments[0] -Value $Loom.Value

        # 2nd arg is if we want to passthru the value after setting the variable
        if (!$Loom.Arguments[1]) {
            return $null
        }

        return , $Loom.Value
    }

    Add-LoomAction @Parameters -Name 'default' -MinArguments 1 -MaxArguments 1 -ArgumentType $lazyArgument -ScriptBlock {
        if ($null -ne $Loom.Value) {
            return , $Loom.Value
        }

        return Invoke-LoomArgument -Loom $Loom -Index 0
    }

    Add-LoomAction @Parameters -Name 'coalesce' -MaxArguments ([int]::MaxValue) -ArgumentType $lazyArgument -ScriptBlock {
        if ($null -ne $Loom.Value) {
            return , $Loom.Value
        }

        for ($i = 0; $i -lt $Loom.Arguments.Count; $i++) {
            # skip a variable that doesn't exist, rather than throwing
            if (Test-LoomMissingVariable -Ast $Loom.Arguments[$i].Ast -Context $Loom.Context) {
                continue
            }

            $result = Invoke-LoomArgument -Loom $Loom -Index $i
            if ($null -ne $result) {
                return , $result
            }
        }

        return $null
    }

    Add-LoomAction @Parameters -Name 'ternary' -ValueType $condition -MinArguments 2 -MaxArguments 2 -ArgumentType $lazyArgument -ScriptBlock {
        # true case
        if ($Loom.Value) {
            return Invoke-LoomArgument -Loom $Loom -Index 0
        }

        # false case
        return Invoke-LoomArgument -Loom $Loom -Index 1
    }

    Add-LoomAction @Parameters -Name 'debug' -ScriptBlock {
        $debugValue = if ($null -ne $Loom.Value) { ConvertTo-LoomString -Value $Loom.Value } else { '(null)' }
        Write-Debug "Loom Debug: $($debugValue)"
        return , $Loom.Value
    }

    Add-LoomAction @Parameters -Name 'isnull' -OutputType $boolOutput -ScriptBlock {
        return ($null -eq $Loom.Value)
    }

    Add-LoomAction @Parameters -Name 'foreach' -OutputType $arrayOutput -ValueType (New-LoomValueType -Type ([array])) -MinArguments 1 -MaxArguments 1 -ArgumentType $lazyArgument -ScriptBlock {
        $index = 0
        $results = [System.Collections.Generic.List[object]]::new()

        # a copy of the metadata, so this loop's item doesn't replace an outer loop's
        $Loom.Metadata = $Loom.Metadata.Clone()

        foreach ($value in $Loom.Value) {
            $Loom.Metadata.Value = $value
            $Loom.Metadata.Index = $index
            $index++

            $result = Invoke-LoomArgument -Loom $Loom -Index 0 -NewScope -Loop
            if ($Loom.Break) {
                break
            }

            if (!$Loom.Continue) {
                $results.Add($result)
            }
        }

        return , $results.ToArray()
    }

    # foreach, with the item also in a variable of its own - like "@for" - so a nested loop can still read it
    Add-LoomAction @Parameters -Name 'for' -OutputType $arrayOutput -ValueType (New-LoomValueType -Type ([array])) -MinArguments 2 -MaxArguments 2 -ArgumentType @(
        New-LoomArgumentType -Type ([string])
        $lazyArgument
    ) -ScriptBlock {
        $name = $Loom.Arguments[0]
        Assert-LoomVariableName -Name $name

        $index = 0
        $results = [System.Collections.Generic.List[object]]::new()
        $Loom.Metadata = $Loom.Metadata.Clone()

        foreach ($value in $Loom.Value) {
            $Loom.Metadata.Value = $value
            $Loom.Metadata.Index = $index
            $index++

            $result = Invoke-LoomArgument -Loom $Loom -Index 1 -Loop -Variables @{ $name = $value }
            if ($Loom.Break) {
                break
            }

            if (!$Loom.Continue) {
                $results.Add($result)
            }
        }

        return , $results.ToArray()
    }

    Add-LoomAction @Parameters -Name 'where' -OutputType $arrayOutput -ValueType (New-LoomValueType -Type ([array])) -MinArguments 1 -MaxArguments 1 -ArgumentType $lazyCondition -ScriptBlock {
        $index = 0
        $results = [System.Collections.Generic.List[object]]::new()

        # a copy of the metadata, so this loop's item doesn't replace an outer loop's
        $Loom.Metadata = $Loom.Metadata.Clone()

        foreach ($value in $Loom.Value) {
            $Loom.Metadata.Value = $value
            $Loom.Metadata.Index = $index
            $index++

            # null for "continue()", so the item is left out
            $result = Invoke-LoomArgument -Loom $Loom -Index 0 -NewScope -Loop
            if ($Loom.Break) {
                break
            }

            if ($result) {
                $results.Add($value)
            }
        }

        return , $results.ToArray()
    }

    Add-LoomAction @Parameters -Name 'and' -OutputType $boolOutput -ValueType $condition -MaxArguments ([int]::MaxValue) -ArgumentType $lazyCondition -ScriptBlock {
        # check value first, as left-hand operand
        if (!$Loom.Value) {
            return $false
        }

        # then check all arguments, as right-hand operands - if any are false, return false
        for ($i = 0; $i -lt $Loom.Arguments.Count; $i++) {
            if (!(Invoke-LoomArgument -Loom $Loom -Index $i)) {
                return $false
            }
        }

        # otherwise, they're all true
        return $true
    }

    Add-LoomAction @Parameters -Name 'or' -OutputType $boolOutput -ValueType $condition -MaxArguments ([int]::MaxValue) -ArgumentType $lazyCondition -ScriptBlock {
        # check value first, as left-hand operand
        if ($Loom.Value) {
            return $true
        }

        # then check all arguments, as right-hand operands - if any are true, return true
        for ($i = 0; $i -lt $Loom.Arguments.Count; $i++) {
            if (Invoke-LoomArgument -Loom $Loom -Index $i) {
                return $true
            }
        }

        # otherwise, they're all false
        return $false
    }

    # the value of the case whose key matches the string value, ignoring case - else the default, or an error. both
    # arguments are lazy: for a dictionary literal, only the matching case's value is evaluated, and the default only
    # when nothing matches. any other dictionary, such as var:cases, is evaluated as a whole first
    # (a single-stage AST may be one hashtable rather than an array, so it's wrapped in @() before indexing stages)
    Add-LoomAction @Parameters -Name 'switch' -ValueType (New-LoomValueType -Type ([string]) -AllowNull) -MinArguments 1 -MaxArguments 2 -ArgumentType $lazyArgument -ScriptBlock {
        # the argument's pipeline stages - a single stage may not be in an array
        $stages = @($Loom.Arguments[0].Ast)

        if (($stages.Count -eq 1) -and ($stages[0].Type -ieq 'Dictionary')) {
            # a dictionary literal: evaluate only the matching case
            if ($null -ne $Loom.Value) {
                foreach ($item in $stages[0].Items) {
                    if ([string]::Equals($item.Key, $Loom.Value, [System.StringComparison]::OrdinalIgnoreCase)) {
                        $result = Invoke-LoomAst -Ast $item.Ast -Context $Loom.Context -Metadata $Loom.Metadata
                        return , $result
                    }
                }
            }
        }
        else {
            # any other expression has to be evaluated to find its keys
            $cases = Invoke-LoomArgument -Loom $Loom -Index 0
            if ($cases -isnot [System.Collections.IDictionary]) {
                throw "The 'core:switch' action argument 1 must be [dict], but got [$(Get-LoomTypeName -Value $cases)]."
            }

            if ($null -ne $Loom.Value) {
                foreach ($key in $cases.Keys) {
                    if ([string]::Equals([string]$key, $Loom.Value, [System.StringComparison]::OrdinalIgnoreCase)) {
                        return , $cases[$key]
                    }
                }
            }
        }

        # no case matched
        if ($Loom.Arguments.Count -ge 2) {
            return Invoke-LoomArgument -Loom $Loom -Index 1
        }

        if ($null -eq $Loom.Value) {
            throw "The 'core:switch' action has no case for a null value, and no default."
        }

        throw "The 'core:switch' action has no case for '$($Loom.Value)', and no default."
    }

    # ends the template with the message as an error, unless the value is true - and outputs nothing when it is
    Add-LoomAction @Parameters -Name 'assert' -ValueType $condition -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([string])) -ScriptBlock {
        if ($Loom.Value -ne $true) {
            Invoke-LoomThrow -Message $Loom.Arguments[0]
        }

        return $null
    }

    Add-LoomAction @Parameters -Name 'not' -OutputType $boolOutput -ValueType $condition -ScriptBlock {
        # we only need to check the value, as the single operand
        return !$Loom.Value
    }

    # equal works on any values, and never converts them
    Add-LoomAction @Parameters -Name 'eq' -OutputType $boolOutput -MinArguments 1 -MaxArguments 1 -ArgumentType $anyArgument -ScriptBlock {
        return Test-LoomEqual -Left $Loom.Value -Right $Loom.Arguments[0]
    }

    Add-LoomAction @Parameters -Name 'ne' -OutputType $boolOutput -MinArguments 1 -MaxArguments 1 -ArgumentType $anyArgument -ScriptBlock {
        return !(Test-LoomEqual -Left $Loom.Value -Right $Loom.Arguments[0])
    }

    # the same, but case matters - in strings and dictionary keys, at any depth
    Add-LoomAction @Parameters -Name 'ceq' -OutputType $boolOutput -MinArguments 1 -MaxArguments 1 -ArgumentType $anyArgument -ScriptBlock {
        return Test-LoomEqual -Left $Loom.Value -Right $Loom.Arguments[0] -CaseSensitive
    }

    Add-LoomAction @Parameters -Name 'cne' -OutputType $boolOutput -MinArguments 1 -MaxArguments 1 -ArgumentType $anyArgument -ScriptBlock {
        return !(Test-LoomEqual -Left $Loom.Value -Right $Loom.Arguments[0] -CaseSensitive)
    }

    # the rest only work on values that have an order, of the same kind - which arrays, dictionaries and null don't
    $comparable = @{
        ValueType    = (New-LoomValueType -Type ([System.IComparable]))
        ArgumentType = (New-LoomArgumentType -Type ([System.IComparable]))
        OutputType   = $boolOutput
    }

    Add-LoomAction @Parameters @comparable -Name 'gt' -MinArguments 1 -MaxArguments 1 -ScriptBlock {
        $left, $right = Get-LoomComparablePair -Left $Loom.Value -Right $Loom.Arguments[0] -ActionName $Loom.Action
        return $left -gt $right
    }

    Add-LoomAction @Parameters @comparable -Name 'lt' -MinArguments 1 -MaxArguments 1 -ScriptBlock {
        $left, $right = Get-LoomComparablePair -Left $Loom.Value -Right $Loom.Arguments[0] -ActionName $Loom.Action
        return $left -lt $right
    }

    Add-LoomAction @Parameters @comparable -Name 'ge' -MinArguments 1 -MaxArguments 1 -ScriptBlock {
        $left, $right = Get-LoomComparablePair -Left $Loom.Value -Right $Loom.Arguments[0] -ActionName $Loom.Action
        return $left -ge $right
    }

    Add-LoomAction @Parameters @comparable -Name 'le' -MinArguments 1 -MaxArguments 1 -ScriptBlock {
        $left, $right = Get-LoomComparablePair -Left $Loom.Value -Right $Loom.Arguments[0] -ActionName $Loom.Action
        return $left -le $right
    }

    Add-LoomAction @Parameters @comparable -Name 'between' -MinArguments 2 -MaxArguments 2 -ScriptBlock {
        # check both types before comparing either
        $low = Get-LoomComparablePair -Left $Loom.Value -Right $Loom.Arguments[0] -ActionName $Loom.Action
        $high = Get-LoomComparablePair -Left $Loom.Value -Right $Loom.Arguments[1] -ActionName $Loom.Action
        return ($low[0] -ge $low[1]) -and ($high[0] -le $high[1])
    }
}
