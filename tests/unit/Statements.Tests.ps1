[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Pester shares variables between setup and test blocks')]
param()

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../../src/Loom.psd1') -Force
    $bool = New-LoomArgumentType -Type ([bool])
    $int = New-LoomArgumentType -Type ([int])
}

AfterAll {
    Remove-Module Loom -Force -ErrorAction SilentlyContinue
}

Describe 'Register-LoomStatement' {
    BeforeEach {
        $context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
        $acme = $context | Get-LoomCollection -Name 'acme'
    }

    Context 'Registering' {
        It 'adds a statement, with or without the @ in its name' {
            $acme | Register-LoomStatement -Name 'one' -ScriptBlock { 'a' }
            $acme | Register-LoomStatement -Name '@two' -ScriptBlock { 'b' }
            Invoke-Loom -Template '{{ @acme.one }}{{ @end }}{{ @ACME.Two }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'ab'
        }

        It 'returns the collection only with -PassThru' {
            $acme | Register-LoomStatement -Name 'one' -ScriptBlock {} | Should-BeNull
            $acme | Register-LoomStatement -Name 'two' -ScriptBlock {} -PassThru | Should-BeSame $acme
        }

        It 'throws when the statement already exists' {
            $acme | Register-LoomStatement -Name 'one' -ScriptBlock {}
            { $acme | Register-LoomStatement -Name '@ONE' -ScriptBlock {} } | Should-Throw -ExceptionMessage "Statement '@acme.ONE' already exists."
        }

        It 'can be named <_>, without changing the built-in blocks' -ForEach @('end', 'else', 'elseif', 'until') {
            $acme | Register-LoomStatement -Name $_ -ScriptBlock { 'custom' }
            $template = "{{ @loom.if false }}a{{ @elseif false }}b{{ @else }}c{{ @end }}{{ @loom.do }}d{{ @until true }}{{ @acme.$_ }}{{ @end }}"
            Invoke-Loom -Template $template -Context $context | Should-BeString -CaseSensitive 'cdcustom'
            Invoke-Loom -Template $template -Context $context -DefaultCollection 'acme' | Should-BeString -CaseSensitive 'cdcustom'
        }

        It 'throws for the invalid name <_>' -ForEach @('a-b', 'a.b', '1st') {
            { $acme | Register-LoomStatement -Name $_ -ScriptBlock {} } | Should-Throw -ExceptionMessage "Invalid statement name: '$_'. Names must start with a letter, and can only have letters, digits and '_'."
        }

        It 'can share a name with a built-in statement' {
            $acme | Register-LoomStatement -Name 'if' -ScriptBlock { 'custom' }
            Invoke-Loom -Template '{{ @acme.if }}{{ @end }}{{ @if true }}built-in{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'custombuilt-in'
        }

        It 'throws when not given a collection' {
            { $context | Register-LoomStatement -Name 'one' -ScriptBlock {} } | Should-Throw -ExceptionMessage 'Expected a collection from Get-LoomCollection, but got a context.'
        }

        It 'throws for parts that were not created with their functions' {
            { $acme | Register-LoomStatement -Name 'one' -ArgumentType @{} -ScriptBlock {} } | Should-Throw -ExceptionMessage 'ArgumentType was not created with New-LoomArgumentType.'
            { $acme | Register-LoomStatement -Name 'one' -End (New-LoomStatementBranch -Name 'x') -ScriptBlock {} } | Should-Throw -ExceptionMessage 'End was not created with New-LoomStatementEnd.'
            { $acme | Register-LoomStatement -Name 'one' -Branch (New-LoomStatementBranch -Name 'x'), @{} -ScriptBlock {} } | Should-Throw -ExceptionMessage 'Branch entry 2 was not created with New-LoomStatementBranch.'
            $acme.Statements.Count | Should-Be 0
        }

        It 'throws for branches that share a name' {
            $branch = New-LoomStatementBranch -Name 'x'
            { $acme | Register-LoomStatement -Name 'one' -Branch $branch, $branch -ScriptBlock {} } | Should-Throw -ExceptionMessage "Statement '@acme.one' has more than one branch named 'x'."
        }

        It 'throws for a branch with the same name as the end' {
            { $acme | Register-LoomStatement -Name 'one' -Branch (New-LoomStatementBranch -Name 'end') -ScriptBlock {} } | Should-Throw -ExceptionMessage "Branch 'end' of statement '@acme.one' has the same name as its end."
            { $acme | Register-LoomStatement -Name 'one' -Branch (New-LoomStatementBranch -Name 'x') -End (New-LoomStatementEnd -Name 'X') -ScriptBlock {} } | Should-Throw -ExceptionMessage "Branch 'x' of statement '@acme.one' has the same name as its end."
            $acme.Statements.Count | Should-Be 0
        }

        It 'can have a branch named end, when something else is the end' {
            $acme | Register-LoomStatement -Name 'one' -Branch (New-LoomStatementBranch -Name 'end') -End (New-LoomStatementEnd -Name 'done') -ScriptBlock { Invoke-LoomBody -Loom $Loom -Branch 'end' }
            Invoke-Loom -Template '{{ @acme.one }}a{{ @end }}b{{ @done }}' -Context $context | Should-BeString -CaseSensitive 'b'
        }
    }

    Context 'Output' {
        It 'outputs everything the script block returns, with nothing between' {
            $acme | Register-LoomStatement -Name 'one' -ScriptBlock { 'a'; 1; $null; $true; Invoke-LoomBody -Loom $Loom }
            Invoke-Loom -Template '{{ @acme.one }}x{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'a1truex'
        }

        It 'outputs nothing when the script block returns nothing' {
            $acme | Register-LoomStatement -Name 'one' -ScriptBlock {}
            Invoke-Loom -Template 'a{{ @acme.one }}x{{ @end }}b' -Context $context | Should-BeString -CaseSensitive 'ab'
        }

        It 'removes the lines of statements, branches and ends that stand alone' {
            $acme | Register-LoomStatement -Name 'one' -Branch (New-LoomStatementBranch -Name 'also') -ScriptBlock {
                Invoke-LoomBody -Loom $Loom
                Invoke-LoomBody -Loom $Loom -Branch 'also'
            }
            Invoke-Loom -Template "a`n{{ @acme.one }}`nb`n  {{ @also }}`nc`n{{ @end }}`nd" -Context $context | Should-BeString -CaseSensitive "a`nb`nc`nd"
        }

        It 'works in a script' {
            $acme | Register-LoomStatement -Name 'one' -ScriptBlock { "[$(Invoke-LoomBody -Loom $Loom)]" }
            Invoke-Loom -Template '@acme.one; "a"; @end' -AsScript -Context $context | Should-BeString -CaseSensitive '[a]'
        }

        It 'nests with itself and built-in statements' {
            $acme | Register-LoomStatement -Name 'one' -ScriptBlock { "[$(Invoke-LoomBody -Loom $Loom)]" }
            Invoke-Loom -Template '{{ @acme.one }}{{ @foreach [1, 2] }}{{ @acme.one }}{{ each:value }}{{ @end }}{{ @end }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive '[[1][2]]'
        }
    }

    Context 'Argument' {
        It 'passes the argument as a value' {
            $acme | Register-LoomStatement -Name 'one' -ArgumentType $int -ScriptBlock { $Loom.Arguments[0] + 1 }
            Invoke-Loom -Template '{{ @acme.one 1 | int:add(2) }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive '4'
        }

        It 'keeps an array whole' {
            $acme | Register-LoomStatement -Name 'one' -ArgumentType (New-LoomArgumentType -Type ([array])) -ScriptBlock { $Loom.Arguments[0].Count }
            Invoke-Loom -Template '{{ @acme.one [1, 2] }}{{ @end }}{{ @acme.one [1] }}{{ @end }}{{ @acme.one [] }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive '210'
        }

        It 'uses the default when it is left out' {
            $acme | Register-LoomStatement -Name 'one' -ArgumentType (New-LoomArgumentType -Default 3) -ScriptBlock { $Loom.Arguments[0] }
            $acme | Register-LoomStatement -Name 'lazy' -ArgumentType (New-LoomArgumentType -Default 3 -Lazy) -ScriptBlock { Invoke-LoomArgument -Loom $Loom -Index 0 }
            Invoke-Loom -Template '{{ @acme.one }}{{ @end }}{{ @acme.lazy }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive '33'
        }

        It 'evaluates a lazy argument each time it is asked to' {
            $acme | Register-LoomStatement -Name 'while' -ArgumentType (New-LoomArgumentType -Type ([bool]) -Lazy) -ScriptBlock {
                while (Invoke-LoomArgument -Loom $Loom -Index 0) { Invoke-LoomBody -Loom $Loom -NewScope }
            }
            Invoke-Loom -Template '{{ @acme.while var:n | lt(3) }}{{ var:n }}{{ var:n | int:add(1) | var("n") }}{{ @end }}' -Context $context -Variables @{ n = 0 } | Should-BeString -CaseSensitive '012'
        }

        It 'throws for <Name>' -ForEach @(
            @{ Name = 'the wrong type'; Template = "a`n{{ @acme.one 'x' }}{{ @end }}"; Message = "The '@acme.one' argument on line 2 must be ``[int``], but got ``[string``]." }
            @{ Name = 'null'; Template = '{{ @acme.one null }}{{ @end }}'; Message = "The '@acme.one' argument on line 1 can't be null." }
            @{ Name = 'the wrong type when lazy'; Template = '{{ @acme.lazy "x" }}{{ @end }}'; Message = "The '@acme.lazy' argument on line 1 must be ``[int``], but got ``[string``]." }
            @{ Name = 'no argument'; Template = '{{ @acme.one }}{{ @end }}'; Message = "The '@acme.one' statement on line 1 needs an argument." }
            @{ Name = 'an argument that is not allowed'; Template = '{{ @acme.none 1 }}{{ @end }}'; Message = "The '@acme.none' statement on line 1 can't have anything after it: '@acme.none 1'." }
            @{ Name = 'no space'; Template = '{{ @acme.one(1) }}{{ @end }}'; Message = "The '@acme.one' statement on line 1 needs a space after '@acme.one': '@acme.one(1)'." }
        ) {
            $acme | Register-LoomStatement -Name 'one' -ArgumentType $int -ScriptBlock {}
            $acme | Register-LoomStatement -Name 'lazy' -ArgumentType (New-LoomArgumentType -Type ([int]) -Lazy) -ScriptBlock { Invoke-LoomArgument -Loom $Loom -Index 0 }
            $acme | Register-LoomStatement -Name 'none' -ScriptBlock {}
            { Invoke-Loom -Template $Template -Context $context } | Should-Throw -ExceptionMessage $Message
        }
    }

    Context 'NamedArgument' {
        BeforeEach {
            $acme | Register-LoomStatement -Name 'for' -ArgumentType (New-LoomArgumentType -Type ([array])) -NamedArgument -ScriptBlock {
                $i = 0
                foreach ($item in $Loom.Arguments[0]) {
                    Invoke-LoomBody -Loom $Loom -Value $item -Index $i -Variables @{ $Loom.ArgumentName = $item }
                    $i++
                }
            }
        }

        It 'can be used to write @for' {
            Invoke-Loom -Template '{{ @acme.for x in var:x }}{{ var:x }}{{ each:value }}{{ each:index }}{{ "new" | var("x") }}{{ @end }}{{ var:x | array:join("") }}' -Context $context -Variables @{ x = @('a', 'b') } | Should-BeString -CaseSensitive 'aa0bb1ab'
        }

        It 'has no name without -NamedArgument' {
            $acme | Register-LoomStatement -Name 'one' -ArgumentType $int -ScriptBlock { $null -eq $Loom.ArgumentName }
            Invoke-Loom -Template '{{ @acme.one 1 }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'true'
        }

        It 'throws for <Template>' -ForEach @(
            @{ Template = '{{ @acme.for }}{{ @end }}'; Message = "The '@acme.for' statement on line 1 must be written as '@acme.for name in value': '@acme.for'." }
            @{ Template = '{{ @acme.for [1] }}{{ @end }}'; Message = "The '@acme.for' statement on line 1 must be written as '@acme.for name in value': '@acme.for ``[1``]'." }
            @{ Template = '{{ @acme.for a-b in [1] }}{{ @end }}'; Message = "The '@acme.for' statement on line 1 has an invalid variable name: 'a-b'. Names can only have letters, digits and '_'." }
            @{ Template = '{{ @acme.for x in 1 }}{{ @end }}'; Message = "The '@acme.for' argument on line 1 must be ``[array``], but got ``[int``]." }
        ) {
            { Invoke-Loom -Template $Template -Context $context } | Should-Throw -ExceptionMessage $Message
        }

        It 'throws when registered without an argument type, or with a default' {
            { $acme | Register-LoomStatement -Name 'one' -NamedArgument -ScriptBlock {} } | Should-Throw -ExceptionMessage "NamedArgument needs an ArgumentType, for the value after 'in'."
            { $acme | Register-LoomStatement -Name 'one' -ArgumentType (New-LoomArgumentType -Default 1) -NamedArgument -ScriptBlock {} } | Should-Throw -ExceptionMessage "A named argument can't have a default, as it always has to be supplied."
        }
    }

    Context 'Branches' {
        BeforeEach {
            $acme | Register-LoomStatement -Name 'if' -ArgumentType $bool -Branch @(
                New-LoomStatementBranch -Name 'elseif' -ArgumentType $bool
                New-LoomStatementBranch -Name 'else'
            ) -ScriptBlock {
                if ($Loom.Arguments[0]) {
                    return Invoke-LoomBody -Loom $Loom
                }

                foreach ($branch in $Loom.Branches) {
                    if (($branch.Name -eq 'else') -or (Invoke-LoomArgument -Loom $Loom -Branch $branch)) {
                        return Invoke-LoomBody -Loom $Loom -Branch $branch
                    }
                }
            }
        }

        It 'can be used to write @if: <A>, <B>, <C>' -ForEach @(
            @{ A = $true; B = $true; C = $true; Expected = 'a' }
            @{ A = $false; B = $true; C = $true; Expected = 'b' }
            @{ A = $false; B = $false; C = $true; Expected = 'c' }
            @{ A = $false; B = $false; C = $false; Expected = 'd' }
        ) {
            Invoke-Loom -Template '{{ @acme.if var:a }}a{{ @elseif var:b }}b{{ @elseif var:c }}c{{ @else }}d{{ @end }}' -Context $context -Variables @{ a = $A; b = $B; c = $C } | Should-BeString -CaseSensitive $Expected
        }

        It 'only evaluates the arguments it asks for' {
            Invoke-Loom -Template '{{ @acme.if true }}a{{ @elseif throw("no") }}b{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'a'
        }

        It 'gives the innermost block its own branches' {
            Invoke-Loom -Template '{{ @acme.if false }}a{{ @else }}{{ @if false }}b{{ @else }}c{{ @end }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'c'
        }

        It 'gives nothing for a branch that is not in the template' {
            $acme | Register-LoomStatement -Name 'one' -Branch (New-LoomStatementBranch -Name 'x' -ArgumentType $int) -ScriptBlock {
                "$($Loom.Branches.Count)$($null -eq (Invoke-LoomBody -Loom $Loom -Branch '@x'))$($null -eq (Invoke-LoomArgument -Loom $Loom -Branch 'x'))"
            }
            Invoke-Loom -Template '{{ @acme.one }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive '0TrueTrue'
        }

        It 'uses the first branch for a name, and the default of its argument' {
            $acme | Register-LoomStatement -Name 'one' -Branch (New-LoomStatementBranch -Name 'x' -ArgumentType (New-LoomArgumentType -Default 5)) -ScriptBlock {
                Invoke-LoomArgument -Loom $Loom -Branch 'x'
                Invoke-LoomBody -Loom $Loom -Branch 'x'
            }
            Invoke-Loom -Template '{{ @acme.one }}{{ @x }}a{{ @x 6 }}b{{ @end }}' -Context $context | Should-BeString -CaseSensitive '5a'
        }

        It 'matches a branch before a statement with the same name' {
            $acme | Register-LoomStatement -Name 'one' -Branch (New-LoomStatementBranch -Name 'foreach') -ScriptBlock { Invoke-LoomBody -Loom $Loom -Branch 'foreach' }
            Invoke-Loom -Template '{{ @acme.one }}a{{ @foreach }}b{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'b'
        }

        It 'throws for <Name>' -ForEach @(
            @{ Name = 'a repeated branch with no argument'; Template = "{{ @acme.if true }}`n{{ @else }}`n{{ @else }}{{ @end }}"; Message = "The '@acme.if' block on line 1 has more than one '@else' (line 3)." }
            @{ Name = 'branches out of order'; Template = "{{ @acme.if true }}`n{{ @else }}`n{{ @elseif true }}{{ @end }}"; Message = "The '@elseif' statement on line 3 must come before the '@else' on line 2, in the '@acme.if' block on line 1." }
            @{ Name = 'a branch with no argument supplied'; Template = '{{ @acme.if true }}{{ @elseif }}{{ @end }}'; Message = "The '@elseif' statement on line 1 needs an argument." }
            @{ Name = 'a branch argument of the wrong type'; Template = "{{ @acme.if false }}`n{{ @elseif 1 }}{{ @end }}"; Message = "The '@elseif' argument on line 2 must be ``[bool``], but got ``[int``]." }
            @{ Name = 'a built-in branch it does not have'; Template = '{{ @acme.none }}{{ @else }}{{ @end }}'; Message = "The '@else' statement on line 1 isn't inside an '@if' or '@acme.if' block." }
            @{ Name = 'a branch outside its block'; Template = '{{ @failed }}'; Message = "The '@failed' statement on line 1 isn't inside an '@acme.none' block." }
            @{ Name = 'an unknown statement'; Template = '{{ @nope }}'; Message = "Unknown statement '@nope' on line 1. Statements are @for, @foreach, @while, @do, @until, @break, @continue, @if, @elseif, @else, @void and @end." }
            @{ Name = 'a block with no end'; Template = "a`n{{ @acme.if true }}"; Message = "The '@acme.if' block on line 2 has no '@end'." }
            @{ Name = 'a branch the statement never has'; Template = '{{ @acme.none }}{{ @end }}'; Message = "The '@acme.none' statement has no '@oops' branch." }
        ) {
            $acme | Register-LoomStatement -Name 'none' -Branch (New-LoomStatementBranch -Name 'failed') -ScriptBlock { Invoke-LoomBody -Loom $Loom -Branch 'oops' }
            { Invoke-Loom -Template $Template -Context $context } | Should-Throw -ExceptionMessage $Message
        }
    }

    Context 'End' {
        BeforeEach {
            $acme | Register-LoomStatement -Name 'do' -End (New-LoomStatementEnd -Name 'until' -ArgumentType $bool) -ScriptBlock {
                $i = 0
                do {
                    Invoke-LoomBody -Loom $Loom -Index $i -NewScope
                    $i++
                } until (Invoke-LoomArgument -Loom $Loom -End)
            }
        }

        It 'can be used to write @do, with @until reading the last pass' {
            Invoke-Loom -Template '{{ @acme.do }}{{ each:index | int:multiply(2) | var("d") }}{{ var:d }}{{ @until var:d | ge(4) }}{{ hasvar("d") }}' -Context $context | Should-BeString -CaseSensitive '024false'
            Invoke-Loom -Template '{{ @acme.do }}x{{ @until each:index | eq(1) }}' -Context $context | Should-BeString -CaseSensitive 'xx'
        }

        It 'throws when closed by something else' {
            { Invoke-Loom -Template "{{ @acme.do }}`n{{ @end }}" -Context $context } | Should-Throw -ExceptionMessage "The '@acme.do' block on line 1 must end with '@until', not '@end' (line 2)."
            { Invoke-Loom -Template '{{ @acme.do }}' -Context $context } | Should-Throw -ExceptionMessage "The '@acme.do' block on line 1 has no '@until'."
            { Invoke-Loom -Template '{{ @until true }}' -Context $context } | Should-Throw -ExceptionMessage "The '@until' statement on line 1 has no '@do' or '@acme.do' block to end."
        }

        It 'throws for an argument of the wrong type' {
            { Invoke-Loom -Template "{{ @acme.do }}`n{{ @until 1 }}" -Context $context } | Should-Throw -ExceptionMessage "The '@until' argument on line 2 must be ``[bool``], but got ``[int``]."
        }

        It 'can give @end an argument' {
            $acme | Register-LoomStatement -Name 'one' -End (New-LoomStatementEnd -ArgumentType $int) -ScriptBlock { Invoke-LoomArgument -Loom $Loom -End }
            Invoke-Loom -Template '{{ @acme.one }}{{ @end 5 }}' -Context $context | Should-BeString -CaseSensitive '5'
        }

        It 'returns null for an end without an argument' {
            $acme | Register-LoomStatement -Name 'one' -ScriptBlock { $null -eq (Invoke-LoomArgument -Loom $Loom -End) }
            Invoke-Loom -Template '{{ @acme.one }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'true'
        }
    }

    Context 'Type and AllowIn' {
        BeforeEach {
            $acme | Register-LoomStatement -Name 'loop' -Type Loop -ArgumentType $int -ScriptBlock {
                for ($i = 0; $i -lt $Loom.Arguments[0]; $i++) {
                    Invoke-LoomBody -Loom $Loom -Index $i -NewScope
                    if ($Loom.Break) { 'left'; break }
                }
            }
            $acme | Register-LoomStatement -Name 'box' -ScriptBlock { "[$(Invoke-LoomBody -Loom $Loom)]" }
            $acme | Register-LoomStatement -Name 'line' -Type Inline -ArgumentType (New-LoomArgumentType -Default '-') -ScriptBlock { $Loom.Arguments[0] }
        }

        It 'outputs an Inline statement, which has no end' {
            Invoke-Loom -Template 'a{{ @acme.line }}{{ @acme.line "+" }}{{ @if true }}{{ @acme.line }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'a-+-'
            { Invoke-Loom -Template '{{ @acme.line }}{{ @end }}' -Context $context } | Should-Throw -ExceptionMessage "The '@end' statement on line 1 has no block to end."
        }

        It 'applies @break and @continue to a Loop' {
            Invoke-Loom -Template '{{ @acme.loop 5 }}{{ @continue each:index | eq(1) }}{{ @break each:index | eq(3) }}{{ each:index }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive '02left'
        }

        It 'applies them to the loop around a Block, which finishes as normal' {
            Invoke-Loom -Template '{{ @foreach [1, 2, 3] }}{{ @acme.box }}{{ each:value }}{{ @break each:value | eq(2) }},{{ @end }} {{ @end }}' -Context $context | Should-BeString -CaseSensitive '[1,] [2]'
        }

        It 'throws for @break in a Block that is not in a loop' {
            { Invoke-Loom -Template '{{ @acme.box }}{{ @break }}{{ @end }}' -Context $context } | Should-Throw -ExceptionMessage "The '@break' statement on line 1 isn't inside a loop."
        }

        It 'renders nothing more when a Loop does not check for @break, but still counts' {
            $acme | Register-LoomStatement -Name 'four' -Type Loop -ScriptBlock { 1..4 | ForEach-Object { Invoke-LoomBody -Loom $Loom -Index $_ } }
            $acme | Register-LoomStatement -Name 'forever' -Type Loop -ScriptBlock { while ($true) { Invoke-LoomBody -Loom $Loom } }
            Invoke-Loom -Template '{{ @acme.four }}{{ each:index }}{{ @break each:index | eq(2) }},{{ @end }}' -Context $context | Should-BeString -CaseSensitive '1,2'
            { Invoke-Loom -Template '{{ @acme.forever }}{{ @break }}{{ @end }}' -Context $context -MaxIterations 10 } | Should-Throw -ExceptionMessage 'The template ran more than 10 loop iterations (MaxIterations).'
        }

        It 'renders no more sections of a Block after @break' {
            $acme | Register-LoomStatement -Name 'twice' -Branch (New-LoomStatementBranch -Name 'then') -ScriptBlock {
                Invoke-LoomBody -Loom $Loom
                Invoke-LoomBody -Loom $Loom -Branch 'then'
            }
            Invoke-Loom -Template '{{ @foreach [1, 2] }}{{ @acme.twice }}a{{ @break }}{{ @then }}b{{ @end }}c{{ @end }}d' -Context $context | Should-BeString -CaseSensitive 'ad'
        }

        It "isn't caught by a statement that handles errors" {
            $acme | Register-LoomStatement -Name 'try' -ScriptBlock { try { Invoke-LoomBody -Loom $Loom } catch { 'caught' } }
            Invoke-Loom -Template '{{ @foreach [1, 2] }}{{ @acme.try }}a{{ @break }}{{ @end }}{{ @end }}b' -Context $context | Should-BeString -CaseSensitive 'ab'
        }

        It 'checks AllowIn <AllowIn> before rendering' -ForEach @(
            @{ AllowIn = 'Block'; Message = "The '@acme.one' statement on line 1 isn't inside a block."; Inside = '{{ @if true }}{{ @acme.one }}{{ @end }}' }
            @{ AllowIn = 'Loop'; Message = "The '@acme.one' statement on line 1 isn't inside a loop."; Inside = '{{ @foreach [1] }}{{ @if true }}{{ @acme.one }}{{ @end }}{{ @end }}' }
        ) {
            $acme | Register-LoomStatement -Name 'one' -Type Inline -AllowIn $AllowIn -ScriptBlock { 'x' }
            $acme | Register-LoomStatement -Name 'two' -AllowIn $AllowIn -ScriptBlock { 'y' }
            { Invoke-Loom -Template '{{ @acme.one }}' -Context $context } | Should-Throw -ExceptionMessage $Message
            { Invoke-Loom -Template '{{ @acme.two }}{{ @end }}' -Context $context } | Should-Throw -ExceptionMessage $Message.Replace('one', 'two')
            Invoke-Loom -Template $Inside -Context $context | Should-BeString -CaseSensitive 'x'
        }

        It 'throws for an Inline statement with branches, an end, or a section' {
            { $acme | Register-LoomStatement -Name 'one' -Type Inline -Branch (New-LoomStatementBranch -Name 'x') -ScriptBlock {} } | Should-Throw -ExceptionMessage "An Inline statement has no section, so it can't have a Branch or End."
            { $acme | Register-LoomStatement -Name 'one' -Type Inline -End (New-LoomStatementEnd) -ScriptBlock {} } | Should-Throw -ExceptionMessage "An Inline statement has no section, so it can't have a Branch or End."
            $acme | Register-LoomStatement -Name 'one' -Type Inline -ScriptBlock { Invoke-LoomBody -Loom $Loom }
            { Invoke-Loom -Template '{{ @acme.one }}' -Context $context } | Should-Throw -ExceptionMessage "Invoke-LoomBody can't be used in the '@acme.one' statement, as it's Inline, so it has no section."
        }
    }

    Context 'Errors' {
        It 'passes on an error from the script block' {
            $acme | Register-LoomStatement -Name 'one' -ScriptBlock { throw 'it broke' }
            { Invoke-Loom -Template '{{ @acme.one }}{{ @end }}' -Context $context } | Should-Throw -ExceptionMessage 'it broke'
        }

        It 'keeps the ID of an error thrown by the template' {
            $acme | Register-LoomStatement -Name 'one' -ScriptBlock { Invoke-LoomBody -Loom $Loom }
            { Invoke-Loom -Template '{{ @acme.one }}{{ throw("stop") }}{{ @end }}' -Context $context } | Should-Throw -ExceptionMessage 'stop' -FullyQualifiedErrorId 'LoomTemplateThrow*'
        }

        It 'can catch an error in the section, without its output or scopes' {
            $acme | Register-LoomStatement -Name 'try' -Branch (New-LoomStatementBranch -Name 'failed') -ScriptBlock {
                try { Invoke-LoomBody -Loom $Loom -NewScope }
                catch { Invoke-LoomBody -Loom $Loom -Branch 'failed' }
            }
            Invoke-Loom -Template '{{ @acme.try }}a{{ @foreach [1] }}{{ 1 | var("x") }}{{ throw("no") }}{{ @end }}{{ @failed }}b{{ hasvar("x") }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'bfalse'
        }

        It 'checks blocks in a custom statement against -Depth' {
            $acme | Register-LoomStatement -Name 'one' -ScriptBlock {}
            { Invoke-Loom -Template '{{ @acme.one }}{{ @acme.one }}{{ @end }}{{ @end }}' -Context $context -Depth 1 } | Should-Throw -ExceptionMessage "The '@acme.one' block on line 1 is nested deeper than the maximum depth of 1."
        }

        It 'throws for the unknown statement <Template>' -ForEach @(
            @{ Template = '{{ @acme.nope }}'; Message = "Unknown statement '@acme.nope' on line 1." }
            @{ Template = '{{ @one }}'; Message = "Unknown statement '@one' on line 1. Did you mean '@acme.one'?" }
            @{ Template = '{{ @loom.end }}'; Message = "Unknown statement '@loom.end' on line 1." }
            @{ Template = '{{ @nope.one }}'; Message = "Unknown collection: 'nope'" }
            @{ Template = '{{ @ }}'; Message = "Unknown statement '@' on line 1. Statements are *" }
        ) {
            $acme | Register-LoomStatement -Name 'one' -ScriptBlock {}
            { Invoke-Loom -Template $Template -Context $context } | Should-Throw -ExceptionMessage $Message
        }
    }

    Context 'Collections' {
        BeforeEach {
            $context | Register-LoomCollection -Name 'v2' -Extends 'loom'
            $v2 = $context | Get-LoomCollection -Name 'v2'
            $v2 | Register-LoomStatement -Name 'if' -ArgumentType $bool -ScriptBlock { 'v2' }
        }

        It 'uses the default collection, then the ones it extends' {
            Invoke-Loom -Template '{{ @if true }}x{{ @end }}{{ @foreach [1] }}y{{ @end }}{{ @loom.if true }}z{{ @end }}' -Context $context -DefaultCollection 'v2' | Should-BeString -CaseSensitive 'v2yz'
            Invoke-Loom -Template '{{ @if true }}x{{ @end }}{{ @v2.for a in [1] }}{{ var:a }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'x1'
        }

        It 'can name every built-in statement in full' {
            Invoke-Loom -Template '{{ @loom.if false }}a{{ @elseif false }}b{{ @else }}c{{ @end }}{{ @loom.do }}d{{ @until true }}{{ @LOOM.While false }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'cd'
        }

        It 'suggests the built-in statement when the default collection does not extend loom' {
            { Invoke-Loom -Template '{{ @if true }}{{ @end }}' -Context $context -DefaultCollection 'acme' } | Should-Throw -ExceptionMessage "Unknown statement '@if' on line 1. Did you mean '@loom.if' or '@v2.if'?"
        }

        It 'blocks the statements of a denied collection, before evaluating the argument' {
            $context | Deny-LoomCollection -Name 'v2'
            { Invoke-Loom -Template '{{ @v2.if throw("no") }}{{ @end }}' -Context $context } | Should-Throw -ExceptionMessage "Access to '@v2.if' is not allowed."
        }

        It 'blocks the built-in statements when loom is denied: <Template>' -ForEach @(
            @{ Template = '{{ @if throw("no") }}{{ @end }}'; Name = 'if' }
            @{ Template = '{{ @loom.do }}{{ @until true }}'; Name = 'do' }
            @{ Template = '{{ @v2.for x in [1] }}{{ @end }}'; Name = 'for' }
        ) {
            $context | Deny-LoomCollection -Name 'loom'
            { Invoke-Loom -Template $Template -Context $context } | Should-Throw -ExceptionMessage "Access to '@$Name' is not allowed."
            Invoke-Loom -Template '{{ @v2.if true }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'v2'
        }

        It "doesn't need the built-in statements to be approved" {
            $context | Approve-LoomCollection -Name 'v2'
            Invoke-Loom -Template '{{ @if true }}x{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'x'
        }

        It "can't get around a denied collection by extending it" {
            $context | Register-LoomCollection -Name 'v3' -Extends 'v2'
            $context | Deny-LoomCollection -Name 'v2'
            { Invoke-Loom -Template '{{ @v3.if true }}{{ @end }}' -Context $context } | Should-Throw -ExceptionMessage "Access to '@v2.if' is not allowed."
        }

        It 'needs the whole collection to be approved, once anything is' {
            $v2 | Register-LoomNamespace -Name 'text'
            $context | Approve-LoomNamespace -Collection 'v2' -Namespace 'text'
            { Invoke-Loom -Template '{{ @v2.if true }}{{ @end }}' -Context $context } | Should-Throw -ExceptionMessage "Access to '@v2.if' is not allowed."
            Invoke-Loom -Template '{{ @if true }}x{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'x'

            $context | Approve-LoomCollection -Name 'v2'
            Invoke-Loom -Template '{{ @v2.if true }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'v2'
        }
    }
}

