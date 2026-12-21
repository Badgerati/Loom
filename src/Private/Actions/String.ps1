function Register-LoomActionString {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'string' -Alias 'str')
    }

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

    $stringOutput = New-LoomOutputType -Type ([string])

    Add-LoomAction @Parameters -Name 'random' -OutputType $stringOutput -MaxArguments 2 -ArgumentType @(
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

    Add-LoomAction @Parameters -Name 'newline' -OutputType $stringOutput -MaxArguments 1 -ArgumentType @(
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
    $Parameters.ValueType = (New-LoomValueType -Type ([string]))

    $stringOutput = New-LoomOutputType -Type ([string])
    $intOutput = New-LoomOutputType -Type ([int])
    $boolOutput = New-LoomOutputType -Type ([bool])
    $nullableStringOutput = New-LoomOutputType -Type ([string]) -AllowNull
    $arrayOutput = New-LoomOutputType -Type ([array])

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

    Add-LoomAction @Parameters -Name 'upper' -OutputType $stringOutput -ScriptBlock {
        return $Loom.Value.ToUpperInvariant()
    }

    Add-LoomAction @Parameters -Name 'lower' -OutputType $stringOutput -ScriptBlock {
        return $Loom.Value.ToLowerInvariant()
    }

    Add-LoomAction @Parameters -Name 'length' -OutputType $intOutput -ScriptBlock {
        return $Loom.Value.Length
    }

    Add-LoomAction @Parameters -Name 'trim' -OutputType $stringOutput -ScriptBlock {
        return $Loom.Value.Trim()
    }

    Add-LoomAction @Parameters @stringArgument -Name 'contains' -OutputType $boolOutput -ScriptBlock {
        # ignores case, as eq does
        return ($Loom.Value.IndexOf($Loom.Arguments[0], [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
    }

    Add-LoomAction @Parameters @stringArgument -Name 'ccontains' -OutputType $boolOutput -ScriptBlock {
        return $Loom.Value.Contains($Loom.Arguments[0])
    }

    Add-LoomAction @Parameters @stringArgument -Name 'matches' -OutputType $boolOutput -ScriptBlock {
        return Test-LoomRegexMatch -Value $Loom.Value -Pattern $Loom.Arguments[0] -Context $Loom.Context -ActionName 'string:matches'
    }

    Add-LoomAction @Parameters @intArgument -Name 'get' -OutputType $nullableStringOutput -ScriptBlock {
        $index = $Loom.Arguments[0]
        if (($index -ge $Loom.Value.Length) -or ($index -lt - $Loom.Value.Length)) {
            return $null
        }

        # return the character as a one-character string, rather than a [char]
        return [string]$Loom.Value[$index]
    }

    Add-LoomAction @Parameters -Name 'split' -OutputType $arrayOutput -MaxArguments 1 -ArgumentType @(
        New-LoomArgumentType -Type ([string]) -Default ' '
    ) -ScriptBlock {
        return , $Loom.Value.Split($Loom.Arguments[0])
    }

    # null counts as empty
    $emptyParameters = $Parameters.Clone()
    $emptyParameters.ValueType = New-LoomValueType -Type ([string]) -AllowNull

    Add-LoomAction @emptyParameters -Name 'isempty' -OutputType $boolOutput -ScriptBlock {
        return [string]::IsNullOrEmpty($Loom.Value)
    }

    Add-LoomAction @Parameters @stringArgument -Name 'append' -OutputType $stringOutput -ScriptBlock {
        return "$($Loom.Value)$($Loom.Arguments[0])"
    }

    Add-LoomAction @Parameters @stringArgument -Name 'prepend' -OutputType $stringOutput -ScriptBlock {
        return "$($Loom.Arguments[0])$($Loom.Value)"
    }

    Add-LoomAction @Parameters -Name 'wrap' -OutputType $stringOutput -MinArguments 1 -MaxArguments 2 -ArgumentType @(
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

    Add-LoomAction @Parameters @intArgument -Name 'repeat' -OutputType $stringOutput -ScriptBlock {
        $times = $Loom.Arguments[0]
        if ($times -lt 0) {
            throw "The 'string:repeat' action argument must be zero or more."
        }

        Assert-LoomSizeLimit -Size ([double]$Loom.Value.Length * $times) -Context $Loom.Context -Kind String -ActionName 'string:repeat'
        return ($Loom.Value * $times)
    }

    Add-LoomAction @Parameters @intArgument -Name 'indent' -OutputType $stringOutput -ScriptBlock {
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
