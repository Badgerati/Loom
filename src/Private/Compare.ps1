# Comparing values, for "eq", "ne", "contains", their case-sensitive "c" versions, "gt", "lt", "ge", "le" and "between".
#
# - PowerShell's own operators filter an array on the left, rather than comparing it, and convert the right-hand value to
#   the left's type ("10" -gt 9 compares text, and $true -eq 'x' is true). So check the types here first, and only use the
#   operators on two values of the same kind.
# - Strings and dictionary keys ignore case, at any depth, unless CaseSensitive is set.
# - Any two numbers are the same kind, whatever their types. Doubles are compared as decimals (Get-LoomNumberPair), as
#   PowerShell compares the two differently in 5.1 and 7. Nothing else is converted.
# - Test-LoomEqual never throws for a type: values of different kinds aren't equal. Arrays and dictionaries are compared by
#   what they hold. Test-LoomArrayItem must always agree with it. Ordering (Get-LoomComparablePair) does throw, as there's no right answer.

function Test-LoomNumber {
    param(
        [Parameter()]
        [object]
        $Value
    )

    # by type code, as 5.1 has no [short] and others - enums have a number's code, but aren't numbers
    if (($null -eq $Value) -or ($Value -is [enum])) {
        return $false
    }

    $code = [int][System.Type]::GetTypeCode($Value.GetType())
    return (($code -ge [int][System.TypeCode]::SByte) -and ($code -le [int][System.TypeCode]::Decimal))
}

function Test-LoomSameKind {
    param(
        [Parameter(Mandatory = $true)]
        [object]
        $Left,

        [Parameter(Mandatory = $true)]
        [object]
        $Right
    )

    if ($Left.GetType() -eq $Right.GetType()) {
        return $true
    }

    return ((Test-LoomNumber -Value $Left) -and (Test-LoomNumber -Value $Right))
}

function Get-LoomNumberPair {
    param(
        [Parameter(Mandatory = $true)]
        [object]
        $Left,

        [Parameter(Mandatory = $true)]
        [object]
        $Right
    )

    # both numbers, ready for PowerShell's operators. those are only safe to use directly without a double, which has to
    # be made a decimal first, so 0.1 and 0.2 add up to 0.3
    if (($Left -isnot [double]) -and ($Left -isnot [single]) -and ($Right -isnot [double]) -and ($Right -isnot [single])) {
        return @($Left, $Right)
    }

    $leftNumber = ConvertTo-LoomDecimal -Value $Left
    $rightNumber = ConvertTo-LoomDecimal -Value $Right

    # one that a decimal can't hold, such as 1e40 or NaN
    if (($null -eq $leftNumber) -or ($null -eq $rightNumber)) {
        return @([double]$Left, [double]$Right)
    }

    return @($leftNumber, $rightNumber)
}

function Get-LoomComparablePair {
    param(
        [Parameter(Mandatory = $true)]
        [object]
        $Left,

        [Parameter(Mandatory = $true)]
        [object]
        $Right,

        [Parameter(Mandatory = $true)]
        [string]
        $ActionName
    )

    # both are already known to be IComparable, from the action's ValueType and ArgumentType
    if (!(Test-LoomSameKind -Left $Left -Right $Right)) {
        throw "The '$($ActionName)' action can't compare [$(Get-LoomTypeName -Value $Left)] with [$(Get-LoomTypeName -Value $Right)]."
    }

    if (Test-LoomNumber -Value $Left) {
        return Get-LoomNumberPair -Left $Left -Right $Right
    }

    return @($Left, $Right)
}

