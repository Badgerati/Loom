# Control statements: splitting a template into them, building the tree, and rendering it. What each statement is, and
# running it, are in src/Private/StatementDefinitions.ps1, and the built-in ones are in src/Private/Statements/. Nothing in
# this file knows about any one statement.
#
# - A statement is one ";"-separated part of a block (or of a script). One starting with "@" is a control statement,
#   otherwise it's an expression. Keywords are case-insensitive. "@" can't start an expression, so nothing else changes.
# - ConvertTo-LoomTemplateNode turns the tokens into a tree of Text, Expression and Statement nodes, checking the whole
#   structure and parsing every AST before anything renders, so a broken template outputs nothing. Structure errors name
#   the statement's line (tokens carry the line their block starts on). Blocks nested deeper than Defaults.Depth throw.
# - Standalone rule: a block holding only control statements, alone on its line apart from spaces and tabs, removes
#   that whole line, including its line break. The decisions are made on the original text, then applied.

function Get-LoomStatement {
    param(
        [Parameter(Mandatory = $true)]
        [string]
        $Statement,

        [Parameter(Mandatory = $true)]
        [int]
        $Line
    )

    # an expression, rather than a control statement
    if (!$Statement.StartsWith('@')) {
        return @{
            Kind  = 'Expression'
            Value = $Statement
            Line  = $Line
        }
    }

    # what a control statement means depends on the block it's in, so that's left for Resolve-LoomStatement
    $null = $Statement -match '^@(?<name>(?:\w+\.)?\w*)(?<rest>[\s\S]*)$'
    return @{
        Kind  = 'Control'
        Value = $Statement
        Name  = $Matches['name']
        Rest  = $Matches['rest']
        Line  = $Line
    }
}

function Resolve-LoomStatement {
    param(
        # a control statement from Get-LoomStatement
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Statement,

        # the innermost open block, if any
        [Parameter()]
        [hashtable]
        $Frame,

        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $keyword = $Statement.Name
    $name = "@$($keyword)"
    $rest = $Statement.Rest
    $text = $Statement.Value
    $line = $Statement.Line
    $definition = $null

    # the innermost block's own branches and end come first
    if ($null -ne $Frame) {
        foreach ($part in (@($Frame.Definition.Branches) + $Frame.Definition.EndStatement)) {
            if ($part.Name -ieq $keyword) {
                $definition = $part
                break
            }
        }
    }

    # otherwise it starts a block
    if ($null -eq $definition) {
        $definition = Find-LoomStatement -Context $Context -Name $keyword
    }

    if ($null -eq $definition) {
        Assert-LoomStatementPart -Context $Context -Name $keyword -Frame $Frame -Line $line
        throw (Get-LoomUnknownStatementMessage -Context $Context -Name $keyword -Statement $text -Line $line)
    }

    $result = @{
        Definition = $definition
        Expression = $null
        Variable   = $null
        Line       = $line
    }

    # the statements that take nothing
    if ($definition.Value -ieq 'None') {
        if (![string]::IsNullOrWhiteSpace($rest)) {
            if (($keyword -ieq 'else') -and ($rest -match '^\s+if\b')) {
                throw "The '$($name) if' statement on line $($line) isn't valid. Use '@elseif' instead."
            }

            throw "The '$($name)' statement on line $($line) can't have anything after it: '$($text)'."
        }

        return $result
    }

    # the others take an argument, after a space
    $named = ($definition.Value -ieq 'NamedArgument')
    if ([string]::IsNullOrWhiteSpace($rest)) {
        if (!$named) {
            if ($definition.ArgumentType.HasDefault) {
                return $result
            }

            throw "The '$($name)' statement on line $($line) needs an argument."
        }
    }
    elseif (![char]::IsWhiteSpace($rest[0])) {
        throw "The '$($name)' statement on line $($line) needs a space after '$($name)': '$($text)'."
    }

    $result.Expression = $rest.Trim()

    # "name in value"
    if ($named) {
        if ($result.Expression -notmatch '^(?<variable>\S+)\s+in\s+(?<value>[\s\S]+)$') {
            throw "The '$($name)' statement on line $($line) must be written as '$($name) name in value': '$($text)'."
        }

        $result.Variable = $Matches['variable']
        $result.Expression = $Matches['value']

        if (!(Test-LoomName -Name $result.Variable)) {
            throw "The '$($name)' statement on line $($line) has an invalid variable name: '$($result.Variable)'. Names can only have letters, digits and '_'."
        }
    }

    return $result
}

function Get-LoomTokenStatement {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Token
    )

    # the token's statements, each with the line it starts on
    $line = $Token.Line
    if ($null -eq $line) {
        $line = 1
    }

    $index = 0
    $parts = @(Split-LoomExpression -Expression $Token.Value -Separator ';' -WithOffset)

    foreach ($part in $parts) {
        $line += Get-LoomLineBreakCount -Value $Token.Value -Start $index -End $part.Offset
        $index = $part.Offset

        # empty statements, such as in "{{ }}" or after a trailing ";", output nothing
        if ([string]::IsNullOrWhiteSpace($part.Value)) {
            continue
        }

        Get-LoomStatement -Statement $part.Value -Line $line
    }
}