Describe 'Unregister-LoomStatement' {
    BeforeEach {
        $context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
        $acme = $context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'one' -ScriptBlock {} -PassThru
    }

    It 'removes the statement, so it can be registered again' {
        $acme | Unregister-LoomStatement -Name '@one' | Should-BeNull
        { Invoke-Loom -Template '{{ @acme.one }}{{ @end }}' -Context $context } | Should-Throw -ExceptionMessage "Unknown statement '@acme.one' on line 1."
        $acme | Register-LoomStatement -Name 'one' -ScriptBlock { 'new' }
        Invoke-Loom -Template '{{ @acme.one }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'new'
    }

    It 'returns the collection with -PassThru' {
        $acme | Unregister-LoomStatement -Name 'one' -PassThru | Should-BeSame $acme
    }

    It 'throws when the statement does not exist' {
        { $acme | Unregister-LoomStatement -Name 'two' } | Should-Throw -ExceptionMessage "Unknown statement: '@acme.two'"
    }
}

Describe 'New-LoomStatementBranch' {
    It 'trims the @ from the name' {
        (New-LoomStatementBranch -Name '@failed').Name | Should-BeString -CaseSensitive 'failed'
    }

    It 'throws for an invalid name' {
        { New-LoomStatementBranch -Name 'a.b' } | Should-Throw -ExceptionMessage "Invalid statement branch name: 'a.b'.*"
    }

    It 'throws for an argument type that was not created with New-LoomArgumentType' {
        { New-LoomStatementBranch -Name 'x' -ArgumentType @{} } | Should-Throw -ExceptionMessage 'ArgumentType was not created with New-LoomArgumentType.'
        { New-LoomStatementBranch -Name 'x' -ArgumentType (New-LoomValueType) } | Should-Throw -ExceptionMessage 'ArgumentType must be created with New-LoomArgumentType, but got one from New-LoomValueType.'
    }
}

