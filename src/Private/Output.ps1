# Writing values as text. ConvertTo-LoomString writes dictionaries as compact JSON with ConvertTo-LoomJson, not
# ConvertTo-Json, which differs in 5.1; an array holding a dictionary is one item per line. Escape strings with
# .Replace(string, string), which is exact, and never with string comparisons or switch cases: PowerShell 7 does those by
# culture, where control characters are all equal.

function ConvertTo-LoomJson {
    param(
        [Parameter()]
        [object]
        $Value,

        [Parameter()]
        [int]
        $Level = 0
    )

    # compact JSON, written here rather than with ConvertTo-Json, so it's the same in Windows PowerShell 5.1 (which
    # escapes characters like "<" and "'", and stops at a depth of 2) and PowerShell 7
    if ($Level -gt 100) {
        throw 'The value is nested more than 100 levels deep, or contains itself, so it cannot be output.'
    }

    if ($null -eq $Value) {
        return 'null'
    }

    if ($Value -is [bool]) {
        if ($Value) {
            return 'true'
        }

        return 'false'
    }

    $invariant = [System.Globalization.CultureInfo]::InvariantCulture

    # whole numbers, of any size - by type code, as Windows PowerShell 5.1 has no [short] and others
    $typeCode = [System.Type]::GetTypeCode($Value.GetType())
    if (@('SByte', 'Byte', 'Int16', 'UInt16', 'Int32', 'UInt32', 'Int64', 'UInt64') -contains [string]$typeCode) {
        return $Value.ToString($invariant)
    }

    if (Test-LoomDecimal -Value $Value) {
        # JSON has no NaN or infinity, so those are strings
        if ([double]::IsNaN($Value) -or [double]::IsInfinity($Value)) {
            return (ConvertTo-LoomJsonString -Value $Value.ToString($invariant))
        }

        return (ConvertTo-LoomDecimalText -Value $Value)
    }

    if ($Value -is [string]) {
        return (ConvertTo-LoomJsonString -Value $Value)
    }

    if ($Value -is [System.Collections.IDictionary]) {
        $entries = foreach ($key in $Value.Keys) {
            (ConvertTo-LoomJsonString -Value ([string]$key)) + ':' + (ConvertTo-LoomJson -Value $Value[$key] -Level ($Level + 1))
        }

        return '{' + (@($entries) -join ',') + '}'
    }

    if (Test-LoomArray -Value $Value) {
        $items = foreach ($item in $Value) {
            ConvertTo-LoomJson -Value $item -Level ($Level + 1)
        }

        return '[' + (@($items) -join ',') + ']'
    }

    if ($Value -is [datetime]) {
        return (ConvertTo-LoomJsonString -Value $Value.ToString('o', $invariant))
    }

    # objects, such as [pscustomobject], are written by their properties
    if ($Value -is [System.Management.Automation.PSCustomObject]) {
        $entries = foreach ($property in $Value.PSObject.Properties) {
            (ConvertTo-LoomJsonString -Value $property.Name) + ':' + (ConvertTo-LoomJson -Value $property.Value -Level ($Level + 1))
        }

        return '{' + (@($entries) -join ',') + '}'
    }

    # anything else is written as its text
    return (ConvertTo-LoomJsonString -Value ([string]$Value))
}

function ConvertTo-LoomJsonString {
    param(
        [Parameter()]
        [AllowEmptyString()]
        [string]
        $Value
    )

    # quote the string, escaping backslashes first, then quotes - with .Replace(), as going through each character is slow
    $text = $Value.Replace('\', '\\').Replace('"', '\"')

    # control characters are rare, so only look for each one when there are any
    if ($text -match '[\x00-\x1F]') {
        $text = $text.Replace("`n", '\n').Replace("`r", '\r').Replace("`t", '\t').Replace("`b", '\b').Replace("`f", '\f')

        for ($code = 0; $code -lt 0x20; $code++) {
            if ($text.IndexOf([char]$code) -ge 0) {
                $text = $text.Replace([string][char]$code, ('\u{0:x4}' -f $code))
            }
        }
    }

    return "`"$($text)`""
}

function ConvertTo-LoomDecimalText {
    param(
        # a [decimal], [double] or [single]
        [Parameter(Mandatory = $true)]
        [object]
        $Value
    )

    # with "." in any culture, and without the trailing zeros a decimal remembers, as 2.50 * 2 is 5.00
    $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    $number = ConvertTo-LoomDecimal -Value $Value
    if ($null -ne $number) {
        return $number.ToString('0.############################', $invariant)
    }

    # a double that a decimal can't hold, such as 1E+40 or NaN
    return $Value.ToString('R', $invariant)
}

function Write-LoomFile {
    param(
        [Parameter(Mandatory = $true)]
        [string]
        $Path,

        [Parameter()]
        [string]
        $Value
    )

    # replaces any existing file, even if it's read-only. not Out-File, which adds a byte order mark in Windows
    # PowerShell 5.1, but not in 7
    $file = [System.IO.FileInfo]::new($Path)
    $readOnly = $file.Exists -and $file.IsReadOnly
    if ($readOnly) {
        $file.IsReadOnly = $false
    }

    try {
        [System.IO.File]::WriteAllText($Path, $Value, [System.Text.UTF8Encoding]::new($false))
    }
    finally {
        if ($readOnly) {
            $file.IsReadOnly = $true
        }
    }
}
