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
}

AfterAll {
    Remove-Module Loom -Force -ErrorAction SilentlyContinue
}

Describe 'Register-LoomCollection' {
    BeforeEach {
        $context = New-LoomContext
    }

    It 'adds an empty collection' {
        $context | Register-LoomCollection -Name 'acme'
        $context.Collections['acme'].Name | Should-BeString -CaseSensitive 'acme'
        $context.Collections['acme'].Namespaces.Count | Should-Be 0
    }

    It 'returns the context only with -PassThru' {
        $context | Register-LoomCollection -Name 'one' | Should-BeNull
        $context | Register-LoomCollection -Name 'two' -PassThru | Should-BeSame $context
    }

    It 'throws when the collection already exists' {
        $context | Register-LoomCollection -Name 'acme'
        { $context | Register-LoomCollection -Name 'ACME' } | Should-Throw -ExceptionMessage "Collection 'ACME' already exists."
    }

    It 'throws for the built-in collection' {
        { $context | Register-LoomCollection -Name 'Loom' } | Should-Throw -ExceptionMessage "The 'loom' collection is built in, so it can't be changed. Register your own with Register-LoomCollection instead."
    }

    It 'throws for the name <_>' -ForEach @('a-b', 'a.b', 'a b', '1st', '_a', "a`n") {
        { $context | Register-LoomCollection -Name $_ } | Should-Throw -ExceptionMessage "Invalid collection name: '$_'. Names must start with a letter, and can only have letters, digits and '_'."
    }

    It 'adds to a context built by hand' {
        $context = @{ Variables = @{}; Defaults = @{ Namespace = 'core' } }
        $context | Register-LoomCollection -Name 'acme'
        $context.Collections.ContainsKey('acme') | Should-BeTrue
    }

    It 'throws when not given a context' {
        $collection = New-TestContext 'custom' | Get-LoomCollection -Name 'acme'
        { $collection | Register-LoomCollection -Name 'other' } | Should-Throw -ExceptionMessage 'Expected a context from New-LoomContext, but got a collection.'
    }
}

Describe 'Get-LoomCollection' {
    It "gets the context's own collection" {
        $context = New-TestContext
        $context | Get-LoomCollection -Name 'ACME' | Should-BeSame $context.Collections['acme']
    }

    It 'throws for an unknown collection' {
        { New-LoomContext | Get-LoomCollection -Name 'acme' } | Should-Throw -ExceptionMessage "Unknown collection: 'acme'"
    }

    It 'throws for the built-in collection' {
        { New-LoomContext | Get-LoomCollection -Name 'loom' } | Should-Throw -ExceptionMessage "The 'loom' collection is built in*"
    }
}

Describe 'Unregister-LoomCollection' {
    It 'removes the collection' {
        $context = New-TestContext 'custom'
        $context | Unregister-LoomCollection -Name 'acme'
        $context.Collections.Count | Should-Be 0
        { Invoke-Loom -Template '{{ acme.custom:x }}' -Context $context } | Should-Throw -ExceptionMessage "Unknown collection: 'acme'"
    }

    It 'returns the context only with -PassThru' {
        $context = New-TestContext
        $context | Unregister-LoomCollection -Name 'acme' -PassThru | Should-BeSame $context
        $context | Register-LoomCollection -Name 'acme'
        $context | Unregister-LoomCollection -Name 'acme' | Should-BeNull
    }

    It 'throws for an unknown or built-in collection' {
        { New-LoomContext | Unregister-LoomCollection -Name 'acme' } | Should-Throw -ExceptionMessage "Unknown collection: 'acme'"
        { New-LoomContext | Unregister-LoomCollection -Name 'loom' } | Should-Throw -ExceptionMessage "The 'loom' collection is built in*"
    }
}

Describe 'Register-LoomNamespace' {
    BeforeEach {
        $context = New-TestContext
        $collection = $context | Get-LoomCollection -Name 'acme'
    }

    It 'adds an empty namespace' {
        $collection | Register-LoomNamespace -Name 'custom'
        $namespace = $context.Collections['acme'].Namespaces['custom']
        $namespace.FullName | Should-BeString -CaseSensitive 'acme.custom'
        $namespace.Actions.Count | Should-Be 0
    }

    It 'returns the collection only with -PassThru, so it can be chained' {
        $collection | Register-LoomNamespace -Name 'one' | Should-BeNull
        $collection | Register-LoomNamespace -Name 'two' -PassThru | Register-LoomNamespace -Name 'three' -PassThru | Should-BeSame $collection
        $collection.Namespaces.Count | Should-Be 3
    }

    It 'adds an alias for the namespace' {
        $collection | Register-LoomNamespace -Name 'custom' -Alias 'cst'
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'x' -Type Property -ScriptBlock { $Loom.Action }
        Invoke-Loom -Template '{{ acme.cst:x }}' -Context $context | Should-BeString -CaseSensitive 'acme.custom:x'
    }

    It 'can use the same names as built-in namespaces and aliases, without changing them' {
        $collection | Register-LoomNamespace -Name 'string' -Alias 'str'
        $context | Get-LoomNamespace -Collection 'acme' -Name 'string' | Register-LoomAction -Name 'upper' -Type Filter -ScriptBlock { 'acme' }
        Invoke-Loom -Template '{{ "a" | acme.str:upper }}{{ "a" | str:upper }}{{ "a" | upper }}' -Context $context | Should-BeString -CaseSensitive 'acmeAA'
    }

    It 'keeps the same name in two collections apart' {
        $context | Register-LoomCollection -Name 'other'
        $collection | Register-LoomNamespace -Name 'custom'
        $context | Get-LoomCollection -Name 'other' | Register-LoomNamespace -Name 'custom'
        foreach ($name in 'acme', 'other') {
            $context | Get-LoomNamespace -Collection $name -Name 'custom' | Register-LoomAction -Name 'x' -Type Property -ScriptBlock { $Loom.Namespace }
        }

        Invoke-Loom -Template '{{ acme.custom:x }},{{ other.custom:x }}' -Context $context | Should-BeString -CaseSensitive 'acme.custom,other.custom'
    }

    It 'throws when <Name> exists, without changing the collection' -ForEach @(
        @{ Name = 'the namespace'; Splat = @{ Name = 'custom'; Alias = 'new' }; Message = "Namespace 'acme.custom' already exists." }
        @{ Name = 'an alias with its name'; Splat = @{ Name = 'cst' }; Message = "Namespace 'acme.cst' already exists, as an alias of 'acme.custom'." }
        @{ Name = 'the alias'; Splat = @{ Name = 'other'; Alias = 'cst' }; Message = "Alias 'acme.cst' already exists." }
        @{ Name = 'a namespace with its alias'; Splat = @{ Name = 'other'; Alias = 'custom' }; Message = "Alias 'acme.custom' already exists, as a namespace." }
        @{ Name = 'an alias the same as the name'; Splat = @{ Name = 'other'; Alias = 'other' }; Message = "Alias 'acme.other' already exists, as a namespace." }
    ) {
        $collection | Register-LoomNamespace -Name 'custom' -Alias 'cst'
        { $collection | Register-LoomNamespace @Splat } | Should-Throw -ExceptionMessage $Message
        $collection.Namespaces.Count | Should-Be 1
        $collection.Aliases.Count | Should-Be 1
    }

    It 'throws for the name or alias <_>' -ForEach @('a-b', 'a.b', '1st') {
        { $collection | Register-LoomNamespace -Name $_ } | Should-Throw -ExceptionMessage "Invalid namespace name: '$_'.*"
        { $collection | Register-LoomNamespace -Name 'ok' -Alias $_ } | Should-Throw -ExceptionMessage "Invalid alias name: '$_'.*"
        $collection.Namespaces.Count | Should-Be 0
    }

    It 'throws when not given a collection' {
        { $context | Register-LoomNamespace -Name 'custom' } | Should-Throw -ExceptionMessage 'Expected a collection from Get-LoomCollection, but got a context.'
    }
}

