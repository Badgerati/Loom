function Register-LoomActionLoom {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'loom' -Alias 'l')
    }

    Register-LoomActionLoomFilter -Parameters $params
    Register-LoomActionLoomFunction -Parameters $params
}

function Register-LoomActionLoomFunction {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Function'

    # ends the template with the message as an error - use it in a lazy argument, such as ternary's, so it only runs
    # when that branch is taken
    Add-LoomAction @Parameters -Name 'throw' -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([string])) -ScriptBlock {
        Invoke-LoomThrow -Message $Loom.Arguments[0]
    }

    # leave the innermost loop, or move on to its next pass, if the condition is true - which it is without one. otherwise
    # gives the value, which is lazy, so the condition can guard it: "each:value | isnull | continue(each:value | upper)"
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
    Add-LoomAction @Parameters -Name 'vars' -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([array])) -ScriptBlock {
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
                throw "The 'loom:vars' action argument 1 must be an array of variable names, but item $($index) isn't a name."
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
    Add-LoomAction @Parameters -Name 'hasvar' -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([string])) -ScriptBlock {
        $name = $Loom.Arguments[0]
        Assert-LoomVariableName -Name $name
        Assert-LoomAccess -Context $Loom.Context -Namespace 'var' -Name $name

        return (Test-LoomVariable -Context $Loom.Context -Name $name)
    }
}

