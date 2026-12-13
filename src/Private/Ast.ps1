function ConvertTo-LoomAst {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]
        $Expression,

        [Parameter(Mandatory = $true)]
        [int]
        $MaxDepth,

        [Parameter()]
        [int]
        $Level = 0
    )

    # split the expression pipeline sub-expressions and convert each to a resolver
    $subExpressions = @(Split-LoomExpression -Expression $Expression -Separator '|' -KeepEmpty)

    # every stage needs something in it - such as the gap in "a || b", or a leading or trailing "|"
    foreach ($subExpression in $subExpressions) {
        if ([string]::IsNullOrWhiteSpace($subExpression)) {
            throw "The expression has an empty pipeline stage: '$($Expression.Trim())'"
        }
    }

    foreach ($subExpression in $subExpressions) {
        ConvertTo-LoomResolver -SubExpression $subExpression -MaxDepth $MaxDepth -Level $Level
    }
}

function Split-LoomExpression {
    param(
        [Parameter()]
        [string]
        $Expression,

        [Parameter(Mandatory = $true)]
        [char]
        $Separator,

        # keep an empty final part, such as after a trailing separator, instead of ignoring it
        [switch]
        $KeepEmpty
    )

    # do nothing if no expression
    if ([string]::IsNullOrWhiteSpace($Expression)) {
        return @()
    }

    # split on the separator - such as "|" for pipelines, "," for arguments, or ";" for statements - but only at the
    # top level: never inside a string, or inside brackets
    $parts = [System.Collections.Generic.List[string]]::new()
    $current = [System.Text.StringBuilder]::new()

    $depth = 0
    $quote = $null
    $isEscaped = $false

    foreach ($char in $Expression.ToCharArray()) {
        # are we starting or ending a string?
        if (!$isEscaped -and (($char -eq "'") -or ($char -eq '"'))) {
            if ($null -eq $quote) {
                $quote = $char
            }
            elseif ($char -eq $quote) {
                $quote = $null
            }
        }

        # outside of strings, track brackets and split on the separator at the top level
        if (!$isEscaped -and ($null -eq $quote)) {
            if ($char -eq '(') {
                $depth++
            }
            elseif ($char -eq ')') {
                $depth--
            }
            elseif (($char -eq $Separator) -and ($depth -eq 0)) {
                $parts.Add($current.ToString().Trim())
                $null = $current.Clear()
                continue
            }
        }

        $null = $current.Append($char)
        $isEscaped = ($char -eq '\')
    }

    # add the final part, unless it's empty - so a trailing separator is ignored
    $last = $current.ToString()
    if ($KeepEmpty -or ![string]::IsNullOrWhiteSpace($last)) {
        $parts.Add($last.Trim())
    }

    return $parts.ToArray()
}