Describe 'Get-LoomNamespace' {
    BeforeEach {
        $context = New-TestContext
        $context | Get-LoomCollection -Name 'acme' | Register-LoomNamespace -Name 'custom' -Alias 'cst'
    }

    It "gets the context's own namespace, by name or alias" {
        $namespace = $context.Collections['acme'].Namespaces['custom']
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Should-BeSame $namespace
        $context | Get-LoomNamespace -Collection 'acme' -Name 'cst' | Should-BeSame $namespace
    }

    It 'throws for <Collection> and <Name>' -ForEach @(
        @{ Collection = 'acme'; Name = 'nope'; Message = "Unknown namespace: 'acme.nope'" }
        @{ Collection = 'nope'; Name = 'custom'; Message = "Unknown collection: 'nope'" }
        @{ Collection = 'loom'; Name = 'string'; Message = "The 'loom' collection is built in*" }
        @{ Collection = 'acme'; Name = 'acme.custom'; Message = "Unknown namespace: 'acme.custom'. Use the Collection parameter*" }
    ) {
        { $context | Get-LoomNamespace -Collection $Collection -Name $Name } | Should-Throw -ExceptionMessage $Message
    }
}

Describe 'Unregister-LoomNamespace' {
    BeforeEach {
        $context = New-TestContext
        $collection = $context | Get-LoomCollection -Name 'acme'
        $collection | Register-LoomNamespace -Name 'custom' -Alias 'cst'
    }

    It 'removes the namespace and its alias, so both can be used again' {
        $collection | Unregister-LoomNamespace -Name 'CUSTOM'
        $collection.Namespaces.Count | Should-Be 0
        $collection.Aliases.Count | Should-Be 0
        $collection | Register-LoomNamespace -Name 'cst' -Alias 'custom'
    }

    It 'returns the collection only with -PassThru' {
        $collection | Register-LoomNamespace -Name 'other'
        $collection | Unregister-LoomNamespace -Name 'custom' | Should-BeNull
        $collection | Unregister-LoomNamespace -Name 'other' -PassThru | Should-BeSame $collection
    }

    It 'throws for an unknown namespace, or an alias' -ForEach @('nope', 'cst') {
        { $collection | Unregister-LoomNamespace -Name $_ } | Should-Throw -ExceptionMessage "Unknown namespace: 'acme.$_'"
        $collection.Namespaces.Count | Should-Be 1
    }
}

Describe 'Unregister-LoomAction' {
    BeforeEach {
        $context = New-TestContext 'custom'
        $namespace = $context | Get-LoomNamespace -Collection 'acme' -Name 'custom'
        $namespace | Register-LoomAction -Name 'one' -Type Property -ScriptBlock { 'one' }
        $namespace | Register-LoomAction -Type Property -ScriptBlock { 'any' }
    }

    It 'removes a named action, so it can be registered again' {
        $namespace | Unregister-LoomAction -Name 'one'
        Invoke-Loom -Template '{{ acme.custom:one }}' -Context $context | Should-BeString -CaseSensitive 'any'
        $namespace | Register-LoomAction -Name 'one' -Type Property -ScriptBlock { 'new' }
        Invoke-Loom -Template '{{ acme.custom:one }}' -Context $context | Should-BeString -CaseSensitive 'new'
    }

    It 'removes the wildcard action without a name' {
        $namespace | Unregister-LoomAction
        { Invoke-Loom -Template '{{ acme.custom:two }}' -Context $context } | Should-Throw -ExceptionMessage "Unknown action: 'acme.custom:two'"
        Invoke-Loom -Template '{{ acme.custom:one }}' -Context $context | Should-BeString -CaseSensitive 'one'
    }

    It 'returns the namespace only with -PassThru' {
        $namespace | Unregister-LoomAction -Name 'one' | Should-BeNull
        $namespace | Unregister-LoomAction -PassThru | Should-BeSame $namespace
    }

    It 'throws for an unknown action' {
        { $namespace | Unregister-LoomAction -Name 'nope' } | Should-Throw -ExceptionMessage "Unknown action: 'acme.custom:nope'"
    }
}

Describe 'Collections in templates' {
    BeforeEach {
        $context = New-TestContext 'date'
        $context | Get-LoomNamespace -Collection 'acme' -Name 'date' | Register-LoomAction -Name 'now' -Type Property -ScriptBlock { 'now' }
    }

    It 'can name the built-in collection' {
        Invoke-Loom -Template '{{ "a" | loom.string:upper }}{{ "b" | LOOM.str:upper }}{{ loom.core:upper("c") }}{{ loom.var:x | loom.core:default("D") }}' | Should-BeString -CaseSensitive 'ABCD'
    }

    It 'can be used in arguments, arrays and dictionaries' {
        Invoke-Loom -Template '{{ upper(acme.date:now) }}{{ [acme.date:now] | join("") }}{{ <k: acme.date:now> }}' -Context $context | Should-BeString -CaseSensitive 'NOWnow{"k":"now"}'
    }

    It 'throws for <Template>' -ForEach @(
        @{ Template = '{{ date:now }}'; Message = "Unknown namespace: 'date'. Did you mean 'acme.date'?" }
        @{ Template = '{{ loom.date:now }}'; Message = "Unknown namespace: 'date'. Did you mean 'acme.date'?" }
        @{ Template = '{{ nope:now }}'; Message = "Unknown namespace: 'nope'" }
        @{ Template = '{{ acme.nope:now }}'; Message = "Unknown namespace: 'acme.nope'" }
        @{ Template = '{{ nope.date:now }}'; Message = "Unknown collection: 'nope'" }
        @{ Template = '{{ acme.date:nope }}'; Message = "Unknown action: 'acme.date:nope'" }
        @{ Template = '{{ acme.date }}'; Message = "Unrecognised expression: 'acme.date'.*" }
        @{ Template = '{{ a.b.c:d }}'; Message = "Unrecognised expression: 'a.b.c:d'.*" }
        @{ Template = '{{ acme.:now }}'; Message = "Unrecognised expression: 'acme.:now'.*" }
    ) {
        { Invoke-Loom -Template $Template -Context $context } | Should-Throw -ExceptionMessage $Message
    }

    It 'suggests every collection with the namespace' {
        $context | Register-LoomCollection -Name 'other'
        $context | Get-LoomCollection -Name 'other' | Register-LoomNamespace -Name 'date'
        { Invoke-Loom -Template '{{ date:now }}' -Context $context } | Should-Throw -ExceptionMessage "Unknown namespace: 'date'. Did you mean 'acme.date' or 'other.date'?"
    }
}

