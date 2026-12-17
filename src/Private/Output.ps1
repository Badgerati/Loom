# Writing values as text. ConvertTo-LoomString writes dictionaries as compact JSON with ConvertTo-LoomJson, not
# ConvertTo-Json, which differs in 5.1; an array holding a dictionary is one item per line. Compare characters by code
# ([int]$char), not with string switch cases: PowerShell 7 compares strings by culture, where control characters are
# all equal.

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

    # whole numbers and decimals, of any size - by type code, as Windows PowerShell 5.1 has no [short] and others
    $typeCode = [System.Type]::GetTypeCode($Value.GetType())
    if (@('SByte', 'Byte', 'Int16', 'UInt16', 'Int32', 'UInt32', 'Int64', 'UInt64', 'Decimal') -contains [string]$typeCode) {
        return $Value.ToString($invariant)
    }

    if (($typeCode -eq [System.TypeCode]::Double) -or ($typeCode -eq [System.TypeCode]::Single)) {
        # JSON has no NaN or infinity, so those are strings
        if ([double]::IsNaN($Value) -or [double]::IsInfinity($Value)) {
            return (ConvertTo-LoomJsonString -Value $Value.ToString($invariant))
        }

        return $Value.ToString('R', $invariant)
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

    # quote the string, escaping quotes, backslashes and control characters
    $builder = [System.Text.StringBuilder]::new($Value.Length + 2)
    $null = $builder.Append('"')

    # compare character codes, not strings - PowerShell 7 compares strings by culture, where control characters are
    # ignored, so they would all match each other
    foreach ($char in $Value.ToCharArray()) {
        switch ([int]$char) {
            0x22 { $null = $builder.Append('\"') }
            0x5C { $null = $builder.Append('\\') }
            0x0A { $null = $builder.Append('\n') }
            0x0D { $null = $builder.Append('\r') }
            0x09 { $null = $builder.Append('\t') }
            0x08 { $null = $builder.Append('\b') }
            0x0C { $null = $builder.Append('\f') }
            default {
                if ([int]$char -lt 0x20) {
                    $null = $builder.Append(('\u{0:x4}' -f [int]$char))
                }
                else {
                    $null = $builder.Append($char)
                }
            }
        }
    }

    $null = $builder.Append('"')
    return $builder.ToString()
}
