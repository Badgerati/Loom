# Control statements: @foreach, @while, @if/@elseif/@else, each closed by @end.
#
# - A statement is one ";"-separated part of a block (or of a script). One starting with "@" is a control statement,
#   otherwise it's an expression. Keywords are case-insensitive. "@" can't start an expression, so nothing else changes.
# - ConvertTo-LoomTemplateNode turns the tokens into a tree of Text, Expression, If, Foreach and While nodes, checking
#   the whole structure and parsing every AST before anything renders, so a broken template outputs nothing. Structure
#   errors name the statement's line (tokens carry the line their block starts on). Blocks nested deeper than
#   Defaults.Depth throw.
# - Standalone rule: a block holding only control statements, alone on its line apart from spaces and tabs, removes
#   that whole line, including its line break. The decisions are made on the original text, then applied.
# - Conditions (@if, @elseif, @while) must be [bool], or $null for false. @foreach needs an array.
# - Each @foreach item and @while pass renders in a new variable scope, with a copy of the metadata (Value and Index,
#   or just Index for @while); @if branches don't get a scope. Every loop pass in a call, including the loom:foreach
#   and loom:where actions, counts against one budget, Defaults.MaxIterations (the actions use Add-LoomIteration; the
#   statement loops count inline, as a function call per pass is slow).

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

    $null = $Statement -match '^@(?<keyword>[A-Za-z]*)(?<rest>[\s\S]*)$'
    $keyword = $Matches['keyword'].ToLowerInvariant()
    $rest = $Matches['rest']
    $name = "@$($Matches['keyword'])"

    # the statements that take an expression, after a space
    if (@('foreach', 'while', 'if', 'elseif') -contains $keyword) {
        if ([string]::IsNullOrWhiteSpace($rest)) {
            if ($keyword -ieq 'foreach') {
                throw "The '$($name)' statement on line $($Line) needs a value to loop over."
            }

            throw "The '$($name)' statement on line $($Line) needs a condition."
        }

        if (![char]::IsWhiteSpace($rest[0])) {
            throw "The '$($name)' statement on line $($Line) needs a space after '$($name)': '$($Statement)'."
        }

        return @{
            Kind       = 'Control'
            Keyword    = $keyword
            Expression = $rest.Trim()
            Line       = $Line
        }
    }

    # the statements that take nothing
    if (@('else', 'end') -contains $keyword) {
        if (![string]::IsNullOrWhiteSpace($rest)) {
            if (($keyword -ieq 'else') -and ($rest -match '^\s+if\b')) {
                throw "The '$($name) if' statement on line $($Line) isn't valid. Use '@elseif' instead."
            }

            throw "The '$($name)' statement on line $($Line) can't have anything after it: '$($Statement)'."
        }

        return @{
            Kind    = 'Control'
            Keyword = $keyword
            Line    = $Line
        }
    }

    $word = ($Statement -split '\s', 2)[0]
    throw "Unknown statement '$($word)' on line $($Line). Statements are @foreach, @while, @if, @elseif, @else and @end."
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
        [int]
        $MaxDepth
    )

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

            $keyword = $statement.Keyword
            $line = $statement.Line
            $frame = $null
            if ($stack.Count -gt 0) {
                $frame = $stack[$stack.Count - 1]
            }

            # a new block
            if (@('foreach', 'while', 'if') -contains $keyword) {
                if (($stack.Count + 1) -gt $MaxDepth) {
                    throw "The '@$($keyword)' block on line $($line) is nested deeper than the maximum depth of $($MaxDepth)."
                }

                $ast = ConvertTo-LoomAst -Expression $statement.Expression -MaxDepth $MaxDepth
                $nodeBody = [System.Collections.Generic.List[object]]::new()

                if ($keyword -ieq 'if') {
                    $node = @{
                        Type     = 'If'
                        Line     = $line
                        Branches = [System.Collections.Generic.List[hashtable]]::new()
                        Else     = $null
                    }

                    $node.Branches.Add(@{ Keyword = 'if'; Ast = $ast; Line = $line; Body = $nodeBody })
                }
                else {
                    $node = @{
                        Type = $(if ($keyword -ieq 'foreach') { 'Foreach' } else { 'While' })
                        Line = $line
                        Ast  = $ast
                        Body = $nodeBody
                    }
                }

                $body.Add($node)
                $stack.Add(@{ Keyword = $keyword; Node = $node; Line = $line; Parent = $body })
                $body = $nodeBody
                continue
            }

            # the next branch of the innermost @if block
            if (($keyword -ieq 'elseif') -or ($keyword -ieq 'else')) {
                if (($null -eq $frame) -or ($frame.Keyword -ine 'if')) {
                    throw "The '@$($keyword)' statement on line $($line) isn't inside an '@if' block."
                }

                if ($null -ne $frame.Node.Else) {
                    if ($keyword -ieq 'else') {
                        throw "The '@if' block on line $($frame.Line) has more than one '@else' (line $($line))."
                    }

                    throw "The '@elseif' statement on line $($line) comes after the '@else' of the '@if' block on line $($frame.Line)."
                }

                $body = [System.Collections.Generic.List[object]]::new()

                if ($keyword -ieq 'elseif') {
                    $ast = ConvertTo-LoomAst -Expression $statement.Expression -MaxDepth $MaxDepth
                    $frame.Node.Branches.Add(@{ Keyword = 'elseif'; Ast = $ast; Line = $line; Body = $body })
                }
                else {
                    $frame.Node.Else = $body
                }

                continue
            }

            # the end of the innermost block
            if ($null -eq $frame) {
                throw "The '@end' statement on line $($line) has no block to end."
            }

            $stack.RemoveAt($stack.Count - 1)
            $body = $frame.Parent
        }
    }

    if ($stack.Count -gt 0) {
        $frame = $stack[$stack.Count - 1]
        throw "The '@$($frame.Keyword)' block on line $($frame.Line) has no '@end'."
    }

    return , $root
}

