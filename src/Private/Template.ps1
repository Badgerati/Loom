# Templates: tokenising into Text and Expression tokens (each Expression token with the Line it starts on), and
# rendering them. Get-LoomTemplateNode tokenises and builds the statement tree (src/Private/Statements.ps1), and
# Invoke-LoomTemplate renders it.
#
# - Trim markers: {{- and -}} trim the neighbouring template text (never the expression's output), by
#   Defaults.TrimMode: All (default, like Jinja), Line or Space. The '-' must touch the braces, so {{ -1 }} is a
#   negative number. An empty expression outputs nothing.
# - Scripts (-AsScript, or a .loom -Path) are one block: no {{ }}, no trim markers.
# - Multiple statements in a block (top-level ';') render in fresh pipelines and join with nothing between.

function ConvertFrom-LoomTemplate {
    param(
        [Parameter(Mandatory = $true)]
        [string]
        $Template,

        [Parameter()]
        [ValidateSet('All', 'Line', 'Space')]
        [string]
        $TrimMode = 'All'
    )

    # keep track of the current position in the template, and of the line number at a position, for errors
    $currentIndex = 0
    $tokens = [System.Collections.Generic.List[hashtable]]::new()

    $line = 1
    $lineIndex = 0

    while ($currentIndex -lt $Template.Length) {
        # find the next "{{", if there isn't one the rest is text
        $start = $Template.IndexOf('{{', $currentIndex, [System.StringComparison]::Ordinal)
        if ($start -lt 0) {
            break
        }

        # find its "}}", if there isn't one the rest is text
        $end = Find-LoomTemplateBlockEnd -Template $Template -Start ($start + 2)
        if ($end -lt 0) {
            break
        }

        # if there's text before the block, emit it as a Text token
        if ($start -gt $currentIndex) {
            $tokens.Add(@{
                    Type  = 'Text'
                    Value = $Template.Substring($currentIndex, $start - $currentIndex)
                })
        }

        # a "-" touching either brace is a trim marker
        $expression = $Template.Substring($start + 2, $end - $start - 2)

        $trimLeft = $expression.StartsWith('-')
        if ($trimLeft) {
            $expression = $expression.Substring(1)
        }

        $trimRight = $expression.EndsWith('-')
        if ($trimRight) {
            $expression = $expression.Substring(0, $expression.Length - 1)
        }

        # the line the block's expression starts on, after any leading whitespace
        $valueIndex = $start + 2 + [int]$trimLeft + ($expression.Length - $expression.TrimStart().Length)
        $line += Get-LoomLineBreakCount -Value $Template -Start $lineIndex -End $valueIndex
        $lineIndex = $valueIndex

        # emit the block as an Expression token - it can hold several statements, split on ";"
        $tokens.Add(@{
                Type  = 'Expression'
                Value = $expression.Trim()
                Line  = $line
                Trim  = @{
                    Left  = $trimLeft
                    Right = $trimRight
                }
            })

        # move to after the block's "}}"
        $currentIndex = $end + 2
    }

    # if there's remaining text after the last token, emit it as a Text token
    if ($currentIndex -lt $Template.Length) {
        $tokens.Add(@{
                Type  = 'Text'
                Value = $Template.Substring($currentIndex)
            })
    }

    # trim markers remove whitespace from the template text either side of an expression - "{{-" trims the text
    # before, and "-}}" trims the text after. the expression's own output is never trimmed
    for ($i = 0; $i -lt $tokens.Count; $i++) {
        $token = $tokens[$i]
        if ($token.Type -ine 'Expression') {
            continue
        }

        if ($token.Trim.Left -and ($i -gt 0) -and ($tokens[$i - 1].Type -ieq 'Text')) {
            $tokens[$i - 1].Value = Remove-LoomTemplateWhitespace -Value $tokens[$i - 1].Value -Side 'End' -TrimMode $TrimMode
        }

        if ($token.Trim.Right -and ($i -lt ($tokens.Count - 1)) -and ($tokens[$i + 1].Type -ieq 'Text')) {
            $tokens[$i + 1].Value = Remove-LoomTemplateWhitespace -Value $tokens[$i + 1].Value -Side 'Start' -TrimMode $TrimMode
        }
    }

    # return the tokens, skipping any text that was trimmed away entirely
    foreach ($token in $tokens) {
        if (($token.Type -ieq 'Text') -and ($token.Value.Length -eq 0)) {
            continue
        }

        $token
    }
}

