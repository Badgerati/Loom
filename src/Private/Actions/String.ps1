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

    Register-LoomAction @Parameters -Name 'random' -MaxArguments 2 -ArgumentType @(
        New-LoomArgumentType -Type ([int])
    ) -ScriptBlock {
        # default length is 8
        $minLength = 8
        $maxLength = 8

        # 2 args means we have arg=min and arg=max supplied, and 1 arg means we only have arg=min/max supplied
        if ($Loom.Arguments.Count -eq 2) {
            $minLength = $Loom.Arguments[0]
            $maxLength = $Loom.Arguments[1]
        }
        elseif ($Loom.Arguments.Count -eq 1) {
            $minLength = $Loom.Arguments[0]
            $maxLength = $Loom.Arguments[0]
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

    Register-LoomAction @Parameters -Name 'newline' -MaxArguments 1 -ArgumentType @(
        New-LoomArgumentType -Type ([int]) -Default 1
    ) -ScriptBlock {
        # one line break by default, or a number of them
        $count = $Loom.Arguments[0]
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
    $Parameters.ValueType = (New-LoomArgumentType -Type ([string]))

    $stringArgument = @{
        MinArguments = 1
        MaxArguments = 1
        ArgumentType = (New-LoomArgumentType -Type ([string]))
    }

    $intArgument = @{
        MinArguments = 1
        MaxArguments = 1
        ArgumentType = (New-LoomArgumentType -Type ([int]))
    }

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

    Register-LoomAction @Parameters @stringArgument -Name 'contains' -ScriptBlock {
        return $Loom.Value.Contains($Loom.Arguments[0])
    }

    Register-LoomAction @Parameters @stringArgument -Name 'matches' -ScriptBlock {
        return Test-LoomRegexMatch -Value $Loom.Value -Pattern $Loom.Arguments[0] -Context $Loom.Context -ActionName 'string:matches'
    }

    Register-LoomAction @Parameters @intArgument -Name 'get' -ScriptBlock {
        $index = $Loom.Arguments[0]
        if (($index -ge $Loom.Value.Length) -or ($index -lt - $Loom.Value.Length)) {
            return $null
        }

        # return the character as a one-character string, rather than a [char]
        return [string]$Loom.Value[$index]
    }

    Register-LoomAction @Parameters -Name 'split' -MaxArguments 1 -ArgumentType @(
        New-LoomArgumentType -Type ([string]) -Default ' '
    ) -ScriptBlock {
        return , $Loom.Value.Split($Loom.Arguments[0])
    }

    Register-LoomAction @Parameters -Name 'isempty' -ScriptBlock {
        return [string]::IsNullOrEmpty($Loom.Value)
    }

    Register-LoomAction @Parameters @stringArgument -Name 'append' -ScriptBlock {
        return "$($Loom.Value)$($Loom.Arguments[0])"
    }

    Register-LoomAction @Parameters @stringArgument -Name 'prepend' -ScriptBlock {
        return "$($Loom.Arguments[0])$($Loom.Value)"
    }

    Register-LoomAction @Parameters -Name 'wrap' -MinArguments 1 -MaxArguments 2 -ArgumentType @(
        New-LoomArgumentType -Type ([string])
    ) -ScriptBlock {
        # if 2 args, we have a left and right wrapper supplied, and if 1 arg, we use the same wrapper for both sides
        $left = $Loom.Arguments[0]
        $right = $Loom.Arguments[0]

        if ($Loom.Arguments.Count -eq 2) {
            $right = $Loom.Arguments[1]
        }

        return "$($left)$($Loom.Value)$($right)"
    }

    Register-LoomAction @Parameters @intArgument -Name 'repeat' -ScriptBlock {
        $times = $Loom.Arguments[0]
        if ($times -lt 0) {
            throw "The 'string:repeat' action argument must be zero or more."
        }

        Assert-LoomSizeLimit -Size ([double]$Loom.Value.Length * $times) -Context $Loom.Context -Kind String -ActionName 'string:repeat'
        return ($Loom.Value * $times)
    }

    Register-LoomAction @Parameters @intArgument -Name 'indent' -ScriptBlock {
        $spaces = $Loom.Arguments[0]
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
