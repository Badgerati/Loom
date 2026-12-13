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

    # quoted literal - ie: "foo" or 'bar'
    if (($SubExpression -match '(?s)^"(.*)"$') -or ($SubExpression -match "(?s)^'(.*)'$")) {
        return New-LoomResolverLiteral -Value $Matches[1]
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

    # check if an expression to be resolved
    if ($SubExpression -imatch '(?s)^((?<ns>\w+):)?(?<name>\w+)(?:\((?<args>.*)\))?$') {
        $obj = @{
            Type      = 'Resolver'
            Namespace = $Matches['ns']
            Name      = $Matches['name']
            Arguments = @(Split-LoomResolverArgument -Arguments $Matches['args'] -MaxDepth $MaxDepth -Level ($Level + 1))
        }

        return $obj
    }

    # otherwise, fallback to generic literal
    return New-LoomResolverLiteral -Value $SubExpression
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
        $Level
    )

    # fail before parsing any deeper than the maximum nesting depth
    if ($Level -gt $MaxDepth) {
        throw "The expression exceeds the maximum nesting depth of $($MaxDepth)."
    }

    # do nothing if no arguments
    if ([string]::IsNullOrWhiteSpace($Arguments)) {
        return @()
    }

    # split on ",", but keep track of depth - to avoid brackets and strings
    $_args = @()
    $currentArg = [string]::Empty

    $Bracket = @{
        Depth = 0
    }

    $String = @{
        Inside   = $false
        OpenChar = $null
    }

    $isEscaped = $false

    # process each character in the expression
    foreach ($char in $Arguments.ToCharArray()) {
        $found = $false

        # are we in a string?
        if (!$isEscaped -and ($char -in "'", '"')) {
            if (!$String.Inside) {
                # starting a new string
                $String.OpenChar = $char
                $String.Inside = $true
            }
            elseif ($char -eq $String.OpenChar) {
                # closing the current string
                $String.OpenChar = $null
                $String.Inside = $false
            }
        }

        # handle sub-argument brackets
        if (!$isEscaped -and !$String.Inside) {
            switch ($char) {
                '(' { $Bracket.Depth++ }
                ')' { $Bracket.Depth-- }
                ',' {
                    if ($Bracket.Depth -eq 0) {
                        # we've hit an argument separator at the root level - split here
                        # and then recursively split the argument on pipelines to handle nested resolvers
                        $_args += @{
                            Ast = Split-LoomAstPipeline -Expression $currentArg.Trim() | ForEach-Object {
                                ConvertTo-LoomResolver -SubExpression $_ -MaxDepth $MaxDepth -Level $Level
                            }
                        }

                        $currentArg = [string]::Empty
                        $found = $true
                    }
                }
            }

            if ($found) {
                continue
            }
        }

        # add current char to the current argument
        $currentArg += $char

        # is escape char?
        $isEscaped = $char -eq '\'
    }

    # add the final argument
    if (![string]::IsNullOrWhiteSpace($currentArg)) {
        $_args += @{
            Ast = Split-LoomAstPipeline -Expression $currentArg.Trim() | ForEach-Object {
                ConvertTo-LoomResolver -SubExpression $_ -MaxDepth $MaxDepth -Level $Level
            }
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