function Test-LoomTemplateLineStart {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]
        $Tokens,

        [Parameter(Mandatory = $true)]
        [int]
        $Index
    )

    # is the token at Index first on its line, apart from spaces and tabs? returns the number of spaces and tabs to
    # remove from the end of the text before it, or -1 if it isn't
    if ($Index -eq 0) {
        return 0
    }

    $previous = $Tokens[$Index - 1]
    if ($previous.Type -ine 'Text') {
        return -1
    }

    $match = [regex]::Match($previous.Value, '(?<=\n)[ \t]*$')
    if ($match.Success) {
        return $match.Length
    }

    # the template's first text, with only spaces and tabs
    if (($Index -eq 1) -and ($previous.Value -match '^[ \t]*$')) {
        return $previous.Value.Length
    }

    return -1
}

function Test-LoomTemplateLineEnd {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]
        $Tokens,

        [Parameter(Mandatory = $true)]
        [int]
        $Index
    )

    # is the token at Index last on its line, apart from spaces and tabs? returns the number of characters to remove
    # from the start of the text after it - its spaces and tabs, and the line break - or -1 if it isn't
    if ($Index -eq ($Tokens.Count - 1)) {
        return 0
    }

    $next = $Tokens[$Index + 1]
    if ($next.Type -ine 'Text') {
        return -1
    }

    $match = [regex]::Match($next.Value, '^[ \t]*\r?\n')
    if ($match.Success) {
        return $match.Length
    }

    # the template's last text, with only spaces and tabs
    if (($Index -eq ($Tokens.Count - 2)) -and ($next.Value -match '^[ \t]*$')) {
        return $next.Value.Length
    }

    return -1
}

