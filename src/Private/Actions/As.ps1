function Register-LoomActionAs {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'as')
    }

    Register-LoomActionAsFilter -Parameters $params
}

function Register-LoomActionAsFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'

    $stringOutput = New-LoomOutputType -Type ([string])
    $boolOutput = New-LoomOutputType -Type ([bool])
    $intOutput = New-LoomOutputType -Type ([int])
    $longOutput = New-LoomOutputType -Type ([long])
    $doubleOutput = New-LoomOutputType -Type ([double])
    $arrayOutput = New-LoomOutputType -Type ([array])

    Add-LoomAction @Parameters -Name 'string' -OutputType $stringOutput -ScriptBlock {
        return ConvertTo-LoomString -Value $Loom.Value
    }

    # these can fail, so they take a default to use instead - including for null. it's lazy, as it's often not needed
    Add-LoomAction @Parameters -Name 'bool' -OutputType $boolOutput -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([bool]) -Lazy) -ScriptBlock {
        if ($Loom.Value -is [bool]) {
            return $Loom.Value
        }

        if ($Loom.Value -is [string]) {
            $text = $Loom.Value.Trim()
            if (@('true', '1') -contains $text) {
                return $true
            }

            if (@('false', '0') -contains $text) {
                return $false
            }
        }
        elseif (Test-LoomNumber -Value $Loom.Value) {
            if ($Loom.Value -eq 1) {
                return $true
            }

            if ($Loom.Value -eq 0) {
                return $false
            }
        }

        return Get-LoomConvertDefault -Loom $Loom -Type 'bool' -Example 'false'
    }

    Add-LoomAction @Parameters -Name 'int' -OutputType $intOutput -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([int]) -Lazy) -ScriptBlock {
        if ($Loom.Value -is [int]) {
            return $Loom.Value
        }

        # rounded, with halves to even
        $number = ConvertTo-LoomNumber -Value $Loom.Value
        if ($null -ne $number) {
            $number = [math]::Round($number)
            if (($number -ge [int]::MinValue) -and ($number -le [int]::MaxValue)) {
                return [int]$number
            }
        }

        return Get-LoomConvertDefault -Loom $Loom -Type 'int' -Example '0'
    }

    Add-LoomAction @Parameters -Name 'long' -OutputType $longOutput -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([long]) -Lazy) -ScriptBlock {
        if (($Loom.Value -is [int]) -or ($Loom.Value -is [long])) {
            return [long]$Loom.Value
        }

        # whole numbers are read directly, as a double can't hold every digit
        $number = [long]0
        if (($Loom.Value -is [string]) -and [long]::TryParse($Loom.Value, [System.Globalization.NumberStyles]::Integer, [cultureinfo]::InvariantCulture, [ref]$number)) {
            return $number
        }

        # rounded, with halves to even. the biggest [long] isn't a double, so compare with one more than it
        $number = ConvertTo-LoomNumber -Value $Loom.Value
        if ($null -ne $number) {
            $number = [math]::Round($number)
            if (($number -ge [long]::MinValue) -and ($number -lt [math]::Pow(2, 63))) {
                return [long]$number
            }
        }

        return Get-LoomConvertDefault -Loom $Loom -Type 'long' -Example '0'
    }

    Add-LoomAction @Parameters -Name 'double' -OutputType $doubleOutput -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([double]) -Lazy) -ScriptBlock {
        if ($Loom.Value -is [double]) {
            return $Loom.Value
        }

        $number = ConvertTo-LoomNumber -Value $Loom.Value
        if ($null -ne $number) {
            return $number
        }

        return Get-LoomConvertDefault -Loom $Loom -Type 'double' -Example '0'
    }

    Add-LoomAction @Parameters -Name 'array' -OutputType $arrayOutput -ScriptBlock {
        # null becomes an empty array
        if ($null -eq $Loom.Value) {
            return , @()
        }

        # collections become arrays of their items
        if (Test-LoomArray -Value $Loom.Value) {
            return , @($Loom.Value)
        }

        # anything else, including strings and dictionaries, becomes a single-item array
        return , @(, $Loom.Value)
    }
}