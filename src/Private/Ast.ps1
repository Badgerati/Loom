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
    # top level: never inside a string, or inside brackets - "()" for arguments or "[]" for arrays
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
            if (($char -eq '(') -or ($char -eq '[')) {
                $depth++
            }
            elseif (($char -eq ')') -or ($char -eq ']')) {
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

function Test-LoomQuoted {
    param(
        [Parameter()]
        [string]
        $Expression
    )

    # is the whole expression one string - so "a" and 'a "b"' are, but "a" "b" isn't - with the same escaping as
    # Split-LoomExpression, so \" doesn't end a string
    if ($Expression.Length -lt 2) {
        return $false
    }

    $quote = $Expression[0]
    if ((($quote -ne '"') -and ($quote -ne "'")) -or ($Expression[$Expression.Length - 1] -ne $quote)) {
        return $false
    }

    $isEscaped = $false
    for ($i = 1; $i -lt $Expression.Length; $i++) {
        $char = $Expression[$i]

        # the first unescaped closing quote has to be the last character
        if (!$isEscaped -and ($char -eq $quote)) {
            return ($i -eq $Expression.Length - 1)
        }

        $isEscaped = ($char -eq '\')
    }

    return $false
}

function Test-LoomUnclosedQuote {
    param(
        [Parameter()]
        [string]
        $Expression
    )

    # does the expression end inside a string - such as the apostrophe in "don't"
    $quote = $null
    $isEscaped = $false

    foreach ($char in $Expression.ToCharArray()) {
        if (!$isEscaped -and (($char -eq "'") -or ($char -eq '"'))) {
            if ($null -eq $quote) {
                $quote = $char
            }
            elseif ($char -eq $quote) {
                $quote = $null
            }
        }

        $isEscaped = ($char -eq '\')
    }

    return ($null -ne $quote)
}

function Test-LoomEnclosed {
    param(
        [Parameter()]
        [string]
        $Expression,

        [Parameter(Mandatory = $true)]
        [char]
        $Open,

        [Parameter(Mandatory = $true)]
        [char]
        $Close
    )

    # is the whole expression one bracketed group - so "[1, 2]" is, but "[1][2]" isn't - ignoring brackets in strings
    if (($Expression.Length -lt 2) -or ($Expression[0] -ne $Open) -or ($Expression[$Expression.Length - 1] -ne $Close)) {
        return $false
    }

    $depth = 0
    $quote = $null
    $isEscaped = $false

    for ($i = 0; $i -lt $Expression.Length; $i++) {
        $char = $Expression[$i]

        if (!$isEscaped -and (($char -eq "'") -or ($char -eq '"'))) {
            if ($null -eq $quote) {
                $quote = $char
            }
            elseif ($char -eq $quote) {
                $quote = $null
            }
        }
        elseif ($null -eq $quote) {
            if ($char -eq $Open) {
                $depth++
            }
            elseif ($char -eq $Close) {
                $depth--

                # the opening bracket closed before the end, so there's more than one group
                if (($depth -eq 0) -and ($i -lt $Expression.Length - 1)) {
                    return $false
                }
            }
        }

        $isEscaped = ($char -eq '\')
    }

    return ($depth -eq 0)
}
