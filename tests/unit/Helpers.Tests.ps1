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
        @{ Name = 'true'; Value = $true; Expected = 'True' }
        @{ Name = 'false'; Value = $false; Expected = 'False' }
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

    It 'formats a hashtable without trailing whitespace' {
        $result = ConvertTo-LoomString -Value @{ key = 'value' }
        $result | Should-HaveType ([string])
        $result | Should-BeLikeString '*key*value'
    }
}