function ConvertTo-LoomTemplateNode {
    param(
        [Parameter()]
        [AllowEmptyCollection()]
        [object[]]
        $Tokens,

        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $MaxDepth = [int]$Context.Defaults.Depth

    if (($null -eq $Tokens) -or ($Tokens.Count -eq 0)) {
        return , ([System.Collections.Generic.List[object]]::new())
    }

    # split each block into its statements
    foreach ($token in $Tokens) {
        if ($token.Type -ieq 'Expression') {
            $token.Statements = @(Get-LoomTokenStatement -Token $token)
            $token.ControlOnly = (($token.Statements.Count -gt 0) -and !($token.Statements | Where-Object { $_.Kind -ine 'Control' }))
        }
    }

    # the standalone rule: a block of only control statements, alone on its line, removes the whole line. decide for
    # every block on the original text first, then remove - so two such lines in a row both go
    $trimStart = New-Object -TypeName 'int[]' -ArgumentList $Tokens.Count
    $trimEnd = New-Object -TypeName 'int[]' -ArgumentList $Tokens.Count

    for ($i = 0; $i -lt $Tokens.Count; $i++) {
        if (($Tokens[$i].Type -ine 'Expression') -or !$Tokens[$i].ControlOnly) {
            continue
        }

        $before = Test-LoomTemplateLineStart -Tokens $Tokens -Index $i
        $after = Test-LoomTemplateLineEnd -Tokens $Tokens -Index $i

        if (($before -ge 0) -and ($after -ge 0)) {
            if ($i -gt 0) {
                $trimEnd[$i - 1] = $before
            }

            if ($i -lt ($Tokens.Count - 1)) {
                $trimStart[$i + 1] = $after
            }
        }
    }

    # build the tree. each open block is a frame on the stack, and new nodes go into the current body
    $root = [System.Collections.Generic.List[object]]::new()
    $body = $root
    $stack = [System.Collections.Generic.List[hashtable]]::new()

    for ($i = 0; $i -lt $Tokens.Count; $i++) {
        $token = $Tokens[$i]

        if ($token.Type -ieq 'Text') {
            $value = $token.Value
            $length = $value.Length - $trimStart[$i] - $trimEnd[$i]
            if ($length -gt 0) {
                $body.Add(@{ Type = 'Text'; Value = $value.Substring($trimStart[$i], $length) })
            }

            continue
        }

        foreach ($statement in $token.Statements) {
            if ($statement.Kind -ieq 'Expression') {
                $body.Add(@{
                        Type = 'Expression'
                        Ast  = (ConvertTo-LoomAst -Expression $statement.Value -MaxDepth $MaxDepth)
                        Line = $statement.Line
                    })

                continue
            }

            $frame = $null
            if ($stack.Count -gt 0) {
                $frame = $stack[$stack.Count - 1]
            }

            $statement = Resolve-LoomStatement -Statement $statement -Frame $frame -Context $Context
            $definition = $statement.Definition
            $line = $statement.Line

            # some statements only make sense inside a block, or a loop at any level
            if (($definition.AllowIn -ieq 'Block') -and ($stack.Count -eq 0)) {
                throw "The '@$($definition.FullName)' statement on line $($line) isn't inside a block."
            }

            if (($definition.AllowIn -ieq 'Loop') -and !($stack | Where-Object { $_.Definition.Type -ieq 'Loop' })) {
                throw "The '@$($definition.FullName)' statement on line $($line) isn't inside a loop."
            }

            if (($definition.Role -ieq 'Block') -and (($stack.Count + 1) -gt $MaxDepth)) {
                throw "The '@$($definition.FullName)' block on line $($line) is nested deeper than the maximum depth of $($MaxDepth)."
            }

            # branches must be in the order they were registered, and ones without an argument can't be repeated
            if (($definition.Role -ieq 'Branch') -and ($frame.Node.Branches.Count -gt 0)) {
                $previous = $frame.Node.Branches[$frame.Node.Branches.Count - 1]

                if ($definition.Order -lt $previous.Definition.Order) {
                    throw "The '@$($definition.Name)' statement on line $($line) must come before the '@$($previous.Definition.Name)' on line $($previous.Line), in the '@$($frame.Definition.FullName)' block on line $($frame.Line)."
                }

                if (($definition.Order -eq $previous.Definition.Order) -and ($definition.Value -ieq 'None')) {
                    throw "The '@$($frame.Definition.FullName)' block on line $($frame.Line) has more than one '@$($definition.Name)' (line $($line))."
                }
            }

            # the structure is valid, so parse the statement's argument
            $ast = $null
            if ($null -ne $statement.Expression) {
                $ast = ConvertTo-LoomAst -Expression $statement.Expression -MaxDepth $MaxDepth
            }

            switch ($definition.Role) {
                'Inline' {
                    $body.Add(@{
                            Type       = 'Statement'
                            Definition = $definition
                            Line       = $line
                            Ast        = $ast
                            Variable   = $statement.Variable
                            Branches   = @()
                        })
                }

                'Block' {
                    $node = @{
                        Type       = 'Statement'
                        Definition = $definition
                        Line       = $line
                        Ast        = $ast
                        Variable   = $statement.Variable
                        Body       = [System.Collections.Generic.List[object]]::new()
                        Branches   = [System.Collections.Generic.List[hashtable]]::new()
                        End        = $null
                    }

                    $body.Add($node)
                    $stack.Add(@{ Definition = $definition; Node = $node; Line = $line; Parent = $body })
                    $body = $node.Body
                }

                'Branch' {
                    $body = [System.Collections.Generic.List[object]]::new()
                    $frame.Node.Branches.Add(@{ Definition = $definition; Ast = $ast; Line = $line; Body = $body })
                }

                'End' {
                    $frame.Node.End = @{ Definition = $definition; Ast = $ast; Line = $line }
                    $stack.RemoveAt($stack.Count - 1)
                    $body = $frame.Parent
                }
            }
        }
    }

    if ($stack.Count -gt 0) {
        $frame = $stack[$stack.Count - 1]
        throw "The '@$($frame.Definition.FullName)' block on line $($frame.Line) has no '@$($frame.Definition.End)'."
    }

    return , $root
}

function Invoke-LoomTemplateNode {
    param(
        [Parameter()]
        [AllowNull()]
        [object]
        $Nodes,

        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter()]
        [hashtable]
        $Metadata,

        [Parameter(Mandatory = $true)]
        [System.Text.StringBuilder]
        $Builder
    )

    # render each node, appending its text to the builder - rather than writing to the pipeline, which is slow when
    # loops nest the output through many calls
    foreach ($node in $Nodes) {
        if ($node.Type -ieq 'Text') {
            $null = $Builder.Append($node.Value)
            continue
        }

        if ($node.Type -ieq 'Expression') {
            $value = Invoke-LoomAst -Ast $node.Ast -Context $Context -Metadata $Metadata

            # "break()" or "continue()" in it ends this section, as "@break" and "@continue" do below
            if ($null -ne $Context.LoopSignal) {
                return
            }

            $null = $Builder.Append((ConvertTo-LoomString -Value $value))
            continue
        }

        # a control statement runs its script block, which renders the sections under it
        Invoke-LoomStatement -Node $node -Context $Context -Metadata $Metadata -Builder $Builder

        # a "@break" or "@continue" in it ends this section too, up to the loop (src/Private/StatementDefinitions.ps1)
        if ($null -ne $Context.LoopSignal) {
            return
        }
    }
}