function Test-LoomStatementCondition {
    param(
        # one stage's hashtable, or an array of stages
        [Parameter(Mandatory = $true)]
        [object]
        $Ast,

        [Parameter(Mandatory = $true)]
        [string]
        $Keyword,

        [Parameter(Mandatory = $true)]
        [int]
        $Line,

        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter()]
        [hashtable]
        $Metadata
    )

    # a condition must be a [bool], or $null for false - like ternary, values aren't converted
    $value = Invoke-LoomAst -Ast $Ast -Context $Context -Metadata $Metadata
    if ($null -eq $value) {
        return $false
    }

    if ($value -is [bool]) {
        return $value
    }

    throw "The '@$($Keyword)' condition on line $($Line) must be [bool], but got [$(Get-LoomTypeName -Value $value)]."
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
            $null = $Builder.Append((ConvertTo-LoomString -Value (Invoke-LoomAst -Ast $node.Ast -Context $Context -Metadata $Metadata)))
            continue
        }

        # the first branch whose condition is true, else the @else - in the same variable scope
        if ($node.Type -ieq 'If') {
            $matched = $false

            foreach ($branch in $node.Branches) {
                if (Test-LoomStatementCondition -Ast $branch.Ast -Keyword $branch.Keyword -Line $branch.Line -Context $Context -Metadata $Metadata) {
                    Invoke-LoomTemplateNode -Nodes $branch.Body -Context $Context -Metadata $Metadata -Builder $Builder
                    $matched = $true
                    break
                }
            }

            if (!$matched -and ($null -ne $node.Else)) {
                Invoke-LoomTemplateNode -Nodes $node.Else -Context $Context -Metadata $Metadata -Builder $Builder
            }

            continue
        }

        # a copy of the metadata, so this loop's item doesn't replace an outer loop's
        $loopMetadata = @{}
        if ($null -ne $Metadata) {
            $loopMetadata = $Metadata.Clone()
        }

        # each pass pushes a variable scope and counts against the loop budget. these are done inline, rather than with
        # Push-LoomScope, Pop-LoomScope and Add-LoomIteration, as a function call costs more than the rest of a pass
        if ($null -eq $Context.Scopes) {
            $Context.Scopes = [System.Collections.Generic.List[hashtable]]::new()
        }

        if ($null -eq $Context.Iterations) {
            $Context.Iterations = 0
        }

        $maxIterations = $Context.Defaults.MaxIterations
        if ($null -eq $maxIterations) {
            $maxIterations = 100000
        }

        # each item of an array, in a new variable scope
        if ($node.Type -ieq 'Foreach') {
            $items = Invoke-LoomAst -Ast $node.Ast -Context $Context -Metadata $Metadata
            if (!(Test-LoomArray -Value $items)) {
                $typeName = 'null'
                if ($null -ne $items) {
                    $typeName = Get-LoomTypeName -Value $items
                }

                throw "The '@foreach' statement on line $($node.Line) must loop over an [array], but got [$($typeName)]."
            }

            $index = 0
            foreach ($item in $items) {
                $Context.Iterations++
                if ($Context.Iterations -gt $maxIterations) {
                    throw "The template ran more than $($maxIterations) loop iterations (MaxIterations)."
                }

                $loopMetadata.Value = $item
                $loopMetadata.Index = $index

                $Context.Scopes.Add(@{})
                try {
                    Invoke-LoomTemplateNode -Nodes $node.Body -Context $Context -Metadata $loopMetadata -Builder $Builder
                }
                finally {
                    $Context.Scopes.RemoveAt($Context.Scopes.Count - 1)
                }

                $index++
            }

            continue
        }

        # while the condition, evaluated outside the loop's scope, is true - each pass in a new variable scope
        if ($node.Type -ieq 'While') {
            # there's no item, and an outer loop's would be confusing, so each:value throws
            $loopMetadata.Remove('Value')

            $index = 0
            while (Test-LoomStatementCondition -Ast $node.Ast -Keyword 'while' -Line $node.Line -Context $Context -Metadata $Metadata) {
                $Context.Iterations++
                if ($Context.Iterations -gt $maxIterations) {
                    throw "The template ran more than $($maxIterations) loop iterations (MaxIterations)."
                }

                $loopMetadata.Index = $index

                $Context.Scopes.Add(@{})
                try {
                    Invoke-LoomTemplateNode -Nodes $node.Body -Context $Context -Metadata $loopMetadata -Builder $Builder
                }
                finally {
                    $Context.Scopes.RemoveAt($Context.Scopes.Count - 1)
                }

                $index++
            }
        }
    }
}
