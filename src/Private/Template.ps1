function ConvertFrom-LoomTemplate {
    param(
        [Parameter(Mandatory = $true)]
        [string]
        $Template
    )

    # define the regex pattern for matching tokens - ie anything between {{ and }}
    $pattern = '\{\{(?<trim_left>\-?)\s*(?<expr>.*?)\s*(?<trim_right>\-?)\}\}'

    # find all expression tokens in the template
    $exprTokens = [regex]::Matches($Template, $pattern, [System.Text.RegularExpressions.RegexOptions]::Singleline)

    # keep track of the current position in the template
    $currentIndex = 0

    foreach ($exprToken in $exprTokens) {
        # if there's text before the token, emit it as a Text token
        if ($exprToken.Index -gt $currentIndex) {
            @{
                Type  = 'Text'
                Value = $Template.Substring($currentIndex, $exprToken.Index - $currentIndex)
            }
        }

        # emit the token as an Expression token
        #TODO: find terminator and split into further expressions
        @{
            Type  = 'Expression'
            Value = $exprToken.Groups['expr'].Value.Trim()
            Trim  = @{
                Left  = ![string]::IsNullOrEmpty($exprToken.Groups['trim_left'].Value)
                Right = ![string]::IsNullOrEmpty($exprToken.Groups['trim_right'].Value)
            }
        }

        # update the current index to after the matched token
        $currentIndex = $exprToken.Index + $exprToken.Length
    }

    # if there's remaining text after the last token, emit it as a Text token
    if ($currentIndex -lt $Template.Length) {
        @{
            Type  = 'Text'
            Value = $Template.Substring($currentIndex)
        }
    }
}