function Register-LoomActionString {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $params = @{
        Namespace  = 'string'
        Context    = $Context
        NoPassThru = $true
    }

    Register-LoomNamespace @params -Alias 'str'
    Register-LoomActionStringFunction -Parameters $params
    Register-LoomActionStringFilter -Parameters $params
}

function Register-LoomActionStringFunction {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Function'

    Register-LoomAction @Parameters -Name 'random' -ScriptBlock {
        if ($Loom.Arguments.Count -gt 2) {
            throw "The 'string:random' action only accepts 1 or 2 arguments."
        }

        # default length is 8
        $minLength = 8
        $maxLength = 8

        # 2 args means we have arg=min and arg=max supplied
        if ($Loom.Arguments.Count -eq 2) {
            $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (![int]::TryParse($result, [ref]$minLength)) {
                throw "The 'string:random' action argument must evaluate to a valid integer: $($result)"
            }

            $result = Invoke-LoomAst -Ast $Loom.Arguments[1].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (![int]::TryParse($result, [ref]$maxLength)) {
                throw "The 'string:random' action argument must evaluate to a valid integer: $($result)"
            }
        }

        # 1 arg means we only have arg=min/max supplied
        elseif ($Loom.Arguments.Count -eq 1) {
            $result = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if (![int]::TryParse($result, [ref]$maxLength)) {
                throw "The 'string:random' action argument must evaluate to a valid integer: $($result)"
            }
            $minLength = $maxLength
        }

        if ($minLength -lt 0) {
            throw "The 'string:random' action length must be zero or more."
        }

        if ($minLength -gt $maxLength) {
            throw "The 'string:random' action min length must be less than or equal to the max length."
        }

        Assert-LoomSizeLimit -Size $maxLength -Context $Loom.Context -Kind String -ActionName 'string:random'

        # build string - one Random for every letter, as calling Get-Random per letter is slow for long strings
        $random = [System.Random]::new()
        $length = $random.Next($minLength, $maxLength + 1)
        $letters = [char[]]::new($length)

        for ($i = 0; $i -lt $length; $i++) {
            $letters[$i] = [char]$random.Next(97, 123)
        }

        return [string]::new($letters)
    }

    Register-LoomAction @Parameters -Name 'newline' -ScriptBlock {
        if ($Loom.Arguments.Count -gt 1) {
            throw "The 'string:newline' action only accepts a single argument."
        }

        # one line break by default, or a number of them
        $count = 1
        if ($Loom.Arguments.Count -eq 1) {
            $count = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if ($count -isnot [int]) {
                throw "The 'string:newline' action argument must evaluate to an integer."
            }
        }

        if ($count -lt 0) {
            throw "The 'string:newline' action argument must be zero or more."
        }

        # the platform's line break, the same as arrays use when they're output
        $newline = [System.Environment]::NewLine
        Assert-LoomSizeLimit -Size ([double]$newline.Length * $count) -Context $Loom.Context -Kind String -ActionName 'string:newline'
        return ($newline * $count)
    }
}