function Get-LoomLineBreakCount {
    param(
        [Parameter()]
        [string]
        $Value,

        [Parameter(Mandatory = $true)]
        [int]
        $Start,

        [Parameter(Mandatory = $true)]
        [int]
        $End
    )

    # the number of "\n" in the value from Start up to, but not including, End
    $count = 0
    for ($i = $Start; $i -lt $End; $i++) {
        if ($Value[$i] -eq "`n") {
            $count++
        }
    }

    return $count
}

function Find-LoomTemplateBlockEnd {
    param(
        [Parameter(Mandatory = $true)]
        [string]
        $Template,

        [Parameter(Mandatory = $true)]
        [int]
        $Start
    )

    # find the "}}" that closes a block, skipping any inside a string - so "{{ '}}' }}" closes at the last "}}"
    $quote = $null

    for ($i = $Start; $i -lt $Template.Length; $i++) {
        $char = $Template[$i]

        if (($char -eq "'") -or ($char -eq '"')) {
            if ($null -eq $quote) {
                $quote = $char
            }
            elseif ($char -eq $quote) {
                $quote = $null
            }
        }
        elseif (($null -eq $quote) -and ($char -eq '}') -and ($i + 1 -lt $Template.Length) -and ($Template[$i + 1] -eq '}')) {
            return $i
        }
    }

    # a string that's never closed, such as the apostrophe in "{{ don't }}", would hide every "}}" - so fall back to
    # the first one
    return $Template.IndexOf('}}', $Start, [System.StringComparison]::Ordinal)
}

function Remove-LoomTemplateWhitespace {
    param(
        [Parameter()]
        [string]
        $Value,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Start', 'End')]
        [string]
        $Side,

        [Parameter(Mandatory = $true)]
        [ValidateSet('All', 'Line', 'Space')]
        [string]
        $TrimMode
    )

    # all whitespace, including any number of line breaks - like Jinja
    if ($TrimMode -ieq 'All') {
        if ($Side -ieq 'Start') {
            return $Value.TrimStart()
        }

        return $Value.TrimEnd()
    }

    # otherwise, spaces and tabs first
    $spaces = [char[]]@(' ', "`t")

    if ($Side -ieq 'Start') {
        $Value = $Value.TrimStart($spaces)
    }
    else {
        $Value = $Value.TrimEnd($spaces)
    }

    if ($TrimMode -ieq 'Space') {
        return $Value
    }

    # then at most one line break, either "\r\n" or "\n"
    if ($Side -ieq 'Start') {
        if ($Value.StartsWith("`r`n")) {
            return $Value.Substring(2)
        }

        if ($Value.StartsWith("`n")) {
            return $Value.Substring(1)
        }

        return $Value
    }

    if ($Value.EndsWith("`r`n")) {
        return $Value.Substring(0, $Value.Length - 2)
    }

    if ($Value.EndsWith("`n")) {
        return $Value.Substring(0, $Value.Length - 1)
    }

    return $Value
}

function Get-LoomTemplateToken {
    param(
        [Parameter()]
        [string]
        $Template,

        [Parameter(Mandatory = $true)]
        [string]
        $TrimMode,

        [switch]
        $AsScript
    )

    if ([string]::IsNullOrEmpty($Template)) {
        return , @()
    }

    # a script is all expressions, so it's one block. trim markers are applied while tokenising
    if ($AsScript) {
        return , @(@{ Type = 'Expression'; Value = $Template; Line = 1 })
    }

    return , @(ConvertFrom-LoomTemplate -Template $Template -TrimMode $TrimMode)
}

function Get-LoomTemplateNode {
    param(
        [Parameter()]
        [string]
        $Template,

        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [switch]
        $AsScript
    )

    # tokenise the template, then build its tree of statements (src/Private/Statements.ps1) - checking its structure
    # and parsing every expression, before anything renders
    $tokens = Get-LoomTemplateToken -Template $Template -TrimMode $Context.Defaults.TrimMode -AsScript:$AsScript
    return , (ConvertTo-LoomTemplateNode -Tokens $tokens -MaxDepth $Context.Defaults.Depth)
}

function Invoke-LoomTemplate {
    param(
        [Parameter()]
        [AllowNull()]
        [object]
        $Nodes,

        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    # render the tree, starting with new metadata
    $builder = [System.Text.StringBuilder]::new()
    Invoke-LoomTemplateNode -Nodes $Nodes -Context $Context -Builder $builder
    return $builder.ToString()
}
