function ConvertTo-LoomAst {
    param(
        [Parameter(Mandatory = $true)]
        [string]
        $Expression,

        [Parameter(Mandatory = $true)]
        [int]
        $MaxDepth
    )

    # split the expression pipeline sub-expressions and convert each to a resolver
    Split-LoomAstPipeline -Expression $Expression | ForEach-Object {
        ConvertTo-LoomResolver -SubExpression $_ -MaxDepth $MaxDepth -Level 0
    }
}

function Split-LoomAstPipeline {
    param(
        [Parameter()]
        [string]
        $Expression
    )

    # do nothing if no expression
    if ([string]::IsNullOrWhiteSpace($Expression)) {
        return @()
    }

    # split on "|", but keep track of depth - to avoid brackets and strings
    $subExprs = @()
    $currentSubExpr = [string]::Empty

    $Bracket = @{
        Depth = 0
    }

    $String = @{
        Inside   = $false
        OpenChar = $null
    }

    $isEscaped = $false

    # process each character in the expression
    foreach ($char in $Expression.ToCharArray()) {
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

        # handle subexpression brackets
        if (!$isEscaped -and !$String.Inside) {
            switch ($char) {
                '(' { $Bracket.Depth++ }
                ')' { $Bracket.Depth-- }
                '|' {
                    if ($Bracket.Depth -eq 0) {
                        # we've hit a pipeline separator at the root level - split here
                        $subExprs += $currentSubExpr.Trim()
                        $currentSubExpr = [string]::Empty
                        $found = $true
                    }
                }
            }

            if ($found) {
                continue
            }
        }

        # add current char to the current subexpression
        $currentSubExpr += $char

        # is escape char?
        $isEscaped = $char -eq '\'
    }

    # add the final subexpression
    if (![string]::IsNullOrWhiteSpace($currentSubExpr)) {
        $subExprs += $currentSubExpr.Trim()
    }

    return $subExprs
}