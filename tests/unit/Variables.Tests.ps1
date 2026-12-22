[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '')]
param()

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../../src/Loom.psd1') -Force

    # a context with an "acme" collection, holding these namespaces
    function New-TestContext {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
        param([string[]]$Namespace, [hashtable]$Variables = @{})

        $context = New-LoomContext -Variables $Variables | Register-LoomCollection -Name 'acme' -PassThru
        foreach ($name in $Namespace) {
            $context | Get-LoomCollection -Name 'acme' | Register-LoomNamespace -Name $name
        }

        return $context
    }
}

AfterAll {
    Remove-Module Loom -Force -ErrorAction SilentlyContinue
}

Describe 'Get-LoomVariable' {
    It 'gets a context variable' {
        $context = New-LoomContext -Variables @{ name = 'John' }
        Get-LoomVariable -Context $context -Name 'name' | Should-BeString -CaseSensitive 'John'
    }

    It 'returns null for a missing variable' {
        $context = New-LoomContext
        Get-LoomVariable -Context $context -Name 'missing' | Should-BeNull
    }

    It 'keeps a single-item collection' {
        $context = New-LoomContext -Variables @{ items = @('a') }
        $value = Get-LoomVariable -Context $context -Name 'items'
        , $value | Should-BeCollection -Expected @('a')
    }

    It 'gets the innermost scope first' {
        $context = New-LoomContext -Variables @{ name = 'outer' }
        $context.Scopes.Add(@{ name = 'inner' })
        Get-LoomVariable -Context $context -Name 'name' | Should-BeString -CaseSensitive 'inner'
    }

    It 'gets a variable from an outer scope' {
        $context = New-LoomContext -Variables @{ name = 'outer' }
        $context.Scopes.Add(@{ other = 1 })
        Get-LoomVariable -Context $context -Name 'name' | Should-BeString -CaseSensitive 'outer'
    }

    It 'is used by custom actions' {
        $context = New-TestContext 'greet' -Variables @{ name = 'John' }
        $context | Get-LoomNamespace -Collection 'acme' -Name 'greet' | Register-LoomAction -Name 'user' -Type Property -ScriptBlock {
            return "Hello, $(Get-LoomVariable -Context $Loom.Context -Name 'name')!"
        }

        Invoke-Loom -Template '{{ acme.greet:user }}' -Context $context | Should-BeString -CaseSensitive 'Hello, John!'
    }

    It 'sees variables created inside a loop' {
        $context = New-TestContext 'custom'
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'item' -Type Filter -ScriptBlock {
            return Get-LoomVariable -Context $Loom.Context -Name 'item'
        }

        Invoke-Loom -Template '{{ ["a", "b"] | foreach(each:value | var("item", true) | acme.custom:item) | array:join(",") }}' -Context $context | Should-BeString -CaseSensitive 'a,b'
    }
}

Describe 'Test-LoomVariable' {
    It 'is true for a variable in any scope, including a null one' {
        $context = New-LoomContext -Variables @{ name = 'John'; empty = $null }
        $context.Scopes.Add(@{ inner = 1 })
        Test-LoomVariable -Context $context -Name 'NAME' | Should-BeTrue
        Test-LoomVariable -Context $context -Name 'empty' | Should-BeTrue
        Test-LoomVariable -Context $context -Name 'inner' | Should-BeTrue
    }

    It 'is true for an empty collection' {
        Test-LoomVariable -Context (New-LoomContext -Variables @{ items = @() }) -Name 'items' | Should-BeTrue
    }

    It 'is false for a missing variable' {
        Test-LoomVariable -Context (New-LoomContext) -Name 'missing' | Should-BeFalse
    }

    It 'throws for an empty name' {
        { Test-LoomVariable -Context (New-LoomContext) -Name '' } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
    }
}

Describe 'Set-LoomVariable' {
    It 'creates a context variable when no scope is open' {
        $context = New-LoomContext
        Set-LoomVariable -Context $context -Name 'name' -Value 'John'
        $context.Variables.name | Should-BeString -CaseSensitive 'John'
    }

    It 'sets a null value' {
        $context = New-LoomContext -Variables @{ name = 'John' }
        Set-LoomVariable -Context $context -Name 'name' -Value $null
        $context.Variables.ContainsKey('name') | Should-BeTrue
        $context.Variables.name | Should-BeNull
    }

    It 'creates a new variable in the innermost scope' {
        $context = New-LoomContext
        $context.Scopes.Add(@{})
        Set-LoomVariable -Context $context -Name 'name' -Value 'John'
        $context.Scopes[0].name | Should-BeString -CaseSensitive 'John'
        $context.Variables.ContainsKey('name') | Should-BeFalse
    }

    It 'updates a variable in the scope that holds it' {
        $context = New-LoomContext -Variables @{ count = 1 }
        $context.Scopes.Add(@{})
        Set-LoomVariable -Context $context -Name 'count' -Value 2
        $context.Variables.count | Should-Be 2
        $context.Scopes[0].ContainsKey('count') | Should-BeFalse
    }

    It 'is used by custom actions' {
        $context = New-TestContext 'counter'
        $context | Get-LoomNamespace -Collection 'acme' -Name 'counter' | Register-LoomAction -Name 'next' -Type Property -ScriptBlock {
            $count = Get-LoomVariable -Context $Loom.Context -Name 'count'
            if ($null -eq $count) { $count = 0 }

            Set-LoomVariable -Context $Loom.Context -Name 'count' -Value ($count + 1)
            return ($count + 1)
        }

        Invoke-Loom -Template '{{ acme.counter:next }},{{ acme.counter:next }},{{ var:count }}' -Context $context | Should-BeString -CaseSensitive '1,2,2'
    }

    It 'throws for an empty name' {
        { Set-LoomVariable -Context (New-LoomContext) -Name '' -Value 1 } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
    }
}
