[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Pester shares variables between setup and test blocks')]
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

    # an environment variable for tests, removed again in AfterAll
    $env:LOOM_ACCESS_TEST = 'loom'
    $env:LOOM_ACCESS_TOKEN = 'secret'
}

AfterAll {
    Remove-Item -Path 'env:LOOM_ACCESS_TEST', 'env:LOOM_ACCESS_TOKEN' -ErrorAction SilentlyContinue
    Remove-Module Loom -Force -ErrorAction SilentlyContinue
}

Describe 'Approve-LoomCollection' {
    BeforeEach {
        $context = New-TestContext 'one', 'two'
        foreach ($name in 'one', 'two') {
            $context | Get-LoomNamespace -Collection 'acme' -Name $name | Register-LoomAction -Name 'x' -Type Property -ScriptBlock { $Loom.Action }
        }
    }

    It 'allows every namespace in only the approved collections' {
        $context | Approve-LoomCollection -Name 'ACME'
        $context.Access.Collections.Approve | Should-BeCollection @('acme')
        Invoke-Loom -Template '{{ acme.one:x }},{{ acme.two:x }}' -Context $context | Should-BeString -CaseSensitive 'acme.one:x,acme.two:x'
        { Invoke-Loom -Template '{{ string:random(1) }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'string:random' is not allowed."
    }

    It 'allows the built-in collection' {
        $context | Approve-LoomCollection -Name 'loom'
        Invoke-Loom -Template '{{ "a" | string:upper }}' -Context $context | Should-BeString -CaseSensitive 'A'
        { Invoke-Loom -Template '{{ acme.one:x }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'acme.one:x' is not allowed."
    }

    It 'combines with approved namespaces' {
        $context | Approve-LoomCollection -Name 'acme'
        $context | Approve-LoomNamespace -Namespace 'string'
        Invoke-Loom -Template '{{ acme.one:x }}{{ "a" | string:upper }}' -Context $context | Should-BeString -CaseSensitive 'acme.one:xA'
        { Invoke-Loom -Template '{{ int:add(1, 2) }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'int:add' is not allowed."
    }

    It 'stays denied for a denied namespace or action' {
        $context | Approve-LoomCollection -Name 'acme'
        $context | Deny-LoomNamespace -Collection 'acme' -Namespace 'one'
        $context | Deny-LoomAction -Collection 'acme' -Namespace 'two' -Name 'x'
        { Invoke-Loom -Template '{{ acme.one:x }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'acme.one:x' is not allowed."
        { Invoke-Loom -Template '{{ acme.two:x }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'acme.two:x' is not allowed."
    }

    It 'throws for an unknown collection, without changing the context' {
        { $context | Approve-LoomCollection -Name 'acme', 'nope' } | Should-Throw -ExceptionMessage "Unknown collection: 'nope'"
        $context.Access.Collections.Approve.Count | Should-Be 0
    }

    It 'returns the context only with -PassThru' {
        $context | Approve-LoomCollection -Name 'acme' | Should-BeNull
        $context | Approve-LoomCollection -Name 'acme' -PassThru | Should-BeSame $context
    }

    It 'throws when not given a context' {
        $collection = $context | Get-LoomCollection -Name 'acme'
        { $collection | Approve-LoomCollection -Name 'acme' } | Should-Throw -ExceptionMessage 'Expected a context from New-LoomContext, but got a collection.'
    }
}

Describe 'Deny-LoomCollection' {
    BeforeEach {
        $context = New-TestContext 'one'
        $context | Get-LoomNamespace -Collection 'acme' -Name 'one' | Register-LoomAction -Name 'x' -Type Property -ScriptBlock { 'x' }
    }

    It 'blocks every namespace in it, and allows the rest' {
        $context | Deny-LoomCollection -Name 'acme'
        { Invoke-Loom -Template '{{ acme.one:x }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'acme.one:x' is not allowed."
        Invoke-Loom -Template '{{ "a" | upper }}' -Context $context | Should-BeString -CaseSensitive 'A'
    }

    It 'wins over an approved collection and namespace' {
        $context | Approve-LoomCollection -Name 'acme'
        $context | Approve-LoomNamespace -Collection 'acme' -Namespace 'one'
        $context | Deny-LoomCollection -Name 'acme'
        { Invoke-Loom -Template '{{ acme.one:x }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'acme.one:x' is not allowed."
    }

    It 'blocks the built-ins, including variables' {
        $context | Deny-LoomCollection -Name 'loom'
        Invoke-Loom -Template '{{ acme.one:x }}' -Context $context | Should-BeString -CaseSensitive 'x'
        { Invoke-Loom -Template '{{ loom.var:a }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'var:a' is not allowed."
    }

    It 'keeps its rules when the collection is removed and registered again' {
        $context | Deny-LoomCollection -Name 'acme'
        $context | Unregister-LoomCollection -Name 'acme'
        $context | Register-LoomCollection -Name 'acme'
        $context | Get-LoomCollection -Name 'acme' | Register-LoomNamespace -Name 'one'
        $context | Get-LoomNamespace -Collection 'acme' -Name 'one' | Register-LoomAction -Name 'x' -Type Property -ScriptBlock { 'x' }
        { Invoke-Loom -Template '{{ acme.one:x }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'acme.one:x' is not allowed."
    }

    It 'returns the context only with -PassThru' {
        $context | Deny-LoomCollection -Name 'acme' | Should-BeNull
        $context | Deny-LoomCollection -Name 'acme' -PassThru | Should-BeSame $context
    }
}

Describe 'Collection access rules' {
    It 'keeps the same names in two collections apart' {
        $context = New-TestContext 'string'
        $context | Get-LoomNamespace -Collection 'acme' -Name 'string' | Register-LoomAction -Name 'upper' -Type Filter -ScriptBlock { 'acme' }
        $context | Deny-LoomNamespace -Namespace 'string'
        Invoke-Loom -Template '{{ "a" | acme.string:upper }}' -Context $context | Should-BeString -CaseSensitive 'acme'
        { Invoke-Loom -Template '{{ "a" | loom.string:upper }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'string:upper' is not allowed."
    }

    It 'applies to custom actions by -Collection' {
        $context = New-TestContext 'one'
        $context | Get-LoomNamespace -Collection 'acme' -Name 'one' | Register-LoomAction -Type Property -ScriptBlock { $Loom.Name }
        $context | Approve-LoomAction -Collection 'acme' -Namespace 'one' -Name 'a*'
        Invoke-Loom -Template '{{ acme.one:abc }}' -Context $context | Should-BeString -CaseSensitive 'abc'
        { Invoke-Loom -Template '{{ acme.one:xyz }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'acme.one:xyz' is not allowed."
    }

    It 'throws for a collection in -Namespace' {
        { New-TestContext 'one' | Deny-LoomNamespace -Namespace 'acme.one' } | Should-Throw -ExceptionMessage "Unknown namespace: 'acme.one'. Use the Collection parameter for a namespace's collection."
    }

    It 'allows everything for a context with only some of the access rules' {
        $context = New-LoomContext
        $context.Access = @{ Actions = @{} }
        Invoke-Loom -Template '{{ "a" | upper }}' -Context $context | Should-BeString -CaseSensitive 'A'
        $context | Deny-LoomNamespace -Namespace 'loom'
        { Invoke-Loom -Template '{{ "a" | upper }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'loom:upper' is not allowed."
    }
}

Describe 'Approve-LoomNamespace' {
    It 'allows only approved namespaces' {
        $context = New-LoomContext | Approve-LoomNamespace -Namespace 'loom', 'string' -PassThru
        Invoke-Loom -Template '{{ "a" | string:upper }}' -Context $context | Should-BeString -CaseSensitive 'A'
        { Invoke-Loom -Template '{{ int:add(1, 2) }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'int:add' is not allowed."
    }

    It 'applies to the default namespace' {
        $context = New-LoomContext | Approve-LoomNamespace -Namespace 'string' -PassThru
        { Invoke-Loom -Template '{{ "a" | upper }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'loom:upper' is not allowed."
    }

    It 'accepts an alias, and stores the namespace name' {
        $context = New-LoomContext | Approve-LoomNamespace -Namespace 'str' -PassThru
        $context.Access.Namespaces.Approve | Should-BeCollection @('string')
        Invoke-Loom -Template '{{ "a" | string:upper }}' -Context $context | Should-BeString -CaseSensitive 'A'
    }

    It 'adds to the list over several calls, without duplicates' {
        $context = New-LoomContext
        $context | Approve-LoomNamespace -Namespace 'loom'
        $context | Approve-LoomNamespace -Namespace 'l', 'var', 'LOOM'
        $context.Access.Namespaces.Approve | Should-BeCollection @('loom', 'var')
    }

    It 'throws for an unknown namespace, without changing the context' {
        $context = New-LoomContext
        { $context | Approve-LoomNamespace -Namespace 'loom', 'unknown' } | Should-Throw -ExceptionMessage "Unknown namespace: 'unknown'"
        $context.Access.Namespaces.Approve.Count | Should-Be 0
    }

    It 'returns the context only with -PassThru' {
        $context = New-LoomContext
        $context | Approve-LoomNamespace -Namespace 'loom' | Should-BeNull
        $context | Approve-LoomNamespace -Namespace 'loom' -PassThru | Should-BeSame $context
    }

    It 'throws for an empty namespace' {
        { New-LoomContext | Approve-LoomNamespace -Namespace '' } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
    }
}

Describe 'Deny-LoomNamespace' {
    It 'blocks denied namespaces, and allows the rest' {
        $context = New-LoomContext | Deny-LoomNamespace -Namespace 'env' -PassThru
        { Invoke-Loom -Template '{{ env:LOOM_ACCESS_TEST }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'env:LOOM_ACCESS_TEST' is not allowed."
        Invoke-Loom -Template '{{ int:add(1, 2) }}' -Context $context | Should-BeString -CaseSensitive '3'
    }

    It 'wins over an approved namespace' {
        $context = New-LoomContext |
            Approve-LoomNamespace -Namespace 'int', 'string' -PassThru |
            Deny-LoomNamespace -Namespace 'int' -PassThru

        { Invoke-Loom -Template '{{ int:add(1, 2) }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'int:add' is not allowed."
        Invoke-Loom -Template '{{ "a" | string:upper }}' -Context $context | Should-BeString -CaseSensitive 'A'
    }

    It 'cannot be bypassed with an alias' {
        $context = New-LoomContext | Deny-LoomNamespace -Namespace 'string' -PassThru
        { Invoke-Loom -Template '{{ str:random(3) }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'string:random' is not allowed."
    }

    It 'applies to custom namespaces' {
        $context = New-TestContext 'custom'
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'hello' -Type Property -ScriptBlock { 'hello' }
        $context | Deny-LoomNamespace -Collection 'acme' -Namespace 'custom'
        { Invoke-Loom -Template '{{ acme.custom:hello }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'acme.custom:hello' is not allowed."
    }

    It 'throws for an unknown namespace' {
        { New-LoomContext | Deny-LoomNamespace -Namespace 'evn' } | Should-Throw -ExceptionMessage "Unknown namespace: 'evn'"
    }

    It 'returns the context only with -PassThru' {
        $context = New-LoomContext
        $context | Deny-LoomNamespace -Namespace 'env' | Should-BeNull
        $context | Deny-LoomNamespace -Namespace 'env' -PassThru | Should-BeSame $context
    }
}

Describe 'Approve-LoomAction' {
    It 'allows only approved actions in the namespace' {
        $context = New-LoomContext | Approve-LoomAction -Namespace 'int' -Name 'random', 'range' -PassThru
        Invoke-Loom -Template '{{ int:range(3) | join(",") }}' -Context $context | Should-BeString -CaseSensitive '1,2,3'
        { Invoke-Loom -Template '{{ int:add(1, 2) }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'int:add' is not allowed."
    }

    It 'does not affect other namespaces' {
        $context = New-LoomContext | Approve-LoomAction -Namespace 'int' -Name 'range' -PassThru
        Invoke-Loom -Template '{{ "abc" | string:length }}' -Context $context | Should-BeString -CaseSensitive '3'
    }

    It 'allows only approved environment variables' {
        $context = New-LoomContext | Approve-LoomAction -Namespace 'env' -Name 'LOOM_ACCESS_TEST' -PassThru
        Invoke-Loom -Template '{{ env:LOOM_ACCESS_TEST }}' -Context $context | Should-BeString -CaseSensitive 'loom'
        { Invoke-Loom -Template '{{ env:LOOM_ACCESS_TOKEN }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'env:LOOM_ACCESS_TOKEN' is not allowed."
    }

    It 'allows only approved variables' {
        $context = New-LoomContext | Approve-LoomAction -Namespace 'var' -Name 'name' -PassThru
        Invoke-Loom -Template '{{ var:name }}' -Context $context -Variables @{ name = 'John'; secret = 'x' } | Should-BeString -CaseSensitive 'John'
        { Invoke-Loom -Template '{{ var:secret }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'var:secret' is not allowed."
    }

    It 'supports wildcards' {
        $context = New-LoomContext | Approve-LoomAction -Namespace 'env' -Name 'LOOM_ACCESS_*' -PassThru
        Invoke-Loom -Template '{{ env:LOOM_ACCESS_TEST }}' -Context $context | Should-BeString -CaseSensitive 'loom'
        { Invoke-Loom -Template '{{ env:PATH }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'env:PATH' is not allowed."
    }

    It 'matches names without case' {
        $context = New-LoomContext | Approve-LoomAction -Namespace 'string' -Name 'UPPER' -PassThru
        Invoke-Loom -Template '{{ "a" | string:upper }}' -Context $context | Should-BeString -CaseSensitive 'A'
    }

    It 'still needs the namespace to be allowed' {
        $context = New-LoomContext |
            Approve-LoomNamespace -Namespace 'string' -PassThru |
            Approve-LoomAction -Namespace 'int' -Name 'add' -PassThru

        { Invoke-Loom -Template '{{ int:add(1, 2) }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'int:add' is not allowed."
    }

    It 'accepts an alias, and stores the rule under the namespace name' {
        $context = New-LoomContext | Approve-LoomAction -Namespace 'str' -Name 'upper' -PassThru
        $context.Access.Actions['string'].Approve | Should-BeCollection @('upper')
    }

    It 'adds to the list over several calls, without duplicates' {
        $context = New-LoomContext
        $context | Approve-LoomAction -Namespace 'int' -Name 'add'
        $context | Approve-LoomAction -Namespace 'int' -Name 'ADD', 'range'
        $context.Access.Actions['int'].Approve | Should-BeCollection @('add', 'range')
    }

    It 'throws for an unknown namespace, without changing the context' {
        $context = New-LoomContext
        { $context | Approve-LoomAction -Namespace 'unknown' -Name 'x' } | Should-Throw -ExceptionMessage "Unknown namespace: 'unknown'"
        $context.Access.Actions.Count | Should-Be 0
    }

    It 'returns the context only with -PassThru' {
        $context = New-LoomContext
        $context | Approve-LoomAction -Namespace 'int' -Name 'add' | Should-BeNull
        $context | Approve-LoomAction -Namespace 'int' -Name 'add' -PassThru | Should-BeSame $context
    }

    It 'throws for an empty name' {
        { New-LoomContext | Approve-LoomAction -Namespace 'int' -Name '' } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
    }
}

Describe 'Deny-LoomAction' {
    It 'blocks denied actions, and allows the rest' {
        $context = New-LoomContext | Deny-LoomAction -Namespace 'string' -Name 'random' -PassThru
        { Invoke-Loom -Template '{{ string:random(3) }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'string:random' is not allowed."
        Invoke-Loom -Template '{{ "a" | string:upper }}' -Context $context | Should-BeString -CaseSensitive 'A'
    }

    It 'can deny an action in one namespace while approving it in another' {
        $context = New-LoomContext |
            Approve-LoomAction -Namespace 'int' -Name 'random' -PassThru |
            Deny-LoomAction -Namespace 'string' -Name 'random' -PassThru

        Invoke-Loom -Template '{{ int:random(10) | is:int }}' -Context $context | Should-BeString -CaseSensitive 'True'
        { Invoke-Loom -Template '{{ string:random(3) }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'string:random' is not allowed."
    }

    It 'wins over an approved action' {
        $context = New-LoomContext |
            Approve-LoomAction -Namespace 'env' -Name 'LOOM_ACCESS_*' -PassThru |
            Deny-LoomAction -Namespace 'env' -Name '*TOKEN*' -PassThru

        Invoke-Loom -Template '{{ env:LOOM_ACCESS_TEST }}' -Context $context | Should-BeString -CaseSensitive 'loom'
        { Invoke-Loom -Template '{{ env:LOOM_ACCESS_TOKEN }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'env:LOOM_ACCESS_TOKEN' is not allowed."
    }

    It 'matches names without case' {
        $context = New-LoomContext | Deny-LoomAction -Namespace 'env' -Name 'loom_access_token' -PassThru
        { Invoke-Loom -Template '{{ env:LOOM_ACCESS_TOKEN }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'env:LOOM_ACCESS_TOKEN' is not allowed."
    }

    It 'cannot be bypassed with an alias' {
        $context = New-LoomContext | Deny-LoomAction -Namespace 'string' -Name 'random' -PassThru
        { Invoke-Loom -Template '{{ str:random(3) }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'string:random' is not allowed."
    }

    It 'throws for an unknown namespace' {
        { New-LoomContext | Deny-LoomAction -Namespace 'unknown' -Name 'x' } | Should-Throw -ExceptionMessage "Unknown namespace: 'unknown'"
    }

    It 'returns the context only with -PassThru' {
        $context = New-LoomContext
        $context | Deny-LoomAction -Namespace 'int' -Name 'add' | Should-BeNull
        $context | Deny-LoomAction -Namespace 'int' -Name 'add' -PassThru | Should-BeSame $context
    }
}

Describe 'Access rules' {
    It 'allows everything by default' {
        $context = New-LoomContext
        Invoke-Loom -Template '{{ env:LOOM_ACCESS_TEST }}' -Context $context | Should-BeString -CaseSensitive 'loom'
        $context.Access.Namespaces.Approve.Count | Should-Be 0
        $context.Access.Namespaces.Deny.Count | Should-Be 0
        $context.Access.Actions.Count | Should-Be 0
    }

    It 'allows everything for a context built without access rules' {
        $context = New-LoomContext
        $context.Remove('Access')
        Invoke-Loom -Template '{{ env:LOOM_ACCESS_TEST }}' -Context $context | Should-BeString -CaseSensitive 'loom'
    }

    It 'adds access rules to a context built without them' {
        $context = New-LoomContext
        $context.Remove('Access')
        $context | Deny-LoomNamespace -Namespace 'env'
        { Invoke-Loom -Template '{{ env:LOOM_ACCESS_TEST }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'env:LOOM_ACCESS_TEST' is not allowed."
    }

    It 'lets generic loom actions pass their work to other namespaces' {
        $context = New-LoomContext | Approve-LoomNamespace -Namespace 'loom' -PassThru
        Invoke-Loom -Template '{{ "abc" | upper }}' -Context $context | Should-BeString -CaseSensitive 'ABC'
        Invoke-Loom -Template '{{ "a,b" | split(",") | join("-") }}' -Context $context | Should-BeString -CaseSensitive 'a-b'
    }

    It 'does not evaluate the arguments of a blocked action' {
        $context = New-TestContext 'track'
        $context | Get-LoomNamespace -Collection 'acme' -Name 'track' | Register-LoomAction -Name 'hit' -Type Function -ScriptBlock {
            $Loom.Context.Variables['hit'] = $true
            return 'hit'
        }

        $context | Deny-LoomAction -Namespace 'string' -Name 'append'
        { Invoke-Loom -Template '{{ "a" | string:append(acme.track:hit) }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'string:append' is not allowed."
        $context.Variables.ContainsKey('hit') | Should-BeFalse
    }

    It 'applies within arguments' {
        $context = New-LoomContext | Deny-LoomNamespace -Namespace 'env' -PassThru
        { Invoke-Loom -Template '{{ "a" | string:append(env:LOOM_ACCESS_TEST) }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'env:LOOM_ACCESS_TEST' is not allowed."
    }

    It 'applies within loops' {
        $context = New-LoomContext | Deny-LoomAction -Namespace 'int' -Name 'add' -PassThru
        { Invoke-Loom -Template '{{ int:range(3) | foreach(each:value | int:add(1)) }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'int:add' is not allowed."
    }

    It 'applies to Invoke-LoomAst' {
        $context = New-LoomContext | Deny-LoomNamespace -Namespace 'env' -PassThru
        $ast = @(@{ Type = 'Resolver'; Namespace = 'env'; Name = 'LOOM_ACCESS_TEST'; Arguments = @() })
        { Invoke-LoomAst -Ast $ast -Context $context } | Should-Throw -ExceptionMessage "Access to 'env:LOOM_ACCESS_TEST' is not allowed."
    }

    It 'keeps rules when Invoke-Loom overrides other settings' {
        $context = New-LoomContext | Deny-LoomNamespace -Namespace 'env' -PassThru
        { Invoke-Loom -Template '{{ env:LOOM_ACCESS_TEST }}' -Context $context -Depth 5 } | Should-Throw -ExceptionMessage "Access to 'env:LOOM_ACCESS_TEST' is not allowed."
    }
}