Describe 'Register-LoomAction' {
    BeforeEach {
        $context = New-TestContext 'custom'
        $namespace = $context | Get-LoomNamespace -Collection 'acme' -Name 'custom'
    }

    Context 'Registration' {
        It 'adds a named action with its settings' {
            $sb = { 'x' }
            $argumentType = New-LoomArgumentType -Type ([int])
            $valueType = New-LoomValueType -Type ([string])
            $outputType = New-LoomOutputType -Type ([string])
            $namespace | Register-LoomAction -Name 'thing' -Type Filter -ValueType $valueType -MinArguments 1 -MaxArguments 2 -ArgumentType $argumentType -OutputType $outputType -ScriptBlock $sb

            $action = $namespace.Actions['thing']
            $action.Type | Should-BeString -CaseSensitive 'Filter'
            $action.ValueType | Should-BeSame $valueType
            $action.MinArguments | Should-Be 1
            $action.MaxArguments | Should-Be 2
            $action.ArgumentType.Length | Should-Be 1
            $action.ArgumentType[0] | Should-BeSame $argumentType
            $action.OutputType | Should-BeSame $outputType
            $action.ScriptBlock | Should-BeSame $sb
        }

        It 'takes no arguments by default' {
            $namespace | Register-LoomAction -Name 'thing' -Type Filter -ScriptBlock { 'x' }

            $action = $namespace.Actions['thing']
            $action.MinArguments | Should-Be 0
            $action.MaxArguments | Should-Be 0
            $action.ArgumentType.Length | Should-Be 0
        }

        It 'adds a wildcard action when no name is supplied' {
            $namespace | Register-LoomAction -Type Property -ScriptBlock { 'x' }
            $namespace.Actions.ContainsKey('*') | Should-BeTrue
        }

        It 'throws when the action already exists' {
            $namespace | Register-LoomAction -Name 'thing' -Type Property -ScriptBlock { 'old' }
            { $namespace | Register-LoomAction -Name 'Thing' -Type Property -ScriptBlock { 'new' } } | Should-Throw -ExceptionMessage "Action 'acme.custom:Thing' already exists."
            Invoke-Loom -Template '{{ acme.custom:thing }}' -Context $context | Should-BeString -CaseSensitive 'old'
        }

        It 'throws when a wildcard action already exists' {
            $namespace | Register-LoomAction -Type Property -ScriptBlock { 'old' }
            { $namespace | Register-LoomAction -Type Property -ScriptBlock { 'new' } } | Should-Throw -ExceptionMessage "Action 'acme.custom:`*' already exists."
        }

        It 'returns the namespace only with -PassThru' {
            $namespace | Register-LoomAction -Name 'one' -Type Property -ScriptBlock { 'x' } | Should-BeNull
            $namespace | Register-LoomAction -Name 'two' -Type Property -ScriptBlock { 'x' } -PassThru | Should-BeSame $namespace
        }

        It 'can be chained' {
            $namespace |
                Register-LoomAction -Name 'one' -Type Property -ScriptBlock { '1' } -PassThru |
                Register-LoomAction -Name 'two' -Type Property -ScriptBlock { '2' }
            Invoke-Loom -Template '{{ acme.custom:one }}{{ acme.custom:two }}' -Context $context | Should-BeString -CaseSensitive '12'
        }
    }

    Context 'Validation' {
        It 'throws for a <Type> instead of a namespace' -ForEach @(
            @{ Type = 'context' }
            @{ Type = 'collection' }
        ) {
            $table = $context
            if ($Type -eq 'collection') {
                $table = $context | Get-LoomCollection -Name 'acme'
            }

            { $table | Register-LoomAction -Name 'thing' -Type Property -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage "Expected a namespace from Get-LoomNamespace, but got a $Type."
        }

        It 'throws for the name <_>' -ForEach @('a-b', 'a.b', '1st', '_a') {
            { $namespace | Register-LoomAction -Name $_ -Type Property -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage "Invalid action name: '$_'.*"
            $namespace.Actions.Count | Should-Be 0
        }

        It 'throws for a wildcard name' {
            { $namespace | Register-LoomAction -Name '*' -Type Property -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'Invalid action name:*'
        }

        It 'throws for an unknown type' {
            { $namespace | Register-LoomAction -Name 'thing' -Type 'Nope' -ScriptBlock { 'x' } } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
        }

        It 'throws when ValueType is supplied for a <_> action' -ForEach @('Property', 'Function') {
            { $namespace | Register-LoomAction -Name 'thing' -Type $_ -ValueType (New-LoomValueType -Type ([string])) -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'ValueType can only be specified for Filter type actions.'
        }

        It 'throws for a ValueType not created with New-LoomValueType' {
            { $namespace | Register-LoomAction -Name 'thing' -Type Filter -ValueType @{ Type = [string] } -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'ValueType was not created with New-LoomValueType.'
        }

        It 'throws for an OutputType not created with New-LoomOutputType' {
            { $namespace | Register-LoomAction -Name 'thing' -Type Filter -OutputType @{ Type = [string] } -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'OutputType was not created with New-LoomOutputType.'
        }

        It 'throws for a <Parameter> created with <Wrong>' -ForEach @(
            @{ Parameter = 'ValueType'; Name = 'ValueType'; Right = 'New-LoomValueType'; Wrong = 'New-LoomArgumentType' }
            @{ Parameter = 'ValueType'; Name = 'ValueType'; Right = 'New-LoomValueType'; Wrong = 'New-LoomOutputType' }
            @{ Parameter = 'ArgumentType'; Name = 'ArgumentType entry 1'; Right = 'New-LoomArgumentType'; Wrong = 'New-LoomValueType' }
            @{ Parameter = 'ArgumentType'; Name = 'ArgumentType entry 1'; Right = 'New-LoomArgumentType'; Wrong = 'New-LoomOutputType' }
            @{ Parameter = 'OutputType'; Name = 'OutputType'; Right = 'New-LoomOutputType'; Wrong = 'New-LoomArgumentType' }
            @{ Parameter = 'OutputType'; Name = 'OutputType'; Right = 'New-LoomOutputType'; Wrong = 'New-LoomValueType' }
        ) {
            $splat = @{ $Parameter = (& $Wrong) }
            { $namespace | Register-LoomAction -Name 'thing' -Type Filter -MaxArguments 1 @splat -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage "$($Name) must be created with $($Right), but got one from $($Wrong)."
        }

        It 'throws when arguments are supplied for a Property action: <Name>' -ForEach @(
            @{ Name = 'MinArguments'; Splat = @{ MinArguments = 1; MaxArguments = 1 } }
            @{ Name = 'MaxArguments'; Splat = @{ MaxArguments = 1 } }
            @{ Name = 'ArgumentType'; Splat = @{ MaxArguments = 1; ArgumentType = 'entry' } }
        ) {
            # the module isn't loaded during discovery, so create the entry here
            if ($Splat.ArgumentType -eq 'entry') {
                $Splat.ArgumentType = New-LoomArgumentType
            }

            { $namespace | Register-LoomAction -Name 'thing' -Type Property @Splat -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'Property type actions cannot take arguments*'
        }

        It 'throws for a negative <_>' -ForEach @('MinArguments', 'MaxArguments') {
            $splat = @{ $_ = -1 }
            { $namespace | Register-LoomAction -Name 'thing' -Type Filter @splat -ScriptBlock { 'x' } } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
        }

        It 'throws when MinArguments is more than MaxArguments' {
            { $namespace | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 2 -MaxArguments 1 -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'MinArguments (2) cannot be more than MaxArguments (1).'
        }

        It 'throws when there are more ArgumentType entries than MaxArguments' {
            { $namespace | Register-LoomAction -Name 'thing' -Type Filter -ArgumentType (New-LoomArgumentType) -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'There are more ArgumentType entries (1) than MaxArguments (0).'
        }

        It 'throws for an ArgumentType entry not created with New-LoomArgumentType' {
            { $namespace | Register-LoomAction -Name 'thing' -Type Filter -MaxArguments 1 -ArgumentType @{ Type = [int] } -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'ArgumentType entry 1 was not created with New-LoomArgumentType.'
        }

        It 'throws when an argument without a default comes after one with a default' {
            $types = @((New-LoomArgumentType -Default 'a'), (New-LoomArgumentType))
            { $namespace | Register-LoomAction -Name 'thing' -Type Filter -MaxArguments 2 -ArgumentType $types -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'ArgumentType entry 2 has no default, but comes after entry 1, which has one.*'
        }

        It 'throws when MinArguments means a default would never be used' {
            { $namespace | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Default 'a') -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'MinArguments (1) means argument 1 is always supplied, so its default would never be used.'
        }
    }

    Context 'Invoking registered actions' {
        It 'invokes a Property action' {
            $namespace | Register-LoomAction -Name 'answer' -Type Property -ScriptBlock { 42 }
            Invoke-Loom -Template '{{ acme.custom:answer }}' -Context $context | Should-BeString -CaseSensitive '42'
        }

        It 'invokes an action through the namespace alias' {
            $namespace | Register-LoomAction -Name 'answer' -Type Property -ScriptBlock { 42 }
            Invoke-Loom -Template '{{ acme.custom:answer }}' -Context $context | Should-BeString -CaseSensitive '42'
        }

        It 'passes the requested name to a wildcard action as $Loom.Name' {
            $namespace | Register-LoomAction -Type Property -ScriptBlock { "name=$($Loom.Name)" }
            Invoke-Loom -Template '{{ acme.custom:anything }}' -Context $context | Should-BeString -CaseSensitive 'name=anything'
        }

        It 'passes the piped value to a Filter action as $Loom.Value' {
            $namespace | Register-LoomAction -Name 'shout' -Type Filter -ScriptBlock { "$($Loom.Value)!" }
            Invoke-Loom -Template '{{ "hi" | acme.custom:shout }}' -Context $context | Should-BeString -CaseSensitive 'hi!'
        }

        It 'uses the first argument as the value of a Filter action that is not piped' {
            $namespace | Register-LoomAction -Name 'shout' -Type Filter -ScriptBlock { "$($Loom.Value)!$($Loom.Arguments.Count)" }
            Invoke-Loom -Template '{{ acme.custom:shout("hi") }}' -Context $context | Should-BeString -CaseSensitive 'hi!0'
        }

        It 'passes evaluated arguments' {
            $namespace | Register-LoomAction -Name 'greet' -Type Filter -MinArguments 1 -MaxArguments 1 -ScriptBlock {
                "$($Loom.Arguments[0]), $($Loom.Value)!"
            }
            Invoke-Loom -Template '{{ var:name | acme.custom:greet(var:greeting | upper) }}' -Context $context -Variables @{ name = 'John'; greeting = 'hi' } | Should-BeString -CaseSensitive 'HI, John!'
        }

        It 'passes a piped value to a Function action as its first argument' {
            $namespace | Register-LoomAction -Name 'sum' -Type Function -MaxArguments ([int]::MaxValue) -ArgumentType (New-LoomArgumentType -Type ([int])) -ScriptBlock {
                $total = 0
                foreach ($arg in $Loom.Arguments) {
                    $total += $arg
                }
                $total
            }
            Invoke-Loom -Template '{{ 1 | acme.custom:sum(2, 3) }}|{{ acme.custom:sum(2, 3) }}|{{ acme.custom:sum }}' -Context $context | Should-BeString -CaseSensitive '6|5|0'
        }

        It 'passes the action name as $Loom.Action' {
            $namespace | Register-LoomAction -Name 'name' -Type Filter -ScriptBlock { $Loom.Action }
            Invoke-Loom -Template '{{ "x" | acme.custom:name }}' -Context $context | Should-BeString -CaseSensitive 'acme.custom:name'
        }

        It 'passes a collection argument as one argument' {
            $namespace | Register-LoomAction -Name 'count' -Type Function -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([array])) -ScriptBlock {
                "$($Loom.Arguments.Count):$($Loom.Arguments[0].Count)"
            }
            Invoke-Loom -Template '{{ acme.custom:count([1, 2, 3]) }}|{{ acme.custom:count(["a"]) }}' -Context $context | Should-BeString -CaseSensitive '1:3|1:1'
        }

        It 'throws for the wrong number of arguments: <Template>' -ForEach @(
            @{ Min = 0; Max = 0; Template = '{{ "x" | acme.custom:thing(1) }}'; Message = "The 'acme.custom:thing' action requires no arguments, but got 1." }
            @{ Min = 1; Max = 1; Template = '{{ "x" | acme.custom:thing }}'; Message = "The 'acme.custom:thing' action requires exactly 1 argument, but got 0." }
            @{ Min = 2; Max = 2; Template = '{{ "x" | acme.custom:thing(1) }}'; Message = "The 'acme.custom:thing' action requires exactly 2 arguments, but got 1." }
            @{ Min = 1; Max = [int]::MaxValue; Template = '{{ "x" | acme.custom:thing }}'; Message = "The 'acme.custom:thing' action requires at least 1 argument, but got 0." }
            @{ Min = 2; Max = [int]::MaxValue; Template = '{{ "x" | acme.custom:thing(1) }}'; Message = "The 'acme.custom:thing' action requires at least 2 arguments, but got 1." }
            @{ Min = 0; Max = 1; Template = '{{ "x" | acme.custom:thing(1, 2) }}'; Message = "The 'acme.custom:thing' action requires at most 1 argument, but got 2." }
            @{ Min = 0; Max = 2; Template = '{{ "x" | acme.custom:thing(1, 2, 3) }}'; Message = "The 'acme.custom:thing' action requires at most 2 arguments, but got 3." }
            @{ Min = 1; Max = 2; Template = '{{ "x" | acme.custom:thing(1, 2, 3) }}'; Message = "The 'acme.custom:thing' action requires 1 to 2 arguments, but got 3." }
        ) {
            $namespace | Register-LoomAction -Name 'thing' -Type Filter -MinArguments $Min -MaxArguments $Max -ScriptBlock { 'x' }
            { Invoke-Loom -Template $Template -Context $context } | Should-Throw -ExceptionMessage $Message
        }

        It 'checks the number of arguments before evaluating any' {
            $namespace | Register-LoomAction -Name 'thing' -Type Filter -ScriptBlock { 'x' }
            { Invoke-Loom -Template '{{ "x" | acme.custom:thing(nope:fail) }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:thing' action requires no arguments, but got 1."
        }

        It 'throws for an argument of the wrong type' {
            $namespace | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 2 -MaxArguments 2 -ArgumentType @(
                New-LoomArgumentType -Type ([string])
                New-LoomArgumentType -Type ([int])
            ) -ScriptBlock { 'x' }
            { Invoke-Loom -Template '{{ "x" | acme.custom:thing("a", "b") }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:thing' action argument 2 must be ``[int``], but got ``[string``]."
        }

        It 'accepts any one of several types' {
            $namespace | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([int]), ([double])) -ScriptBlock { $Loom.Arguments[0] }
            Invoke-Loom -Template '{{ "x" | acme.custom:thing(1) }}|{{ "x" | acme.custom:thing(1.5) }}' -Context $context | Should-BeString -CaseSensitive '1|1.5'
            { Invoke-Loom -Template '{{ "x" | acme.custom:thing("1") }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:thing' action argument 1 must be ``[int``] or ``[double``], but got ``[string``]."
        }

        It 'throws for a null argument, unless it allows null' {
            $namespace | Register-LoomAction -Name 'strict' -Type Filter -MinArguments 1 -MaxArguments 1 -ScriptBlock { 'x' }
            $namespace | Register-LoomAction -Name 'loose' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -AllowNull) -ScriptBlock { $null -eq $Loom.Arguments[0] }

            { Invoke-Loom -Template '{{ "x" | acme.custom:strict(null) }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:strict' action argument 1 can't be null."
            Invoke-Loom -Template '{{ "x" | acme.custom:loose(null) }}' -Context $context | Should-BeString -CaseSensitive 'True'
        }

        It 'applies the last ArgumentType entry to any arguments after it' {
            $namespace | Register-LoomAction -Name 'thing' -Type Filter -MaxArguments ([int]::MaxValue) -ArgumentType @(
                New-LoomArgumentType -Type ([string])
                New-LoomArgumentType -Type ([int])
            ) -ScriptBlock { $Loom.Arguments -join ',' }

            Invoke-Loom -Template '{{ "x" | acme.custom:thing("a", 1, 2, 3) }}' -Context $context | Should-BeString -CaseSensitive 'a,1,2,3'
            { Invoke-Loom -Template '{{ "x" | acme.custom:thing("a", 1, 2, "b") }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:thing' action argument 4 must be ``[int``], but got ``[string``]."
        }

        It 'adds the defaults of arguments that are not supplied' {
            $namespace | Register-LoomAction -Name 'say' -Type Filter -MinArguments 1 -MaxArguments 3 -ArgumentType @(
                New-LoomArgumentType -Type ([string])
                New-LoomArgumentType -Type ([string]) -Default '!'
                New-LoomArgumentType -Type ([int]) -Default 1
            ) -ScriptBlock { "$($Loom.Arguments.Count):$($Loom.Arguments[0]), $($Loom.Value)$($Loom.Arguments[1] * $Loom.Arguments[2])" }

            Invoke-Loom -Template '{{ "John" | acme.custom:say("Hi") }}' -Context $context | Should-BeString -CaseSensitive '3:Hi, John!'
            Invoke-Loom -Template '{{ "John" | acme.custom:say("Hi", "?") }}' -Context $context | Should-BeString -CaseSensitive '3:Hi, John?'
            Invoke-Loom -Template '{{ "John" | acme.custom:say("Hi", "?", 3) }}' -Context $context | Should-BeString -CaseSensitive '3:Hi, John???'
        }

        It 'leaves lazy arguments unevaluated, for Invoke-LoomArgument' {
            $namespace | Register-LoomAction -Name 'twice' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
                $Loom.Arguments[0].ContainsKey('Ast')
                $Loom.Metadata.Value = 'a'
                Invoke-LoomArgument -Loom $Loom -Index 0
                $Loom.Metadata.Value = 'b'
                Invoke-LoomArgument -Loom $Loom -Index 0
            }

            Invoke-Loom -Template '{{ "x" | acme.custom:twice(each:value | upper) | join(",") }}' -Context $context | Should-BeString -CaseSensitive 'True,A,B'
        }

        It 'does not evaluate a lazy argument that is not used' {
            $namespace | Register-LoomAction -Name 'first' -Type Filter -MinArguments 2 -MaxArguments 2 -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
                Invoke-LoomArgument -Loom $Loom -Index 0
            }

            Invoke-Loom -Template '{{ "x" | acme.custom:first("a", nope:fail) }}' -Context $context | Should-BeString -CaseSensitive 'a'
        }

        It 'passes a piped value to a lazy first argument of a Function action' {
            $namespace | Register-LoomAction -Name 'echo' -Type Function -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
                return , (Invoke-LoomArgument -Loom $Loom -Index 0)
            }

            Invoke-Loom -Template '{{ [1, 2] | acme.custom:echo | length }}' -Context $context | Should-BeString -CaseSensitive '2'
        }

        It 'throws when a Filter action is piped a value that is not its ValueType' {
            $namespace | Register-LoomAction -Name 'shout' -Type Filter -ValueType (New-LoomValueType -Type ([string])) -ScriptBlock { "$($Loom.Value)!" }
            { Invoke-Loom -Template '{{ 5 | acme.custom:shout }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:shout' action value must be ``[string``], but got ``[int``]."
            { Invoke-Loom -Template '{{ acme.custom:shout(5) }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:shout' action value must be ``[string``], but got ``[int``]."
        }

        It 'accepts a value of any one of several types' {
            $namespace | Register-LoomAction -Name 'half' -Type Filter -ValueType (New-LoomValueType -Type ([int]), ([double])) -ScriptBlock { $Loom.Value / 2 }
            Invoke-Loom -Template '{{ 5 | acme.custom:half }}|{{ 5.0 | acme.custom:half }}' -Context $context | Should-BeString -CaseSensitive '2.5|2.5'
            { Invoke-Loom -Template '{{ "5" | acme.custom:half }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:half' action value must be ``[int``] or ``[double``], but got ``[string``]."
        }

        It 'throws for a null value, unless it allows null' {
            $namespace | Register-LoomAction -Name 'strict' -Type Filter -ValueType (New-LoomValueType -Type ([string])) -ScriptBlock { 'x' }
            $namespace | Register-LoomAction -Name 'loose' -Type Filter -ValueType (New-LoomValueType -Type ([string]) -AllowNull) -ScriptBlock { $null -eq $Loom.Value }

            { Invoke-Loom -Template '{{ null | acme.custom:strict }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:strict' action value can't be null."
            Invoke-Loom -Template '{{ null | acme.custom:loose }}' -Context $context | Should-BeString -CaseSensitive 'True'
        }

        It 'allows a null value without a ValueType' {
            $namespace | Register-LoomAction -Name 'any' -Type Filter -ScriptBlock { $null -eq $Loom.Value }
            Invoke-Loom -Template '{{ null | acme.custom:any }}' -Context $context | Should-BeString -CaseSensitive 'True'
        }

        It 'uses the ValueType default only when there is no value at all' {
            $namespace | Register-LoomAction -Name 'greet' -Type Filter -MaxArguments 1 -ValueType (New-LoomValueType -Type ([string]) -Default 'World') -ScriptBlock { "Hello, $($Loom.Value)!" }

            Invoke-Loom -Template '{{ acme.custom:greet }}|{{ "John" | acme.custom:greet }}|{{ acme.custom:greet("Jane") }}' -Context $context | Should-BeString -CaseSensitive 'Hello, World!|Hello, John!|Hello, Jane!'
            { Invoke-Loom -Template '{{ null | acme.custom:greet }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:greet' action value can't be null."
        }

        It 'keeps a single-item collection returned with the comma operator' {
            $namespace | Register-LoomAction -Name 'wrap' -Type Filter -ScriptBlock { return , @($Loom.Value) }
            Invoke-Loom -Template '{{ "a" | acme.custom:wrap | is:array }}' -Context $context | Should-BeString -CaseSensitive 'True'
        }

        It 'checks the output of a <_> action' -ForEach @('Property', 'Function', 'Filter') {
            $namespace | Register-LoomAction -Name 'good' -Type $_ -OutputType (New-LoomOutputType -Type ([int])) -ScriptBlock { 5 }
            $namespace | Register-LoomAction -Name 'bad' -Type $_ -OutputType (New-LoomOutputType -Type ([int])) -ScriptBlock { '5' }

            Invoke-Loom -Template '{{ acme.custom:good }}' -Context $context | Should-BeString -CaseSensitive '5'
            { Invoke-Loom -Template '{{ acme.custom:bad }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:bad' action output must be ``[int``], but got ``[string``]."
        }

        It 'checks the output of a wildcard action, naming the action used' {
            $namespace | Register-LoomAction -Type Property -OutputType (New-LoomOutputType -Type ([int])) -ScriptBlock { 'x' }
            { Invoke-Loom -Template '{{ acme.custom:port }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:port' action output must be ``[int``], but got ``[string``]."
        }

        It 'accepts output of any one of several types' {
            $namespace | Register-LoomAction -Name 'echo' -Type Filter -OutputType (New-LoomOutputType -Type ([int]), ([double])) -ScriptBlock { $Loom.Value }
            Invoke-Loom -Template '{{ 5 | acme.custom:echo }}|{{ 5.5 | acme.custom:echo }}' -Context $context | Should-BeString -CaseSensitive '5|5.5'
            { Invoke-Loom -Template '{{ "5" | acme.custom:echo }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:echo' action output must be ``[int``] or ``[double``], but got ``[string``]."
        }

        It 'throws for null output, or none, unless it allows null' {
            $namespace | Register-LoomAction -Name 'strict' -Type Filter -OutputType (New-LoomOutputType) -ScriptBlock { $null }
            $namespace | Register-LoomAction -Name 'nothing' -Type Filter -OutputType (New-LoomOutputType -Type ([string])) -ScriptBlock {}
            $namespace | Register-LoomAction -Name 'loose' -Type Filter -OutputType (New-LoomOutputType -Type ([string]) -AllowNull) -ScriptBlock {}

            { Invoke-Loom -Template '{{ acme.custom:strict }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:strict' action output can't be null."
            { Invoke-Loom -Template '{{ acme.custom:nothing }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:nothing' action output can't be null."
            Invoke-Loom -Template '{{ acme.custom:loose | isnull }}' -Context $context | Should-BeString -CaseSensitive 'True'
        }

        It 'throws, with a hint, for an array that was unrolled' {
            $hint = 'To return an array, use "return , $array", so that it isn''t unrolled.'
            $arrayType = New-LoomOutputType -Type ([array])
            $namespace | Register-LoomAction -Name 'one' -Type Filter -OutputType $arrayType -ScriptBlock { return @(1) }
            $namespace | Register-LoomAction -Name 'none' -Type Filter -OutputType $arrayType -ScriptBlock { return @() }
            $namespace | Register-LoomAction -Name 'kept' -Type Filter -OutputType $arrayType -ScriptBlock { return , @(1) }
            $namespace | Register-LoomAction -Name 'empty' -Type Filter -OutputType $arrayType -ScriptBlock { return , @() }

            { Invoke-Loom -Template '{{ acme.custom:one }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:one' action output must be ``[array``], but got ``[int``]. $($hint)"
            { Invoke-Loom -Template '{{ acme.custom:none }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:none' action output can't be null. $($hint)"
            Invoke-Loom -Template '{{ acme.custom:kept | length }}{{ acme.custom:empty | length }}' -Context $context | Should-BeString -CaseSensitive '10'
        }

        It 'catches other output from the script block' {
            $namespace | Register-LoomAction -Name 'stray' -Type Filter -OutputType (New-LoomOutputType -Type ([string])) -ScriptBlock {
                $list = [System.Collections.ArrayList]::new()
                $list.Add('x')
                return 'hi'
            }

            { Invoke-Loom -Template '{{ acme.custom:stray }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:stray' action output must be ``[string``], but got ``[array``]."
        }

        It 'does not check the output of an action that leaves a loop' {
            $strict = New-LoomOutputType -Type ([string])
            $namespace | Register-LoomAction -Name 'leave' -Type Function -OutputType $strict -ScriptBlock { Exit-LoomLoop -Loom $Loom }
            $namespace | Register-LoomAction -Name 'lazy' -Type Function -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy) -OutputType $strict -ScriptBlock { Invoke-LoomArgument -Loom $Loom -Index 0 }

            Invoke-Loom -Template '{{ [1, 2] | foreach(acme.custom:leave) | length }}' -Context $context | Should-BeString -CaseSensitive '0'
            Invoke-Loom -Template '{{ [1, 2] | foreach(acme.custom:lazy(break())) | length }}' -Context $context | Should-BeString -CaseSensitive '0'
            Invoke-Loom -Template '{{ @foreach [1, 2] }}a{{ acme.custom:leave }}b{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'a'
        }

        It 'allows any output without an OutputType' {
            $namespace | Register-LoomAction -Name 'any' -Type Filter -ScriptBlock { $Loom.Value }
            Invoke-Loom -Template '{{ null | acme.custom:any | isnull }}{{ 5 | acme.custom:any }}' -Context $context | Should-BeString -CaseSensitive 'True5'
        }

        It 'throws the error thrown by an action' {
            $namespace | Register-LoomAction -Name 'fail' -Type Property -ScriptBlock { throw 'Custom action failed.' }
            { Invoke-Loom -Template '{{ acme.custom:fail }}' -Context $context } | Should-Throw -ExceptionMessage 'Custom action failed.'
        }
    }
}

Describe 'Extending' {
    BeforeAll {
        # adds actions that return their full name, such as "v2.string:upper"
        function Add-TestAction($Context, $Collection, $Namespace, [string[]]$Name) {
            foreach ($n in $Name) {
                $Context | Get-LoomNamespace -Collection $Collection -Name $Namespace | Register-LoomAction -Name $n -Type Filter -ScriptBlock { $Loom.Action }
            }
        }
    }

    Context 'A collection' {
        BeforeEach {
            $context = New-LoomContext -DefaultCollection 'v2' -Variables @{ name = 'john' }
            $context | Register-LoomCollection -Name 'v2' -Extends 'loom'
            $context | Get-LoomCollection -Name 'v2' | Register-LoomNamespace -Name 'string'
            Add-TestAction -Context $context -Collection 'v2' -Namespace 'string' -Name 'upper'
        }

        It 'uses its own actions first, and the extended ones for the rest' {
            Invoke-Loom -Template '{{ "a" | string:upper }},{{ "B" | string:lower }},{{ int:add(1, 2) }}' -Context $context | Should-BeString -CaseSensitive 'v2.string:upper,b,3'
        }

        It 'can still name the extended collection' {
            Invoke-Loom -Template '{{ "a" | loom.string:upper }}' -Context $context | Should-BeString -CaseSensitive 'A'
        }

        It "uses its own action through the extended collection's alias" {
            Invoke-Loom -Template '{{ "a" | str:upper }},{{ "B" | str:lower }}' -Context $context | Should-BeString -CaseSensitive 'v2.string:upper,b'
        }

        It 'works without being the default' {
            Invoke-Loom -Template '{{ "a" | v2.string:upper }},{{ "B" | v2.string:lower }},{{ "a" | string:upper }}' -Context $context -DefaultCollection 'loom' | Should-BeString -CaseSensitive 'v2.string:upper,b,A'
        }

        It 'keeps statements, loops, variables and missing variables working' {
            Invoke-Loom -Template '{{ @foreach [1, 2] }}{{ each:value }}{{ @end }}{{ var:name }}{{ var:missing | default("x") }}{{ coalesce(var:a, v:b, "y") }}{{ hasvar("name") }}' -Context $context | Should-BeString -CaseSensitive '12johnxyTrue'
        }

        It "keeps the built-in actions' own routing" {
            Invoke-Loom -Template '{{ "a" | upper }}' -Context $context | Should-BeString -CaseSensitive 'A'
        }

        It 'can replace a core action' {
            $context | Get-LoomCollection -Name 'v2' | Register-LoomNamespace -Name 'core'
            Add-TestAction -Context $context -Collection 'v2' -Namespace 'core' -Name 'upper', 'default'
            Invoke-Loom -Template '{{ "a" | upper }},{{ "B" | lower }}' -Context $context | Should-BeString -CaseSensitive 'v2.core:upper,b'
            { Invoke-Loom -Template '{{ var:missing | default }}' -Context $context } | Should-Throw -ExceptionMessage "Variable 'missing' doesn't exist.*"
        }

        It 'can extend a collection that extends another' {
            $context | Register-LoomCollection -Name 'v3' -Extends 'v2'
            $context | Get-LoomCollection -Name 'v3' | Register-LoomNamespace -Name 'string'
            Add-TestAction -Context $context -Collection 'v3' -Namespace 'string' -Name 'trim'
            Invoke-Loom -Template '{{ "a" | string:trim }},{{ "a" | str:upper }},{{ "B" | string:lower }}' -Context $context -DefaultCollection 'v3' | Should-BeString -CaseSensitive 'v3.string:trim,v2.string:upper,b'
        }

        It 'lets a wildcard action handle every name' {
            $context | Get-LoomCollection -Name 'v2' | Register-LoomNamespace -Name 'int'
            $context | Get-LoomNamespace -Collection 'v2' -Name 'int' | Register-LoomAction -Type Property -ScriptBlock { "any $($Loom.Name)" }
            Invoke-Loom -Template '{{ int:add }}' -Context $context | Should-BeString -CaseSensitive 'any add'
        }

        It 'throws for an unknown name: <Template>' -ForEach @(
            @{ Template = '{{ string:nope }}'; Message = "Unknown action: 'v2.string:nope'" }
            @{ Template = '{{ int:nope }}'; Message = "Unknown action: 'int:nope'" }
            @{ Template = '{{ nope:x }}'; Message = "Unknown namespace: 'v2.nope'" }
        ) {
            { Invoke-Loom -Template $Template -Context $context } | Should-Throw -ExceptionMessage $Message
        }

        It 'throws for an unknown collection to extend, without registering it' {
            { $context | Register-LoomCollection -Name 'v3' -Extends 'nope' } | Should-Throw -ExceptionMessage "Unknown collection: 'nope'"
            $context.Collections.ContainsKey('v3') | Should-BeFalse
        }

        It "can't be removed while it's extended" {
            $context | Register-LoomCollection -Name 'v3' -Extends 'V2'
            { $context | Unregister-LoomCollection -Name 'V2' } | Should-Throw -ExceptionMessage "Collection 'v2' can't be removed, because it's extended by 'v3'."
            $context | Unregister-LoomCollection -Name 'v3'
            $context | Unregister-LoomCollection -Name 'v2'
            $context.Collections.Count | Should-Be 0
        }
    }

    Context 'A namespace' {
        BeforeEach {
            $context = New-TestContext
            $collection = $context | Get-LoomCollection -Name 'acme'
            $collection | Register-LoomNamespace -Name 'text' -Alias 'txt' -Extends 'string'
            Add-TestAction -Context $context -Collection 'acme' -Namespace 'text' -Name 'upper'
        }

        It 'uses its own actions first, and the extended ones for the rest' {
            Invoke-Loom -Template '{{ "a" | acme.text:upper }},{{ "B" | acme.text:lower }},{{ "B" | acme.txt:lower }}' -Context $context | Should-BeString -CaseSensitive 'acme.text:upper,b,b'
        }

        It 'can extend a built-in alias, or a custom namespace' {
            $collection | Register-LoomNamespace -Name 'one' -Extends 'str'
            $collection | Register-LoomNamespace -Name 'two' -Extends 'acme.txt'
            $collection.Namespaces['one'].Extends | Should-BeString -CaseSensitive 'string'
            $collection.Namespaces['two'].Extends | Should-BeString -CaseSensitive 'acme.text'
            Invoke-Loom -Template '{{ "B" | acme.one:lower }},{{ "a" | acme.two:upper }},{{ "B" | acme.two:lower }}' -Context $context | Should-BeString -CaseSensitive 'b,acme.text:upper,b'
        }

        It 'can extend variables' {
            $collection | Register-LoomNamespace -Name 'data' -Extends 'var'
            Invoke-Loom -Template '{{ acme.data:a }}{{ acme.data:b | default("x") }}' -Context $context -Variables @{ a = 1 } | Should-BeString -CaseSensitive '1x'
            { Invoke-Loom -Template '{{ acme.data:b }}' -Context $context } | Should-Throw -ExceptionMessage "Variable 'b' doesn't exist.*"
        }

        It 'looks in its own, then the namespace it extends, then the one its collection extends' {
            $collection | Register-LoomNamespace -Name 'other'
            Add-TestAction -Context $context -Collection 'acme' -Namespace 'other' -Name 'trim', 'upper'
            $context | Register-LoomCollection -Name 'v2' -Extends 'loom'
            $context | Get-LoomCollection -Name 'v2' | Register-LoomNamespace -Name 'string' -Extends 'acme.other'
            Add-TestAction -Context $context -Collection 'v2' -Namespace 'string' -Name 'upper'
            Invoke-Loom -Template '{{ "a" | v2.string:upper }},{{ "a" | v2.string:trim }},{{ "B" | v2.string:lower }}' -Context $context | Should-BeString -CaseSensitive 'v2.string:upper,acme.other:trim,b'
        }

        It 'stops when namespaces extend each other through their collections' {
            $context | Register-LoomCollection -Name 'one'
            $context | Register-LoomCollection -Name 'two' -Extends 'one'
            $context | Get-LoomCollection -Name 'two' | Register-LoomNamespace -Name 'x'
            $context | Get-LoomCollection -Name 'one' | Register-LoomNamespace -Name 'x' -Extends 'two.x'
            { Invoke-Loom -Template '{{ two.x:nope }}' -Context $context } | Should-Throw -ExceptionMessage "Unknown action: 'two.x:nope'"
        }

        It 'throws for an unknown namespace to extend: <Extends>' -ForEach @(
            @{ Extends = 'nope'; Message = "Unknown namespace: 'nope'" }
            @{ Extends = 'text'; Message = "Unknown namespace: 'text'. Did you mean 'acme.text'?" }
            @{ Extends = 'acme.new'; Message = "Unknown namespace: 'acme.new'" }
            @{ Extends = 'nope.text'; Message = "Unknown collection: 'nope'" }
        ) {
            { $collection | Register-LoomNamespace -Name 'new' -Extends $Extends } | Should-Throw -ExceptionMessage $Message
            $collection.Namespaces.ContainsKey('new') | Should-BeFalse
        }

        It "can't be removed while it's extended, and neither can its collection" {
            $context | Register-LoomCollection -Name 'other'
            $context | Get-LoomCollection -Name 'other' | Register-LoomNamespace -Name 'more' -Extends 'acme.text'
            { $collection | Unregister-LoomNamespace -Name 'TEXT' } | Should-Throw -ExceptionMessage "Namespace 'acme.text' can't be removed, because it's extended by 'other.more'."
            { $context | Unregister-LoomCollection -Name 'acme' } | Should-Throw -ExceptionMessage "Collection 'acme' can't be removed, because it's extended by 'other.more'."
            $context | Get-LoomCollection -Name 'other' | Unregister-LoomNamespace -Name 'more'
            $context | Unregister-LoomCollection -Name 'acme'
        }

        It "doesn't stop a collection being removed when it only extends itself" {
            $collection | Register-LoomNamespace -Name 'more' -Extends 'acme.text'
            $context | Unregister-LoomCollection -Name 'acme'
            $context.Collections.ContainsKey('acme') | Should-BeFalse
        }
    }

    Context 'Access rules' {
        BeforeEach {
            $context = New-LoomContext -DefaultCollection 'v2'
            $context | Register-LoomCollection -Name 'v2' -Extends 'loom'
            $context | Get-LoomCollection -Name 'v2' | Register-LoomNamespace -Name 'string'
            Add-TestAction -Context $context -Collection 'v2' -Namespace 'string' -Name 'upper'
        }

        It 'check the namespace that holds the action' {
            $context | Deny-LoomNamespace -Namespace 'string'
            Invoke-Loom -Template '{{ "a" | string:upper }}' -Context $context | Should-BeString -CaseSensitive 'v2.string:upper'
            { Invoke-Loom -Template '{{ "a" | string:lower }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'string:lower' is not allowed."
        }

        It "can't be bypassed by extending: <Template>" -ForEach @(
            @{ Template = '{{ env:PATH }}' }
            @{ Template = '{{ v2.env:PATH }}' }
            @{ Template = '{{ v2.settings:PATH }}' }
        ) {
            $context | Get-LoomCollection -Name 'v2' | Register-LoomNamespace -Name 'settings' -Extends 'env'
            $context | Deny-LoomNamespace -Namespace 'env'
            { Invoke-Loom -Template $Template -Context $context } | Should-Throw -ExceptionMessage "Access to 'env:PATH' is not allowed."
        }

        It 'block a variable, even with a fallback' {
            $context | Deny-LoomAction -Namespace 'var' -Name 'secret'
            { Invoke-Loom -Template '{{ var:secret | default("x") }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'var:secret' is not allowed."
        }

        It 'use loom by default, whatever the default collection is' {
            $context | Deny-LoomAction -Namespace 'string' -Name 'upper'
            $context.Access.Actions.ContainsKey('string') | Should-BeTrue
            Invoke-Loom -Template '{{ "a" | string:upper }}' -Context $context | Should-BeString -CaseSensitive 'v2.string:upper'
        }

        It 'need each collection to be approved' {
            $context | Approve-LoomCollection -Name 'v2'
            Invoke-Loom -Template '{{ "a" | string:upper }}' -Context $context | Should-BeString -CaseSensitive 'v2.string:upper'
            { Invoke-Loom -Template '{{ "a" | string:lower }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'string:lower' is not allowed."
        }
    }
}

Describe 'DefaultCollection' {
    BeforeEach {
        $context = New-TestContext 'date'
        $context | Get-LoomNamespace -Collection 'acme' -Name 'date' | Register-LoomAction -Name 'now' -Type Property -ScriptBlock { 'now' }
    }

    It 'is used for a namespace without a collection' {
        Invoke-Loom -Template '{{ date:now }},{{ "a" | loom.string:upper }}' -Context $context -DefaultCollection 'acme' | Should-BeString -CaseSensitive 'now,A'
    }

    It 'is used with the default namespace' {
        Invoke-Loom -Template '{{ now }}' -Context $context -DefaultCollection 'acme' -DefaultNamespace 'date' | Should-BeString -CaseSensitive 'now'
    }

    It "doesn't fall back to the built-in actions, but suggests them" {
        { Invoke-Loom -Template '{{ "a" | string:upper }}' -Context $context -DefaultCollection 'acme' } | Should-Throw -ExceptionMessage "Unknown namespace: 'acme.string'. Did you mean 'loom.string'?"
        { Invoke-Loom -Template '{{ "a" | upper }}' -Context $context -DefaultCollection 'acme' } | Should-Throw -ExceptionMessage "Unknown namespace: 'acme.core'. Did you mean 'loom.core'?"
    }

    It 'applies to the context, unless overridden for one call' {
        $context.Defaults.Collection = 'acme'
        Invoke-Loom -Template '{{ date:now }}' -Context $context | Should-BeString -CaseSensitive 'now'
        Invoke-Loom -Template '{{ "a" | upper }}' -Context $context -DefaultCollection 'loom' | Should-BeString -CaseSensitive 'A'
        $context.Defaults.Collection | Should-BeString -CaseSensitive 'acme'
    }

    It 'is loom for a context without the setting' {
        $context.Defaults.Remove('Collection')
        Invoke-Loom -Template '{{ "a" | upper }}' -Context $context | Should-BeString -CaseSensitive 'A'
    }

    It 'throws for an unknown collection' {
        { Invoke-Loom -Template '{{ date:now }}' -DefaultCollection 'nope' } | Should-Throw -ExceptionMessage "Unknown collection: 'nope'"
    }

    It 'throws for an empty name' {
        { Invoke-Loom -Template 'x' -DefaultCollection '' } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
        { New-LoomContext -DefaultCollection '' } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
    }

    It 'is set on a new context' {
        (New-LoomContext).Defaults.Collection | Should-BeString -CaseSensitive 'loom'
        (New-LoomContext -DefaultCollection 'acme').Defaults.Collection | Should-BeString -CaseSensitive 'acme'
    }
}
