function ConvertTo-LoomResolver {
    param(
        [Parameter()]
        [string]
        $SubExpression,

        [Parameter(Mandatory = $true)]
        [int]
        $MaxDepth,

        [Parameter(Mandatory = $true)]
        [int]
        $Level
    )

    # if no subexpression, return null
    if ([string]::IsNullOrEmpty($SubExpression)) {
        return $null
    }

    # quoted literal - ie: "foo" or 'bar' - but only when the whole subexpression is one string, so not "a" "b"
    if (Test-LoomQuoted -Expression $SubExpression) {
        return New-LoomResolverLiteral -Value (ConvertFrom-LoomQuoted -Expression $SubExpression)
    }

    # integer literal - ie: 123
    if ($SubExpression -match '^\-?\d+$') {
        return New-LoomResolverLiteral -Value ([int]$SubExpression)
    }

    # double literal - ie: 3.14
    if ($SubExpression -match '^\-?\d+\.\d+$') {
        return New-LoomResolverLiteral -Value ([double]$SubExpression)
    }

    # boolean literal - ie: true or false
    if ($SubExpression -imatch '^true$') {
        return New-LoomResolverLiteral -Value $true
    }

    if ($SubExpression -imatch '^false$') {
        return New-LoomResolverLiteral -Value $false
    }

    # null literal - ie: null
    if ($SubExpression -imatch '^null$') {
        return New-LoomResolverLiteral -Value $null
    }

    # array literal - ie: [1, 2, var:count] - each item is an expression of its own, like an argument
    if (Test-LoomEnclosed -Expression $SubExpression -Open '[' -Close ']') {
        return @{
            Type  = 'Array'
            Items = @(Split-LoomResolverArgument -Arguments $SubExpression.Substring(1, $SubExpression.Length - 2) -MaxDepth $MaxDepth -Level ($Level + 1) -Array)
        }
    }

    # dictionary literal - ie: <name: "John", age: var:age> - each value is an expression of its own, like an argument
    if (Test-LoomEnclosed -Expression $SubExpression -Open '<' -Close '>') {
        return @{
            Type  = 'Dictionary'
            Items = @(Split-LoomResolverDictionary -Entries $SubExpression.Substring(1, $SubExpression.Length - 2) -MaxDepth $MaxDepth -Level ($Level + 1))
        }
    }

    # check if an expression to be resolved
    if ($SubExpression -imatch '(?s)^((?<ns>(?:\w+\.)?\w+):)?(?<name>\w+)(?:\((?<args>.*)\))?$') {
        $obj = @{
            Type      = 'Resolver'
            Namespace = $Matches['ns']
            Name      = $Matches['name']
            Arguments = @(Split-LoomResolverArgument -Arguments $Matches['args'] -MaxDepth $MaxDepth -Level ($Level + 1) -Name ($SubExpression -replace '(?s)\(.*$', ''))
        }

        return $obj
    }

    # anything else is an error - strings have to be quoted, so a typo is never output as text
    # backslashes don't escape quotes - a quote is doubled instead
    if ($SubExpression -match '\\[''"]') {
        throw "Unrecognised expression: '$($SubExpression)'. Backslashes don't escape quotes in strings; double the quote instead, such as `"say `"`"hi`"`"`" or 'it''s'."
    }

    if (Test-LoomUnclosedQuote -Expression $SubExpression) {
        throw "The expression has an unclosed string: '$($SubExpression)'"
    }

    if ($SubExpression -match '[''"]') {
        throw "Unrecognised expression: '$($SubExpression)'. Strings must be in quotes."
    }

    throw "Unrecognised expression: '$($SubExpression)'. Strings must be in quotes, such as `"$($SubExpression)`"."
}

function New-LoomResolverLiteral {
    param(
        [Parameter()]
        [object]
        $Value
    )

    return @{
        Type  = 'Literal'
        Value = $Value
    }
}

function Split-LoomResolverArgument {
    param(
        [Parameter()]
        [string]
        $Arguments,

        [Parameter(Mandatory = $true)]
        [int]
        $MaxDepth,

        [Parameter(Mandatory = $true)]
        [int]
        $Level,

        # the resolver the arguments belong to, as written - for error messages
        [Parameter()]
        [string]
        $Name,

        # the arguments are the items of an array literal
        [switch]
        $Array
    )

    # fail before parsing any deeper than the maximum nesting depth
    if ($Level -gt $MaxDepth) {
        throw "The expression exceeds the maximum nesting depth of $($MaxDepth)."
    }

    # do nothing if no arguments
    if ([string]::IsNullOrWhiteSpace($Arguments)) {
        return @()
    }

    # split on "," at the top level, then convert each argument to its own pipeline of resolvers
    $_args = @()

    foreach ($argument in @(Split-LoomExpression -Expression $Arguments -Separator ',')) {
        # an empty argument, such as the gap in "a,, b", is an error - use null for no value
        if ([string]::IsNullOrWhiteSpace($argument)) {
            if ($Array) {
                throw "Array item $($_args.Length + 1) is empty. Use null for no value, or remove the extra comma."
            }

            throw "Argument $($_args.Length + 1) of '$($Name)' is empty. Use null for no value, or remove the extra comma."
        }

        $_args += @{
            Ast = ConvertTo-LoomAst -Expression $argument -MaxDepth $MaxDepth -Level $Level
        }
    }

    return $_args
}

function Split-LoomResolverDictionary {
    param(
        [Parameter()]
        [string]
        $Entries,

        [Parameter(Mandatory = $true)]
        [int]
        $MaxDepth,

        [Parameter(Mandatory = $true)]
        [int]
        $Level
    )

    # fail before parsing any deeper than the maximum nesting depth
    if ($Level -gt $MaxDepth) {
        throw "The expression exceeds the maximum nesting depth of $($MaxDepth)."
    }

    # do nothing if no entries - "<>" is an empty dictionary
    if ([string]::IsNullOrWhiteSpace($Entries)) {
        return @()
    }

    # split on "," at the top level, then split each entry into its key and value - the value is its own pipeline
    $items = @()
    $keys = @{}

    foreach ($entry in @(Split-LoomExpression -Expression $Entries -Separator ',')) {
        $index = $items.Length + 1

        # an empty entry, such as the gap in "a: 1,, b: 2", is an error
        if ([string]::IsNullOrWhiteSpace($entry)) {
            throw "Dictionary item $($index) is empty. Remove the extra comma."
        }

        $keyEnd = Find-LoomDictionaryKeyEnd -Entry $entry
        $keyText = ''
        if ($keyEnd -ge 0) {
            $keyText = $entry.Substring(0, $keyEnd).Trim()
        }

        if ([string]::IsNullOrEmpty($keyText)) {
            throw "Dictionary item $($index) has no key: '$($entry)'. Use key: value."
        }

        # keys are strings: bare keys are letters, digits and "_", like variable names, and anything else goes in quotes
        if (Test-LoomQuoted -Expression $keyText) {
            $key = ConvertFrom-LoomQuoted -Expression $keyText
            if ($key.Length -eq 0) {
                throw "Dictionary item $($index) has an empty key."
            }
        }
        elseif (Test-LoomName -Name $keyText) {
            $key = $keyText
        }
        else {
            throw "Dictionary item $($index) has an invalid key: '$($keyText)'. Keys without quotes can only have letters, digits and '_'; put any other key in quotes."
        }

        # keys are case-insensitive, like PowerShell's hashtables, so "a" and "A" are the same key
        if ($keys.ContainsKey($key)) {
            throw "Dictionary item $($index) has a duplicate key: '$($key)'."
        }

        $keys[$key] = $true

        $valueText = $entry.Substring($keyEnd + 1).Trim()
        if ([string]::IsNullOrEmpty($valueText)) {
            throw "Dictionary item $($index) ('$($key)') has no value. Use null for no value."
        }

        $items += @{
            Key = $key
            Ast = ConvertTo-LoomAst -Expression $valueText -MaxDepth $MaxDepth -Level $Level
        }
    }

    return $items
}

function Invoke-LoomResolver {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Resolver,

        [Parameter()]
        [object]
        $Value,

        [Parameter()]
        [hashtable]
        $Context,

        [Parameter()]
        [hashtable]
        $Metadata,

        [switch]
        $InPipeline
    )

    # if it's a literal value, just return it
    if ($Resolver.Type -ieq 'Literal') {
        if ($null -ne $Value) {
            throw "Cannot provide a value to a literal value: '$($Resolver.Value)'"
        }

        # a literal can hold a collection, when a piped value becomes a function's first argument
        return , $Resolver.Value
    }

    # if it's an array literal, evaluate each item, and check they're all the same type
    if ($Resolver.Type -ieq 'Array') {
        if ($null -ne $Value) {
            throw 'Cannot provide a value to an array literal.'
        }

        $items = [System.Collections.Generic.List[object]]::new()
        foreach ($item in $Resolver.Items) {
            $items.Add((Invoke-LoomAst -Ast $item.Ast -Context $Context -Metadata $Metadata))

            # the item left the loop's pass, such as with "break()", so there's no array
            if ($null -ne $Context.LoopSignal) {
                return $null
            }
        }

        Assert-LoomArrayType -Items $items
        return , $items.ToArray()
    }

    # if it's a dictionary literal, evaluate each value in order - values can be null, unlike array items
    if ($Resolver.Type -ieq 'Dictionary') {
        if ($null -ne $Value) {
            throw 'Cannot provide a value to a dictionary literal.'
        }

        $dictionary = [ordered]@{}
        foreach ($item in $Resolver.Items) {
            $dictionary[$item.Key] = (Invoke-LoomAst -Ast $item.Ast -Context $Context -Metadata $Metadata)
        }

        return , $dictionary
    }

    # invoke resolver action
    $params = @{
        Namespace  = $Resolver.Namespace
        Name       = $Resolver.Name
        Arguments  = $Resolver.Arguments
        Value      = $Value
        Context    = $Context
        Metadata   = $Metadata
        InPipeline = $InPipeline
    }

    return Invoke-LoomResolverAction @params
}

function Invoke-LoomResolverAction {
    param(
        [Parameter()]
        [string]
        $Namespace,

        [Parameter(Mandatory = $true)]
        [string]
        $Name,

        [Parameter()]
        [hashtable[]]
        $Arguments,

        # arguments that are already evaluated, used instead of Arguments - when a generic action passes its work on
        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]]
        $ArgumentValues,

        [Parameter()]
        [object]
        $Value,

        [Parameter()]
        [hashtable]
        $Context,

        [Parameter()]
        [hashtable]
        $Metadata,

        [switch]
        $InPipeline,

        # set when a generic action passes its work to another namespace, so only what templates write is checked
        [switch]
        $Internal
    )

    # find the action, and use the name of the namespace that holds it, rather than any alias or a namespace that
    # extends it, so access rules can't be bypassed by using one
    $found = Find-LoomAction -Context $Context -Namespace $Namespace -Name $Name
    $Namespace = $found.Namespace.FullName
    $action = $found.Action

    # check access before the action is run, so a blocked action never evaluates its arguments
    if (!$Internal) {
        Assert-LoomAccess -Context $Context -Namespace $Namespace -Name $Name
    }

    # error if no action found
    if ($null -eq $action) {
        throw "Unknown action: '$($Namespace):$($Name)'"
    }

    $actionName = "$($Namespace):$($Name)"

    # each supplied argument, either still to evaluate (Ast) or already evaluated (Value)
    $supplied = [System.Collections.Generic.List[hashtable]]::new()
    if ($PSBoundParameters.ContainsKey('ArgumentValues')) {
        foreach ($argumentValue in $ArgumentValues) {
            $supplied.Add(@{ Evaluated = $true; Value = $argumentValue })
        }
    }
    else {
        foreach ($argument in $Arguments) {
            $supplied.Add(@{ Evaluated = $false; Ast = $argument.Ast })
        }
    }

    # property action verification
    if ($action.Type -ieq 'Property') {
        # cannot be used inside of the pipeline
        if ($InPipeline) {
            throw "Cannot use property action '$($actionName)' in a pipeline."
        }

        # cannot have arguments
        if ($supplied.Count -gt 0) {
            throw "Cannot provide arguments to property action '$($actionName)'."
        }
    }

    # function action verification - a piped value becomes the first argument
    elseif ($action.Type -ieq 'Function') {
        if ($InPipeline) {
            $supplied.Insert(0, @{ Evaluated = $true; Value = $Value })
        }

        $Value = $null
    }

    # filter action verification
    elseif ($action.Type -ieq 'Filter') {
        # if outside pipeline, first argument becomes "value"
        $hasValue = $InPipeline
        if (!$InPipeline -and ($supplied.Count -gt 0)) {
            $hasValue = $true
            $first = $supplied[0]
            $supplied.RemoveAt(0)

            if ($first.Evaluated) {
                $Value = $first.Value
            }
            # default and coalesce accept a variable that doesn't exist, as null
            elseif (($Namespace -ieq 'core') -and (@('default', 'coalesce') -contains $Name) -and (Test-LoomMissingVariable -Ast $first.Ast -Context $Context)) {
                $Value = $null
            }
            else {
                $Value = Invoke-LoomAst -Ast $first.Ast -Context $Context -Metadata $Metadata

                # the value left the loop's pass, such as with "break()", so the action isn't run
                if ($null -ne $Context.LoopSignal) {
                    return $null
                }
            }
        }

        # check the value against its rules, using the default when there's no value at all
        if ($null -ne $action.ValueType) {
            if (!$hasValue -and $action.ValueType.HasDefault) {
                $Value = $action.ValueType.Default
            }

            Assert-LoomTypeRule -Rule $action.ValueType -Value $Value -Description "The '$($actionName)' action value"
        }
    }

    # check the number of arguments before evaluating any of them
    if ($action.Type -ine 'Property') {
        $minimum = 0
        $maximum = 0
        if ($null -ne $action.MinArguments) {
            $minimum = $action.MinArguments
        }

        if ($null -ne $action.MaxArguments) {
            $maximum = $action.MaxArguments
        }

        Assert-LoomArgumentCount -Action $actionName -Count $supplied.Count -Minimum $minimum -Maximum $maximum
    }

    # evaluate and check each argument - lazy ones are left for the action to evaluate with Invoke-LoomArgument
    $values = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $supplied.Count; $i++) {
        $item = $supplied[$i]
        $argumentType = Get-LoomArgumentTypeAt -ArgumentType $action.ArgumentType -Index $i

        if (($null -ne $argumentType) -and $argumentType.Lazy) {
            if ($item.Evaluated) {
                $values.Add(@{ Ast = @(New-LoomResolverLiteral -Value $item.Value) })
            }
            else {
                $values.Add(@{ Ast = $item.Ast })
            }

            continue
        }

        $argumentValue = $item.Value
        if (!$item.Evaluated) {
            $argumentValue = Invoke-LoomAst -Ast $item.Ast -Context $Context -Metadata $Metadata

            if ($null -ne $Context.LoopSignal) {
                return $null
            }
        }

        Assert-LoomTypeRule -Rule $argumentType -Value $argumentValue -Description "The '$($actionName)' action argument $($i + 1)"
        $values.Add($argumentValue)
    }

    # add the defaults of any arguments that weren't supplied
    if ($null -ne $action.ArgumentType) {
        for ($i = $supplied.Count; $i -lt $action.ArgumentType.Length; $i++) {
            $argumentType = $action.ArgumentType[$i]
            if (!$argumentType.HasDefault) {
                break
            }

            if ($argumentType.Lazy) {
                $values.Add(@{ Ast = @(New-LoomResolverLiteral -Value $argumentType.Default) })
            }
            else {
                $values.Add($argumentType.Default)
            }
        }
    }

    # loom variable
    $Loom = @{
        Value         = $Value
        Arguments     = $values.ToArray()
        ArgumentTypes = $action.ArgumentType
        Context       = $Context
        Namespace     = $Namespace
        Action        = $actionName
        Metadata      = $Metadata
        Break         = $false
        Continue      = $false
    }

    # functions have no value - it's their first argument
    if ($action.Type -ieq 'Function') {
        $Loom.Remove('Value')
    }

    # wildcard actions get the requested name
    if ($found.Wildcard) {
        $Loom.Name = $Name
    }

    # invoke the action with $Loom defined in its own scope - scriptblocks registered outside the module are bound
    # to the caller's session state, so they can't see this function's local variables
    $variables = [System.Collections.Generic.List[psvariable]]::new()
    $variables.Add([psvariable]::new('Loom', $Loom))

    try {
        $result = $action.ScriptBlock.InvokeWithContext($null, $variables)
    }
    catch [System.Management.Automation.MethodInvocationException] {
        # a lazy argument left the loop's pass, which ends the action without a result
        if (Test-LoomLoopStop -Exception $_.Exception.InnerException) {
            return $null
        }

        # rethrow the action's own error, rather than the "Exception calling InvokeWithContext" wrapper
        # - this keeps its error record, so the LoomTemplateThrow ID of core:throw/assert survives lazy arguments, loops
        # and includes
        throw $_.Exception.InnerException
    }

    # return the result as a single object, so a collection isn't unrolled - actions that return a collection
    # must do so with "return ,$collection", otherwise a single-item collection arrives here as its item
    $output = $null
    if ($result.Count -eq 1) {
        $output = $result[0]
    }
    elseif ($result.Count -gt 1) {
        $output = @($result)
    }

    # check the output against its rules, unless the action left a loop's pass, such as "break", as then it has none
    if (($null -ne $action.OutputType) -and ($null -eq $Context.LoopSignal)) {
        Assert-LoomTypeRule -Rule $action.OutputType -Value $output -Description "The '$($actionName)' action output"
    }

    return , $output
}