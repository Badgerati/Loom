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
        return New-LoomResolverLiteral -Value $SubExpression.Substring(1, $SubExpression.Length - 2)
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

    # check if an expression to be resolved
    if ($SubExpression -imatch '(?s)^((?<ns>\w+):)?(?<name>\w+)(?:\((?<args>.*)\))?$') {
        $obj = @{
            Type      = 'Resolver'
            Namespace = $Matches['ns']
            Name      = $Matches['name']
            Arguments = @(Split-LoomResolverArgument -Arguments $Matches['args'] -MaxDepth $MaxDepth -Level ($Level + 1) -Name ($SubExpression -replace '(?s)\(.*$', ''))
        }

        return $obj
    }

    # anything else is an error - strings have to be quoted, so a typo is never output as text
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
        }

        Assert-LoomArrayType -Items $items
        return , $items.ToArray()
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

    # default namespace
    if ([string]::IsNullOrEmpty($Namespace)) {
        $Namespace = $Context.Defaults.Namespace
    }

    # resolve any alias, so access rules can't be bypassed by using one
    $Namespace = Resolve-LoomNamespace -Context $Context -Namespace $Namespace

    # check access before the action is found or run, so a blocked action never evaluates its arguments
    if (!$Internal) {
        Assert-LoomAccess -Context $Context -Namespace $Namespace -Name $Name
    }

    # loom variable
    $Loom = @{
        Value     = $Value
        Arguments = $Arguments
        Context   = $Context
        Namespace = $Namespace
        Metadata  = $Metadata
    }

    # full actions (namespace:name)
    $action = $null
    if ($Context.Actions[$Namespace].ContainsKey($Name)) {
        $action = $Context.Actions[$Namespace][$Name]
    }

    # partial actions (namespace:*)
    elseif ($Context.Actions[$Namespace].ContainsKey('*')) {
        $Loom.Name = $Name
        $action = $Context.Actions[$Namespace]['*']
    }

    # error if no action found
    if ($null -eq $action) {
        throw "Unknown action: '$($Namespace):$($Name)'"
    }

    # property action verification
    if ($action.Type -ieq 'Property') {
        # cannot be used inside of the pipeline
        if ($InPipeline) {
            throw "Cannot use property action '$($Namespace):$($Name)' in a pipeline."
        }

        # cannot have arguments
        if ($Arguments.Length -gt 0) {
            throw "Cannot provide arguments to property action '$($Namespace):$($Name)'."
        }
    }

    # function action verification
    elseif ($action.Type -ieq 'Function') {
        # if inside pipeline, reformat "value" into a "literal" first argument
        if ($InPipeline) {
            $valueAst = New-LoomResolverLiteral -Value $Value

            if (($null -eq $Arguments) -or ($Arguments.Length -eq 0)) {
                $Arguments = @(@{ Ast = $valueAst })
            }
            else {
                $Arguments = @(@{ Ast = $valueAst }) + $Arguments
            }

            $Loom.Arguments = $Arguments
            $Loom.Remove('Value')
        }
    }

    # filter action verification
    elseif ($action.Type -ieq 'Filter') {
        # if outside pipeline, first argument becomes "value"
        if (!$InPipeline -and ($Arguments.Length -gt 0)) {
            $Value = Invoke-LoomAst -Ast $Arguments[0].Ast -Context $Context -Metadata $Loom.Metadata

            # remove the first item, or set to empty if only one argument
            if ($Arguments.Length -gt 1) {
                $Arguments = $Arguments[1..($Arguments.Length - 1)]
            }
            else {
                $Arguments = @()
            }

            $Loom.Value = $Value
            $Loom.Arguments = $Arguments
        }

        if (($null -ne $action.ValueType) -and ($null -ne $Value) -and ($Value -isnot $action.ValueType)) {
            throw "Value provided to filter action '$($Namespace):$($Name)' is not of the expected type '$($action.ValueType)'. Got value '$($Value)' of type '$($Value.GetType().FullName)'."
        }
    }

    # invoke the action with $Loom defined in its own scope - scriptblocks registered outside the module are bound
    # to the caller's session state, so they can't see this function's local variables
    $variables = [System.Collections.Generic.List[psvariable]]::new()
    $variables.Add([psvariable]::new('Loom', $Loom))

    try {
        $result = $action.ScriptBlock.InvokeWithContext($null, $variables)
    }
    catch [System.Management.Automation.MethodInvocationException] {
        # rethrow the action's own error, rather than the "Exception calling InvokeWithContext" wrapper
        throw $_.Exception.InnerException
    }

    # return the result as a single object, so a collection isn't unrolled - actions that return a collection
    # must do so with "return ,$collection", otherwise a single-item collection arrives here as its item
    switch ($result.Count) {
        0 { return $null }
        1 { return , $result[0] }
        default { return , @($result) }
    }
}