function Register-LoomActionStringFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'
    $Parameters.ValueType = ([string])

    Register-LoomAction @Parameters -Name 'upper' -ScriptBlock {
        return $Loom.Value.ToUpperInvariant()
    }

    Register-LoomAction @Parameters -Name 'lower' -ScriptBlock {
        return $Loom.Value.ToLowerInvariant()
    }

    Register-LoomAction @Parameters -Name 'length' -ScriptBlock {
        return $Loom.Value.Length
    }

    Register-LoomAction @Parameters -Name 'trim' -ScriptBlock {
        return $Loom.Value.Trim()
    }

    Register-LoomAction @Parameters -Name 'contains' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'string:contains' action requires exactly one argument."
        }

        $substring = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if ($substring -isnot [string]) {
            throw "The 'string:contains' action argument must evaluate to a string."
        }

        return $Loom.Value.Contains($substring)
    }

    Register-LoomAction @Parameters -Name 'matches' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'string:matches' action requires exactly one argument."
        }

        $pattern = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if ($pattern -isnot [string]) {
            throw "The 'string:matches' action argument must evaluate to a string."
        }

        return Test-LoomRegexMatch -Value $Loom.Value -Pattern $pattern -Context $Loom.Context -ActionName 'string:matches'
    }

    Register-LoomAction @Parameters -Name 'get' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'string:get' action requires exactly one argument."
        }

        $index = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if ($index -isnot [int]) {
            throw "The 'string:get' action argument must evaluate to an integer."
        }

        if (($index -ge $Loom.Value.Length) -or ($index -lt - $Loom.Value.Length)) {
            return $null
        }

        # return the character as a one-character string, rather than a [char]
        return [string]$Loom.Value[$index]
    }

    Register-LoomAction @Parameters -Name 'split' -ScriptBlock {
        if ($Loom.Arguments.Count -gt 1) {
            throw "The 'string:split' action only accepts a single argument."
        }

        $separator = ' '
        if ($Loom.Arguments.Count -eq 1) {
            $separator = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if ($separator -isnot [string]) {
                throw "The 'string:split' action argument must evaluate to a string."
            }
        }

        return , $Loom.Value.Split($separator)
    }

    Register-LoomAction @Parameters -Name 'isempty' -ScriptBlock {
        return [string]::IsNullOrEmpty($Loom.Value)
    }

    Register-LoomAction @Parameters -Name 'append' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'string:append' action requires exactly one argument."
        }

        $append = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        return "$($Loom.Value)$($append)"
    }

    Register-LoomAction @Parameters -Name 'prepend' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'string:prepend' action requires exactly one argument."
        }

        $prepend = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        return "$($prepend)$($Loom.Value)"
    }

    Register-LoomAction @Parameters -Name 'wrap' -ScriptBlock {
        if ($Loom.Arguments.Count -lt 1) {
            throw "The 'string:wrap' action requires at least 1 argument."
        }

        if ($Loom.Arguments.Count -gt 2) {
            throw "The 'string:wrap' action requires at most 2 arguments."
        }

        $left = [string]::Empty
        $right = [string]::Empty

        # if 2 args, we have a left and right wrapper supplied
        if ($Loom.Arguments.Count -eq 2) {
            $left = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            $right = Invoke-LoomAst -Ast $Loom.Arguments[1].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        }

        # if 1 arg, we use the same wrapper for both sides
        elseif ($Loom.Arguments.Count -eq 1) {
            $wrapper = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            $left = $wrapper
            $right = $wrapper
        }

        return "$($left)$($Loom.Value)$($right)"
    }

    Register-LoomAction @Parameters -Name 'repeat' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'string:repeat' action requires exactly one argument."
        }

        $times = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if ($times -isnot [int]) {
            throw "The 'string:repeat' action argument must evaluate to an integer."
        }

        if ($times -lt 0) {
            throw "The 'string:repeat' action argument must be zero or more."
        }

        Assert-LoomSizeLimit -Size ([double]$Loom.Value.Length * $times) -Context $Loom.Context -Kind String -ActionName 'string:repeat'
        return ($Loom.Value * $times)
    }

    Register-LoomAction @Parameters -Name 'indent' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'string:indent' action requires exactly one argument."
        }

        $spaces = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if ($spaces -isnot [int]) {
            throw "The 'string:indent' action argument must evaluate to an integer."
        }

        if ($spaces -lt 0) {
            throw "The 'string:indent' action argument must be zero or more."
        }

        # every line gets the indent, so check the final length before building anything
        $lines = $Loom.Value -split "`n"
        Assert-LoomSizeLimit -Size ($Loom.Value.Length + ([double]$spaces * $lines.Count)) -Context $Loom.Context -Kind String -ActionName 'string:indent'

        $indent = ' ' * $spaces
        $value = $lines | ForEach-Object { "$($indent)$($_)" }
        return ConvertTo-LoomString -Value $value
    }
}