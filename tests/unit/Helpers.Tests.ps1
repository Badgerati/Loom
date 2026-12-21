BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../../src/Loom.psd1') -Force
}

AfterAll {
    Remove-Module Loom -Force -ErrorAction SilentlyContinue
}

Describe 'ConvertTo-LoomString' {
    It 'returns an empty string for null' {
        ConvertTo-LoomString -Value $null | Should-BeEmptyString
    }

    It 'returns an empty string when no value is supplied' {
        ConvertTo-LoomString | Should-BeEmptyString
    }

    It 'returns a string unchanged, including surrounding whitespace' {
        ConvertTo-LoomString -Value "  text`n" | Should-BeString -CaseSensitive "  text`n"
    }

    It 'returns an empty string unchanged' {
        ConvertTo-LoomString -Value '' | Should-BeEmptyString
    }

    It 'converts a <Name> to a string' -ForEach @(
        @{ Name = 'integer'; Value = 42; Expected = '42' }
        @{ Name = 'negative integer'; Value = -7; Expected = '-7' }
        @{ Name = 'true'; Value = $true; Expected = 'true' }
        @{ Name = 'false'; Value = $false; Expected = 'false' }
    ) {
        $result = ConvertTo-LoomString -Value $Value
        $result | Should-HaveType ([string])
        $result | Should-BeString -CaseSensitive $Expected
    }

    It 'puts each item of an array on its own line' {
        $expected = @('1', '2', '3') -join [System.Environment]::NewLine
        ConvertTo-LoomString -Value @(1, 2, 3) | Should-BeString -CaseSensitive $expected
    }

    It 'returns an empty string for an empty array' {
        ConvertTo-LoomString -Value @() | Should-BeEmptyString
    }

    It 'formats a hashtable as compact JSON' {
        $result = ConvertTo-LoomString -Value @{ key = 'value' }
        $result | Should-HaveType ([string])
        $result | Should-BeString -CaseSensitive '{"key":"value"}'
    }

    It 'formats an ordered dictionary as JSON, keeping its order and types' {
        $value = [ordered]@{ s = 'a'; i = 1; d = 2.5; t = $true; f = $false; n = $null; list = @(1, 2); empty = @(); inner = [ordered]@{ x = 'y' } }
        ConvertTo-LoomString -Value $value | Should-BeString -CaseSensitive '{"s":"a","i":1,"d":2.5,"t":true,"f":false,"n":null,"list":[1,2],"empty":[],"inner":{"x":"y"}}'
    }

    It 'formats an empty dictionary as JSON' {
        ConvertTo-LoomString -Value @{} | Should-BeString -CaseSensitive '{}'
    }

    It 'escapes quotes, backslashes and control characters in JSON, but not angle brackets, ampersands or apostrophes' {
        $value = [ordered]@{ text = "a`"b\c`nd`te$([char]1)<>&'" }
        ConvertTo-LoomString -Value $value | Should-BeString -CaseSensitive '{"text":"a\"b\\c\nd\te\u0001<>&''"}'
    }

    It 'formats other numbers, dates and objects in JSON' {
        $value = [ordered]@{
            long    = [long]5
            decimal = [decimal]1.5
            nan     = [double]::NaN
            date    = [datetime]::new(2026, 1, 2, 3, 4, 5, [System.DateTimeKind]::Utc)
            object  = [pscustomobject]@{ a = 1 }
        }

        ConvertTo-LoomString -Value $value | Should-BeString -CaseSensitive '{"long":5,"decimal":1.5,"nan":"NaN","date":"2026-01-02T03:04:05.0000000Z","object":{"a":1}}'
    }

    It 'puts each dictionary in an array on its own line' {
        $expected = @('{"a":1}', '{"b":2}', 'x') -join [System.Environment]::NewLine
        ConvertTo-LoomString -Value @([ordered]@{ a = 1 }, [ordered]@{ b = 2 }, 'x') | Should-BeString -CaseSensitive $expected
    }

    It 'keeps the order of an array with items of several types' {
        $expected = @('1.5', 'a', 'true', '2', '', '{"a":1}', '5000000000') -join [System.Environment]::NewLine
        ConvertTo-LoomString -Value @(1.5, 'a', $true, 2, $null, @(), @{ a = 1 }, 5000000000) | Should-BeString -CaseSensitive $expected
    }

    It 'removes trailing blank lines from an array' {
        ConvertTo-LoomString -Value @('', 'a ', '', ' ') | Should-BeString -CaseSensitive "$([System.Environment]::NewLine)a"
    }

    It 'throws for a dictionary that contains itself' {
        $value = @{}
        $value.self = $value
        { ConvertTo-LoomString -Value $value } | Should-Throw -ExceptionMessage 'The value is nested more than 100 levels deep, or contains itself, so it cannot be output.'
    }
}
