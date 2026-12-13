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

    # define the regex pattern for matching tokens - ie anything between {{ and }}
    $pattern = '\{\{(?<trim_left>\-?)\s*(?<expr>.*?)\s*(?<trim_right>\-?)\}\}'

    # find all expression tokens in the template
    $exprTokens = [regex]::Matches($Template, $pattern, [System.Text.RegularExpressions.RegexOptions]::Singleline)

    # keep track of the current position in the template
    $currentIndex = 0
    $tokens = [System.Collections.Generic.List[hashtable]]::new()

    foreach ($exprToken in $exprTokens) {
        # if there's text before the token, emit it as a Text token
        if ($exprToken.Index -gt $currentIndex) {
            $tokens.Add(@{
                    Type  = 'Text'
                    Value = $Template.Substring($currentIndex, $exprToken.Index - $currentIndex)
                })
        }

        # emit the token as an Expression token
        #TODO: find terminator and split into further expressions
        $tokens.Add(@{
                Type  = 'Expression'
                Value = $exprToken.Groups['expr'].Value.Trim()
                Trim  = @{
                    Left  = ![string]::IsNullOrEmpty($exprToken.Groups['trim_left'].Value)
                    Right = ![string]::IsNullOrEmpty($exprToken.Groups['trim_right'].Value)
                }
            })

        # update the current index to after the matched token
        $currentIndex = $exprToken.Index + $exprToken.Length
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