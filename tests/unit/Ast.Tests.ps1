[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Pester shares variables between setup and test blocks')]
param()

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../../src/Loom.psd1') -Force

    # it's private, so run it in the module
    function Invoke-LoomAst {
        & (Get-Module -Name Loom) { Invoke-LoomAst @args } @args
    }

    # build parsed pipeline stages by hand, in the shape Invoke-LoomAst evaluates
    function New-TestLiteral {
        param($Value)
        @{ Type = 'Literal'; Value = $Value }
    }

    function New-TestResolver {
        param([string]$Namespace, [string]$Name, [hashtable[]]$Arguments = @())
        @{ Type = 'Resolver'; Namespace = $Namespace; Name = $Name; Arguments = $Arguments }
    }

    function New-TestArgument {
        param([hashtable[]]$Ast)
        @{ Ast = $Ast }
    }
}

AfterAll {
    Remove-Module Loom -Force -ErrorAction SilentlyContinue
}

Describe 'Invoke-LoomAst' {
    BeforeEach {
        $context = New-LoomContext -Variables @{ name = 'john' }
    }

    It 'returns null for a null AST' {
        Invoke-LoomAst -Ast $null -Context $context | Should-BeNull
    }

    It 'returns null for an empty AST' {
        Invoke-LoomAst -Ast @() -Context $context | Should-BeNull
    }

    It 'returns the value of a literal' {
        Invoke-LoomAst -Ast @(New-TestLiteral 42) -Context $context | Should-Be 42
    }

    It 'keeps the type of a literal' {
        Invoke-LoomAst -Ast @(New-TestLiteral 42) -Context $context | Should-HaveType ([int])
    }

    It 'resolves a property' {
        Invoke-LoomAst -Ast @(New-TestResolver -Namespace 'var' -Name 'name') -Context $context | Should-BeString -CaseSensitive 'john'
    }

    It 'passes the result of each stage to the next' {
        $ast = @(
            New-TestResolver -Namespace 'var' -Name 'name'
            New-TestResolver -Namespace 'string' -Name 'upper'
            New-TestResolver -Namespace 'string' -Name 'append' -Arguments @(New-TestArgument @(New-TestLiteral '!'))
        )
        Invoke-LoomAst -Ast $ast -Context $context | Should-BeString -CaseSensitive 'JOHN!'
    }

    It 'uses the default namespace for a stage without one' {
        $ast = @(
            New-TestLiteral 'abc'
            New-TestResolver -Name 'isnull'
        )
        Invoke-LoomAst -Ast $ast -Context $context | Should-BeFalse
    }

    It 'evaluates arguments that are pipelines' {
        $argument = New-TestArgument @(
            New-TestResolver -Namespace 'var' -Name 'name'
            New-TestResolver -Namespace 'string' -Name 'upper'
        )
        $ast = @(
            New-TestLiteral 'hi '
            New-TestResolver -Namespace 'string' -Name 'append' -Arguments @($argument)
        )
        Invoke-LoomAst -Ast $ast -Context $context | Should-BeString -CaseSensitive 'hi JOHN'
    }

    It 'passes -Value into the first stage with -InPipeline' {
        Invoke-LoomAst -Ast @(New-TestResolver -Namespace 'string' -Name 'upper') -Context $context -Value 'abc' -InPipeline | Should-BeString -CaseSensitive 'ABC'
    }

    It 'throws when -Value is passed to a literal' {
        { Invoke-LoomAst -Ast @(New-TestLiteral 'x') -Context $context -Value 'abc' } | Should-Throw -ExceptionMessage "Cannot provide a value to a literal value: 'x'"
    }

    It 'throws when the first stage is a property and -InPipeline is supplied' {
        { Invoke-LoomAst -Ast @(New-TestResolver -Namespace 'var' -Name 'name') -Context $context -InPipeline } | Should-Throw -ExceptionMessage "Cannot use property action 'var:name' in a pipeline."
    }

    It 'makes -Metadata available to each:value and each:index' {
        $metadata = @{ Value = 'item'; Index = 3 }
        Invoke-LoomAst -Ast @(New-TestResolver -Namespace 'each' -Name 'value') -Context $context -Metadata $metadata | Should-BeString -CaseSensitive 'item'
        Invoke-LoomAst -Ast @(New-TestResolver -Namespace 'each' -Name 'index') -Context $context -Metadata $metadata | Should-Be 3
    }

    It 'returns all items when the result is a collection' {
        $result = Invoke-LoomAst -Ast @(New-TestResolver -Namespace 'int' -Name 'range' -Arguments @(New-TestArgument @(New-TestLiteral 3))) -Context $context
        Should-BeCollection -Actual $result -Expected @(1, 2, 3)
    }

    It 'returns a single-item collection as a collection' {
        $context.Variables['one'] = @('solo')
        $result = Invoke-LoomAst -Ast @(New-TestResolver -Namespace 'var' -Name 'one') -Context $context

        Should-HaveType -Actual $result -Expected ([object[]])
        Should-BeCollection -Actual $result -Expected @('solo')
    }

    It 'throws for an unknown namespace' {
        { Invoke-LoomAst -Ast @(New-TestResolver -Namespace 'nope' -Name 'thing') -Context $context } | Should-Throw -ExceptionMessage "Unknown namespace: 'nope'"
    }
}
