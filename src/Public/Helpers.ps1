<#
.SYNOPSIS
Converts a value to a string for template output.

.DESCRIPTION
Converts a value to the string written into the template output. $null becomes an empty string, strings are
returned unchanged, and any other value is formatted with Out-String, with trailing whitespace removed.

.PARAMETER Value
The value to convert.

.EXAMPLE
ConvertTo-LoomString -Value @(1, 2, 3)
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

    return ($Value | Out-String).TrimEnd()
}