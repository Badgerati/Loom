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
        $KeepEmpty,

        # return each part as @{ Value; Offset }, where Offset is the index of the trimmed part's first character in
        # the expression - so statements can find their line number
        [switch]
        $WithOffset
    )

    # do nothing if no expression
    if ([string]::IsNullOrWhiteSpace($Expression)) {
        return @()
    }

    # split on the separator - such as "|" for pipelines, "," for arguments, or ";" for statements - but only at the
    # top level: never inside a string, or inside brackets - "()" for arguments, "[]" for arrays, or "<>" for
    # dictionaries
    $parts = [System.Collections.Generic.List[object]]::new()
    $current = [System.Text.StringBuilder]::new()
    $partStart = 0

    $depth = 0
    $quote = $null

    for ($i = 0; $i -lt $Expression.Length; $i++) {
        $char = $Expression[$i]

        # are we starting or ending a string?
        if (($char -eq "'") -or ($char -eq '"')) {
            if ($null -eq $quote) {
                $quote = $char
            }
            elseif ($char -eq $quote) {
                $quote = $null
            }
        }

        # outside of strings, track brackets and split on the separator at the top level
        if ($null -eq $quote) {
            if (($char -eq '(') -or ($char -eq '[') -or ($char -eq '<')) {
                $depth++
            }
            elseif (($char -eq ')') -or ($char -eq ']') -or ($char -eq '>')) {
                $depth--
            }
            elseif (($char -eq $Separator) -and ($depth -eq 0)) {
                $parts.Add((New-LoomExpressionPart -Value $current.ToString() -Start $partStart -WithOffset:$WithOffset))
                $null = $current.Clear()
                $partStart = $i + 1
                continue
            }
        }

        $null = $current.Append($char)
    }

    # add the final part, unless it's empty - so a trailing separator is ignored
    $last = $current.ToString()
    if ($KeepEmpty -or ![string]::IsNullOrWhiteSpace($last)) {
        $parts.Add((New-LoomExpressionPart -Value $last -Start $partStart -WithOffset:$WithOffset))
    }

    return $parts.ToArray()
}

function New-LoomExpressionPart {
    param(
        [Parameter()]
        [string]
        $Value,

        [Parameter(Mandatory = $true)]
        [int]
        $Start,

        [switch]
        $WithOffset
    )

    # a part of a split expression, trimmed - with its offset in the expression, if asked for
    $trimmed = $Value.Trim()
    if (!$WithOffset) {
        return $trimmed
    }

    return @{
        Value  = $trimmed
        Offset = $Start + ($Value.Length - $Value.TrimStart().Length)
    }
}

function Test-LoomQuoted {
    param(
        [Parameter()]
        [string]
        $Expression
    )

    # is the whole expression one string - so "a", 'a "b"' and "say ""hi""" are, but "a" "b" isn't. a doubled quote
    # is a quote inside the string, and backslashes are just characters
    if ($Expression.Length -lt 2) {
        return $false
    }

    $quote = $Expression[0]
    if ((($quote -ne '"') -and ($quote -ne "'")) -or ($Expression[$Expression.Length - 1] -ne $quote)) {
        return $false
    }

    for ($i = 1; $i -lt $Expression.Length; $i++) {
        if ($Expression[$i] -ne $quote) {
            continue
        }

        # a doubled quote is part of the string, so skip both
        if (($i + 1 -lt $Expression.Length - 1) -and ($Expression[$i + 1] -eq $quote)) {
            $i++
            continue
        }

        # otherwise it closes the string, and has to be the last character
        return ($i -eq $Expression.Length - 1)
    }

    return $false
}

function ConvertFrom-LoomQuoted {
    param(
        [Parameter(Mandatory = $true)]
        [string]
        $Expression
    )

    # the text of a quoted string, from Test-LoomQuoted - without its quotes, and with each doubled quote made single
    $quote = [string]$Expression[0]
    return $Expression.Substring(1, $Expression.Length - 2).Replace($quote + $quote, $quote)
}

function Test-LoomUnclosedQuote {
    param(
        [Parameter()]
        [string]
        $Expression
    )

    # does the expression end inside a string - such as the apostrophe in "don't"
    $quote = $null

    foreach ($char in $Expression.ToCharArray()) {
        if (($char -eq "'") -or ($char -eq '"')) {
            if ($null -eq $quote) {
                $quote = $char
            }
            elseif ($char -eq $quote) {
                $quote = $null
            }
        }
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

    for ($i = 0; $i -lt $Expression.Length; $i++) {
        $char = $Expression[$i]

        if (($char -eq "'") -or ($char -eq '"')) {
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
    }

    return ($depth -eq 0)
}

function Find-LoomDictionaryKeyEnd {
    param(
        [Parameter()]
        [string]
        $Entry
    )

    # the first ":" outside a string - the end of a dictionary entry's key, as a quoted key can hold a ":"
    $quote = $null

    for ($i = 0; $i -lt $Entry.Length; $i++) {
        $char = $Entry[$i]

        if (($char -eq "'") -or ($char -eq '"')) {
            if ($null -eq $quote) {
                $quote = $char
            }
            elseif ($char -eq $quote) {
                $quote = $null
            }
        }
        elseif (($char -eq ':') -and ($null -eq $quote)) {
            return $i
        }
    }

    return -1
}
