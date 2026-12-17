<#
.SYNOPSIS
Converts a value to a string for template output.

.DESCRIPTION
Converts a value to the string written into the template output. $null becomes an empty string, strings are
returned unchanged, and dictionaries, such as hashtables, become compact JSON (for example {"name":"John","age":42}).
In an array, each item is on its own line, with any dictionaries as JSON. Any other value is formatted with
Out-String, with trailing whitespace removed.

.PARAMETER Value
The value to convert.

.EXAMPLE
ConvertTo-LoomString -Value @(1, 2, 3)

.EXAMPLE
ConvertTo-LoomString -Value ([ordered]@{ name = 'John'; tags = @('a', 'b') })
#>
function ConvertTo-LoomString {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [object]
        $Value
    )

    if ($null -eq $Value) {
        return ''
    }

    if ($Value -is [string]) {
        return $Value
    }

    # ints and bools directly, as Out-String is slow - these are often output once per loop pass
    if ($Value -is [int]) {
        return $Value.ToString([System.Globalization.CultureInfo]::InvariantCulture)
    }

    if ($Value -is [bool]) {
        return $Value.ToString()
    }

    # dictionaries are compact JSON
    if ($Value -is [System.Collections.IDictionary]) {
        return (ConvertTo-LoomJson -Value $Value)
    }

    # an array holding a dictionary has each item on its own line, as Out-String would, but with dictionaries as JSON
    if (Test-LoomArray -Value $Value) {
        $hasDictionary = $false
        foreach ($item in $Value) {
            if ($item -is [System.Collections.IDictionary]) {
                $hasDictionary = $true
                break
            }
        }

        if ($hasDictionary) {
            $lines = foreach ($item in $Value) {
                ConvertTo-LoomString -Value $item
            }

            return (@($lines) -join [System.Environment]::NewLine)
        }
    }

    return ($Value | Out-String).TrimEnd()
}