Describe 'New-LoomStatementEnd' {
    It 'is named end by default, and trims the @ from a name' {
        (New-LoomStatementEnd).Name | Should-BeString -CaseSensitive 'end'
        (New-LoomStatementEnd -Name '@until').Name | Should-BeString -CaseSensitive 'until'
    }

    It 'throws for an invalid name or argument type' {
        { New-LoomStatementEnd -Name '1' } | Should-Throw -ExceptionMessage "Invalid statement end name: '1'.*"
        { New-LoomStatementEnd -ArgumentType @{} } | Should-Throw -ExceptionMessage 'ArgumentType was not created with New-LoomArgumentType.'
    }
}

Describe 'Invoke-LoomBody' {
    BeforeEach {
        $context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
        $acme = $context | Get-LoomCollection -Name 'acme'
    }

    It 'returns the section as text' {
        $acme | Register-LoomStatement -Name 'one' -ScriptBlock { (Invoke-LoomBody -Loom $Loom).ToUpperInvariant() }
        Invoke-Loom -Template '{{ @acme.one }}a{{ var:x }}{{ @end }}' -Context $context -Variables @{ x = 'b' } | Should-BeString -CaseSensitive 'AB'
    }

    It 'sets each:value and each:index, without changing an outer loop' {
        $acme | Register-LoomStatement -Name 'one' -ScriptBlock { Invoke-LoomBody -Loom $Loom -Value @('a', 'b') -Index 7 }
        Invoke-Loom -Template '{{ @foreach [1] }}{{ @acme.one }}{{ each:value | array:join("") }}{{ each:index }}{{ @end }}{{ each:value }}{{ each:index }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'ab710'
    }

    It 'keeps the item of the loop around it when neither is supplied' {
        $acme | Register-LoomStatement -Name 'one' -ScriptBlock { Invoke-LoomBody -Loom $Loom }
        Invoke-Loom -Template '{{ @foreach ["a"] }}{{ @acme.one }}{{ each:value }}{{ each:index }}{{ @end }}{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'a0'
    }

    It "doesn't mix in the item of the loop around it when one is supplied" {
        $acme | Register-LoomStatement -Name 'one' -ScriptBlock { Invoke-LoomBody -Loom $Loom -Index 1 }
        { Invoke-Loom -Template '{{ @foreach ["a"] }}{{ @acme.one }}{{ each:value }}{{ @end }}{{ @end }}' -Context $context } | Should-Throw -ExceptionMessage "'each:value' can't be used in a loop that only has 'each:index', such as '@while' or '@do'."
    }

    It 'only keeps variables without -NewScope' {
        $acme | Register-LoomStatement -Name 'keep' -ScriptBlock { Invoke-LoomBody -Loom $Loom }
        $acme | Register-LoomStatement -Name 'scope' -ScriptBlock { Invoke-LoomBody -Loom $Loom -NewScope }
        Invoke-Loom -Template '{{ @acme.keep }}{{ 1 | var("a") }}{{ @end }}{{ @acme.scope }}{{ 1 | var("b") }}{{ 2 | var("a") }}{{ @end }}{{ var:a }}{{ hasvar("b") }}' -Context $context | Should-BeString -CaseSensitive '2false'
    }

    It 'sets variables for the section only' {
        $acme | Register-LoomStatement -Name 'one' -ScriptBlock { Invoke-LoomBody -Loom $Loom -Variables @{ a = 'in'; list = @(1) } }
        Invoke-Loom -Template '{{ @acme.one }}{{ var:a }}{{ var:list | array:length }}{{ "x" | var("a") }}{{ var:a }}{{ "y" | var("b") }}{{ @end }}{{ var:a }}{{ hasvar("list") }}{{ var:b }}' -Context $context -Variables @{ a = 'out'; b = '' } | Should-BeString -CaseSensitive 'in1xoutfalsey'
    }

    It 'throws for an invalid variable name' {
        $acme | Register-LoomStatement -Name 'one' -ScriptBlock { Invoke-LoomBody -Loom $Loom -Variables @{ 'a-b' = 1 } }
        { Invoke-Loom -Template '{{ @acme.one }}{{ @end }}' -Context $context } | Should-Throw -ExceptionMessage "Invalid variable name: 'a-b'.*"
    }

    It 'counts towards MaxIterations' {
        $acme | Register-LoomStatement -Name 'forever' -ScriptBlock { while ($true) { Invoke-LoomBody -Loom $Loom } }
        { Invoke-Loom -Template '{{ @acme.forever }}x{{ @end }}' -Context $context -MaxIterations 20 } | Should-Throw -ExceptionMessage 'The template ran more than 20 loop iterations (MaxIterations).'
    }

    It "doesn't count a section that's only rendered once" {
        $acme | Register-LoomStatement -Name 'once' -ScriptBlock { Invoke-LoomBody -Loom $Loom }
        $acme | Register-LoomStatement -Name 'twice' -ScriptBlock { Invoke-LoomBody -Loom $Loom; Invoke-LoomBody -Loom $Loom }
        $template = '{{ @foreach [1, 2] }}{{ @if true }}{{ @acme.once }}x{{ @end }}{{ @end }}{{ @end }}'
        Invoke-Loom -Template $template -Context $context -MaxIterations 2 | Should-BeString -CaseSensitive 'xx'
        Invoke-Loom -Template '{{ @acme.twice }}x{{ @end }}' -Context $context -MaxIterations 1 | Should-BeString -CaseSensitive 'xx'
        { Invoke-Loom -Template '{{ @acme.twice }}{{ @acme.twice }}x{{ @end }}{{ @end }}' -Context $context -MaxIterations 2 } | Should-Throw -ExceptionMessage 'The template ran more than 2 loop iterations (MaxIterations).'
    }

    It 'throws in an action' {
        $acme | Register-LoomNamespace -Name 'text'
        $context | Get-LoomNamespace -Collection 'acme' -Name 'text' | Register-LoomAction -Name 'one' -Type Function -ScriptBlock { Invoke-LoomBody -Loom $Loom }
        $context | Get-LoomNamespace -Collection 'acme' -Name 'text' | Register-LoomAction -Name 'two' -Type Function -ScriptBlock { Invoke-LoomArgument -Loom $Loom -End }
        { Invoke-Loom -Template '{{ acme.text:one() }}' -Context $context } | Should-Throw -ExceptionMessage 'Invoke-LoomBody can only be used in a statement, registered with Register-LoomStatement.'
        { Invoke-Loom -Template '{{ acme.text:two() }}' -Context $context } | Should-Throw -ExceptionMessage 'Invoke-LoomArgument -End can only be used in a statement, registered with Register-LoomStatement.'
    }

    It 'throws for a branch that is not an entry or a name' {
        $acme | Register-LoomStatement -Name 'one' -ScriptBlock { Invoke-LoomBody -Loom $Loom -Branch @{ Name = 'x' } }
        { Invoke-Loom -Template '{{ @acme.one }}{{ @end }}' -Context $context } | Should-Throw -ExceptionMessage "Branch must be an entry of `$Loom.Branches, or a branch's name."
    }
}

Describe '<Function>' -ForEach @(
    @{ Function = 'Exit-LoomLoop'; Expected = '1.' }
    @{ Function = 'Step-LoomLoop'; Expected = '1.2.' }
) {
    BeforeEach {
        $context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
        $acme = $context | Get-LoomCollection -Name 'acme'
        $acme | Register-LoomStatement -Name 'one' -Type Inline -ScriptBlock ([scriptblock]::Create("$Function -Loom `$Loom; '.'"))
    }

    It 'applies to the loop around the statement, keeping its output' {
        Invoke-Loom -Template '{{ @foreach [1, 2] }}{{ each:value }}{{ @acme.one }}x{{ @end }}' -Context $context | Should-BeString -CaseSensitive $Expected
    }

    It 'throws when the statement is not in a loop' {
        { Invoke-Loom -Template "a`n{{ @acme.one }}" -Context $context } | Should-Throw -ExceptionMessage "$Function can only be used inside a loop, but the '@acme.one' statement on line 2 isn't in one."
    }
}
