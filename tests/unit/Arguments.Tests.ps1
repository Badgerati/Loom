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

Describe 'New-LoomArgumentType' {
    It 'allows any type, not null, with no default, evaluated, by default' {
        $argumentType = New-LoomArgumentType
        $argumentType.Type.Length | Should-Be 0
        $argumentType.AllowNull | Should-BeFalse
        $argumentType.HasDefault | Should-BeFalse
        $argumentType.Lazy | Should-BeFalse
    }

    It 'sets the types, null, and lazy options' {
        $argumentType = New-LoomArgumentType -Type ([int]), ([double]) -AllowNull -Lazy
        Should-BeCollection -Actual $argumentType.Type -Expected @([int], [double])
        $argumentType.AllowNull | Should-BeTrue
        $argumentType.Lazy | Should-BeTrue
    }

    It 'sets a default' {
        $argumentType = New-LoomArgumentType -Type ([string]) -Default 'a'
        $argumentType.HasDefault | Should-BeTrue
        $argumentType.Default | Should-BeString -CaseSensitive 'a'
    }

    It 'sets a null default when null is allowed' {
        $argumentType = New-LoomArgumentType -Default $null -AllowNull
        $argumentType.HasDefault | Should-BeTrue
        $argumentType.Default | Should-BeNull
    }

    It 'throws for a default of the wrong type' {
        { New-LoomArgumentType -Type ([int]) -Default 'a' } | Should-Throw -ExceptionMessage 'The default value must be `[int`], but got `[string`].'
    }

    It 'throws for a null default when null is not allowed' {
        { New-LoomArgumentType -Default $null } | Should-Throw -ExceptionMessage "The default value can't be null."
    }

    It 'matches array types to collections only' {
        $context = New-TestContext 'custom'
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'thing' -Type Function -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([array])) -ScriptBlock { 'ok' }

        Invoke-Loom -Template '{{ acme.custom:thing([1]) }}' -Context $context | Should-BeString -CaseSensitive 'ok'
        { Invoke-Loom -Template '{{ acme.custom:thing("a") }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:thing' action argument 1 must be ``[array``], but got ``[string``]."
    }
}

Describe 'Invoke-LoomArgument' {
    BeforeEach {
        $context = New-TestContext 'custom'
    }

    It 'evaluates a lazy argument' {
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
            Invoke-LoomArgument -Loom $Loom -Index 0
        }

        Invoke-Loom -Template '{{ "x" | acme.custom:thing(var:name | upper) }}' -Context $context -Variables @{ name = 'john' } | Should-BeString -CaseSensitive 'JOHN'
    }

    It 'checks the type of a lazy argument' {
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy -Type ([int])) -ScriptBlock {
            Invoke-LoomArgument -Loom $Loom -Index 0
        }

        { Invoke-Loom -Template '{{ "x" | acme.custom:thing("a") }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:thing' action argument 1 must be ``[int``], but got ``[string``]."
    }

    It 'checks a lazy argument for null' {
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
            Invoke-LoomArgument -Loom $Loom -Index 0
        }

        { Invoke-Loom -Template '{{ "x" | acme.custom:thing(null) }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:thing' action argument 1 can't be null."
    }

    It 'returns the default of a lazy argument that is not supplied' {
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'thing' -Type Filter -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy -Default 'none') -ScriptBlock {
            Invoke-LoomArgument -Loom $Loom -Index 0
        }

        Invoke-Loom -Template '{{ "x" | acme.custom:thing }}' -Context $context | Should-BeString -CaseSensitive 'none'
    }

    It 'returns an argument that is not lazy as it is' {
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ScriptBlock {
            Invoke-LoomArgument -Loom $Loom -Index 0
        }

        Invoke-Loom -Template '{{ "x" | acme.custom:thing("a" | upper) }}' -Context $context | Should-BeString -CaseSensitive 'A'
    }

    It 'returns null for an argument that is not supplied' {
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'thing' -Type Filter -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
            $null -eq (Invoke-LoomArgument -Loom $Loom -Index 0)
        }

        Invoke-Loom -Template '{{ "x" | acme.custom:thing }}' -Context $context | Should-BeString -CaseSensitive 'True'
    }

    It 'keeps a single-item collection' {
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
            return , (Invoke-LoomArgument -Loom $Loom -Index 0)
        }

        Invoke-Loom -Template '{{ "x" | acme.custom:thing(["a"]) | is:array }}' -Context $context | Should-BeString -CaseSensitive 'True'
    }

    It 'evaluates in a new scope with -NewScope' {
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy -AllowNull) -ScriptBlock {
            Invoke-LoomArgument -Loom $Loom -Index 0 -NewScope
        }

        Invoke-Loom -Template '{{ "x" | acme.custom:thing("a" | var("y")); hasvar("y") }}' -Context $context | Should-BeString -CaseSensitive 'False'
        Invoke-Loom -Template '{{ "x" | acme.custom:thing("a" | var("y")); var:y }}' -Context $context -Variables @{ y = 'old' } | Should-BeString -CaseSensitive 'a'
    }

    It 'evaluates in the current scope without -NewScope' {
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy -AllowNull) -ScriptBlock {
            Invoke-LoomArgument -Loom $Loom -Index 0
        }

        Invoke-Loom -Template '{{ "x" | acme.custom:thing("a" | var("y")); var:y }}' -Context $context | Should-BeString -CaseSensitive 'a'
    }

    It 'throws for a negative index' {
        { Invoke-LoomArgument -Loom @{ Arguments = @() } -Index -1 } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
    }
}
