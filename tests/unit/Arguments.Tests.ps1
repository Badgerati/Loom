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

Describe 'New-LoomValueType' {
    It 'allows any type, not null, with no default, by default' {
        $valueType = New-LoomValueType
        $valueType.Type.Length | Should-Be 0
        $valueType.AllowNull | Should-BeFalse
        $valueType.HasDefault | Should-BeFalse
    }

    It 'sets the types, null, and default' {
        $valueType = New-LoomValueType -Type ([int]), ([double]) -AllowNull -Default $null
        Should-BeCollection -Actual $valueType.Type -Expected @([int], [double])
        $valueType.AllowNull | Should-BeTrue
        $valueType.HasDefault | Should-BeTrue
    }

    It 'throws for a default of the wrong type' {
        { New-LoomValueType -Type ([int]) -Default 'a' } | Should-Throw -ExceptionMessage 'The default value must be `[int`], but got `[string`].'
    }

    It 'has no Lazy option' {
        (Get-Command New-LoomValueType).Parameters.ContainsKey('Lazy') | Should-BeFalse
    }
}

Describe 'New-LoomOutputType' {
    It 'allows any type, not null, by default' {
        $outputType = New-LoomOutputType
        $outputType.Type.Length | Should-Be 0
        $outputType.AllowNull | Should-BeFalse
    }

    It 'sets the types and null' {
        $outputType = New-LoomOutputType -Type ([int]), ([double]) -AllowNull
        Should-BeCollection -Actual $outputType.Type -Expected @([int], [double])
        $outputType.AllowNull | Should-BeTrue
    }

    It 'has no <_> option' -ForEach @('Default', 'Lazy') {
        (Get-Command New-LoomOutputType).Parameters.ContainsKey($_) | Should-BeFalse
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

        Invoke-Loom -Template '{{ "x" | acme.custom:thing(var:name | string:upper) }}' -Context $context -Variables @{ name = 'john' } | Should-BeString -CaseSensitive 'JOHN'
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

    It 'evaluates a lazy argument with variables of its own: <Name>' -ForEach @(
        @{ Name = 'an action'; Template = '{{ "x" | acme.custom:thing(var:item) }}{{ var:item }}' }
        @{ Name = 'a statement'; Template = '{{ @acme.with var:item }}{{ @end }}{{ var:item }}' }
    ) {
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
            Invoke-LoomArgument -Loom $Loom -Index 0 -Variables @{ item = 'inner ' }
        }

        $context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'with' -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
            Invoke-LoomArgument -Loom $Loom -Index 0 -Variables @{ item = 'inner ' }
        }

        Invoke-Loom -Template $Template -Context $context -Variables @{ item = 'outer' } | Should-BeString -CaseSensitive 'inner outer'
    }

    It 'throws for an invalid variable name in Variables' {
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
            Invoke-LoomArgument -Loom $Loom -Index 0 -Variables @{ 'bad-name' = 1 }
        }

        { Invoke-Loom -Template '{{ "x" | acme.custom:thing(1) }}' -Context $context } | Should-Throw -ExceptionMessage "Invalid variable name: 'bad-name'. Names can only have letters, digits and '_'."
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

        Invoke-Loom -Template '{{ "x" | acme.custom:thing("a" | string:upper) }}' -Context $context | Should-BeString -CaseSensitive 'A'
    }

    It 'returns null for an argument that is not supplied' {
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'thing' -Type Filter -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
            $null -eq (Invoke-LoomArgument -Loom $Loom -Index 0)
        }

        Invoke-Loom -Template '{{ "x" | acme.custom:thing }}' -Context $context | Should-BeString -CaseSensitive 'true'
    }

    It 'keeps a single-item collection' {
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
            return , (Invoke-LoomArgument -Loom $Loom -Index 0)
        }

        Invoke-Loom -Template '{{ "x" | acme.custom:thing(["a"]) | is:array }}' -Context $context | Should-BeString -CaseSensitive 'true'
    }

    It 'evaluates in a new scope with -NewScope' {
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy -AllowNull) -ScriptBlock {
            Invoke-LoomArgument -Loom $Loom -Index 0 -NewScope
        }

        Invoke-Loom -Template '{{ "x" | acme.custom:thing("a" | var("y")); hasvar("y") }}' -Context $context | Should-BeString -CaseSensitive 'false'
        Invoke-Loom -Template '{{ "x" | acme.custom:thing("a" | var("y")); var:y }}' -Context $context -Variables @{ y = 'old' } | Should-BeString -CaseSensitive 'a'
    }

    It 'evaluates in the current scope without -NewScope' {
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy -AllowNull) -ScriptBlock {
            Invoke-LoomArgument -Loom $Loom -Index 0
        }

        Invoke-Loom -Template '{{ "x" | acme.custom:thing("a" | var("y")); var:y }}' -Context $context | Should-BeString -CaseSensitive 'a'
    }

    Context 'Break and continue' {
        BeforeEach {
            $namespace = $context | Get-LoomNamespace -Collection 'acme' -Name 'custom'
            $lazy = New-LoomArgumentType -Lazy

            # a loop of its own
            $namespace | Register-LoomAction -Name 'times' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType $lazy -ScriptBlock {
                $Loom.Metadata = $Loom.Metadata.Clone()
                $results = for ($i = 0; $i -lt $Loom.Value; $i++) {
                    $Loom.Metadata.Index = $i
                    $result = Invoke-LoomArgument -Loom $Loom -Index 0 -NewScope -Loop
                    if ($Loom.Break) { break }
                    if ($Loom.Continue) { continue }
                    $result
                }

                return , @($results)
            }
        }

        It 'ends the action when a lazy argument breaks' {
            $namespace | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType $lazy -ScriptBlock {
                $text = Invoke-LoomArgument -Loom $Loom -Index 0
                throw "not reached: $($text.Trim())"
            }

            Invoke-Loom -Template '{{ @foreach [1, 2] }}a{{ "x" | acme.custom:thing(break()) }}b{{ @end }}c' -Context $context | Should-BeString -CaseSensitive 'ac'
            Invoke-Loom -Template '{{ [1, 2] | foreach("x" | acme.custom:thing(break())) | array:length }}' -Context $context | Should-BeString -CaseSensitive '0'
        }

        It 'still breaks when the action catches the stop' {
            $namespace | Register-LoomAction -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType $lazy -ScriptBlock {
                try { Invoke-LoomArgument -Loom $Loom -Index 0 } catch { 'caught' }
            }

            Invoke-Loom -Template '{{ @foreach [1, 2] }}a{{ "x" | acme.custom:thing(break()) }}b{{ @end }}c' -Context $context | Should-BeString -CaseSensitive 'ac'
        }

        It 'applies to the action with -Loop' {
            Invoke-Loom -Template '{{ 5 | acme.custom:times(each:index | eq(2) | break(each:index)) | array:join(",") }}' -Context $context | Should-BeString -CaseSensitive '0,1'
            Invoke-Loom -Template '{{ 4 | acme.custom:times(each:index | eq(2) | continue(each:index)) | array:join(",") }}' -Context $context | Should-BeString -CaseSensitive '0,1,3'
            Invoke-Loom -Template '{{ @foreach [1, 2] }}{{ 3 | acme.custom:times(break()) | array:length }}b{{ @end }}' -Context $context | Should-BeString -CaseSensitive '0b0b'
        }

        It 'is only in a loop while evaluating with -Loop' {
            $namespace | Register-LoomAction -Name 'both' -Type Filter -MinArguments 2 -MaxArguments 2 -ArgumentType $lazy -ScriptBlock {
                $null = Invoke-LoomArgument -Loom $Loom -Index 0 -Loop
                Invoke-LoomArgument -Loom $Loom -Index 1
            }

            { Invoke-Loom -Template '{{ 1 | acme.custom:both(2, break()) }}' -Context $context } | Should-Throw -ExceptionMessage "The 'core:break' action can only be used inside a loop."
            Invoke-Loom -Template '{{ 1 | acme.custom:both(break(), 3) }}' -Context $context | Should-BeString -CaseSensitive '3'
        }

        It 'stops a loop that never checks for a break' {
            $namespace | Register-LoomAction -Name 'forever' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType $lazy -ScriptBlock {
                while ($true) {
                    $null = Invoke-LoomArgument -Loom $Loom -Index 0 -Loop
                }
            }

            { Invoke-Loom -Template '{{ 1 | acme.custom:forever(break()) }}' -Context $context -MaxIterations 10 } | Should-Throw -ExceptionMessage 'The template ran more than 10 loop iterations (MaxIterations).'
        }

        It 'gives a statement null, and sets Break, keeping its text' {
            $context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'thing' -ArgumentType $lazy -ScriptBlock {
                '1'
                $value = Invoke-LoomArgument -Loom $Loom -Index 0
                "$($null -eq $value),$($Loom.Break)"
                Invoke-LoomBody -Loom $Loom
            }

            Invoke-Loom -Template '{{ @foreach [1, 2] }}a{{ @acme.thing break() }}b{{ @end }}c{{ @end }}d' -Context $context | Should-BeString -CaseSensitive 'a1True,Trued'
        }

        It 'throws for -Loop in a statement' {
            $context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'thing' -ArgumentType $lazy -ScriptBlock {
                Invoke-LoomArgument -Loom $Loom -Index 0 -Loop
            }

            { Invoke-Loom -Template '{{ @acme.thing 1 }}{{ @end }}' -Context $context } | Should-Throw -ExceptionMessage 'Invoke-LoomArgument -Loop can only be used in an action.*'
        }

        It 'lets an action use <Function>' -ForEach @(
            @{ Function = 'Exit-LoomLoop'; Expected = 'ac' }
            @{ Function = 'Step-LoomLoop'; Expected = 'aabc' }
        ) {
            $script = [scriptblock]::Create("if (`$Loom.Value) { $Function -Loom `$Loom }; 'ignored' | Out-Null")
            $namespace | Register-LoomAction -Name 'leave' -Type Filter -ScriptBlock $script

            Invoke-Loom -Template '{{ @foreach [1, 2] }}a{{ each:value | eq(1) | acme.custom:leave }}b{{ @end }}c' -Context $context | Should-BeString -CaseSensitive $Expected
            { Invoke-Loom -Template '{{ true | acme.custom:leave }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:leave' action can only be used inside a loop."
        }
    }

    It 'throws for a negative index' {
        { Invoke-LoomArgument -Loom @{ Arguments = @() } -Index -1 } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
    }
}
