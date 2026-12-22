<#
.SYNOPSIS
Converts a value to a string for template output.

.DESCRIPTION
Converts a value to the string written into the template output. $null becomes an empty string, strings are
returned unchanged, bools become "true" or "false", numbers always use "." for decimals, and dictionaries, such as hashtables, become compact JSON (for
example {"name":"John","age":42}). In an array, each item is on its own line. Any other value is formatted with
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
    if (($Value -is [int]) -or ($Value -is [long])) {
        return $Value.ToString([System.Globalization.CultureInfo]::InvariantCulture)
    }

    if (Test-LoomDecimal -Value $Value) {
        return (ConvertTo-LoomDecimalText -Value $Value)
    }

    if ($Value -is [bool]) {
        return $(if ($Value) { 'true' } else { 'false' })
    }

    # dictionaries are compact JSON
    if ($Value -is [System.Collections.IDictionary]) {
        return (ConvertTo-LoomJson -Value $Value)
    }

    # each item of an array is on its own line, as Out-String would do - but write what we can directly, as it's slow
    if (Test-LoomArray -Value $Value) {
        $invariant = [System.Globalization.CultureInfo]::InvariantCulture
        $lines = [System.Collections.Generic.List[string]]::new()
        $writeItems = $false

        # the items of other types, by their line
        $others = [ordered]@{}

        foreach ($item in $Value) {
            if ($item -is [string]) {
                $lines.Add($item)
            }
            elseif (($item -is [int]) -or ($item -is [long])) {
                $lines.Add($item.ToString($invariant))
            }
            elseif (Test-LoomDecimal -Value $item) {
                $lines.Add((ConvertTo-LoomDecimalText -Value $item))
            }

            # Out-String writes these differently, so with any of them, every item is written on its own
            elseif ($item -is [bool]) {
                $writeItems = $true
                $lines.Add($(if ($item) { 'true' } else { 'false' }))
            }
            elseif (($item -is [System.Collections.IDictionary]) -or (Test-LoomArray -Value $item)) {
                $writeItems = $true

                # an empty array has no lines
                if (($item -is [System.Collections.IDictionary]) -or (@($item).Count -gt 0)) {
                    $lines.Add((ConvertTo-LoomString -Value $item))
                }
            }
            else {
                $others[[string]$lines.Count] = $item
                $lines.Add('')
            }
        }

        if ($writeItems) {
            foreach ($line in $others.Keys) {
                $lines[[int]$line] = ConvertTo-LoomString -Value $others[$line]
            }

            return ($lines -join [System.Environment]::NewLine)
        }

        if ($others.Count -eq 0) {
            return ($lines -join [System.Environment]::NewLine).TrimEnd()
        }
    }

    return ($Value | Out-String).TrimEnd()
}