function Test-LoomEqual {
    param(
        [Parameter()]
        [object]
        $Left,

        [Parameter()]
        [object]
        $Right,

        [Parameter()]
        [int]
        $Level = 0,

        [switch]
        $CaseSensitive
    )

    # the same limit as for output - only a value that contains itself should get this deep
    if ($Level -gt 100) {
        throw 'The value is nested more than 100 levels deep, or contains itself, so it cannot be compared.'
    }

    if (($null -eq $Left) -or ($null -eq $Right)) {
        return (($null -eq $Left) -and ($null -eq $Right))
    }

    # dictionaries: the same keys, in any order, with equal values
    $leftDictionary = $Left -is [System.Collections.IDictionary]
    $rightDictionary = $Right -is [System.Collections.IDictionary]
    if ($leftDictionary -or $rightDictionary) {
        if (!$leftDictionary -or !$rightDictionary -or ($Left.Count -ne $Right.Count)) {
            return $false
        }

        # look keys up in a copy, as an ordered dictionary takes a whole number as a position rather than a key. keys
        # ignore case, as in templates, unless the dictionary itself has keys that only differ by case
        $lookup = @{}
        if (!$CaseSensitive) {
            foreach ($entry in $Right.GetEnumerator()) {
                $lookup[$entry.Key] = $entry.Value
            }
        }

        if ($CaseSensitive -or ($lookup.Count -ne $Right.Count)) {
            $lookup = [System.Collections.Generic.Dictionary[object, object]]::new()
            foreach ($entry in $Right.GetEnumerator()) {
                $lookup[$entry.Key] = $entry.Value
            }
        }

        foreach ($entry in $Left.GetEnumerator()) {
            if (!$lookup.ContainsKey($entry.Key)) {
                return $false
            }

            if (!(Test-LoomEqual -Left $entry.Value -Right $lookup[$entry.Key] -Level ($Level + 1) -CaseSensitive:$CaseSensitive)) {
                return $false
            }
        }

        return $true
    }

    # arrays: the same number of items, equal and in the same order
    $leftArray = Test-LoomArray -Value $Left
    $rightArray = Test-LoomArray -Value $Right
    if ($leftArray -or $rightArray) {
        if (!$leftArray -or !$rightArray) {
            return $false
        }

        $leftItems = @($Left)
        $rightItems = @($Right)
        if ($leftItems.Count -ne $rightItems.Count) {
            return $false
        }

        for ($i = 0; $i -lt $leftItems.Count; $i++) {
            if (!(Test-LoomEqual -Left $leftItems[$i] -Right $rightItems[$i] -Level ($Level + 1) -CaseSensitive:$CaseSensitive)) {
                return $false
            }
        }

        return $true
    }

    # single values
    if (!(Test-LoomSameKind -Left $Left -Right $Right)) {
        return $false
    }

    if (Test-LoomNumber -Value $Left) {
        $leftNumber, $rightNumber = Get-LoomNumberPair -Left $Left -Right $Right
        return [bool]($leftNumber -eq $rightNumber)
    }

    if ($CaseSensitive) {
        return [bool]($Left -ceq $Right)
    }

    return [bool]($Left -eq $Right)
}

function Test-LoomArrayItem {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object]
        $Items,

        [Parameter()]
        [object]
        $Value,

        [switch]
        $CaseSensitive
    )

    # an array or dictionary has to be compared with each item in full
    if (($null -eq $Value) -or ($Value -is [System.Collections.IDictionary]) -or (Test-LoomArray -Value $Value)) {
        foreach ($item in $Items) {
            if (Test-LoomEqual -Left $item -Right $Value -CaseSensitive:$CaseSensitive) {
                return $true
            }
        }

        return $false
    }

    # for a single value, only check the types of items that PowerShell says are equal, as a function call for every item
    # is slow - except for doubles, which can't be compared directly
    $isDouble = (($Value -is [double]) -or ($Value -is [single]))
    foreach ($item in $Items) {
        if ($isDouble -or ($item -is [double]) -or ($item -is [single])) {
            if (Test-LoomEqual -Left $item -Right $Value) {
                return $true
            }

            continue
        }

        $equal = if ($CaseSensitive) { $item -ceq $Value } else { $item -eq $Value }
        if ($equal -and (Test-LoomSameKind -Left $item -Right $Value)) {
            return $true
        }
    }

    return $false
}