function Register-LoomActionLoomFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'

    # the generic filters pass any argument on, for the matching namespace's action to check
    $anyArgument = New-LoomArgumentType -AllowNull
    $lazyArgument = New-LoomArgumentType -Lazy -AllowNull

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

    Add-LoomAction @Parameters -Name 'ternary' -ValueType (New-LoomArgumentType -Type ([bool]) -AllowNull) -MinArguments 2 -MaxArguments 2 -ArgumentType $lazyArgument -ScriptBlock {
        # true case
        if ($Loom.Value) {
            return Invoke-LoomArgument -Loom $Loom -Index 0
        }

        # false case
        return Invoke-LoomArgument -Loom $Loom -Index 1
    }

    Add-LoomAction @Parameters -Name 'debug' -ScriptBlock {
        $debugValue = if ($null -ne $Loom.Value) { $Loom.Value } else { '(null)' }
        Write-Debug "Loom Debug: $($debugValue)"
        return , $Loom.Value
    }

    Add-LoomAction @Parameters -Name 'isempty' -ScriptBlock {
        if ($null -eq $Loom.Value) {
            return $true
        }

        if ($Loom.Value -is [bool]) {
            return $false
        }

        $result = Resolve-LoomActionByType -Name 'isempty' -Value $Loom.Value -ArgumentValues $Loom.Arguments -Context $Loom.Context
        if ($result -is [bool]) {
            return $result
        }

        return $false
    }

    Add-LoomAction @Parameters -Name 'isnull' -ScriptBlock {
        return ($null -eq $Loom.Value)
    }

    Add-LoomAction @Parameters -Name 'foreach' -ValueType (New-LoomArgumentType -Type ([array])) -MinArguments 1 -MaxArguments 1 -ArgumentType $lazyArgument -ScriptBlock {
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

    Add-LoomAction @Parameters -Name 'where' -ValueType (New-LoomArgumentType -Type ([array])) -MinArguments 1 -MaxArguments 1 -ArgumentType $lazyArgument -ScriptBlock {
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

            if (($result -is [bool]) -and $result) {
                $results.Add($value)
            }
        }

        return , $results.ToArray()
    }

    Add-LoomAction @Parameters -Name 'and' -MaxArguments ([int]::MaxValue) -ArgumentType $lazyArgument -ScriptBlock {
        # check value first, as left-hand operand
        if (!([bool]$Loom.Value)) {
            return $false
        }

        # then check all arguments, as right-hand operands - if any are false, return false
        for ($i = 0; $i -lt $Loom.Arguments.Count; $i++) {
            if (!([bool](Invoke-LoomArgument -Loom $Loom -Index $i))) {
                return $false
            }
        }

        # otherwise, they're all true
        return $true
    }

    Add-LoomAction @Parameters -Name 'or' -MaxArguments ([int]::MaxValue) -ArgumentType $lazyArgument -ScriptBlock {
        # check value first, as left-hand operand
        if ([bool]$Loom.Value) {
            return $true
        }

        # then check all arguments, as right-hand operands - if any are true, return true
        for ($i = 0; $i -lt $Loom.Arguments.Count; $i++) {
            if ([bool](Invoke-LoomArgument -Loom $Loom -Index $i)) {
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
    Add-LoomAction @Parameters -Name 'switch' -ValueType (New-LoomArgumentType -Type ([string]) -AllowNull) -MinArguments 1 -MaxArguments 2 -ArgumentType $lazyArgument -ScriptBlock {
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
                throw "The 'loom:switch' action argument 1 must be [dict], but got [$(Get-LoomTypeName -Value $cases)]."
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
            throw "The 'loom:switch' action has no case for a null value, and no default."
        }

        throw "The 'loom:switch' action has no case for '$($Loom.Value)', and no default."
    }

    # ends the template with the message as an error, unless the value is true - and outputs nothing when it is
    Add-LoomAction @Parameters -Name 'assert' -ValueType (New-LoomArgumentType -Type ([bool]) -AllowNull) -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([string])) -ScriptBlock {
        if ($Loom.Value -ne $true) {
            Invoke-LoomThrow -Message $Loom.Arguments[0]
        }

        return $null
    }

    Add-LoomAction @Parameters -Name 'not' -ScriptBlock {
        # we only need to check the value, as the single operand
        return !([bool]$Loom.Value)
    }

    #TODO: ValueType of System.IComparable ?
    Add-LoomAction @Parameters -Name 'eq' -MinArguments 1 -MaxArguments 1 -ArgumentType $anyArgument -ScriptBlock {
        return $Loom.Value -eq $Loom.Arguments[0]
    }

    Add-LoomAction @Parameters -Name 'ne' -MinArguments 1 -MaxArguments 1 -ArgumentType $anyArgument -ScriptBlock {
        return $Loom.Value -ne $Loom.Arguments[0]
    }

    Add-LoomAction @Parameters -Name 'gt' -MinArguments 1 -MaxArguments 1 -ArgumentType $anyArgument -ScriptBlock {
        return $Loom.Value -gt $Loom.Arguments[0]
    }

    Add-LoomAction @Parameters -Name 'lt' -MinArguments 1 -MaxArguments 1 -ArgumentType $anyArgument -ScriptBlock {
        return $Loom.Value -lt $Loom.Arguments[0]
    }

    Add-LoomAction @Parameters -Name 'ge' -MinArguments 1 -MaxArguments 1 -ArgumentType $anyArgument -ScriptBlock {
        return $Loom.Value -ge $Loom.Arguments[0]
    }

    Add-LoomAction @Parameters -Name 'le' -MinArguments 1 -MaxArguments 1 -ArgumentType $anyArgument -ScriptBlock {
        return $Loom.Value -le $Loom.Arguments[0]
    }

    Add-LoomAction @Parameters -Name 'between' -MinArguments 2 -MaxArguments 2 -ArgumentType $anyArgument -ScriptBlock {
        return ($Loom.Value -ge $Loom.Arguments[0]) -and ($Loom.Value -le $Loom.Arguments[1])
    }

    Add-LoomAction @Parameters -Name 'split' -MaxArguments 1 -ArgumentType $anyArgument -ScriptBlock {
        if ($Loom.Value -isnot [string]) {
            return , $Loom.Value
        }

        return Resolve-LoomActionByType -Name 'split' -Value $Loom.Value -ArgumentValues $Loom.Arguments -Context $Loom.Context
    }

    Add-LoomAction @Parameters -Name 'join' -MaxArguments 1 -ArgumentType $anyArgument -ScriptBlock {
        if (!(Test-LoomArray -Value $Loom.Value)) {
            return , $Loom.Value
        }

        return Resolve-LoomActionByType -Name 'join' -Value $Loom.Value -ArgumentValues $Loom.Arguments -Context $Loom.Context
    }

    Add-LoomAction @Parameters -Name 'contains' -MinArguments 1 -MaxArguments 1 -ArgumentType $anyArgument -ScriptBlock {
        $result = Resolve-LoomActionByType -Name 'contains' -Value $Loom.Value -ArgumentValues $Loom.Arguments -Context $Loom.Context
        return (($result -is [bool]) -and $result)
    }

    Add-LoomAction @Parameters -Name 'matches' -MinArguments 1 -MaxArguments 1 -ArgumentType $anyArgument -ScriptBlock {
        $result = Resolve-LoomActionByType -Name 'matches' -Value $Loom.Value -ArgumentValues $Loom.Arguments -Context $Loom.Context
        return (($result -is [bool]) -and $result)
    }

    Add-LoomAction @Parameters -Name 'upper' -ScriptBlock {
        return Resolve-LoomActionByType -Name 'upper' -Value $Loom.Value -Context $Loom.Context
    }

    Add-LoomAction @Parameters -Name 'lower' -ScriptBlock {
        return Resolve-LoomActionByType -Name 'lower' -Value $Loom.Value -Context $Loom.Context
    }

    Add-LoomAction @Parameters -Name 'length' -ScriptBlock {
        $result = Resolve-LoomActionByType -Name 'length' -Value $Loom.Value -Context $Loom.Context
        if ($result -is [int]) {
            return $result
        }

        return 0
    }

    Add-LoomAction @Parameters -Name 'trim' -ScriptBlock {
        if ($Loom.Value -isnot [string]) {
            return , $Loom.Value
        }

        return Resolve-LoomActionByType -Name 'trim' -Value $Loom.Value -Context $Loom.Context
    }

    Add-LoomAction @Parameters -Name 'get' -MinArguments 1 -MaxArguments 1 -ArgumentType @(
        New-LoomArgumentType -Type ([int])
    ) -ScriptBlock {
        # strings use string:get, so a character is returned as a string
        if ($Loom.Value -is [string]) {
            return Resolve-LoomActionByType -Name 'get' -Value $Loom.Value -ArgumentValues $Loom.Arguments -Context $Loom.Context
        }

        $index = $Loom.Arguments[0]
        if (($index -ge $Loom.Value.Length) -or ($index -lt - $Loom.Value.Length)) {
            return $null
        }

        return , $Loom.Value[$index]
    }
}
