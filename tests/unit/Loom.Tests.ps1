[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Pester shares variables between setup and test blocks')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingCmdletAliases', 'loom', Justification = 'A test calls Invoke-Loom by its loom alias')]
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

    $fixtures = Join-Path $PSScriptRoot 'fixtures'
}

AfterAll {
    Remove-Module Loom -Force -ErrorAction SilentlyContinue
}

Describe 'Invoke-Loom' {
    Context 'Text' {
        It 'returns text with no expressions unchanged' {
            Invoke-Loom -Template 'Just some text.' | Should-BeString -CaseSensitive 'Just some text.'
        }

        It 'returns an empty string for an empty template' {
            Invoke-Loom -Template '' | Should-BeEmptyString
        }

        It 'returns an empty string when no template is supplied' {
            Invoke-Loom | Should-BeEmptyString
        }

        It 'preserves text around and between expressions' {
            Invoke-Loom -Template '<{{ 1 }}|{{ 2 }}>' | Should-BeString -CaseSensitive '<1|2>'
        }

        It 'preserves newlines in multi-line templates' {
            $template = "line 1`n{{ var:x }}`nline 3"
            Invoke-Loom -Template $template -Variables @{ x = 'line 2' } | Should-BeString -CaseSensitive "line 1`nline 2`nline 3"
        }

        It 'ignores whitespace inside the braces' {
            Invoke-Loom -Template '{{var:x}}|{{   var:x   }}' -Variables @{ x = 'a' } | Should-BeString -CaseSensitive 'a|a'
        }

        It 'accepts expressions that span multiple lines' {
            $template = "{{ var:x |`n    string:upper }}"
            Invoke-Loom -Template $template -Variables @{ x = 'abc' } | Should-BeString -CaseSensitive 'ABC'
        }

        It 'accepts trim markers around an expression' {
            Invoke-Loom -Template '{{- var:x -}}' -Variables @{ x = 'a' } | Should-BeString -CaseSensitive 'a'
        }

        It 'outputs nothing for an empty expression' {
            Invoke-Loom -Template 'a{{ }}b' | Should-BeString -CaseSensitive 'ab'
        }
    }

    Context 'Trim' {
        It 'trims whitespace before an expression with {{-' {
            Invoke-Loom -Template "a `t`n`n  {{- 1 }} b" | Should-BeString -CaseSensitive 'a1 b'
        }

        It 'trims whitespace after an expression with -}}' {
            Invoke-Loom -Template "a {{ 1 -}} `t`n`n  b" | Should-BeString -CaseSensitive 'a 1b'
        }

        It 'trims both sides with {{- and -}}' {
            Invoke-Loom -Template "<tags>`n    {{- var:x -}}`n</tags>" -Variables @{ x = 'web' } | Should-BeString -CaseSensitive '<tags>web</tags>'
        }

        It 'trims Windows line breaks' {
            Invoke-Loom -Template "a`r`n`r`n{{- 1 -}}`r`n`r`nb" | Should-BeString -CaseSensitive 'a1b'
        }

        It 'does not trim without the markers' {
            Invoke-Loom -Template "a`n {{ 1 }} `nb" | Should-BeString -CaseSensitive "a`n 1 `nb"
        }

        It 'does not trim the output of the expression' {
            Invoke-Loom -Template 'x {{- "  a  " -}} y' | Should-BeString -CaseSensitive 'x  a  y'
        }

        It 'trims text between adjacent expressions' {
            Invoke-Loom -Template "{{ 1 -}} `n {{- 2 }}" | Should-BeString -CaseSensitive '12'
        }

        It 'trims at the start and end of the template' {
            Invoke-Loom -Template "`n {{- 1 -}} `n" | Should-BeString -CaseSensitive '1'
        }

        It 'joins lines with an empty expression' {
            Invoke-Loom -Template "a`n{{- -}}`nb" | Should-BeString -CaseSensitive 'ab'
        }

        It 'trims around expressions that span multiple lines' {
            Invoke-Loom -Template "a`n{{- int:range(3) |`n    array:join(`",`") -}}`nb" | Should-BeString -CaseSensitive 'a1,2,3b'
        }

        It 'treats {{-1 as a trim marker, and {{ -1 as a negative number' {
            Invoke-Loom -Template 'x {{-1 }} y' | Should-BeString -CaseSensitive 'x1 y'
            Invoke-Loom -Template 'x {{ -1 }} y' | Should-BeString -CaseSensitive 'x -1 y'
        }

        It 'only treats a dash touching the braces as a marker' {
            Invoke-Loom -Template 'x {{ "y" | str:append(" -") }} z' | Should-BeString -CaseSensitive 'x y - z'
            { Invoke-Loom -Template 'x {{ "y" - }} z' } | Should-Throw -ExceptionMessage "Unrecognised expression: '`"y`" -'*"
        }

        It 'trims a template file' {
            $expected = Get-Content -Path (Join-Path $fixtures 'trim-expected.txt') -Raw
            Invoke-Loom -Path (Join-Path $fixtures 'trim-template.txt') -Variables @{ items = @('a', 'b', 'c') } | Should-BeString -CaseSensitive $expected
        }
    }

    Context 'TrimMode' {
        BeforeAll {
            $template = "<a>  `n`n    {{- 1 -}}  `n`n</a>"
        }

        It 'trims all whitespace by default' {
            Invoke-Loom -Template $template | Should-BeString -CaseSensitive '<a>1</a>'
        }

        It 'trims all whitespace with All' {
            Invoke-Loom -Template $template -TrimMode All | Should-BeString -CaseSensitive '<a>1</a>'
        }

        It 'trims spaces, tabs and one line break with Line' {
            Invoke-Loom -Template $template -TrimMode Line | Should-BeString -CaseSensitive "<a>  `n1`n</a>"
        }

        It 'trims one Windows line break with Line' {
            Invoke-Loom -Template "a`r`n`r`n {{- 1 -}} `r`n`r`nb" -TrimMode Line | Should-BeString -CaseSensitive "a`r`n1`r`nb"
        }

        It 'trims only spaces and tabs with Space' {
            Invoke-Loom -Template "<a>`t `n`t {{- 1 -}} `t`n `t</a>" -TrimMode Space | Should-BeString -CaseSensitive "<a>`t `n1`n `t</a>"
        }

        It 'throws for an unknown trim mode' {
            { Invoke-Loom -Template 'x' -TrimMode 'Some' } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
        }
    }

    Context 'Input' {
        It 'accepts the template from the pipeline' {
            'Hi {{ var:name }}' | Invoke-Loom -Variables @{ name = 'John' } | Should-BeString -CaseSensitive 'Hi John'
        }

        It 'accepts the template as the first positional argument' {
            Invoke-Loom 'Hi {{ var:name }}' -Variables @{ name = 'John' } | Should-BeString -CaseSensitive 'Hi John'
        }

        It 'can be called with the loom alias' {
            loom -Template '{{ "x" }}' | Should-BeString -CaseSensitive 'x'
        }

        It 'reads the template from a file with -Path' {
            $expected = Get-Content -Path (Join-Path $fixtures 'expected.txt') -Raw
            $result = Invoke-Loom -Path (Join-Path $fixtures 'template.txt') -Variables @{ name = 'John'; items = @('a', 'b', 'c') }
            $result | Should-BeString -CaseSensitive $expected
        }

        It 'returns a file with no expressions unchanged' {
            $path = Join-Path $fixtures 'plain.txt'
            Invoke-Loom -Path $path | Should-BeString -CaseSensitive (Get-Content -Path $path -Raw)
        }

        It 'throws when the -Path file does not exist' {
            { Invoke-Loom -Path (Join-Path $fixtures 'missing.txt') } | Should-Throw -ExceptionMessage "The template file '*missing.txt' doesn't exist."
        }

        It 'reads the -Path file as UTF-8' {
            $expected = "caf$([char]0xE9)"
            Invoke-Loom -Path (Join-Path $fixtures 'include/utf8.txt') | Should-BeString -CaseSensitive $expected
        }

        It 'reads a -Path file with a UTF-8 byte order mark' {
            Invoke-Loom -Path (Join-Path $fixtures 'bom.txt') -Variables @{ name = 'John' } | Should-BeString -CaseSensitive 'Hello, John!'
        }
    }

    Context 'Dictionary literals' {
        It 'creates a dictionary, output as compact JSON' {
            Invoke-Loom -Template '{{ <name: "John", age: 42> }}' | Should-BeString -CaseSensitive '{"name":"John","age":42}'
        }

        It 'creates an empty dictionary' {
            Invoke-Loom -Template '{{ <> | is:dict }}' | Should-BeString -CaseSensitive 'true'
            Invoke-Loom -Template '{{ <> }}' | Should-BeString -CaseSensitive '{}'
        }

        It 'keeps the order of its keys' {
            Invoke-Loom -Template '{{ <z: 1, a: 2, m: 3> }}' | Should-BeString -CaseSensitive '{"z":1,"a":2,"m":3}'
        }

        It 'allows expressions and pipelines as values' {
            Invoke-Loom -Template '{{ <name: var:name | string:upper, count: var:items | array:length> }}' -Variables @{ name = 'john'; items = @(1, 2) } | Should-BeString -CaseSensitive '{"name":"JOHN","count":2}'
        }

        It 'allows separators and brackets inside values' {
            Invoke-Loom -Template '{{ <a: "x" | string:append(",|;:<>")> }}' | Should-BeString -CaseSensitive '{"a":"x,|;:<>"}'
        }

        It 'allows values of each type, including null' {
            Invoke-Loom -Template '{{ <s: "a", i: 1, d: 1.5, b: true, n: null, list: [1, 2], dict: <x: "y">> }}' | Should-BeString -CaseSensitive '{"s":"a","i":1,"d":1.5,"b":true,"n":null,"list":[1,2],"dict":{"x":"y"}}'
        }

        It 'keeps a single-item array as a value' {
            Invoke-Loom -Template '{{ <list: ["a"]> | dict:get("list") | is:array }}' | Should-BeString -CaseSensitive 'true'
        }

        It 'works with the dict actions, with case-insensitive keys' {
            Invoke-Loom -Template '{{ <name: "John"> | dict:get("NAME") }}' | Should-BeString -CaseSensitive 'John'
            Invoke-Loom -Template '{{ <name: "John"> | dict:contains("name") }}' | Should-BeString -CaseSensitive 'true'
            Invoke-Loom -Template '{{ <a: 1, b: 2> | dict:length }}' | Should-BeString -CaseSensitive '2'
        }

        It 'can be an array item, and set as a variable' {
            Invoke-Loom -Template '{{ [<a: 1>, <a: 2>] | foreach(each:value | dict:get("a")) | array:join(",") }}' | Should-BeString -CaseSensitive '1,2'
            Invoke-Loom -Template '{{ <a: 1> | var("d"); var:d | dict:get("a") }}' | Should-BeString -CaseSensitive '1'
        }

        It 'can be an argument' {
            Invoke-Loom -Template '{{ eq(<a: 1>, null) }}' | Should-BeString -CaseSensitive 'false'
        }

        It 'outputs each dictionary of an array on its own line' {
            $expected = @('{"a":1}', '{"b":2}') -join [System.Environment]::NewLine
            Invoke-Loom -Template '{{ [<a: 1>, <b: 2>] }}' | Should-BeString -CaseSensitive $expected
        }

        It 'allows bare keys with <Name>' -ForEach @(
            @{ Name = 'letters and digits'; Key = 'abc123' }
            @{ Name = 'a leading digit'; Key = '9lives' }
            @{ Name = 'an underscore'; Key = '_private' }
        ) {
            Invoke-Loom -Template "{{ <$($Key): 1> }}" | Should-BeString -CaseSensitive "{`"$($Key)`":1}"
        }

        It 'allows any key in quotes' {
            Invoke-Loom -Template '{{ <"first name": 1, ''a:b'': 2, "last-name": 3, "x.y": 4> }}' | Should-BeString -CaseSensitive '{"first name":1,"a:b":2,"last-name":3,"x.y":4}'
        }

        It 'ignores a trailing comma' {
            Invoke-Loom -Template '{{ <a: 1,> }}' | Should-BeString -CaseSensitive '{"a":1}'
        }

        It 'is ignored inside strings' {
            Invoke-Loom -Template '{{ "<a: 1>" }}' | Should-BeString -CaseSensitive '<a: 1>'
        }

        It 'throws for <Name>' -ForEach @(
            @{ Name = 'an entry without a key'; Template = '{{ <a 1> }}'; Message = "Dictionary item 1 has no key: 'a 1'. Use key: value." }
            @{ Name = 'an empty key'; Template = '{{ <: 1> }}'; Message = "Dictionary item 1 has no key: ': 1'. Use key: value." }
            @{ Name = 'an empty quoted key'; Template = '{{ <"": 1> }}'; Message = 'Dictionary item 1 has an empty key.' }
            @{ Name = 'an entry without a value'; Template = '{{ <a: > }}'; Message = "Dictionary item 1 ('a') has no value. Use null for no value." }
            @{ Name = 'an empty entry'; Template = '{{ <a: 1,, b: 2> }}'; Message = 'Dictionary item 2 is empty. Remove the extra comma.' }
            @{ Name = 'a duplicate key'; Template = '{{ <a: 1, b: 2, a: 3> }}'; Message = "Dictionary item 3 has a duplicate key: 'a'." }
            @{ Name = 'a duplicate key in another case'; Template = '{{ <a: 1, A: 2> }}'; Message = "Dictionary item 2 has a duplicate key: 'A'." }
            @{ Name = 'a bare key with a space'; Template = '{{ <first name: 1> }}'; Message = "Dictionary item 1 has an invalid key: 'first name'. Keys without quotes can only have letters, digits and '_'; put any other key in quotes." }
            @{ Name = 'a bare key with a dash'; Template = '{{ <first-name: 1> }}'; Message = "Dictionary item 1 has an invalid key: 'first-name'.*" }
            @{ Name = 'a bare key with a dot'; Template = '{{ <a.b: 1> }}'; Message = "Dictionary item 1 has an invalid key: 'a.b'.*" }
            @{ Name = 'a bare key with a bracket'; Template = '{{ <a(b): 1> }}'; Message = "Dictionary item 1 has an invalid key: 'a(b)'.*" }
            @{ Name = 'a piped value'; Template = '{{ "x" | <a: 1> }}'; Message = 'Cannot provide a value to a dictionary literal.' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage $Message
        }

        It 'throws for an unclosed dictionary' {
            { Invoke-Loom -Template '{{ <a: 1 }}' } | Should-Throw -ExceptionMessage "Unrecognised expression: '<a: 1'*"
        }

        It 'counts as a level of nesting' {
            Invoke-Loom -Template '{{ <a: <b: 1>> }}' -Depth 2 | Should-BeString -CaseSensitive '{"a":{"b":1}}'
            { Invoke-Loom -Template '{{ <a: <b: 1>> }}' -Depth 1 } | Should-Throw -ExceptionMessage 'The expression exceeds the maximum nesting depth of 1.'
        }
    }

    Context 'Array literals' {
        BeforeAll {
            $variables = @{ count = 3; name = 'john'; list = @(1, 2); other = @(3) }
        }

        It 'creates an array of literals' {
            Invoke-Loom -Template '{{ [1, 2, 3] | array:join(",") }}' | Should-BeString -CaseSensitive '1,2,3'
        }

        It 'returns a real array, even for one or no items' {
            Invoke-Loom -Template '{{ [5] | is:array }}' | Should-BeString -CaseSensitive 'true'
            Invoke-Loom -Template '{{ [] | is:array }}' | Should-BeString -CaseSensitive 'true'
            Invoke-Loom -Template '{{ [] | array:length }}' | Should-BeString -CaseSensitive '0'
        }

        It 'allows expressions and pipelines as items' {
            Invoke-Loom -Template '{{ [1, 2, var:count] | array:join(",") }}' -Variables $variables | Should-BeString -CaseSensitive '1,2,3'
            Invoke-Loom -Template '{{ ["a", var:name | string:upper] | array:join(" ") }}' -Variables $variables | Should-BeString -CaseSensitive 'a JOHN'
        }

        It 'allows items of each type' -ForEach @(
            @{ Template = '{{ ["a", "b"] | array:join }}'; Expected = 'a b' }
            @{ Template = '{{ [1.5, 2.5] | array:join }}'; Expected = '1.5 2.5' }
            @{ Template = '{{ [true, false] | array:join }}'; Expected = 'true false' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive $Expected
        }

        It 'works with array actions' {
            Invoke-Loom -Template '{{ [1, 2] | array:contains(2) }}' | Should-BeString -CaseSensitive 'true'
            Invoke-Loom -Template '{{ ["a", "b"] | where(each:value | eq("b")) | array:join }}' | Should-BeString -CaseSensitive 'b'
        }

        It 'can be used as an argument' {
            Invoke-Loom -Template '{{ coalesce(null, [1, 2]) | array:length }}' | Should-BeString -CaseSensitive '2'
        }

        It 'can use each:value inside a loop' {
            Invoke-Loom -Template '{{ int:range(3) | foreach([each:value, 0] | array:join("-")) | array:join(",") }}' | Should-BeString -CaseSensitive '1-0,2-0,3-0'
        }

        It 'allows nested arrays, without flattening them' {
            Invoke-Loom -Template '{{ [[1, 2], [3]] | array:length }}' | Should-BeString -CaseSensitive '2'
            Invoke-Loom -Template '{{ [[1, 2], [3]] | array:get(0) | array:join("+") }}' | Should-BeString -CaseSensitive '1+2'
            Invoke-Loom -Template '{{ [var:list, var:other] | array:get(1) | is:array }}' -Variables $variables | Should-BeString -CaseSensitive 'true'
        }

        It 'does not split on | , [ or ] inside strings' {
            Invoke-Loom -Template '{{ ["a|b", "c,d", "]["] | array:join(";") }}' | Should-BeString -CaseSensitive 'a|b;c,d;]['
        }

        It 'ignores a trailing comma' {
            Invoke-Loom -Template '{{ [1, 2,] | array:length }}' | Should-BeString -CaseSensitive '2'
        }

        It 'throws for more than one bracketed group' {
            { Invoke-Loom -Template '{{ [1][2] }}' } | Should-Throw -ExceptionMessage 'Unrecognised expression: ''`[1`]`[2`]''.*'
        }

        It 'throws for items of different types: <Template>' -ForEach @(
            @{ Template = '{{ [1, 2.5, "a"] }}'; Message = 'item 3 is `[string`], but item 1 is `[int`]' }
            @{ Template = '{{ [2.5, true] }}'; Message = 'item 2 is `[bool`], but item 1 is `[decimal`]' }
            @{ Template = '{{ [1, "a"] }}'; Message = 'item 2 is `[string`], but item 1 is `[int`]' }
            @{ Template = '{{ ["a", "b", true] }}'; Message = 'item 3 is `[bool`], but item 1 is `[string`]' }
            @{ Template = '{{ [[1], 1] }}'; Message = 'item 2 is `[int`], but item 1 is `[array`]' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "Array items must all be the same type: $($Message)."
        }

        It 'makes mixed numbers the widest type: <Template> is <Expected>' -ForEach @(
            @{ Template = '[1, 2]'; Expected = 'Int32,Int32' }
            @{ Template = '[1, 2.5]'; Expected = 'Decimal,Decimal' }
            @{ Template = '[2.5, 1]'; Expected = 'Decimal,Decimal' }
            @{ Template = '[1, 5000000000]'; Expected = 'Int64,Int64' }
            @{ Template = '[5000000000, 1]'; Expected = 'Int64,Int64' }
            @{ Template = '[1, 5000000000, 2.5]'; Expected = 'Decimal,Decimal,Decimal' }
            @{ Template = '[2.5, 1, 5000000000]'; Expected = 'Decimal,Decimal,Decimal' }
            @{ Template = '[var:big, int:add(1, 1)]'; Expected = 'Int64,Int64' }
            @{ Template = '[9007199254740994, 2.5]'; Expected = 'Decimal,Decimal' }

            # each array is worked out on its own
            @{ Template = '[[1], [2.5]] | array:get(0)'; Expected = 'Int32' }

            # and one that isn't written in the template is left alone
            @{ Template = 'var:mixed'; Expected = 'Int32,Double' }
        ) {
            $context = New-TestContext 'arrays'
            $context | Get-LoomNamespace -Collection 'acme' -Name 'arrays' |
                Register-LoomAction -Name 'types' -Type Filter -ScriptBlock { "$($Loom.Value.GetType().Name) $(@($Loom.Value | ForEach-Object { $_.GetType().Name }) -join ',')" }

            Invoke-Loom -Template "{{ $Template | acme.arrays:types }}" -Context $context -Variables @{ big = [long]5; mixed = @(1, 2.5) } |
                Should-BeString -CaseSensitive "Object[] $Expected"
        }

        It 'keeps the values of mixed numbers' {
            Invoke-Loom -Template '{{ [1, 5000000000, 2.5] | array:join(" ") }}' | Should-BeString -CaseSensitive '1 5000000000 2.5'
        }

        It 'keeps every digit of a long, and makes doubles decimals' {
            $context = New-TestContext 'digits'
            $context | Get-LoomNamespace -Collection 'acme' -Name 'digits' |
                Register-LoomAction -Name 'type' -Type Filter -ScriptBlock { $Loom.Value.GetType().Name }

            Invoke-Loom -Template '{{ [9007199254740993, 2.5] | array:join(" ") }}' | Should-BeString -CaseSensitive '9007199254740993 2.5'
            Invoke-Loom -Template '{{ [var:price] | array:get(0) | acme.digits:type }}' -Context $context -Variables @{ price = 9.99 } | Should-BeString -CaseSensitive 'Decimal'
        }

        It 'throws for a double that a decimal can''t hold' {
            { Invoke-Loom -Template '{{ [1, var:big] }}' -Variables @{ big = 1e40 } } | Should-Throw -ExceptionMessage "Array item 2 doesn't fit in a ``[decimal``]: 1E+40."
        }

        It 'leaves the pass for a break() part-way through an array' {
            Invoke-Loom -Template '{{ @foreach [1, 2] }}a{{ [1, break(), "x"] }}b{{ @end }}c' | Should-BeString -CaseSensitive 'ac'
        }

        It 'throws at the first wrong item, without evaluating the rest: <Template>' -ForEach @(
            @{ Template = '[1, "a", throw("evaluated")]'; Message = 'Array items must all be the same type: item 2 is `[string`], but item 1 is `[int`].' }
            @{ Template = '[1, null, throw("evaluated")]'; Message = 'Array item 2 is null, but array items can''t be null.' }
        ) {
            { Invoke-Loom -Template "{{ $Template }}" } | Should-Throw -ExceptionMessage $Message
        }

        It 'throws for null items: <Template>' -ForEach @(
            @{ Template = '{{ [1, null] }}' }
            @{ Template = '{{ [1, var:empty] }}' }
        ) {
            { Invoke-Loom -Template $Template -Variables @{ empty = $null } } | Should-Throw -ExceptionMessage "Array item 2 is null, but array items can't be null."
        }

        It 'throws for empty items: <Template>' -ForEach @(
            @{ Template = '{{ [1, , 3] }}'; Item = 2 }
            @{ Template = '{{ [, 1] }}'; Item = 1 }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "Array item $($Item) is empty. Use null for no value, or remove the extra comma."
        }

        It 'throws for a piped value' {
            { Invoke-Loom -Template '{{ "a" | [1] }}' } | Should-Throw -ExceptionMessage 'Cannot provide a value to an array literal.'
        }

        It 'counts towards the nesting depth' {
            Invoke-Loom -Template '{{ [[1]] | array:length }}' -Depth 2 | Should-BeString -CaseSensitive '1'
            { Invoke-Loom -Template '{{ [[1]] }}' -Depth 1 } | Should-Throw -ExceptionMessage 'The expression exceeds the maximum nesting depth of 1.'
        }

        It 'applies access rules to the actions inside' {
            $context = New-LoomContext | Deny-LoomNamespace -Namespace 'env' -PassThru
            { Invoke-Loom -Template '{{ [env:PATH] }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'env:PATH' is not allowed."
        }
    }

    Context 'Literals' {
        It 'outputs a <Name> literal' -ForEach @(
            @{ Name = 'single-quoted string'; Template = "{{ 'hello world' }}"; Expected = 'hello world' }
            @{ Name = 'double-quoted string'; Template = '{{ "hello world" }}'; Expected = 'hello world' }
            @{ Name = 'integer'; Template = '{{ 42 }}'; Expected = '42' }
            @{ Name = 'negative integer'; Template = '{{ -7 }}'; Expected = '-7' }
            @{ Name = 'true'; Template = '{{ true }}'; Expected = 'true' }
            @{ Name = 'false'; Template = '{{ FALSE }}'; Expected = 'false' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive $Expected
        }

        It 'outputs an empty string for a null literal' {
            Invoke-Loom -Template '{{ null }}' | Should-BeEmptyString
        }

        It 'keeps a string literal containing a pipe as one value' {
            Invoke-Loom -Template '{{ "a | b" }}' | Should-BeString -CaseSensitive 'a | b'
        }

        It 'throws when a literal is used after the start of a pipeline' {
            { Invoke-Loom -Template '{{ "a" | "b" }}' } | Should-Throw -ExceptionMessage "Cannot provide a value to a literal value: 'b'"
        }
    }

    Context 'Variables' {
        It 'outputs a variable' {
            Invoke-Loom -Template '{{ var:name }}' -Variables @{ name = 'John' } | Should-BeString -CaseSensitive 'John'
        }

        It 'outputs a variable through the v alias' {
            Invoke-Loom -Template '{{ v:name }}' -Variables @{ name = 'John' } | Should-BeString -CaseSensitive 'John'
        }

        It 'outputs an empty string for a null variable' {
            Invoke-Loom -Template '[{{ var:empty }}]' -Variables @{ empty = $null } | Should-BeString -CaseSensitive '[]'
        }

        It 'outputs each item of an array variable on its own line' {
            $expected = @('1', '2', '3') -join [System.Environment]::NewLine
            Invoke-Loom -Template '{{ var:items }}' -Variables @{ items = @(1, 2, 3) } | Should-BeString -CaseSensitive $expected
        }

        It 'can set a variable in one expression and read it in a later one' {
            Invoke-Loom -Template '{{ "John" | var("name") }}Hi {{ var:name }}' | Should-BeString -CaseSensitive 'Hi John'
        }

        It 'outputs the value when setting a variable with passthru' {
            Invoke-Loom -Template '{{ "John" | var("name", true) }}' | Should-BeString -CaseSensitive 'John'
        }
    }

    Context 'Missing variables' {
        It 'throws for a variable that does not exist: <Template>' -ForEach @(
            @{ Template = '{{ var:missing }}' }
            @{ Template = '{{ v:missing }}' }
            @{ Template = '{{ var:missing | string:upper }}' }
            @{ Template = '{{ string:upper(var:missing) }}' }
            @{ Template = '{{ var:missing | isnull }}' }
            @{ Template = '{{ var:missing | string:isempty }}' }
            @{ Template = '{{ var:missing | eq(null) }}' }
            @{ Template = '{{ 1 | gt(var:missing) }}' }
            @{ Template = '{{ [var:missing] }}' }
            @{ Template = '{{ dict:get(<a: var:missing>, "a") }}' }
            @{ Template = '{{ @if var:missing }}x{{ @end }}' }
            @{ Template = '{{ @foreach var:missing }}x{{ @end }}' }
            @{ Template = '{{ @while var:missing }}x{{ @end }}' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "Variable 'missing' doesn't exist. Use 'default' for a fallback, or 'hasvar' to check for it."
        }

        It 'only throws for what runs' {
            Invoke-Loom -Template '{{ @if false }}{{ var:missing }}{{ @else }}a{{ @end }}{{ true | ternary("b", var:missing) }}' | Should-BeString -CaseSensitive 'ab'
        }

        It 'accepts one given directly to default or coalesce: <Template>' -ForEach @(
            @{ Template = '{{ var:missing | default("x") }}' }
            @{ Template = '{{ v:missing | c:default("x") }}' }
            @{ Template = '{{ default(var:missing, "x") }}' }
            @{ Template = '{{ var:missing | coalesce("x") }}' }
            @{ Template = '{{ coalesce(var:missing, v:other, "x") }}' }
            @{ Template = '{{ null | coalesce(var:missing, "x", var:other) }}' }
            @{ Template = '{{ var:missing | default("X") | string:lower }}' }
            @{ Template = '{{ string:lower(var:missing | default("X")) }}' }
            @{ Template = '{{ coalesce(var:missing | default(null), "x") }}' }
            @{ Template = '{{ @if var:missing | default(true) }}x{{ @end }}' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive 'x'
        }

        It 'returns null for an optional variable' {
            Invoke-Loom -Template '{{ var:missing | default(null) | isnull }},{{ coalesce(var:missing, var:other) | isnull }}' | Should-BeString -CaseSensitive 'true,true'
        }

        It 'throws for one not given directly to default or coalesce: <Template>' -ForEach @(
            @{ Template = '{{ var:missing | string:upper | default("x") }}' }
            @{ Template = '{{ default(var:missing | string:upper, "x") }}' }
            @{ Template = '{{ coalesce(string:upper(var:missing), "x") }}' }
            @{ Template = '{{ null | default(var:missing) }}' }
            @{ Template = '{{ var:other | default(var:missing) }}' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "Variable 'missing' doesn't exist.*"
        }

        It 'still throws for other mistakes before default: <Template>' -ForEach @(
            @{ Template = '{{ var:missing(1) | default("x") }}'; Message = "Cannot provide arguments to property action 'var:missing'." }
            @{ Template = '{{ var:missing | default }}'; Message = "The 'core:default' action *" }
            @{ Template = '{{ each:value | default("x") }}'; Message = "'each:value' can only be used inside a loop." }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage $Message
        }

        It 'throws for a blocked variable, even with a fallback: <Template>' -ForEach @(
            @{ Template = '{{ var:secret | default("x") }}' }
            @{ Template = '{{ default(var:secret, "x") }}' }
            @{ Template = '{{ coalesce(null, var:secret, "x") }}' }
            @{ Template = '{{ hasvar("secret") }}' }
        ) {
            $context = New-LoomContext | Deny-LoomAction -Namespace 'var' -Name 'secret' -PassThru
            { Invoke-Loom -Template $Template -Context $context } | Should-Throw -ExceptionMessage "Access to 'var:secret' is not allowed."
        }

        It 'throws for a blocked default' {
            $context = New-LoomContext | Deny-LoomAction -Namespace 'core' -Name 'default' -PassThru
            { Invoke-Loom -Template '{{ var:missing | default("x") }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'core:default' is not allowed."
        }

        It "doesn't treat another namespace's default as a fallback" {
            $context = New-TestContext 'custom'
            $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'default' -Type Filter -ScriptBlock { 'custom' }
            { Invoke-Loom -Template '{{ var:missing | acme.custom:default }}' -Context $context } | Should-Throw -ExceptionMessage "Variable 'missing' doesn't exist.*"
            { Invoke-Loom -Template '{{ acme.custom:default(var:missing) }}' -Context $context } | Should-Throw -ExceptionMessage "Variable 'missing' doesn't exist.*"
            { Invoke-Loom -Template '{{ var:missing | default }}' -Context $context -DefaultNamespace 'acme.custom' } | Should-Throw -ExceptionMessage "Variable 'missing' doesn't exist.*"
        }
    }

    Context 'MissingVariable' {
        It 'uses null for a missing variable' {
            Invoke-Loom -Template '[{{ var:missing }}]{{ vars(["missing"]) }}{{ var:missing | isnull | ternary("x", "y") }}{{ hasvar("missing") }}' -MissingVariable Null | Should-BeString -CaseSensitive '[]{"missing":null}xfalse'
        }

        It 'throws with Error' {
            { Invoke-Loom -Template '{{ var:missing }}' -MissingVariable Error } | Should-Throw -ExceptionMessage "Variable 'missing' doesn't exist.*"
        }

        It 'still throws for each outside a loop' {
            { Invoke-Loom -Template '{{ each:index }}' -MissingVariable Null } | Should-Throw -ExceptionMessage "'each:index' can only be used inside a loop."
        }

        It 'throws for an unknown value' {
            { Invoke-Loom -Template 'x' -MissingVariable 'Some' } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
        }
    }

    Context 'Hasvar' {
        It 'returns whether a variable exists, including a null one' {
            Invoke-Loom -Template '{{ hasvar("a") }},{{ "A" | hasvar }},{{ hasvar("n") }},{{ hasvar("b") }}' -Variables @{ a = 1; n = $null } | Should-BeString -CaseSensitive 'true,true,true,false'
        }

        It 'can be used as a condition' {
            Invoke-Loom -Template '{{ @if hasvar("a") }}{{ var:a }}{{ @end }}{{ @if hasvar("b") | not }}none{{ @end }}' -Variables @{ a = 1 } | Should-BeString -CaseSensitive '1none'
        }

        It 'looks in every scope' {
            Invoke-Loom -Template '{{ @foreach [1] }}{{ 1 | var("in"); hasvar("in"); hasvar("out") }}{{ @end }}{{ hasvar("in") }}' -Variables @{ out = 1 } | Should-BeString -CaseSensitive 'truetruefalse'
        }

        It 'throws for <Name>' -ForEach @(
            @{ Name = 'no name'; Template = '{{ hasvar }}'; Message = "The 'core:hasvar' action *" }
            @{ Name = 'null'; Template = '{{ hasvar(null) }}'; Message = "The 'core:hasvar' action argument 1 can't be null." }
            @{ Name = 'a number'; Template = '{{ hasvar(1) }}'; Message = "The 'core:hasvar' action argument 1 must be *" }
            @{ Name = 'an invalid name'; Template = '{{ hasvar("a-b") }}'; Message = "Invalid variable name: 'a-b'.*" }
            @{ Name = 'an empty name'; Template = '{{ hasvar("") }}'; Message = "Invalid variable name: ''.*" }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage $Message
        }
    }

    Context 'Each outside a loop' {
        It 'throws for each:<Name>' -ForEach @(
            @{ Name = 'value' }
            @{ Name = 'index' }
        ) {
            { Invoke-Loom -Template "{{ each:$Name }}" } | Should-Throw -ExceptionMessage "'each:$Name' can only be used inside a loop."
            { Invoke-Loom -Template "{{ @foreach [1] }}{{ @end }}{{ each:$Name }}" } | Should-Throw -ExceptionMessage "'each:$Name' can only be used inside a loop."
        }

        It 'throws for each:value in a @while or @do, even inside a @foreach' -ForEach @(
            @{ Template = '{{ @while true }}{{ each:value }}{{ @end }}' }
            @{ Template = '{{ @do }}{{ each:value }}{{ @until true }}' }
            @{ Template = '{{ @foreach [1] }}{{ @do }}{{ @until each:value | eq(1) }}{{ @end }}' }
            @{ Template = '{{ @foreach [1] }}{{ @while true }}{{ each:value }}{{ @end }}{{ @end }}' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "'each:value' can't be used in a loop that only has 'each:index', such as '@while' or '@do'."
        }

        It 'keeps the item of a @foreach inside or around a @while' {
            Invoke-Loom -Template '{{ 0 | var("i") }}{{ @foreach ["a"] }}{{ @while var:i | lt(2) }}{{ @foreach ["b"] }}{{ each:value }}{{ @end }}{{ var:i | int:add(1) | var("i") }}{{ @end }}{{ each:value }}{{ @end }}' | Should-BeString -CaseSensitive 'bba'
        }

        It 'allows an item that is null' {
            Invoke-Loom -Template '{{ @foreach var:items }}[{{ each:value }}]{{ @end }}' -Variables @{ items = @('a', $null) } | Should-BeString -CaseSensitive '[a][]'
        }
    }

    Context 'Variable names' {
        It 'allows letters, digits and underscores' {
            $accented = "caf$([char]0xE9)"
            $variables = @{ first_name = 'a'; '1st' = 'b'; 2 = 'c'; $accented = 'd' }
            Invoke-Loom -Template "{{ var:first_name; var:1st; var:2; var:$accented }}" -Variables $variables | Should-BeString -CaseSensitive 'abcd'
        }

        It 'throws for the name <Name>, wherever it is created' -ForEach @(
            @{ Name = 'first-name' }
            @{ Name = 'a.b' }
            @{ Name = 'first name' }
            @{ Name = 'a:b' }
            @{ Name = "a`n" }
        ) {
            $message = "Invalid variable name: '$Name'. Names can only have letters, digits and '_'."
            $path = [System.IO.Path]::GetFullPath((Join-Path $fixtures 'include/empty.txt')).Replace('\', '/')

            { Invoke-Loom -Template 'x' -Variables @{ $Name = 1 } } | Should-Throw -ExceptionMessage $message
            { New-LoomContext -Variables @{ $Name = 1 } } | Should-Throw -ExceptionMessage $message
            { Invoke-Loom -Template '{{ 1 | var(var:n) }}' -Variables @{ n = $Name } } | Should-Throw -ExceptionMessage $message
            { Invoke-Loom -Template '{{ vars([var:n]) }}' -Variables @{ n = $Name } } | Should-Throw -ExceptionMessage $message
            { Invoke-Loom -Template '{{ template:include(var:p, var:v) }}' -IncludePath (Join-Path $fixtures 'include') -Variables @{ p = $path; v = @{ $Name = 1 } } } | Should-Throw -ExceptionMessage $message
        }

        It 'leaves a supplied context untouched when a name is invalid' {
            $context = New-LoomContext
            { Invoke-Loom -Template 'x' -Context $context -Variables @{ a = 1; 'b-c' = 2 } } | Should-Throw
            $context.Variables.Count | Should-Be 0
        }
    }

    Context 'Supplied variables' {
        It "doesn't change the supplied hashtable" {
            $variables = @{ a = 1 }
            Invoke-Loom -Template '{{ 2 | var("a"); 3 | var("b"); var:a; var:b }}' -Variables $variables | Should-BeString -CaseSensitive '23'
            $variables.Count | Should-Be 1
            $variables.a | Should-Be 1
        }

        It "doesn't change a hashtable supplied to New-LoomContext, but keeps variables in the context" {
            $variables = @{ a = 1 }
            $context = New-LoomContext -Variables $variables
            $null = Invoke-Loom -Template '{{ 2 | var("a") }}' -Context $context
            Invoke-Loom -Template '{{ var:a }}' -Context $context | Should-BeString -CaseSensitive '2'
            $variables.a | Should-Be 1
        }
    }

    Context 'Scopes' {
        It 'removes a variable created inside foreach once the loop ends' {
            Invoke-Loom -Template '[{{ ["a", "b"] | foreach(each:value | var("last")); hasvar("last") }}]' | Should-BeString -CaseSensitive '[false]'
        }

        It 'removes a variable created inside where once the loop ends' {
            Invoke-Loom -Template '[{{ ["a", "b"] | where(each:value | var("last", true) | eq("a")) | var("kept"); hasvar("last") }}]' | Should-BeString -CaseSensitive '[false]'
        }

        It 'gives each item a new scope' {
            Invoke-Loom -Template '{{ ["a", "b"] | foreach(var:seen | default("none") | string:append(each:value | var("seen", true))) | array:join(",") }}' | Should-BeString -CaseSensitive 'nonea,noneb'
        }

        It 'updates a variable that exists outside the loop' {
            Invoke-Loom -Template '{{ 0 | var("total"); [3, 8, 1] | foreach(var:total | int:add(each:value) | var("total")); var:total }}' | Should-BeString -CaseSensitive '12'
        }

        It 'updates a variable supplied with -Variables' {
            Invoke-Loom -Template '{{ ["a", "b"] | foreach(each:value | var("last")); var:last }}' -Variables @{ last = '' } | Should-BeString -CaseSensitive 'b'
        }

        It 'reads outer variables inside a loop' {
            Invoke-Loom -Template '{{ ["a", "b"] | foreach(each:value | string:append(var:suffix)) | array:join(",") }}' -Variables @{ suffix = '!' } | Should-BeString -CaseSensitive 'a!,b!'
        }

        It 'keeps the outer item in nested loops' {
            Invoke-Loom -Template '{{ var:a | foreach(var:b | foreach(each:value) | array:join("") | string:append(each:value)) | array:join(",") }}' -Variables @{ a = @('x', 'y'); b = @('1', '2') } | Should-BeString -CaseSensitive '12x,12y'
        }

        It 'keeps the outer index in nested loops' {
            Invoke-Loom -Template '{{ ["x", "y"] | foreach(["1", "2"] | foreach(each:index) | array:length | int:add(each:index)) | array:join(",") }}' | Should-BeString -CaseSensitive '2,3'
        }

        It 'closes the scope when the loop throws' {
            $context = New-LoomContext
            { Invoke-Loom -Template '{{ [1] | foreach(each:value | var("x") | int:add(1)) }}' -Context $context } | Should-Throw
            Invoke-Loom -Template '[{{ hasvar("x") }}]' -Context $context | Should-BeString -CaseSensitive '[false]'
            $context.Scopes.Count | Should-Be 0
        }

        It "doesn't keep loop variables in a supplied context" {
            $context = New-LoomContext
            Invoke-Loom -Template '{{ [1] | foreach(each:value | var("x")) }}' -Context $context | Out-Null
            $context.Variables.ContainsKey('x') | Should-BeFalse
        }
    }

    Context 'Vars' {
        It 'returns every variable, sorted by name' {
            Invoke-Loom -Template '{{ 3 | var("c"); vars }}' -Variables @{ b = 'two'; A = 1; n = $null } | Should-BeString -CaseSensitive '{"A":1,"b":"two","c":3,"n":null}'
        }

        It 'returns an empty dictionary when there are no variables' {
            Invoke-Loom -Template '{{ vars }}{{ vars() }}' | Should-BeString -CaseSensitive '{}{}'
        }

        It 'merges the scopes, with the innermost winning' {
            # a loop can't hide an outer variable from a template, so check the scopes directly
            $context = New-LoomContext -Variables @{ x = 'outer'; y = 1 }
            $context.Scopes.Add(@{ X = 'middle' })
            $context.Scopes.Add(@{ x = 'inner'; z = 2 })
            & (Get-Module Loom) { param($c) ConvertTo-LoomString -Value (Get-LoomVisibleVariable -Context $c) } $context | Should-BeString '{"x":"inner","y":1,"z":2}'
        }

        It "includes a loop's variables only inside the loop" {
            Invoke-Loom -Template '{{ @foreach [1, 2] }}{{ each:value | var("i"); vars }}{{ @end }}{{ vars }}' -Variables @{ a = 0 } | Should-BeString -CaseSensitive '{"a":0,"i":1}{"a":0,"i":2}{"a":0}'
        }

        It 'returns a copy, which later changes do not affect' {
            Invoke-Loom -Template '{{ vars | var("all"); 2 | var("a"); var:all }}' -Variables @{ a = 1 } | Should-BeString -CaseSensitive '{"a":1}'
        }

        It 'returns only the named variables, in the order given' {
            Invoke-Loom -Template '{{ vars(["c", "a", "n", "A"]) }}' -Variables @{ a = 1; b = 2; c = 3; n = $null } | Should-BeString -CaseSensitive '{"c":3,"a":1,"n":null}'
        }

        It 'throws for a named variable that does not exist' {
            { Invoke-Loom -Template '{{ vars(["a", "missing"]) }}' -Variables @{ a = 1 } } | Should-Throw -ExceptionMessage "Variable 'missing' doesn't exist. Use 'default' for a fallback, or 'hasvar' to check for it."
        }

        It 'takes the names from a pipeline or a variable' {
            Invoke-Loom -Template '{{ var:names | vars }}{{ vars(var:names) }}' -Variables @{ names = @('a'); a = 1 } | Should-BeString -CaseSensitive '{"a":1}{"a":1}'
        }

        It 'returns an empty dictionary for no names' {
            Invoke-Loom -Template '{{ vars([]) }}' -Variables @{ a = 1 } | Should-BeString -CaseSensitive '{}'
        }

        It 'keeps arrays as they are' {
            Invoke-Loom -Template '{{ vars }}{{ vars(["one"]) }}' -Variables @{ one = @('x') } | Should-BeString -CaseSensitive '{"one":["x"]}{"one":["x"]}'
        }

        It 'throws for names that are not an array' {
            { Invoke-Loom -Template '{{ vars("a") }}' } | Should-Throw -ExceptionMessage "The 'core:vars' action argument 1 must be ``[array``], but got ``[string``]."
        }

        It 'throws for an item that is not a name' -ForEach @(
            @{ Names = '[1]' }
            @{ Names = '[""]' }
        ) {
            { Invoke-Loom -Template "{{ vars($Names) }}" } | Should-Throw -ExceptionMessage "The 'core:vars' action argument 1 must be an array of variable names, but item 1 isn't a name."
        }

        It 'leaves out variables the access rules block' {
            $context = New-LoomContext | Deny-LoomAction -Namespace 'var' -Name '*secret*' -PassThru
            Invoke-Loom -Template '{{ vars }}' -Context $context -Variables @{ a = 1; mySecret = 'x' } | Should-BeString -CaseSensitive '{"a":1}'
        }

        It 'throws when a named variable is blocked' {
            $context = New-LoomContext | Approve-LoomAction -Namespace 'var' -Name 'a' -PassThru
            { Invoke-Loom -Template '{{ vars(["a", "b"]) }}' -Context $context -Variables @{ a = 1; b = 2 } } | Should-Throw -ExceptionMessage "Access to 'var:b' is not allowed."
        }

        It 'throws when the whole var namespace is blocked' -ForEach @(
            @{ Template = '{{ vars }}' }
            @{ Template = '{{ vars(["a"]) }}' }
        ) {
            $context = New-LoomContext | Deny-LoomNamespace -Namespace 'var' -PassThru
            { Invoke-Loom -Template $Template -Context $context -Variables @{ a = 1 } } | Should-Throw -ExceptionMessage "Access to 'var:`*' is not allowed."
        }
    }

    Context 'Includes' {
        BeforeAll {
            $include = Join-Path $fixtures 'include'
            $shared = Join-Path $fixtures 'shared'

            # an absolute path, with forward slashes so it works on every platform
            function Get-IncludeFixture($name) {
                return [System.IO.Path]::GetFullPath((Join-Path $include $name)).Replace('\', '/')
            }
        }

        It 'includes templates from the template folder and its sub-folders' {
            Invoke-Loom -Path (Join-Path $include 'page.txt') -Variables @{ title = 'Hi' } | Should-BeString -CaseSensitive 'Header: Hi|Body|Footer'
        }

        It 'includes through the tpl alias' {
            Invoke-Loom -Path (Join-Path $include 'page.txt') -Variables @{ title = '' } | Should-BeString -CaseSensitive 'Header: |Body|Footer'
        }

        It 'includes a path that is piped in, or built from a variable' {
            Invoke-Loom -Path (Join-Path $include 'dynamic.txt') -Variables @{ name = 'partials/footer' } | Should-BeString -CaseSensitive 'Footer'
        }

        It 'returns text that can be piped on' {
            Invoke-Loom -Path (Join-Path $include 'upper.txt') | Should-BeString -CaseSensitive 'FOOTER'
        }

        It 'includes relative to the including template' {
            Invoke-Loom -Path (Join-Path $include 'nested.txt') | Should-BeString -CaseSensitive 'Inner+Sibling'
        }

        It 'allows .. that stays inside the template folder' {
            Invoke-Loom -Path (Join-Path $include 'partials/back.txt') | Should-BeString -CaseSensitive 'Footer'
        }

        It 'renders a .loom template as a script' {
            Invoke-Loom -Template '{{ template:include(var:p, <name: var:name>) }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'script.loom'); name = 'x' } | Should-BeString -CaseSensitive 'Script: X'
        }

        It 'applies the trim mode to included templates' {
            Invoke-Loom -Template '{{ template:include(var:p) }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'trim.txt') } -TrimMode Space | Should-BeString -CaseSensitive 'A B C'
        }

        It 'includes an empty template' {
            Invoke-Loom -Template '[{{ template:include(var:p) }}]' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'empty.txt') } | Should-BeString -CaseSensitive '[]'
        }

        It 'reads included templates as UTF-8' {
            $expected = "caf$([char]0xE9)"
            Invoke-Loom -Template '{{ template:include(var:p) }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'utf8.txt') } | Should-BeString -CaseSensitive $expected
        }

        It 'includes a template more than once, such as in a loop' {
            Invoke-Loom -Template '{{ int:range(3) | foreach(template:include(var:p)) | array:join(",") }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'partials/footer.txt') } | Should-BeString -CaseSensitive 'Footer,Footer,Footer'
        }

        It 'includes from -IncludePath, where templates include their own siblings' {
            $path = [System.IO.Path]::GetFullPath((Join-Path $shared 'uses-own.txt')).Replace('\', '/')
            Invoke-Loom -Template '{{ template:include(var:p, <title: var:title>) }}' -IncludePath $shared -Variables @{ p = $path; title = 'T' } | Should-BeString -CaseSensitive 'Shared T!'
        }

        It 'includes from -IncludePath, as well as the template folder' {
            $path = [System.IO.Path]::GetFullPath((Join-Path $shared 'footer.txt')).Replace('\', '/')
            Invoke-Loom -Path (Join-Path $include 'dynamic.txt') -IncludePath $shared -Variables @{ name = $path.Substring(0, $path.Length - 4); title = 'T' } | Should-BeString -CaseSensitive 'Shared T'
        }

        It "doesn't change the parent's variables, even when they are all passed" -ForEach @(
            @{ Call = 'template:include(var:p)' }
            @{ Call = 'template:include(var:p, vars)' }
        ) {
            Invoke-Loom -Template "{{ $Call }}|{{ var:existing }}|{{ hasvar('created') }}" -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'vars.txt'); existing = 'old' } | Should-BeString -CaseSensitive '[inner]|old|false'
        }

        It "doesn't see the parent's variables, including a loop's" {
            $variables = @{ p = (Get-IncludeFixture 'values/outer.txt'); other = 'hidden' }
            { Invoke-Loom -Template '{{ template:include(var:p) }}' -IncludePath $include -Variables $variables } | Should-Throw -ExceptionMessage "Variable 'name' doesn't exist. Use 'default' for a fallback, or 'hasvar' to check for it."
            { Invoke-Loom -Template '{{ @foreach [1] }}{{ "x" | var("name"); template:include(var:p) }}{{ @end }}' -IncludePath $include -Variables $variables } | Should-Throw -ExceptionMessage "Variable 'name' doesn't exist. Use 'default' for a fallback, or 'hasvar' to check for it."
        }

        It 'sees every variable when passed vars' {
            Invoke-Loom -Template '{{ @foreach [1] }}{{ "x" | var("name"); template:include(var:p, vars) }}{{ @end }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'values/outer.txt'); other = 'seen' } | Should-BeString -CaseSensitive 'x/seen'
        }

        It "keeps the parent's variables after an error in an included template" {
            $context = New-LoomContext -Variables @{ p = (Get-IncludeFixture 'throw.txt'); name = 'kept' }
            { Invoke-Loom -Template '{{ template:include(var:p) }}' -IncludePath $include -Context $context } | Should-Throw -ExceptionMessage 'from partial'
            Invoke-Loom -Template '{{ var:name }}' -Context $context | Should-BeString -CaseSensitive 'kept'
        }

        It "doesn't change a hashtable passed as the values" {
            $values = @{ name = 'old' }
            $null = Invoke-Loom -Template '{{ template:include(var:p, var:values) }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'values/shadow.txt'); values = $values }
            $values.name | Should-BeString -CaseSensitive 'old'
        }

        It 'passes values to the included template' {
            Invoke-Loom -Template '{{ template:include(var:p, <item: "a", index: 1>) }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'values/row.txt') } | Should-BeString -CaseSensitive '[a:1]'
        }

        It "passes a loop's values to the included template" {
            Invoke-Loom -Path (Join-Path $include 'values/loop.txt') -Variables @{ items = @('x', 'y') } | Should-BeString -CaseSensitive '[x:0],[y:1]'
        }

        It 'passes values from a variable holding a hashtable' {
            Invoke-Loom -Template '{{ template:include(var:p, var:values) }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'values/row.txt'); values = @{ item = 'h'; index = 2 } } | Should-BeString -CaseSensitive '[h:2]'
        }

        It 'passes values to a nested include' {
            Invoke-Loom -Template '{{ template:include(var:p, <item: "a", index: 0>) }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'values/nested.txt') } | Should-BeString -CaseSensitive '[A:0]'
        }

        It "keeps the passed values apart from the parent's variables of the same name" {
            Invoke-Loom -Template '{{ template:include(var:p, <name: "passed">) }}|{{ var:name }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'values/shadow.txt'); name = 'parent' } | Should-BeString -CaseSensitive 'passed-changed|parent'
        }

        It "doesn't see the parent's other variables when passed values" {
            $variables = @{ p = (Get-IncludeFixture 'values/outer.txt'); other = 'hidden' }
            { Invoke-Loom -Template '{{ template:include(var:p, <name: "passed">) }}' -IncludePath $include -Variables $variables } | Should-Throw -ExceptionMessage "Variable 'other' doesn't exist. Use 'default' for a fallback, or 'hasvar' to check for it."
            Invoke-Loom -Template '{{ template:include(var:p, <name: "passed">) }}' -IncludePath $include -Variables $variables -MissingVariable Null | Should-BeString -CaseSensitive 'passed/'
        }

        It "doesn't keep the passed values after the include" {
            Invoke-Loom -Template '{{ template:include(var:p, <item: "a", index: 1>) }}[{{ hasvar("item") }}]' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'values/row.txt') } | Should-BeString -CaseSensitive '[a:1][false]'
        }

        It 'allows null and an empty dictionary for the values' {
            Invoke-Loom -Template '{{ template:include(var:p, null) }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'partials/footer.txt') } | Should-BeString -CaseSensitive 'Footer'
            Invoke-Loom -Template '{{ template:include(var:p, <>) }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'partials/footer.txt') } | Should-BeString -CaseSensitive 'Footer'
        }

        It 'throws for values that are not a dictionary' {
            { Invoke-Loom -Template '{{ template:include(var:p, "x") }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'partials/footer.txt') } } | Should-Throw -ExceptionMessage "The 'template:include' action argument 2 must be ``[dict``], but got ``[string``]."
        }

        It "doesn't give the included template the loop's values" {
            { Invoke-Loom -Template '{{ ["a", "b"] | foreach(template:include(var:p)) | array:join(",") }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'each.txt') } } | Should-Throw -ExceptionMessage "'each:value' can only be used inside a loop."
        }

        It 'throws for a template outside the template folder' {
            { Invoke-Loom -Path (Join-Path $include 'escape.txt') } | Should-Throw -ExceptionMessage "*plain.txt' can't be included: it's outside the include folders."
        }

        It 'throws for a folder that only starts with the same name' {
            { Invoke-Loom -Path (Join-Path $include 'prefix.txt') } | Should-Throw -ExceptionMessage "*x.txt' can't be included: it's outside the include folders."
        }

        It 'throws for an absolute path outside the include folders' {
            $path = [System.IO.Path]::GetFullPath((Join-Path $fixtures 'plain.txt')).Replace('\', '/')
            { Invoke-Loom -Template '{{ template:include(var:p) }}' -IncludePath $include -Variables @{ p = $path } } | Should-Throw -ExceptionMessage "*can't be included: it's outside the include folders."
        }

        It 'throws for a template supplied as a string, without -IncludePath' {
            { Invoke-Loom -Template '{{ template:include(var:p) }}' -Variables @{ p = (Get-IncludeFixture 'empty.txt') } } | Should-Throw -ExceptionMessage "*can't be included: there are no include folders. Use Invoke-Loom -Path, or -IncludePath."
        }

        It 'throws for a relative path in a template supplied as a string' {
            { Invoke-Loom -Template '{{ template:include("empty.txt") }}' -IncludePath $include } | Should-Throw -ExceptionMessage "The include path 'empty.txt' is relative, but the template wasn't loaded from a file.*"
        }

        It 'throws for a missing template' {
            { Invoke-Loom -Path (Join-Path $include 'missing.txt') } | Should-Throw -ExceptionMessage "*nope.txt' can't be included: it doesn't exist."
        }

        It 'throws for a folder' {
            { Invoke-Loom -Template '{{ template:include(var:p) }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'partials') } } | Should-Throw -ExceptionMessage "*can't be included: it doesn't exist."
        }

        It 'throws for an include loop' {
            { Invoke-Loom -Path (Join-Path $include 'loop/a.txt') } | Should-Throw -ExceptionMessage "*a.txt' can't be included, as it would loop: *a.txt -> *b.txt -> *a.txt"
        }

        It 'throws for a template that includes itself' {
            { Invoke-Loom -Path (Join-Path $include 'loop/self.txt') } | Should-Throw -ExceptionMessage "*self.txt' can't be included, as it would loop: *self.txt -> *self.txt"
        }

        It 'counts each include as a level of -Depth' {
            Invoke-Loom -Path (Join-Path $include 'depth/one.txt') -Depth 2 | Should-BeString -CaseSensitive '123'
            { Invoke-Loom -Path (Join-Path $include 'depth/one.txt') -Depth 1 } | Should-Throw -ExceptionMessage "*three.txt' can't be included: includes are nested deeper than the maximum depth of 1."
        }

        It 'throws for <Name>' -ForEach @(
            @{ Name = 'an alternate data stream'; Path = 'C:/x/a.txt:secret' }
            @{ Name = 'a drive-relative path'; Path = 'C:a.txt' }
            @{ Name = 'a provider path'; Path = 'HKLM:/x' }
        ) {
            { Invoke-Loom -Template '{{ template:include(var:p) }}' -IncludePath $include -Variables @{ p = $Path } } | Should-Throw -ExceptionMessage "The include path '$($Path)' isn't allowed: it can only have a ':' after a drive letter, such as 'C:\'."
        }

        It 'throws for a device path <Path>' -ForEach @(
            @{ Path = '\\?\C:\x.txt' }
            @{ Path = '\\.\C:\x.txt' }
            @{ Path = '//./C:/x.txt' }
        ) {
            { Invoke-Loom -Template '{{ template:include(var:p) }}' -IncludePath $include -Variables @{ p = $Path } } | Should-Throw -ExceptionMessage "The include path '$($Path.Replace('?', '`?'))' isn't allowed: device paths can't be included."
        }

        It 'throws for an empty path' {
            { Invoke-Loom -Template '{{ template:include("") }}' -IncludePath $include } | Should-Throw -ExceptionMessage "The 'template:include' action needs a path."
        }

        It 'throws for a path that is not a string' {
            { Invoke-Loom -Template '{{ template:include(1) }}' -IncludePath $include } | Should-Throw -ExceptionMessage "The 'template:include' action argument 1 must be ``[string``], but got ``[int``]."
        }

        It 'can be denied with the access rules' {
            $context = New-LoomContext | Deny-LoomNamespace -Namespace 'template' -PassThru
            { Invoke-Loom -Path (Join-Path $include 'page.txt') -Context $context } | Should-Throw -ExceptionMessage "Access to 'template:include' is not allowed."
        }

        It 'resets the include state after an error' {
            $context = New-LoomContext
            { Invoke-Loom -Path (Join-Path $include 'missing.txt') -Context $context } | Should-Throw
            Invoke-Loom -Path (Join-Path $include 'nested.txt') -Context $context | Should-BeString -CaseSensitive 'Inner+Sibling'
        }
    }

    Context 'Environment variables' {
        BeforeAll {
            $env:LOOM_TEST_VALUE = 'from-env'
        }

        AfterAll {
            Remove-Item -Path 'Env:LOOM_TEST_VALUE' -ErrorAction SilentlyContinue
        }

        It 'outputs an environment variable' {
            Invoke-Loom -Template '{{ env:LOOM_TEST_VALUE }}' | Should-BeString -CaseSensitive 'from-env'
        }

        It 'outputs an empty string for a missing environment variable' {
            Invoke-Loom -Template '[{{ env:LOOM_TEST_MISSING }}]' | Should-BeString -CaseSensitive '[]'
        }
    }

    Context 'Pipelines and actions' {
        It 'pipes a value through a chain of filters' {
            Invoke-Loom -Template '{{ var:x | string:trim | string:upper }}' -Variables @{ x = '  abc  ' } | Should-BeString -CaseSensitive 'ABC'
        }

        It 'treats the first argument of a filter as its value when not piped' {
            Invoke-Loom -Template '{{ string:upper(var:x) }}' -Variables @{ x = 'abc' } | Should-BeString -CaseSensitive 'ABC'
        }

        It 'treats a piped value as the first argument of a function' {
            Invoke-Loom -Template '{{ 3 | int:range | array:join(",") }}' | Should-BeString -CaseSensitive '1,2,3'
        }

        It 'calls an action through a namespace alias' {
            Invoke-Loom -Template '{{ var:x | str:upper }}' -Variables @{ x = 'abc' } | Should-BeString -CaseSensitive 'ABC'
        }

        It 'evaluates pipelines inside arguments' {
            Invoke-Loom -Template '{{ var:x | str:append(var:y | string:upper) }}' -Variables @{ x = 'a'; y = 'b' } | Should-BeString -CaseSensitive 'aB'
        }

        It 'chooses a value with ternary' -ForEach @(
            @{ Count = 7; Expected = 'big' }
            @{ Count = 2; Expected = 'small' }
        ) {
            $template = '{{ var:count | int:add(5) | gt(10) | ternary("big", "small") }}'
            Invoke-Loom -Template $template -Variables @{ count = $Count } | Should-BeString -CaseSensitive $Expected
        }

        It 'falls back to a default for a missing variable' {
            Invoke-Loom -Template '{{ var:missing | default("none") }}' | Should-BeString -CaseSensitive 'none'
        }

        It 'loops over items with foreach and each:value' {
            Invoke-Loom -Template '{{ var:items | foreach(each:value | string:upper) | array:join("") }}' -Variables @{ items = @('a', 'b') } | Should-BeString -CaseSensitive 'AB'
        }

        It 'exposes the loop index with each:index' {
            Invoke-Loom -Template '{{ int:range(4) | foreach(each:index) | array:join(",") }}' | Should-BeString -CaseSensitive '0,1,2,3'
        }

        It 'filters items with where' {
            Invoke-Loom -Template '{{ int:range(6) | where(each:value | int:mod(2) | eq(0)) | array:join(",") }}' | Should-BeString -CaseSensitive '2,4,6'
        }

        It 'reads a value from a dictionary variable' {
            Invoke-Loom -Template '{{ var:user | dict:get("email") }}' -Variables @{ user = @{ email = 'john@example.com' } } | Should-BeString -CaseSensitive 'john@example.com'
        }
    }

    Context 'Collections' {
        BeforeAll {
            $variables = @{
                tags   = @('web', 'api')
                one    = @('solo')
                nested = @(@(1, 2), @(3))
                user   = @{ name = 'John'; age = 42 }
                list   = [System.Collections.Generic.List[string]]@('x', 'y')
            }
        }

        It 'keeps a single-item collection as a collection after <Name>' -ForEach @(
            @{ Name = 'a variable'; Template = '{{ var:one | array:length }}' }
            @{ Name = 'where'; Template = '{{ var:tags | where(each:value | eq("api")) | array:length }}' }
            @{ Name = 'foreach'; Template = '{{ var:one | foreach(each:value) | array:length }}' }
            @{ Name = 'split'; Template = '{{ "abc" | string:split(",") | array:length }}' }
            @{ Name = 'int:range'; Template = '{{ int:range(1) | array:length }}' }
            @{ Name = 'upper'; Template = '{{ var:one | array:upper | array:length }}' }
            @{ Name = 'default'; Template = '{{ var:one | default("x") | array:length }}' }
            @{ Name = 'coalesce'; Template = '{{ var:missing | coalesce(var:one) | array:length }}' }
            @{ Name = 'setting a variable'; Template = '{{ var:one | var("copy") }}{{ var:copy | array:length }}' }
        ) {
            Invoke-Loom -Template $Template -Variables $variables | Should-BeString -CaseSensitive '1'
        }

        It 'returns an empty collection when where matches nothing' {
            Invoke-Loom -Template '{{ var:tags | where(each:value | eq("x")) | array:length }}' -Variables $variables | Should-BeString -CaseSensitive '0'
        }

        It 'keeps nested collections' {
            Invoke-Loom -Template '{{ var:nested | foreach(each:value | array:length) | array:join(",") }}' -Variables $variables | Should-BeString -CaseSensitive '2,1'
            Invoke-Loom -Template '{{ var:nested | array:get(0) | array:join("+") }}' -Variables $variables | Should-BeString -CaseSensitive '1+2'
        }

        It 'joins any list, not just arrays' {
            Invoke-Loom -Template '{{ var:list | array:join("-") }}' -Variables $variables | Should-BeString -CaseSensitive 'x-y'
        }

        It 'uses the dict actions for dictionaries in <Name>' -ForEach @(
            @{ Name = 'contains'; Template = '{{ var:user | dict:contains("age") }}'; Expected = 'true' }
            @{ Name = 'length'; Template = '{{ var:user | dict:length }}'; Expected = '2' }
            @{ Name = 'isempty'; Template = '{{ var:user | dict:isempty }}'; Expected = 'false' }
        ) {
            Invoke-Loom -Template $Template -Variables $variables | Should-BeString -CaseSensitive $Expected
        }

        It 'returns dictionary keys as a collection' {
            Invoke-Loom -Template '{{ var:user | dict:keys | is:array }}' -Variables $variables | Should-BeString -CaseSensitive 'true'
        }
    }

    Context 'Types' {
        BeforeAll {
            $variables = @{
                tags = @('web', 'api')
                one  = @('solo')
                user = @{ name = 'John' }
                list = [System.Collections.Generic.List[string]]@('x', 'y')
            }
        }

        It 'as:array converts <Name> to an array of <Expected> items' -ForEach @(
            @{ Name = 'an integer'; Template = '{{ 7 | as:array | array:length }}'; Expected = '1' }
            @{ Name = 'a string'; Template = '{{ "abc" | as:array | array:length }}'; Expected = '1' }
            @{ Name = 'a dictionary'; Template = '{{ var:user | as:array | array:length }}'; Expected = '1' }
            @{ Name = 'null'; Template = '{{ null | as:array | array:length }}'; Expected = '0' }
            @{ Name = 'an array'; Template = '{{ var:tags | as:array | array:length }}'; Expected = '2' }
            @{ Name = 'a single-item array'; Template = '{{ var:one | as:array | array:length }}'; Expected = '1' }
            @{ Name = 'a list'; Template = '{{ var:list | as:array | array:length }}'; Expected = '2' }
        ) {
            Invoke-Loom -Template $Template -Variables $variables | Should-BeString -CaseSensitive $Expected
        }

        It 'as:array returns an array' {
            Invoke-Loom -Template '{{ 7 | as:array | is:array }}' | Should-BeString -CaseSensitive 'true'
        }

        It 'is:array is <Expected> for <Name>' -ForEach @(
            @{ Name = 'an array'; Template = '{{ var:tags | is:array }}'; Expected = 'true' }
            @{ Name = 'a single-item array'; Template = '{{ var:one | is:array }}'; Expected = 'true' }
            @{ Name = 'a list'; Template = '{{ var:list | is:array }}'; Expected = 'true' }
            @{ Name = 'a string'; Template = '{{ "abc" | is:array }}'; Expected = 'false' }
            @{ Name = 'a dictionary'; Template = '{{ var:user | is:array }}'; Expected = 'false' }
            @{ Name = 'an integer'; Template = '{{ 7 | is:array }}'; Expected = 'false' }
            @{ Name = 'null'; Template = '{{ null | is:array }}'; Expected = 'false' }
        ) {
            Invoke-Loom -Template $Template -Variables $variables | Should-BeString -CaseSensitive $Expected
        }
    }

    Context 'Conversions' {
        It 'converts <Template> to <Expected>' -ForEach @(
            @{ Template = '5 | as:int'; Expected = '5' }
            @{ Template = '" 5 " | as:int'; Expected = '5' }
            @{ Template = '"-2.5" | as:int'; Expected = '-2' }
            @{ Template = '3.5 | as:int'; Expected = '4' }
            @{ Template = '"1e3" | as:int'; Expected = '1000' }
            @{ Template = 'true | as:int'; Expected = '1' }
            @{ Template = '"1.5" | as:decimal'; Expected = '1.5' }
            @{ Template = '5 | as:decimal | is:decimal'; Expected = 'true' }
            @{ Template = '" TRUE " | as:bool'; Expected = 'true' }
            @{ Template = '"0" | as:bool'; Expected = 'false' }
            @{ Template = '1.0 | as:bool'; Expected = 'true' }
            @{ Template = 'false | as:bool(true)'; Expected = 'false' }
        ) {
            Invoke-Loom -Template "{{ $Template }}" | Should-BeString -CaseSensitive $Expected
        }

        It 'throws for <Template>' -ForEach @(
            @{ Template = '"abc" | as:int'; Value = "'abc'"; Type = 'int'; Default = '0' }
            @{ Template = 'null | as:int'; Value = 'null'; Type = 'int'; Default = '0' }
            @{ Template = '"" | as:int'; Value = "''"; Type = 'int'; Default = '0' }
            @{ Template = '"1kb" | as:int'; Value = "'1kb'"; Type = 'int'; Default = '0' }
            @{ Template = '"1,000" | as:int'; Value = "'1,000'"; Type = 'int'; Default = '0' }
            @{ Template = '99999999999.0 | as:int'; Value = '99999999999'; Type = 'int'; Default = '0' }
            @{ Template = '[5] | as:int'; Value = '`[array`]'; Type = 'int'; Default = '0' }
            @{ Template = '"1e999" | as:decimal'; Value = "'1e999'"; Type = 'decimal'; Default = '0' }
            @{ Template = 'vars | as:decimal'; Value = '`[dict`]'; Type = 'decimal'; Default = '0' }
            @{ Template = '"yes" | as:bool'; Value = "'yes'"; Type = 'bool'; Default = 'false' }
            @{ Template = '2 | as:bool'; Value = '2'; Type = 'bool'; Default = 'false' }
            @{ Template = 'null | as:bool'; Value = 'null'; Type = 'bool'; Default = 'false' }
        ) {
            { Invoke-Loom -Template "{{ $Template }}" } | Should-Throw -ExceptionMessage "The 'as:$($Type)' action can't convert $($Value) to ``[$($Type)``]. Give it a default, such as 'as:$($Type)($($Default))', to avoid this error."
        }

        It 'uses the default for <Template>' -ForEach @(
            @{ Template = '"abc" | as:int(5)'; Expected = '5' }
            @{ Template = 'null | as:int(8080)'; Expected = '8080' }
            @{ Template = '"x" | as:decimal(2) | is:decimal'; Expected = 'true' }
            @{ Template = 'env:LOOM_NOT_SET | as:bool(false)'; Expected = 'false' }
        ) {
            Invoke-Loom -Template "{{ $Template }}" | Should-BeString -CaseSensitive $Expected
        }

        It 'only evaluates the default when it is needed' {
            Invoke-Loom -Template '{{ "1" | as:int(throw("no")) }}' | Should-BeString -CaseSensitive '1'
            { Invoke-Loom -Template '{{ "x" | as:int(throw("bad port")) }}' } | Should-Throw -ExceptionMessage 'bad port'
        }

        It 'checks the type of the default' {
            { Invoke-Loom -Template '{{ "x" | as:int("5") }}' } | Should-Throw -ExceptionMessage "The 'as:int' action argument 1 must be ``[int``], but got ``[string``]."
        }

        It 'can leave a loop from the default' {
            Invoke-Loom -Template '{{ ["1", "x", "3"] | foreach(each:value | as:int(continue())) | array:join(",") }}' | Should-BeString -CaseSensitive '1,3'
        }

        It 'reads numbers the same in any culture' {
            $culture = [cultureinfo]::CurrentCulture
            try {
                [cultureinfo]::CurrentCulture = 'de-DE'
                Invoke-Loom -Template '{{ "1.5" | as:decimal | eq(1.5) }}|{{ "1,5" | as:decimal(0) | eq(0.0) }}' | Should-BeString -CaseSensitive 'true|true'
            }
            finally {
                [cultureinfo]::CurrentCulture = $culture
            }
        }
    }

    Context 'Type actions' {
        It '<Name> needs its namespace' -ForEach @(
            @{ Name = 'upper'; Expected = "'array:upper' or 'string:upper'" }
            @{ Name = 'join'; Expected = "'array:join'" }
            @{ Name = 'length'; Expected = "'array:length', 'dict:length' or 'string:length'" }
        ) {
            { Invoke-Loom -Template "{{ 'a' | $Name }}" } | Should-Throw -ExceptionMessage "Unknown action: 'core:$($Name)'. Did you mean $($Expected)?"
        }

        It 'suggests nothing for an action that is not in any namespace' {
            { Invoke-Loom -Template '{{ nope }}' } | Should-Throw -ExceptionMessage "Unknown action: 'core:nope'"
        }

        It 'isempty is <Expected> for <Template>' -ForEach @(
            @{ Template = 'null | string:isempty'; Expected = 'true' }
            @{ Template = '"" | string:isempty'; Expected = 'true' }
            @{ Template = '" " | string:isempty'; Expected = 'false' }
            @{ Template = 'null | array:isempty'; Expected = 'true' }
            @{ Template = '[] | array:isempty'; Expected = 'true' }
            @{ Template = '[1] | array:isempty'; Expected = 'false' }
            @{ Template = 'null | dict:isempty'; Expected = 'true' }
            @{ Template = 'vars | dict:isempty'; Expected = 'true' }
        ) {
            Invoke-Loom -Template "{{ $Template }}" | Should-BeString -CaseSensitive $Expected
        }

        It 'array:<_> only accepts strings' -ForEach @('upper', 'lower') {
            { Invoke-Loom -Template "{{ [1] | array:$_ }}" } | Should-Throw -ExceptionMessage "The 'array:$($_)' action value must only have ``[string``] items, but item 1 is ``[int``]."
            { Invoke-Loom -Template "{{ var:x | array:$_ }}" -Variables @{ x = @('a', $null) } } | Should-Throw -ExceptionMessage "The 'array:$($_)' action value must only have ``[string``] items, but item 2 is null."
        }
    }

    Context 'Conditions' {
        It 'gives <Expected> for <Template>' -ForEach @(
            @{ Template = 'true | and(true, true)'; Expected = 'true' }
            @{ Template = 'true | and(true, null)'; Expected = 'false' }
            @{ Template = 'null | and(true)'; Expected = 'false' }
            @{ Template = 'false | and(throw("no"))'; Expected = 'false' }
            @{ Template = 'null | or(false, true)'; Expected = 'true' }
            @{ Template = 'false | or(null)'; Expected = 'false' }
            @{ Template = 'true | or(throw("no"))'; Expected = 'true' }
            @{ Template = 'true | not'; Expected = 'false' }
            @{ Template = 'null | not'; Expected = 'true' }
            @{ Template = '[1, 2] | where(null) | array:length'; Expected = '0' }
        ) {
            Invoke-Loom -Template "{{ $Template }}" | Should-BeString -CaseSensitive $Expected
        }

        It 'throws for a condition that is not a bool: <Template>' -ForEach @(
            @{ Template = '"false" | and(true)'; Action = 'and'; Part = 'value'; Actual = 'string' }
            @{ Template = 'true | and("x")'; Action = 'and'; Part = 'argument 1'; Actual = 'string' }
            @{ Template = '1 | or(true)'; Action = 'or'; Part = 'value'; Actual = 'int' }
            @{ Template = 'false | or(false, 1)'; Action = 'or'; Part = 'argument 2'; Actual = 'int' }
            @{ Template = '"false" | not'; Action = 'not'; Part = 'value'; Actual = 'string' }
            @{ Template = '[1, 2] | where("yes")'; Action = 'where'; Part = 'argument 1'; Actual = 'string' }
        ) {
            { Invoke-Loom -Template "{{ $Template }}" } | Should-Throw -ExceptionMessage "The 'core:$($Action)' action $($Part) must be ``[bool``], but got ``[$($Actual)``]."
        }
    }

    Context 'Number types' {
        BeforeAll {
            $variables = @{ long = [long]5; big = [long]5000000000; max = [long]::MaxValue }
        }

        It 'gives <Expected> for <Template>' -ForEach @(
            # a whole number is accepted by any number type it fits, which the action gets
            @{ Template = 'var:long | int:add(1) | is:int'; Expected = 'true' }
            @{ Template = '5 | int:add(var:long)'; Expected = '10' }
            @{ Template = '5 | long:add(1) | is:long'; Expected = 'true' }
            @{ Template = '5 | decimal:add(1) | is:decimal'; Expected = 'true' }
            @{ Template = '5.5 | decimal:add(var:long)'; Expected = '10.5' }
            @{ Template = '"a" | string:repeat(var:long)'; Expected = 'aaaaa' }

            # but the types are still told apart
            @{ Template = 'var:long | is:int'; Expected = 'false' }
            @{ Template = '5 | is:long'; Expected = 'false' }
            @{ Template = '5 | is:decimal'; Expected = 'false' }

            # literals too big for an int
            @{ Template = '5000000000 | is:long'; Expected = 'true' }
            @{ Template = '-9223372036854775808'; Expected = '-9223372036854775808' }

            # counts, lengths and positions drop a remainder
            @{ Template = '"ab" | string:repeat(2.9)'; Expected = 'abab' }
            @{ Template = '"a" | string:indent(1.9)'; Expected = ' a' }
            @{ Template = 'string:random(4.7) | string:length'; Expected = '4' }
            @{ Template = '"abc" | string:get(1.9)'; Expected = 'b' }
            @{ Template = '[1, 2, 3] | array:get(1.9)'; Expected = '2' }
            @{ Template = '1.25 | decimal:round(1.9) | eq(1.2)'; Expected = 'true' }

            @{ Template = '7 | int:divide(2)'; Expected = '3' }
            @{ Template = '-7 | int:divide(2)'; Expected = '-3' }
            @{ Template = '-2147483648 | int:mod(-1)'; Expected = '0' }
            @{ Template = 'var:max | long:subtract(1)'; Expected = '9223372036854775806' }
            @{ Template = 'var:big | long:multiply(2)'; Expected = '10000000000' }
            @{ Template = '-7 | long:divide(2)'; Expected = '-3' }
            @{ Template = '-7 | long:mod(2)'; Expected = '-1' }
            @{ Template = 'var:big | long:negate'; Expected = '-5000000000' }
            @{ Template = 'long:random(5, 5)'; Expected = '5' }
            @{ Template = 'long:random(var:max, var:max)'; Expected = '9223372036854775807' }

            @{ Template = '"9223372036854775807" | as:long'; Expected = '9223372036854775807' }
            @{ Template = '"1e3" | as:long'; Expected = '1000' }
            @{ Template = '2.5 | as:long | is:long'; Expected = 'true' }
            @{ Template = '"9223372036854775808" | as:long(1)'; Expected = '1' }
        ) {
            Invoke-Loom -Template "{{ $Template }}" -Variables $variables | Should-BeString -CaseSensitive $Expected
        }

        It 'throws for <Template>' -ForEach @(
            @{ Template = 'var:big | int:add(1)'; Message = 'The ''int:add'' action value must be `[int`], but got `[long`]. 5000000000 doesn''t fit in an `[int`].' }
            @{ Template = '1 | int:add(1.5)'; Message = 'The ''int:add'' action argument 1 must be `[int`], but got `[decimal`].' }
            @{ Template = '1.5 | long:add(1)'; Message = 'The ''long:add'' action value must be `[long`], but got `[decimal`].' }
            @{ Template = '"a" | string:repeat(var:big)'; Message = 'The ''string:repeat'' action argument doesn''t fit in an `[int`]: 5000000000.' }
            @{ Template = '2147483647 | int:add(1)'; Message = 'The ''int:add'' action result is too big for an `[int`]: 2147483648. Use ''long:add'' for bigger numbers.' }
            @{ Template = 'var:max | long:add(1)'; Message = 'The ''long:add'' action result is too big for a `[long`]: 9223372036854775808.' }
            @{ Template = '-9223372036854775808 | long:subtract(1)'; Message = 'The ''long:subtract'' action result is too small for a `[long`]: -9223372036854775809.' }
            @{ Template = '1 | long:divide(0)'; Message = 'The ''long:divide'' action argument cannot be zero.' }
            @{ Template = '1 | long:mod(0)'; Message = 'The ''long:mod'' action argument cannot be zero.' }
            @{ Template = 'long:random(2, 1)'; Message = 'The ''long:random'' action min value must be less than or equal to the max value.' }
            @{ Template = '"x" | as:long'; Message = 'The ''as:long'' action can''t convert ''x'' to `[long`]*' }
            @{ Template = '99999999999999999999'; Message = 'The whole number ''99999999999999999999'' is too big. Write it as a decimal, such as ''99999999999999999999.0''.' }
        ) {
            { Invoke-Loom -Template "{{ $Template }}" -Variables $variables } | Should-Throw -ExceptionMessage $Message
        }

        It 'gives a custom action the type it asks for, but its output must match exactly' {
            $context = New-TestContext 'custom'
            $namespace = $context | Get-LoomNamespace -Collection 'acme' -Name 'custom'
            $namespace | Register-LoomAction -Name 'type' -Type Filter -ValueType (New-LoomValueType -Type ([double])) -ScriptBlock { $Loom.Value.GetType().Name }
            $namespace | Register-LoomAction -Name 'out' -Type Function -OutputType (New-LoomOutputType -Type ([decimal])) -ScriptBlock { 5 }

            Invoke-Loom -Template '{{ 5 | acme.custom:type }}' -Context $context | Should-BeString -CaseSensitive 'Double'
            { Invoke-Loom -Template '{{ acme.custom:out }}' -Context $context } | Should-Throw -ExceptionMessage "The 'acme.custom:out' action output must be ``[decimal``], but got ``[int``]."
        }
    }

    Context 'Decimals' {
        BeforeAll {
            $variables = @{
                double  = 9.99
                decimal = 9.99d
                single  = [single]9.99
                json    = ('{ "price": 9.99 }' | ConvertFrom-Json).price
                sum     = 0.1 + 0.2
                whole   = 9007199254740991.0
                max     = [long]::MaxValue
                big     = 1e40
                nan     = [double]::NaN
                small   = 1e-30
                prices  = @(1.5, 2.50d, 1e-7)
                dict    = [ordered]@{ a = 1.10d; b = 9.99; c = 0.1 + 0.2; d = 1e40 }
            }
        }

        It 'gives <Expected> for <Template>' -ForEach @(
            @{ Template = '0.1 | decimal:add(0.2) | eq(0.3)'; Expected = 'true' }
            @{ Template = 'var:max | decimal:add(1)'; Expected = '9223372036854775808' }
            @{ Template = 'var:whole | decimal:add(1)'; Expected = '9007199254740992' }
            @{ Template = '1.0 | decimal:divide(3)'; Expected = '0.3333333333333333333333333333' }
            @{ Template = '0.1234567890123456789012345678'; Expected = '0.1234567890123456789012345678' }

            # doubles are decimals too, however they arrive
            @{ Template = 'var:double | is:decimal'; Expected = 'true' }
            @{ Template = 'var:decimal | is:decimal'; Expected = 'true' }
            @{ Template = 'var:json | decimal:add(1)'; Expected = '10.99' }
            @{ Template = 'var:single | decimal:add(1)'; Expected = '10.99' }
            @{ Template = 'var:double | eq(var:decimal)'; Expected = 'true' }
            @{ Template = 'var:decimal | eq(9.99)'; Expected = 'true' }
            @{ Template = 'var:sum | eq(0.3)'; Expected = 'true' }
            @{ Template = 'var:sum | le(0.3)'; Expected = 'true' }
            @{ Template = 'var:double | between(9.99, 9.99)'; Expected = 'true' }
            @{ Template = 'var:prices | array:contains(1.5)'; Expected = 'true' }
            @{ Template = '[1.5, 2.5] | array:contains(var:sum)'; Expected = 'false' }

            # trailing zeros aren't output, and no exponents
            @{ Template = '1.0'; Expected = '1' }
            @{ Template = '2.50 | dec:multiply(2)'; Expected = '5' }
            @{ Template = 'var:prices | array:join(" ")'; Expected = '1.5 2.5 0.0000001' }
            @{ Template = 'var:dict'; Expected = '{"a":1.1,"b":9.99,"c":0.3,"d":1E+40}' }

            # a double that doesn't fit can still be output and compared
            @{ Template = 'var:big'; Expected = '1E+40' }
            @{ Template = 'var:small'; Expected = '1E-30' }
            @{ Template = 'var:big | gt(5)'; Expected = 'true' }
        ) {
            Invoke-Loom -Template "{{ $Template }}" -Variables $variables | Should-BeString -CaseSensitive $Expected
        }

        It 'throws for <Template>' -ForEach @(
            @{ Template = 'var:big | decimal:add(1)'; Message = 'The ''decimal:add'' action value doesn''t fit in a `[decimal`]: 1E+40.' }
            @{ Template = '1 | decimal:add(var:nan)'; Message = 'The ''decimal:add'' action argument 1 doesn''t fit in a `[decimal`]: NaN.' }
            @{ Template = 'var:small | decimal:add(1)'; Message = 'The ''decimal:add'' action value doesn''t fit in a `[decimal`]: 1E-30.' }
            @{ Template = '79228162514264337593543950335.0 | decimal:multiply(2)'; Message = 'The ''decimal:multiply'' action result doesn''t fit in a `[decimal`].' }
            @{ Template = '1.5 | decimal:round(29)'; Message = 'The ''decimal:round'' action digits must be between 0 and 28.' }
            @{ Template = 'decimal:range(-70000000000000000000000000000.0, 70000000000000000000000000000.0, 70000000000000000000000000000.0)'; Message = 'The ''decimal:range'' action arguments are too far apart for a range.' }
        ) {
            { Invoke-Loom -Template "{{ $Template }}" -Variables $variables } | Should-Throw -ExceptionMessage $Message
        }

        It 'uses "." whatever the culture' {
            $culture = [cultureinfo]::CurrentCulture
            try {
                [cultureinfo]::CurrentCulture = [cultureinfo]'de-DE'
                Invoke-Loom -Template '{{ var:double }} {{ 1.5 }} {{ [1.5, 2.5] | array:join(" ") }}' -Variables @{ double = 9.99 } | Should-BeString -CaseSensitive '9.99 1.5 1.5 2.5'
            }
            finally {
                [cultureinfo]::CurrentCulture = $culture
            }
        }

        It 'lets a custom action take and return doubles' {
            $context = New-TestContext 'doubles'
            $namespace = $context | Get-LoomNamespace -Collection 'acme' -Name 'doubles'
            $namespace | Register-LoomAction -Name 'type' -Type Filter -ValueType (New-LoomValueType -Type ([double])) -ScriptBlock { $Loom.Value.GetType().Name }
            $namespace | Register-LoomAction -Name 'half' -Type Function -OutputType (New-LoomOutputType -Type ([decimal])) -ScriptBlock { 0.5 }

            Invoke-Loom -Template '{{ 1.5 | acme.doubles:type }} {{ acme.doubles:half | decimal:add(1) }}' -Context $context | Should-BeString -CaseSensitive 'Double 1.5'
        }
    }

    Context 'Range steps' {
        It 'gives <Expected> for <Template>' -ForEach @(
            @{ Template = 'int:range(1, 10, 3)'; Expected = '1 4 7 10' }
            @{ Template = 'int:range(5, 1, -1)'; Expected = '5 4 3 2 1' }
            @{ Template = 'int:range(5, 5, -1)'; Expected = '5' }
            @{ Template = 'long:range(5000000000, 5000000004, 2)'; Expected = '5000000000 5000000002 5000000004' }
        ) {
            Invoke-Loom -Template "{{ $Template | array:join }}" | Should-BeString -CaseSensitive $Expected
        }

        It 'has no rounding errors in <Template>' -ForEach @(
            @{ Template = 'decimal:range(1.5, 3.5)'; Expected = '[1.5, 2.5, 3.5]' }
            @{ Template = 'decimal:range(1.5, 3.5, 0.6)'; Expected = '[1.5, 2.1, 2.7, 3.3]' }
            @{ Template = 'decimal:range(0, 0.5, 0.1)'; Expected = '[0.0, 0.1, 0.2, 0.3, 0.4, 0.5]' }
            @{ Template = 'decimal:range(0.3, 0, -0.1)'; Expected = '[0.3, 0.2, 0.1, 0.0]' }
        ) {
            Invoke-Loom -Template "{{ $Template | eq($Expected) }}" | Should-BeString -CaseSensitive 'true'
        }

        It 'returns items of its own type' {
            Invoke-Loom -Template '{{ int:range(2) | array:get(0) | is:int }}|{{ long:range(2) | array:get(0) | is:long }}|{{ decimal:range(2) | array:get(0) | is:decimal }}' | Should-BeString -CaseSensitive 'true|true|true'
        }

        It 'throws for <Template>' -ForEach @(
            @{ Template = 'int:range(1, 5, 0)'; Message = "The 'int:range' action step can't be zero." }
            @{ Template = 'int:range(5, 1)'; Message = "The 'int:range' action start value must be less than or equal to the end value." }
            @{ Template = 'int:range(1, 5, -1)'; Message = "The 'int:range' action start value must be greater than or equal to the end value, as the step is negative." }
            @{ Template = 'decimal:range(0, 1000, 0.1)'; Message = "The 'decimal:range' action result would be 10001 items, over the limit of 5000." }
            @{ Template = 'decimal:range(0, 100000000000000000000000000000000000.0)'; Message = "The number '100000000000000000000000000000000000.0' is too big for a ``[decimal``]." }
        ) {
            { Invoke-Loom -Template "{{ $Template }}" } | Should-Throw -ExceptionMessage $Message
        }
    }

    Context 'Get defaults' {
        It 'gives <Expected> for <Template>' -ForEach @(
            @{ Template = 'var:user | dict:get("phone", "n/a")'; Expected = 'n/a' }
            @{ Template = 'var:user | dict:get("email", "n/a")'; Expected = 'n/a' }
            @{ Template = 'var:user | dict:get("name", throw("no"))'; Expected = 'John' }
            @{ Template = 'var:user | dict:get("tags", ["a"]) | array:length'; Expected = '1' }
            @{ Template = '["a"] | array:get(3, "none")'; Expected = 'none' }
            @{ Template = '["a"] | array:get(0, throw("no"))'; Expected = 'a' }
            @{ Template = '"abc" | string:get(9, "z")'; Expected = 'z' }
            @{ Template = 'var:user | dict:get("phone") | isnull'; Expected = 'true' }
        ) {
            Invoke-Loom -Template "{{ $Template }}" -Variables @{ user = @{ name = 'John'; email = $null } } | Should-BeString -CaseSensitive $Expected
        }

        It 'only accepts a string as the default of string:get' {
            { Invoke-Loom -Template '{{ "abc" | string:get(9, 1) }}' } | Should-Throw -ExceptionMessage "The 'string:get' action argument 2 must be ``[string``], but got ``[int``]."
        }
    }

    Context 'Text output' {
        It 'writes bools in lower case: <Template>' -ForEach @(
            @{ Template = 'true'; Expected = 'true' }
            @{ Template = 'false | as:string'; Expected = 'false' }
            @{ Template = '[true, false] | array:join(",")'; Expected = 'true,false' }
        ) {
            Invoke-Loom -Template "{{ $Template }}" | Should-BeString -CaseSensitive $Expected
        }

        It 'writes the bools of an array in lower case, each on its own line' {
            $newline = [System.Environment]::NewLine
            Invoke-Loom -Template '{{ [true, false] }}' | Should-BeString -CaseSensitive "true$($newline)false"
            Invoke-Loom -Template '{{ [[true], [], [false]] }}' | Should-BeString -CaseSensitive "true$($newline)false"
        }

        It 'splits on the whole separator' {
            Invoke-Loom -Template '{{ "a--b-c" | string:split("--") | array:join("|") }}|{{ "a b" | string:split("") | array:length }}' | Should-BeString -CaseSensitive 'a|b-c|1'
        }

        It 'indents each line, keeping its line ending' {
            Invoke-Loom -Template '{{ var:x | string:indent(2) }}' -Variables @{ x = "a`r`nb`nc`r`n" } | Should-BeString -CaseSensitive "  a`r`n  b`n  c`r`n"
        }
    }

    Context 'Multiple expressions' {
        It 'joins the results of expressions separated by ;' {
            Invoke-Loom -Template '{{ "a"; "b"; "c" }}' | Should-BeString -CaseSensitive 'abc'
        }

        It 'outputs nothing for expressions that return null, such as setting a variable' {
            Invoke-Loom -Template '{{ var:items | array:length | var("count"); "Items: "; var:count }}' -Variables @{ items = @(1, 2, 3) } | Should-BeString -CaseSensitive 'Items: 3'
        }

        It 'shares variables with later blocks' {
            Invoke-Loom -Template '{{ "John" | var("name"); }}Hello, {{ var:name }}!' | Should-BeString -CaseSensitive 'Hello, John!'
        }

        It 'ignores a trailing ; and empty expressions' {
            Invoke-Loom -Template '{{ "a"; }}' | Should-BeString -CaseSensitive 'a'
            Invoke-Loom -Template '{{ "a";; ; "b" }}' | Should-BeString -CaseSensitive 'ab'
            Invoke-Loom -Template 'x{{ ; }}y' | Should-BeString -CaseSensitive 'xy'
        }

        It 'does not split on ; inside strings' {
            Invoke-Loom -Template '{{ "a;b" | string:upper }}' | Should-BeString -CaseSensitive 'A;B'
            Invoke-Loom -Template "{{ 'a;b' | string:upper }}" | Should-BeString -CaseSensitive 'A;B'
        }

        It 'does not split on ; inside brackets' {
            Invoke-Loom -Template '{{ "a" | str:append(";") | str:append(";b") }}' | Should-BeString -CaseSensitive 'a;;b'
        }

        It 'allows expressions on separate lines' {
            Invoke-Loom -Template "{{`n    `"a`" | string:upper;`n    `"b`";`n}}" | Should-BeString -CaseSensitive 'Ab'
        }

        It 'starts a fresh pipeline for each expression' {
            Invoke-Loom -Template '{{ int:range(2) | foreach(each:value); "|"; int:range(3) | foreach(each:index) | array:join(",") }}' | Should-BeString -CaseSensitive "1$([System.Environment]::NewLine)2|0,1,2"
        }

        It 'applies the depth limit to each expression' {
            Invoke-Loom -Template '{{ string:upper("a"); string:lower("B") }}' -Depth 1 | Should-BeString -CaseSensitive 'Ab'
        }

        It 'trims around a block of several expressions' {
            Invoke-Loom -Template "x`n{{- `"a`"; `"b`" -}}`ny" | Should-BeString -CaseSensitive 'xaby'
        }
    }

    Context 'Blocks' {
        It 'does not end a block at }} inside a string' {
            Invoke-Loom -Template "{{ '}}' }}" | Should-BeString -CaseSensitive '}}'
            Invoke-Loom -Template '{{ "}}" | string:length }} after' | Should-BeString -CaseSensitive '2 after'
        }

        It 'does not start a block at {{ inside a string' {
            Invoke-Loom -Template '{{ "{{" }}' | Should-BeString -CaseSensitive '{{'
        }

        It 'handles doubled quotes inside a string' {
            Invoke-Loom -Template '{{ "a""}}" | string:length }}' | Should-BeString -CaseSensitive '4'
        }

        It 'still closes a block with an unmatched quote, such as an apostrophe, and throws for the unclosed string' {
            { Invoke-Loom -Template "{{ don't }} after" } | Should-Throw -ExceptionMessage "The expression has an unclosed string: 'don't'"
        }

        It 'leaves a block with no closing }} as text' {
            Invoke-Loom -Template 'a {{ "b"' | Should-BeString -CaseSensitive 'a {{ "b"'
        }

        It 'throws for an empty argument: <Template>' -ForEach @(
            @{ Template = '{{ coalesce(null,, "z") }}'; Message = "Argument 2 of 'coalesce' is empty.*" }
            @{ Template = '{{ coalesce(, "z") }}'; Message = "Argument 1 of 'coalesce' is empty.*" }
            @{ Template = '{{ str:append("a", , "b") }}'; Message = "Argument 2 of 'str:append' is empty.*" }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage $Message
        }

        It 'ignores a trailing comma in arguments' {
            Invoke-Loom -Template '{{ str:upper("a",) }}' | Should-BeString -CaseSensitive 'A'
        }
    }

    Context 'Scripts' {
        It 'treats the whole template as expressions with -AsScript' {
            Invoke-Loom -Template '"a"; "b" | string:upper; ' -AsScript | Should-BeString -CaseSensitive 'aB'
        }

        It 'runs a .loom file as a script' {
            $expected = "Items: 3$([System.Environment]::NewLine)A, B, C"
            Invoke-Loom -Path (Join-Path $fixtures 'script.loom') -Variables @{ items = @('a', 'b', 'c') } | Should-BeString -CaseSensitive $expected
        }

        It 'expands a .loom file as a template with -AsScript:$false' {
            $path = Join-Path $fixtures 'script.loom'
            Invoke-Loom -Path $path -AsScript:$false | Should-BeString -CaseSensitive (Get-Content -Path $path -Raw)
        }

        It 'runs any file as a script with -AsScript' {
            Invoke-Loom -Path (Join-Path $fixtures 'script.txt') -AsScript | Should-BeString -CaseSensitive 'aB'
        }

        It 'expands other files as templates by default' {
            $path = Join-Path $fixtures 'script.txt'
            Invoke-Loom -Path $path | Should-BeString -CaseSensitive (Get-Content -Path $path -Raw)
        }

        It 'does not apply trim markers or braces in a script' {
            Invoke-Loom -Template '"{{- a -}}"' -AsScript | Should-BeString -CaseSensitive '{{- a -}}'
        }

        It 'returns an empty string for an empty script' {
            Invoke-Loom -Template ' ; ' -AsScript | Should-BeEmptyString
        }
    }

    Context 'Newlines' {
        BeforeAll {
            $newline = [System.Environment]::NewLine
        }

        It 'returns one line break by default' {
            Invoke-Loom -Template '{{ string:newline }}' | Should-BeString -CaseSensitive $newline
        }

        It 'returns a number of line breaks' {
            Invoke-Loom -Template '{{ str:newline(3) }}' | Should-BeString -CaseSensitive ($newline * 3)
            Invoke-Loom -Template '{{ 2 | str:newline }}' | Should-BeString -CaseSensitive ($newline * 2)
        }

        It 'returns an empty string for zero' {
            Invoke-Loom -Template '{{ str:newline(0) }}' | Should-BeEmptyString
        }

        It 'throws for a negative count' {
            { Invoke-Loom -Template '{{ str:newline(-1) }}' } | Should-Throw -ExceptionMessage "The 'string:newline' action argument must be zero or more."
        }

        It 'throws for a count that is not an integer' {
            { Invoke-Loom -Template '{{ str:newline("2") }}' } | Should-Throw -ExceptionMessage "The 'string:newline' action argument 1 must be ``[int``] or ``[decimal``], but got ``[string``]."
        }

        It 'throws for more than one argument' {
            { Invoke-Loom -Template '{{ str:newline(1, 2) }}' } | Should-Throw -ExceptionMessage "The 'string:newline' action requires at most 1 argument, but got 2."
        }

        It 'respects the string size limit' {
            { Invoke-Loom -Template '{{ str:newline(20) }}' -MaxStringLength 10 } | Should-Throw -ExceptionMessage "The 'string:newline' action result would be * characters, over the limit of 10."
        }
    }

    Context 'Characters and ranges' {
        It '<Name> returns a character as a string' -ForEach @(
            @{ Name = 'string:get'; Template = '{{ "abc" | string:get(1) | is:string }}' }
            @{ Name = 'string:get, from the end'; Template = '{{ "abc" | string:get(-1) | is:string }}' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive 'true'
        }

        It 'can use string actions on a character from get' {
            Invoke-Loom -Template '{{ "abc" | string:get(0) | str:upper | str:append("!") }}' | Should-BeString -CaseSensitive 'A!'
        }

        It 'returns null from get for an index out of range' {
            Invoke-Loom -Template '{{ "abc" | string:get(5) | isnull }}' | Should-BeString -CaseSensitive 'true'
        }

        It 'decimal:range returns whole numbers as decimals' {
            Invoke-Loom -Template '{{ decimal:range(3) | array:join(",") }}' | Should-BeString -CaseSensitive '1,2,3'
            Invoke-Loom -Template '{{ decimal:range(2, 4) | foreach(each:value | is:decimal) | array:join(",") }}' | Should-BeString -CaseSensitive 'true,true,true'
        }

        It 'decimal:range items can be used with decimal actions' {
            Invoke-Loom -Template '{{ decimal:range(2) | foreach(each:value | decimal:add(0.5)) | array:join(",") }}' | Should-BeString -CaseSensitive '1.5,2.5'
        }

        It 'decimal:range returns an array for a single item' {
            Invoke-Loom -Template '{{ decimal:range(1) | is:array }}' | Should-BeString -CaseSensitive 'true'
        }
    }

    Context 'Whole number limits' {
        It 'gives results up to the limits of an int' {
            Invoke-Loom -Template '{{ int:add(2147483646, 1) | is:int }}{{ int:subtract(-2147483647, 1) }}' | Should-BeString -CaseSensitive 'true-2147483648'
        }

        It 'throws for a result that does not fit in an int: <Template>' -ForEach @(
            @{ Template = '{{ int:add(2147483647, 1) }}'; Message = "The 'int:add' action result is too big for an ``[int``]: 2147483648. Use '*' for bigger numbers." }
            @{ Template = '{{ int:subtract(-2147483648, 1) }}'; Message = "The 'int:subtract' action result is too small for an ``[int``]: -2147483649. Use '*' for bigger numbers." }
            @{ Template = '{{ int:multiply(100000, 100000) }}'; Message = "The 'int:multiply' action result is too big for an ``[int``]: 10000000000. Use '*' for bigger numbers." }
            @{ Template = '{{ int:divide(-2147483648, -1) }}'; Message = "The 'int:divide' action result is too big for an ``[int``]: 2147483648. Use '*' for bigger numbers." }
            @{ Template = '{{ int:negate(-2147483648) }}'; Message = "The 'int:negate' action result is too big for an ``[int``]: 2147483648. Use '*' for bigger numbers." }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage $Message
        }
    }

    Context 'Random numbers' {
        It 'decimal:random stays at or above min and below max' {
            $context = New-LoomContext
            $results = 1..200 | ForEach-Object { [double](Invoke-Loom -Template '{{ decimal:random(1.0, 2.0) }}' -Context $context) }

            ($results | Measure-Object -Minimum).Minimum | Should-BeGreaterThanOrEqual 1.0
            ($results | Measure-Object -Maximum).Maximum | Should-BeLessThan 2.0
        }

        It 'decimal:random returns min when min and max are equal' {
            Invoke-Loom -Template '{{ decimal:random(2.5, 2.5) | eq(2.5) }}' | Should-BeString -CaseSensitive 'true'
        }

        It 'int:random can use the biggest int as its max' {
            Invoke-Loom -Template '{{ int:random(2147483647, 2147483647) }}|{{ int:random(0, 2147483647) | is:int }}' | Should-BeString -CaseSensitive '2147483647|true'
        }

        It 'int:random stays between min and max, inclusive' {
            $context = New-LoomContext
            $results = 1..200 | ForEach-Object { [int](Invoke-Loom -Template '{{ int:random(1, 3) }}' -Context $context) }

            ($results | Measure-Object -Minimum).Minimum | Should-BeGreaterThanOrEqual 1
            ($results | Measure-Object -Maximum).Maximum | Should-BeLessThanOrEqual 3
        }
    }

    Context 'Arguments' {
        It 'passes each:value to an action inside a loop' {
            Invoke-Loom -Template '{{ ["a", "z"] | foreach(var:s | string:contains(each:value)) | array:join(",") }}' -Variables @{ s = 'abc' } | Should-BeString -CaseSensitive 'true,false'
            Invoke-Loom -Template '{{ [0, 2] | foreach(var:s | string:get(each:value)) | array:join(",") }}' -Variables @{ s = 'abc' } | Should-BeString -CaseSensitive 'a,c'
        }

        It 'evaluates the arguments of an action once' {
            $context = New-TestContext 'custom' -Variables @{ calls = 0 }
            $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'tick' -Type Property -ScriptBlock {
                $Loom.Context.Variables.calls++
                'b'
            }

            Invoke-Loom -Template '{{ "abc" | string:contains(acme.custom:tick) }}:{{ var:calls }}' -Context $context | Should-BeString -CaseSensitive 'true:1'
        }

        It 'throws for arguments to an action that takes none: <Template>' -ForEach @(
            @{ Template = '{{ "a" | string:upper("x") }}'; Action = 'string:upper' }
            @{ Template = '{{ 1 | is:int(2) }}'; Action = 'is:int' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "The '$($Action)' action requires no arguments, but got 1."
        }

        It 'throws when default has no argument, even for a value' {
            { Invoke-Loom -Template '{{ "a" | default }}' } | Should-Throw -ExceptionMessage "The 'core:default' action requires exactly 1 argument, but got 0."
        }

        It 'throws for an argument of the wrong type: <Template>' -ForEach @(
            @{ Template = '{{ int:random("5") }}'; Action = 'int:random'; Expected = '`[int`]'; Actual = 'string' }
            @{ Template = '{{ "x" | str:wrap(1) }}'; Action = 'string:wrap'; Expected = '`[string`]'; Actual = 'int' }
            @{ Template = '{{ "x" | str:append(true) }}'; Action = 'string:append'; Expected = '`[string`]'; Actual = 'bool' }
            @{ Template = '{{ "x" | str:prepend(1.5) }}'; Action = 'string:prepend'; Expected = '`[string`]'; Actual = 'decimal' }
            @{ Template = '{{ 1.5 | decimal:round("1") }}'; Action = 'decimal:round'; Expected = '`[int`] or `[decimal`]'; Actual = 'string' }
            @{ Template = '{{ 1.5 | decimal:add("1") }}'; Action = 'decimal:add'; Expected = '`[decimal`]'; Actual = 'string' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "The '$($Action)' action argument 1 must be $($Expected), but got ``[$($Actual)``]."
        }

        It 'throws for a null argument: <Template>' -ForEach @(
            @{ Template = '{{ "x" | str:append(null) }}'; Action = 'string:append' }
            @{ Template = '{{ "x" | string:contains(null) }}'; Action = 'string:contains' }
            @{ Template = '{{ 1 | int:add(null) }}'; Action = 'int:add' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "The '$($Action)' action argument 1 can't be null."
        }

        It 'accepts null where an action allows it' {
            Invoke-Loom -Template '{{ null | eq(null) }}|{{ var:x | array:contains(null) }}' -Variables @{ x = @('a', $null) } | Should-BeString -CaseSensitive 'true|true'
        }

        It 'throws for a null value piped to a typed action: <Template>' -ForEach @(
            @{ Template = '{{ null | string:upper }}'; Action = 'string:upper' }
            @{ Template = '{{ null | int:add(1) }}'; Action = 'int:add' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "The '$($Action)' action value can't be null."
        }

        It 'treats a null value as false in ternary' {
            Invoke-Loom -Template '{{ null | ternary("a", "b") }}' | Should-BeString -CaseSensitive 'b'
        }

        It 'still throws for a ternary value that is not a bool' {
            { Invoke-Loom -Template '{{ "yes" | ternary("a", "b") }}' } | Should-Throw -ExceptionMessage "The 'core:ternary' action value must be ``[bool``], but got ``[string``]."
        }

        It 'does not treat a string as an array' {
            { Invoke-Loom -Template '{{ "abc" | array:length }}' } | Should-Throw -ExceptionMessage "The 'array:length' action value must be ``[array``], but got ``[string``]."
        }

        It 'accepts an int for a decimal argument' {
            Invoke-Loom -Template '{{ 1.5 | decimal:add(1) }}|{{ decimal:range(1, 3) | array:join(",") }}' | Should-BeString -CaseSensitive '2.5|1,2,3'
        }
    }

    Context 'Comparisons' {
        It 'gives <Expected> for <Template>, and the opposite for ne' -ForEach @(
            @{ Template = '1 | eq(1)'; Expected = 'true' }
            @{ Template = '1 | eq(2)'; Expected = 'false' }
            @{ Template = '1 | eq(1.0)'; Expected = 'true' }
            @{ Template = 'var:long | eq(5)'; Expected = 'true' }
            @{ Template = 'var:decimal | eq(var:long)'; Expected = 'true' }
            @{ Template = '"a" | eq("A")'; Expected = 'true' }
            @{ Template = 'var:date | eq(var:date)'; Expected = 'true' }
            @{ Template = 'var:day | eq(1)'; Expected = 'false' }
            @{ Template = '1 | eq("1")'; Expected = 'false' }
            @{ Template = '"1" | eq(1)'; Expected = 'false' }
            @{ Template = 'true | eq("x")'; Expected = 'false' }
            @{ Template = 'true | eq(1)'; Expected = 'false' }
            @{ Template = 'null | eq(null)'; Expected = 'true' }
            @{ Template = '1 | eq(null)'; Expected = 'false' }
            @{ Template = 'null | eq("")'; Expected = 'false' }
            @{ Template = '[1, 2] | eq(1)'; Expected = 'false' }
            @{ Template = '1 | eq([1])'; Expected = 'false' }
            @{ Template = '[1, 2] | eq([1, 2])'; Expected = 'true' }
            @{ Template = '[1, 2] | eq([2, 1])'; Expected = 'false' }
            @{ Template = '[1, 2] | eq([1, 2, 3])'; Expected = 'false' }
            @{ Template = '[1] | eq([1])'; Expected = 'true' }
            @{ Template = '[] | eq([])'; Expected = 'true' }
            @{ Template = '[] | eq(null)'; Expected = 'false' }
            @{ Template = 'null | eq([])'; Expected = 'false' }
            @{ Template = '["a"] | eq(["A"])'; Expected = 'true' }
            @{ Template = '["1"] | eq([1])'; Expected = 'false' }
            @{ Template = '[[1], [2, 3]] | eq([[1], [2, 3]])'; Expected = 'true' }
            @{ Template = '[[1], [2, 3]] | eq([[1], [2, 4]])'; Expected = 'false' }
            @{ Template = 'var:list | eq([1, 2])'; Expected = 'true' }
            @{ Template = 'var:nulls | eq(var:nulls)'; Expected = 'true' }
            @{ Template = 'var:intKeys | eq(var:intKeys)'; Expected = 'true' }
            @{ Template = 'var:caseKeys | eq(var:caseKeys)'; Expected = 'true' }
        ) {
            $caseKeys = [System.Collections.Generic.Dictionary[string, object]]::new()
            $caseKeys['a'] = 1
            $caseKeys['A'] = 2

            $variables = @{
                long     = [long]5
                decimal  = 5d
                date     = [datetime]'2026-01-02'
                day      = [System.DayOfWeek]::Monday
                list     = [System.Collections.Generic.List[int]]@(1, 2)
                nulls    = @('a', $null)
                intKeys  = [ordered]@{ [object]5 = 'a'; [object]6 = 'b' }
                caseKeys = $caseKeys
            }

            $opposite = if ($Expected -eq 'true') { 'false' } else { 'true' }
            $notEqual = $Template.Replace('| eq(', '| ne(')
            Invoke-Loom -Template "{{ $Template }}|{{ $notEqual }}" -Variables $variables | Should-BeString -CaseSensitive "$($Expected)|$($opposite)"
        }

        # not in the test name above, as Pester expands the angle brackets
        It 'compares dictionaries by their keys and values: <Name>' -ForEach @(
            @{ Name = 'the same'; Template = '{{ <a: 1, b: [2]> | eq(<a: 1, b: [2]>) }}'; Expected = 'true' }
            @{ Name = 'another order'; Template = '{{ <a: 1, b: 2> | eq(<b: 2, a: 1>) }}'; Expected = 'true' }
            @{ Name = 'another case'; Template = '{{ <a: "x"> | eq(<A: "X">) }}'; Expected = 'true' }
            @{ Name = 'another value'; Template = '{{ <a: 1> | eq(<a: 2>) }}'; Expected = 'false' }
            @{ Name = 'another key'; Template = '{{ <a: null> | eq(<b: null>) }}'; Expected = 'false' }
            @{ Name = 'another length'; Template = '{{ <a: 1> | eq(<a: 1, b: 2>) }}'; Expected = 'false' }
            @{ Name = 'not a dictionary'; Template = '{{ <a: 1> | eq(1) }}'; Expected = 'false' }
            @{ Name = 'an array'; Template = '{{ [1] | eq(<a: 1>) }}'; Expected = 'false' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive $Expected
        }

        It 'gives <Expected> for <Template>, agreeing with eq' -ForEach @(
            @{ Template = '["a", "b"] | array:contains("A")'; Expected = 'true' }
            @{ Template = '["a", "b"] | array:contains("c")'; Expected = 'false' }
            @{ Template = '[1, 2] | array:contains(2)'; Expected = 'true' }
            @{ Template = '[1, 2] | array:contains(1.0)'; Expected = 'true' }
            @{ Template = '[0] | array:contains(0)'; Expected = 'true' }
            @{ Template = '[false] | array:contains(false)'; Expected = 'true' }
            @{ Template = '[""] | array:contains("")'; Expected = 'true' }
            @{ Template = '[1, 2] | array:contains("1")'; Expected = 'false' }
            @{ Template = '["1"] | array:contains(1)'; Expected = 'false' }
            @{ Template = '[true] | array:contains("x")'; Expected = 'false' }
            @{ Template = '[[1], [2]] | array:contains([1])'; Expected = 'true' }
            @{ Template = '[[1], [2]] | array:contains([3])'; Expected = 'false' }
            @{ Template = '[[1], [2]] | array:contains(1)'; Expected = 'false' }
            @{ Template = '[<a: 1>] | array:contains(<a: 1>)'; Expected = 'true' }
            @{ Template = '[] | array:contains(1)'; Expected = 'false' }
            @{ Template = '[1] | array:contains(null)'; Expected = 'false' }
            @{ Template = 'var:nulls | array:contains(null)'; Expected = 'true' }
            @{ Template = 'var:nulls | array:contains("A")'; Expected = 'true' }
        ) {
            $list, $item = $Template -split ' \| ', 2
            $equal = $item.Replace('array:contains(', 'eq(')
            $withEq = "$($list) | where(each:value | $($equal)) | array:length | gt(0)"
            Invoke-Loom -Template "{{ $Template }}|{{ $withEq }}" -Variables @{ nulls = @('a', $null) } | Should-BeString -CaseSensitive "$($Expected)|$($Expected)"
        }

        It 'finds text in a string, ignoring case' {
            Invoke-Loom -Template '{{ "Hello" | string:contains("hELL") }}|{{ "Hello" | string:contains("x") }}|{{ "Hello" | string:contains("") }}' | Should-BeString -CaseSensitive 'true|false|true'
        }

        It 'matches case with the c versions, and not without: <Name>' -ForEach @(
            @{ Name = 'eq, strings'; Template = '"a" | ceq("A")'; Same = '"a" | ceq("a")' }
            @{ Name = 'eq, arrays'; Template = '[["a"]] | ceq([["A"]])'; Same = '[["a"]] | ceq([["a"]])' }
            @{ Name = 'eq, dictionary keys'; Template = '<a: 1> | ceq(<A: 1>)'; Same = '<a: 1, b: 2> | ceq(<b: 2, a: 1>)' }
            @{ Name = 'eq, dictionary values'; Template = '[<a: "x">] | ceq([<a: "X">])'; Same = '[<a: "x">] | ceq([<a: "x">])' }
            @{ Name = 'contains, a string'; Template = '"Hello" | string:ccontains("hell")'; Same = '"Hello" | string:ccontains("Hell")' }
            @{ Name = 'contains, an array'; Template = '["a", "b"] | array:ccontains("A")'; Same = '["a", "b"] | array:ccontains("b")' }
            @{ Name = 'contains, nested arrays'; Template = '[["a"]] | array:ccontains(["A"])'; Same = '[["a"]] | array:ccontains(["a"])' }
            @{ Name = 'contains, a dictionary'; Template = '<Name: 1> | dict:ccontains("name")'; Same = '<Name: 1> | dict:ccontains("Name")' }
        ) {
            $ignored = $Template.Replace('ceq(', 'eq(').Replace('ccontains(', 'contains(')
            Invoke-Loom -Template "{{ $Template }}|{{ $ignored }}|{{ $Same }}" | Should-BeString -CaseSensitive 'false|true|true'
        }

        It 'cne is the opposite of ceq' {
            Invoke-Loom -Template '{{ "a" | cne("A") }}|{{ "a" | cne("a") }}|{{ "a" | ne("A") }}' | Should-BeString -CaseSensitive 'true|false|false'
        }

        It 'the c versions follow the other rules too' {
            Invoke-Loom -Template '{{ 1 | ceq(1.0) }}|{{ 1 | ceq("1") }}|{{ null | ceq(null) }}|{{ [1] | array:ccontains("1") }}|{{ [1] | array:ccontains(1.0) }}' | Should-BeString -CaseSensitive 'true|false|true|false|true'
        }

        It 'throws for comparing values that contain themselves' {
            $one = [System.Collections.ArrayList]::new()
            $null = $one.Add($one)
            $two = [System.Collections.ArrayList]::new()
            $null = $two.Add($two)

            { Invoke-Loom -Template '{{ var:one | eq(var:two) }}' -Variables @{ one = $one; two = $two } } | Should-Throw -ExceptionMessage 'The value is nested more than 100 levels deep, or contains itself, so it cannot be compared.'
        }

        It 'orders <Name>' -ForEach @(
            @{ Name = 'numbers'; Low = '1'; High = '2' }
            @{ Name = 'different kinds of number'; Low = '2'; High = '2.5' }
            @{ Name = 'numbers from variables'; Low = 'var:long'; High = 'var:decimal' }
            @{ Name = 'strings'; Low = '"a"'; High = '"B"' }
            @{ Name = 'dates'; Low = 'var:old'; High = 'var:new' }
            @{ Name = 'bools'; Low = 'false'; High = 'true' }
        ) {
            $variables = @{ long = [long]5; decimal = 5.5d; old = [datetime]'2026-01-01'; new = [datetime]'2026-01-02' }
            $template = '{{ LOW | lt(HIGH) }}{{ LOW | gt(HIGH) }}{{ LOW | le(LOW) }}{{ LOW | ge(HIGH) }}{{ LOW | between(LOW, HIGH) }}{{ HIGH | between(LOW, LOW) }}'
            Invoke-Loom -Template $template.Replace('LOW', $Low).Replace('HIGH', $High) -Variables $variables | Should-BeString -CaseSensitive 'truefalsetruefalsetruefalse'
        }

        It '<_> throws for values without an order, or of different types' -ForEach @('gt', 'lt', 'ge', 'le', 'between') {
            $more = if ($_ -eq 'between') { ', 1' } else { '' }

            { Invoke-Loom -Template "{{ [1, 2] | $($_)(1$more) }}" } | Should-Throw -ExceptionMessage "The 'core:$($_)' action value must be ``[comparable``], but got ``[array``]."
            { Invoke-Loom -Template "{{ <a: 1> | $($_)(1$more) }}" } | Should-Throw -ExceptionMessage "The 'core:$($_)' action value must be ``[comparable``], but got ``[dict``]."
            { Invoke-Loom -Template "{{ null | $($_)(1$more) }}" } | Should-Throw -ExceptionMessage "The 'core:$($_)' action value can't be null."
            { Invoke-Loom -Template "{{ 1 | $($_)([1]$more) }}" } | Should-Throw -ExceptionMessage "The 'core:$($_)' action argument 1 must be ``[comparable``], but got ``[array``]."
            { Invoke-Loom -Template "{{ 1 | $($_)(null$more) }}" } | Should-Throw -ExceptionMessage "The 'core:$($_)' action argument 1 can't be null."
            { Invoke-Loom -Template "{{ '10' | $($_)(9$more) }}" } | Should-Throw -ExceptionMessage "The 'core:$($_)' action can't compare ``[string``] with ``[int``]."
        }

        It 'between checks both of its arguments' {
            { Invoke-Loom -Template '{{ 5 | between(1, "9") }}' } | Should-Throw -ExceptionMessage "The 'core:between' action can't compare ``[int``] with ``[string``]."
        }
    }

    Context 'Switch' {
        It 'returns the matching case' {
            Invoke-Loom -Template '{{ var:env | switch(<dev: "Development", prod: "Production">) }}' -Variables @{ env = 'prod' } | Should-BeString -CaseSensitive 'Production'
        }

        It 'matches keys ignoring case' {
            Invoke-Loom -Template '{{ var:env | switch(<dev: "Development", prod: "Production">) }}' -Variables @{ env = 'PROD' } | Should-BeString -CaseSensitive 'Production'
        }

        It 'matches a quoted key' {
            Invoke-Loom -Template '{{ var:env | switch(<"Dev Box": "box">) }}' -Variables @{ env = 'dev box' } | Should-BeString -CaseSensitive 'box'
        }

        It 'returns the default when no case matches' {
            Invoke-Loom -Template '{{ var:env | switch(<dev: 1>, "other") }}' -Variables @{ env = 'qa' } | Should-BeString -CaseSensitive 'other'
        }

        It 'returns the default for a null value' {
            Invoke-Loom -Template '{{ null | switch(<dev: 1>, "none") }}' | Should-BeString -CaseSensitive 'none'
        }

        It 'only evaluates the matching case of a dictionary literal' {
            Invoke-Loom -Template '{{ var:env | switch(<dev: throw("not dev"), prod: "Production", qa: throw("not qa")>, throw("not default")) }}' -Variables @{ env = 'prod' } | Should-BeString -CaseSensitive 'Production'
        }

        It 'only evaluates the default when no case matches' {
            Invoke-Loom -Template '{{ var:env | switch(<dev: throw("not dev")>, "fallback") }}' -Variables @{ env = 'qa' } | Should-BeString -CaseSensitive 'fallback'
        }

        It 'throws through the default, such as with throw' {
            { Invoke-Loom -Template '{{ var:env | switch(<dev: 1>, throw("unknown env")) }}' -Variables @{ env = 'qa' } } | Should-Throw -ExceptionMessage 'unknown env'
        }

        It 'returns a case of any type' {
            Invoke-Loom -Template '{{ var:env | switch(<list: ["a"]>) | is:array }}' -Variables @{ env = 'list' } | Should-BeString -CaseSensitive 'true'
            Invoke-Loom -Template '{{ var:env | switch(<n: 2>) | int:add(1) }}' -Variables @{ env = 'n' } | Should-BeString -CaseSensitive '3'
        }

        It 'uses the loop values in a case' {
            Invoke-Loom -Template '{{ ["a", "b", "c"] | foreach(each:value | switch(<a: "first", b: each:index | as:string>, "?")) | array:join(",") }}' | Should-BeString -CaseSensitive 'first,1,?'
        }

        It 'works without a pipe' {
            Invoke-Loom -Template '{{ switch(var:env, <dev: "D">, "x") }}' -Variables @{ env = 'dev' } | Should-BeString -CaseSensitive 'D'
        }

        It 'uses a dictionary from a variable' {
            Invoke-Loom -Template '{{ var:env | switch(var:cases, "none") }}' -Variables @{ env = 'B'; cases = @{ a = 1; b = 2 } } | Should-BeString -CaseSensitive '2'
            Invoke-Loom -Template '{{ var:env | switch(var:cases, "none") }}' -Variables @{ env = 'z'; cases = @{ a = 1 } } | Should-BeString -CaseSensitive 'none'
        }

        It 'throws when no case matches and there is no default' {
            { Invoke-Loom -Template '{{ var:env | switch(<dev: 1>) }}' -Variables @{ env = 'qa' } } | Should-Throw -ExceptionMessage "The 'core:switch' action has no case for 'qa', and no default."
            { Invoke-Loom -Template '{{ null | switch(<dev: 1>) }}' } | Should-Throw -ExceptionMessage "The 'core:switch' action has no case for a null value, and no default."
        }

        It "doesn't use the LoomTemplateThrow error ID when no case matches" {
            try {
                Invoke-Loom -Template '{{ "qa" | switch(<dev: 1>) }}' | Out-Null
                throw 'The template did not throw.'
            }
            catch {
                $_.FullyQualifiedErrorId | Should-NotBe 'LoomTemplateThrow'
            }
        }

        It 'throws for a value that is not a string' {
            { Invoke-Loom -Template '{{ 1 | switch(<"1": "one">) }}' } | Should-Throw -ExceptionMessage "The 'core:switch' action value must be ``[string``], but got ``[int``]."
        }

        It 'throws for cases that are not a dictionary' {
            { Invoke-Loom -Template '{{ "a" | switch("nope") }}' } | Should-Throw -ExceptionMessage "The 'core:switch' action argument 1 must be ``[dict``], but got ``[string``]."
        }

        It 'throws for a duplicate case' {
            { Invoke-Loom -Template '{{ "a" | switch(<a: 1, A: 2>) }}' } | Should-Throw -ExceptionMessage "Dictionary item 2 has a duplicate key: 'A'."
        }

        It 'throws for no or too many arguments' {
            { Invoke-Loom -Template '{{ "a" | switch }}' } | Should-Throw -ExceptionMessage "The 'core:switch' action requires 1 to 2 arguments, but got 0."
            { Invoke-Loom -Template '{{ "a" | switch(<a: 1>, 2, 3) }}' } | Should-Throw -ExceptionMessage "The 'core:switch' action requires 1 to 2 arguments, but got 3."
        }
    }

    Context 'Throw and assert' {
        BeforeAll {
            # the error record of a template's own error, from throw or assert
            function Get-ThrowError([string]$Template, [hashtable]$Variables = @{}) {
                try {
                    Invoke-Loom -Template $Template -Variables $Variables | Out-Null
                }
                catch {
                    return $_
                }

                throw 'The template did not throw.'
            }
        }

        It 'throws the message, with the LoomTemplateThrow error ID' {
            $err = Get-ThrowError '{{ throw("stop here") }}'
            $err.Exception.Message | Should-BeString -CaseSensitive 'stop here'
            $err.FullyQualifiedErrorId | Should-BeString -CaseSensitive 'LoomTemplateThrow'
        }

        It 'throws a piped message' {
            (Get-ThrowError '{{ "piped" | throw }}').Exception.Message | Should-BeString -CaseSensitive 'piped'
        }

        It 'throws a default message for an empty one' {
            (Get-ThrowError '{{ throw(" ") }}').Exception.Message | Should-BeString -CaseSensitive 'The template threw an error.'
        }

        It 'only throws when a lazy branch reaches it' {
            $template = '{{ var:env | eq("prod") | ternary("live", throw("env must be prod")) }}'
            Invoke-Loom -Template $template -Variables @{ env = 'prod' } | Should-BeString -CaseSensitive 'live'
            (Get-ThrowError $template @{ env = 'dev' }).Exception.Message | Should-BeString -CaseSensitive 'env must be prod'
        }

        It 'throws for a missing value with default' {
            $template = '{{ var:key | default(throw("key is required")) }}'
            Invoke-Loom -Template $template -Variables @{ key = 'abc' } | Should-BeString -CaseSensitive 'abc'
            (Get-ThrowError $template).FullyQualifiedErrorId | Should-BeString -CaseSensitive 'LoomTemplateThrow'
        }

        It 'keeps the error ID from inside a loop' {
            (Get-ThrowError '{{ [1, 2] | foreach(each:value | eq(2) | ternary(throw("two"), each:value)) }}').FullyQualifiedErrorId | Should-BeString -CaseSensitive 'LoomTemplateThrow'
        }

        It 'keeps the error ID from an included template' {
            $path = [System.IO.Path]::GetFullPath((Join-Path $fixtures 'include/throw.txt')).Replace('\', '/')
            try {
                Invoke-Loom -Template '{{ template:include(var:p) }}' -IncludePath (Join-Path $fixtures 'include') -Variables @{ p = $path } | Out-Null
                throw 'The template did not throw.'
            }
            catch {
                $_.Exception.Message | Should-BeString -CaseSensitive 'from partial'
                $_.FullyQualifiedErrorId | Should-BeString -CaseSensitive 'LoomTemplateThrow'
            }
        }

        It "gives Loom's own errors a different error ID" {
            (Get-ThrowError '{{ throw(1) }}').FullyQualifiedErrorId | Should-NotBe 'LoomTemplateThrow'
        }

        It 'throws for a message that is not a string' {
            { Invoke-Loom -Template '{{ throw(1) }}' } | Should-Throw -ExceptionMessage "The 'core:throw' action argument 1 must be ``[string``], but got ``[int``]."
        }

        It 'outputs nothing when an assert is true' {
            Invoke-Loom -Template '[{{ var:port | is:int | assert("port must be a number") }}]' -Variables @{ port = 80 } | Should-BeString -CaseSensitive '[]'
        }

        It 'throws the message when an assert is <Name>' -ForEach @(
            @{ Name = 'false'; Template = '{{ false | assert("failed") }}' }
            @{ Name = 'null'; Template = '{{ null | assert("failed") }}' }
            @{ Name = 'false, without a pipe'; Template = '{{ assert(false, "failed") }}' }
        ) {
            $err = Get-ThrowError $Template
            $err.Exception.Message | Should-BeString -CaseSensitive 'failed'
            $err.FullyQualifiedErrorId | Should-BeString -CaseSensitive 'LoomTemplateThrow'
        }

        It 'throws a default message for an assert with an empty one' {
            (Get-ThrowError '{{ false | assert("") }}').Exception.Message | Should-BeString -CaseSensitive 'The template threw an error.'
        }

        It 'throws for an assert of a value that is not a boolean' {
            { Invoke-Loom -Template '{{ "yes" | assert("x") }}' } | Should-Throw -ExceptionMessage "The 'core:assert' action value must be ``[bool``], but got ``[string``]."
        }

        It 'throws for an assert without a message' {
            { Invoke-Loom -Template '{{ true | assert }}' } | Should-Throw -ExceptionMessage "The 'core:assert' action requires exactly 1 argument, but got 0."
        }

        It 'can be denied with the access rules' {
            $context = New-LoomContext | Deny-LoomAction -Namespace 'core' -Name 'throw' -PassThru
            { Invoke-Loom -Template '{{ throw("x") }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'core:throw' is not allowed."
        }
    }

    Context 'Statements' {
        BeforeAll {
            $statements = Join-Path $fixtures 'statements'
        }

        It 'loops over an array with @foreach, each:value and each:index' {
            Invoke-Loom -Template '{{ @foreach ["a", "b"] }}{{ each:index }}{{ each:value }}{{ @end }}' | Should-BeString -CaseSensitive '0a1b'
        }

        It 'outputs nothing for an empty array with @foreach' {
            Invoke-Loom -Template 'x{{ @foreach [] }}y{{ @end }}z' | Should-BeString -CaseSensitive 'xz'
        }

        It 'gives each:value and each:index of the innermost @foreach' {
            Invoke-Loom -Template '{{ @foreach [1, 2] }}{{ @foreach ["a", "b"] }}{{ each:value }}{{ each:index }}{{ @end }};{{ each:value }} {{ @end }}' | Should-BeString -CaseSensitive 'a0b1;1 a0b1;2 '
        }

        It 'throws when @foreach is given <Name>' -ForEach @(
            @{ Name = 'a string'; Value = '"abc"'; Type = 'string' }
            @{ Name = 'an int'; Value = '3'; Type = 'int' }
            @{ Name = 'a dictionary'; Value = '<a: 1>'; Type = 'dict' }
        ) {
            { Invoke-Loom -Template "{{ @foreach $Value }}x{{ @end }}" } | Should-Throw -ExceptionMessage "The '@foreach' argument on line 1 must be ``[array``], but got ``[$Type``]."
        }

        It 'throws when @foreach is given null' {
            { Invoke-Loom -Template '{{ @foreach null }}x{{ @end }}' } | Should-Throw -ExceptionMessage "The '@foreach' argument on line 1 can't be null."
        }

        It 'throws when the <_> action is given a value that is not an array' -ForEach @('foreach', 'where') {
            { Invoke-Loom -Template "{{ 'abc' | $($_)(true) }}" } | Should-Throw -ExceptionMessage "The 'core:$($_)' action value must be ``[array``], but got ``[string``]."
            { Invoke-Loom -Template "{{ null | $($_)(true) }}" } | Should-Throw -ExceptionMessage "The 'core:$($_)' action value*"
        }

        It 'removes a variable created in a @foreach item once the item ends' {
            Invoke-Loom -Template '{{ @foreach [1, 2] }}{{ var:x | default("-") }}{{ each:value | var("x") }}{{ @end }}{{ var:x | default("gone") }}' | Should-BeString -CaseSensitive '--gone'
        }

        It 'updates an outer variable from inside a @foreach' {
            Invoke-Loom -Template '{{ 0 | var("total") }}{{ @foreach [1, 2, 3] }}{{ var:total | int:add(each:value) | var("total") }}{{ @end }}{{ var:total }}' | Should-BeString -CaseSensitive '6'
        }

        It 'repeats @while its condition is true' {
            Invoke-Loom -Template '{{ 0 | var("c") }}{{ @while var:c | lt(3) }}{{ var:c }}{{ var:c | int:add(1) | var("c") }}{{ @end }}' | Should-BeString -CaseSensitive '012'
        }

        It 'gives the pass number as each:index in @while' {
            Invoke-Loom -Template '{{ 0 | var("c") }}{{ @while var:c | lt(3) }}{{ each:index }}{{ var:c | int:add(1) | var("c") }}{{ @end }}' | Should-BeString -CaseSensitive '012'
        }

        It 'loops over an array with @for, reading the item by name' {
            Invoke-Loom -Template '{{ @for x in ["a", "b"] }}{{ var:x }}{{ each:value }}{{ each:index }}{{ @end }}' | Should-BeString -CaseSensitive 'aa0bb1'
            Invoke-Loom -Template 'a{{ @FOR x IN [] }}b{{ @end }}c' | Should-BeString -CaseSensitive 'ac'
        }

        It 'reads the item of an outer @for by name' {
            Invoke-Loom -Template '{{ @for x in ["a", "b"] }}{{ @for y in [1, 2] }}{{ var:x }}{{ var:y }} {{ @end }}{{ @end }}' | Should-BeString -CaseSensitive 'a1 a2 b1 b2 '
        }

        It 'hides an outer variable with the same name in @for, without changing it' {
            Invoke-Loom -Template '{{ @for x in [1, 2] }}{{ var:x }}{{ "changed" | var("x") }}{{ var:x }}{{ @end }}{{ var:x }}' -Variables @{ x = 'outer' } | Should-BeString -CaseSensitive '1changed2changedouter'
            Invoke-Loom -Template '{{ @for x in var:x }}{{ var:x }}{{ @end }}{{ var:x | array:length }}' -Variables @{ x = @('a', 'b') } | Should-BeString -CaseSensitive 'ab2'
        }

        It 'removes the @for variable after the loop' {
            Invoke-Loom -Template '{{ @for x in [1] }}{{ @end }}{{ hasvar("x") }}' | Should-BeString -CaseSensitive 'false'
        }

        It 'keeps null, array and dictionary items whole in @for' {
            Invoke-Loom -Template '{{ @for x in var:items }}{{ var:x | isnull }}{{ @end }}' -Variables @{ items = @($null, 1) } | Should-BeString -CaseSensitive 'truefalse'
            Invoke-Loom -Template '{{ @for x in [[1], [2, 3]] }}{{ var:x | array:length }}{{ @end }}' | Should-BeString -CaseSensitive '12'
            Invoke-Loom -Template '{{ @for x in [<a: 1>, <a: 2>] }}{{ var:x | dict:get("a") }}{{ @end }}' | Should-BeString -CaseSensitive '12'
        }

        It 'reads a @for over several lines, with "in" in the array' {
            Invoke-Loom -Template "{{ @for x`n  in`n  ['a in b',`n 'c'] }}{{ var:x }};{{ @end }}" | Should-BeString -CaseSensitive 'a in b;c;'
        }

        It 'throws when @for is given a value that is not an array' {
            { Invoke-Loom -Template '{{ @for x in "abc" }}{{ @end }}' } | Should-Throw -ExceptionMessage "The '@for' argument on line 1 must be ``[array``], but got ``[string``]."
            { Invoke-Loom -Template '{{ @for x in null }}{{ @end }}' } | Should-Throw -ExceptionMessage "The '@for' argument on line 1 can't be null."
        }

        It 'repeats @do until its condition is true' {
            Invoke-Loom -Template '{{ 0 | var("c") }}{{ @do }}{{ each:index }}{{ var:c | int:add(1) | var("c") }}{{ @until var:c | ge(3) }}' | Should-BeString -CaseSensitive '012'
        }

        It 'runs @do at least once' {
            Invoke-Loom -Template '{{ @do }}x{{ @until true }}' | Should-BeString -CaseSensitive 'x'
        }

        It 'reads variables and each:index of the pass in @until' {
            Invoke-Loom -Template '{{ @do }}{{ each:index | int:multiply(2) | var("d") }}{{ var:d }}{{ @until var:d | ge(4) }}{{ hasvar("d") }}' | Should-BeString -CaseSensitive '024false'
            Invoke-Loom -Template '{{ @do }}x{{ @until each:index | eq(2) }}' | Should-BeString -CaseSensitive 'xxx'
        }

        It 'treats a null @until condition as false' {
            { Invoke-Loom -Template '{{ @do }}x{{ @until null }}' -MaxIterations 5 } | Should-Throw -ExceptionMessage 'The template ran more than 5 loop iterations (MaxIterations).'
        }

        It 'names the line of @until for a condition that is not a bool' {
            { Invoke-Loom -Template "{{ @do }}`nx`n{{ @until 'a' }}" } | Should-Throw -ExceptionMessage "The '@until' argument on line 3 must be ``[bool``], but got ``[string``]."
        }

        It 'nests @do blocks, and other blocks inside them' {
            Invoke-Loom -Template '{{ @do }}a{{ @do }}b{{ @until each:index | eq(1) }}{{ @if each:index | eq(0) }}c{{ @end }}{{ @until each:index | eq(1) }}' | Should-BeString -CaseSensitive 'abbcabb'
        }

        It 'removes the lines of @for and @do statements that stand alone' {
            Invoke-Loom -Template "{{ @for x in [1, 2] }}`n- {{ var:x }}`n{{ @end }}`n{{ @do }}`nb`n{{ @until true }}`nc" | Should-BeString -CaseSensitive "- 1`n- 2`nb`nc"
        }

        It 'runs @for and @do in a script' {
            Invoke-Loom -Template '@for x in [1, 2]; var:x; @end; @do; "a"; @until each:index | eq(1)' -AsScript | Should-BeString -CaseSensitive '12aa'
        }

        It 'chooses the <Name> with @if' -ForEach @(
            @{ Name = 'if branch'; X = $true; Y = $true; Expected = 'x' }
            @{ Name = 'elseif branch'; X = $false; Y = $true; Expected = 'y' }
            @{ Name = 'else branch'; X = $false; Y = $false; Expected = 'z' }
        ) {
            Invoke-Loom -Template '{{ @if var:x }}x{{ @elseif var:y }}y{{ @else }}z{{ @end }}' -Variables @{ x = $X; y = $Y } | Should-BeString -CaseSensitive $Expected
        }

        It 'outputs nothing when no @if branch matches and there is no @else' {
            Invoke-Loom -Template 'a{{ @if false }}b{{ @elseif false }}c{{ @end }}d' | Should-BeString -CaseSensitive 'ad'
        }

        It 'treats a null condition as false' {
            Invoke-Loom -Template '{{ @if null }}yes{{ @else }}no{{ @end }}' | Should-BeString -CaseSensitive 'no'
            Invoke-Loom -Template '{{ @while null }}x{{ @end }}done' | Should-BeString -CaseSensitive 'done'
        }

        It 'throws for a <Keyword> condition that is not a bool' -ForEach @(
            @{ Keyword = 'if'; Template = '{{ @if 1 }}x{{ @end }}' }
            @{ Keyword = 'elseif'; Template = '{{ @if false }}x{{ @elseif "yes" }}y{{ @end }}' }
            @{ Keyword = 'while'; Template = '{{ @while 1 }}x{{ @end }}' }
            @{ Keyword = 'until'; Template = '{{ @do }}x{{ @until 1 }}' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "The '@$Keyword' argument on line 1 must be ``[bool``], but got ``[*``]."
        }

        It 'only evaluates the branch that matches' {
            Invoke-Loom -Template '{{ @if true }}a{{ @elseif core:throw("no") }}b{{ @else }}{{ core:throw("no") }}{{ @end }}' | Should-BeString -CaseSensitive 'a'
        }

        It 'keeps variables created inside @if' {
            Invoke-Loom -Template '{{ @if true }}{{ "a" | var("z") }}{{ @end }}{{ var:z }}' | Should-BeString -CaseSensitive 'a'
        }

        It 'reads keywords in any case' {
            Invoke-Loom -Template '{{ @IF true }}a{{ @Else }}b{{ @END }}' | Should-BeString -CaseSensitive 'a'
        }

        It 'runs statements inside one block' {
            Invoke-Loom -Template '{{ @if var:x; "yes"; @else; "no"; @end }}' -Variables @{ x = $false } | Should-BeString -CaseSensitive 'no'
        }

        It 'still calls the foreach action without @' {
            Invoke-Loom -Template '{{ [1, 2] | foreach(each:value | int:add(1)) | array:join(",") }}' | Should-BeString -CaseSensitive '2,3'
        }

        It 'runs statements in a script' {
            Invoke-Loom -Template '@foreach int:range(3); each:value; @end' -AsScript | Should-BeString -CaseSensitive '123'
        }

        It 'runs statements in a .loom file' {
            Invoke-Loom -Path (Join-Path $statements 'script.loom') | Should-BeString -CaseSensitive 'Ab'
        }

        It 'gives the line in a .loom file for a structure error' {
            { Invoke-Loom -Path (Join-Path $statements 'broken.loom') } | Should-Throw -ExceptionMessage "The '@end' statement on line 3 has no block to end."
        }

        It 'removes the lines of statements that stand alone, with <Name> line breaks' -ForEach @(
            @{ Name = 'LF'; NewLine = "`n" }
            @{ Name = 'CRLF'; NewLine = "`r`n" }
        ) {
            $template = @('{{ @foreach ["a", "b"] }}', '- {{ each:value }}', '{{ @end }}', 'end') -join $NewLine
            Invoke-Loom -Template $template | Should-BeString -CaseSensitive (@('- a', '- b', 'end') -join $NewLine)
        }

        It 'removes indented standalone statements, and blank lines between them' {
            $template = "start`n  {{ @if true }}`n  {{ @if true }}`n    x`n  {{ @end }}`n  {{ @end }}`nend"
            Invoke-Loom -Template $template | Should-BeString -CaseSensitive "start`n    x`nend"
        }

        It 'keeps a line where a statement shares it with text' {
            Invoke-Loom -Template "a {{ @if true }}b{{ @end }} c`nd" | Should-BeString -CaseSensitive "a b c`nd"
        }

        It 'keeps the line of a block that holds an expression as well as statements' {
            Invoke-Loom -Template "{{ @if true; 'x' }}`ny`n{{ @end }}" | Should-BeString -CaseSensitive "x`ny`n"
        }

        It 'removes standalone statements on the first and last lines' {
            Invoke-Loom -Template "{{ @if true }}`nx`n{{ @end }}" | Should-BeString -CaseSensitive "x`n"
        }

        It 'applies trim markers to statements' {
            Invoke-Loom -Template "a`n {{- @if true -}} `n b `n {{- @end -}} `n c" | Should-BeString -CaseSensitive 'abc'
        }

        It 'includes partials inside a loop, with statements in the partial' {
            $expected = "Items:`r`n* a`r`n- b`r`nDone"
            Invoke-Loom -Path (Join-Path $statements 'page.txt') -Variables @{ items = @('a', 'b') } | Should-BeString -CaseSensitive $expected
        }

        It 'throws for an unclosed block in an included partial' {
            { Invoke-Loom -Path (Join-Path $statements 'unclosed.txt') } | Should-Throw -ExceptionMessage "The '@if' block on line 2 has no '@end'."
        }

        It 'throws for a syntax error in a branch that does not run' {
            { Invoke-Loom -Template '{{ @if false }}{{ upper( }}{{ @end }}' } | Should-Throw -ExceptionMessage "Unrecognised expression: 'upper('*"
        }

        It 'checks the structure before rendering anything' {
            Mock -CommandName Write-LoomFile -ModuleName Loom -MockWith {}
            { Invoke-Loom -Template '{{ "x" }}{{ @end }}' -OutFile 'out.txt' } | Should-Throw -ExceptionMessage "The '@end' statement on line 1 has no block to end."
            Should-Invoke -CommandName Write-LoomFile -ModuleName Loom -Times 0 -Exactly
        }

        It 'throws for <Name>' -ForEach @(
            @{ Name = 'an @end with no block'; Template = "a`n{{ @end }}"; Message = "The '@end' statement on line 2 has no block to end." }
            @{ Name = 'an @else outside @if'; Template = '{{ @foreach [1] }}{{ @else }}{{ @end }}'; Message = "The '@else' statement on line 1 isn't inside an '@if' block." }
            @{ Name = 'an @elseif outside @if'; Template = '{{ @elseif true }}'; Message = "The '@elseif' statement on line 1 isn't inside an '@if' block." }
            @{ Name = 'a second @else'; Template = "{{ @if true }}`n{{ @else }}`n{{ @else }}`n{{ @end }}"; Message = "The '@if' block on line 1 has more than one '@else' (line 3)." }
            @{ Name = 'an @elseif after @else'; Template = "{{ @if true }}{{ @else }}`n{{ @elseif true }}{{ @end }}"; Message = "The '@elseif' statement on line 2 must come before the '@else' on line 1, in the '@if' block on line 1." }
            @{ Name = 'a block with no @end'; Template = "a`n`n{{ @while false }}"; Message = "The '@while' block on line 3 has no '@end'." }
            @{ Name = 'an unknown statement'; Template = '{{ @loop [1] }}'; Message = "Unknown statement '@loop' on line 1. Statements are @for, @foreach, @while, @do, @until, @break, @continue, @if, @elseif, @else, @void and @end." }
            @{ Name = 'a @for with nothing after it'; Template = '{{ @for }}{{ @end }}'; Message = "The '@for' statement on line 1 must be written as '@for name in value': '@for'." }
            @{ Name = 'a @for with no name'; Template = '{{ @for var:x }}{{ @end }}'; Message = "The '@for' statement on line 1 must be written as '@for name in value': '@for var:x'." }
            @{ Name = 'a @for with no array'; Template = '{{ @for x in }}{{ @end }}'; Message = "The '@for' statement on line 1 must be written as '@for name in value': '@for x in'." }
            @{ Name = 'a @for with two names'; Template = '{{ @for a, b in var:x }}{{ @end }}'; Message = "The '@for' statement on line 1 must be written as '@for name in value': '@for a, b in var:x'." }
            @{ Name = 'a @for with an invalid name'; Template = "a`n{{ @for my-item in var:x }}{{ @end }}"; Message = "The '@for' statement on line 2 has an invalid variable name: 'my-item'. Names can only have letters, digits and '_'." }
            @{ Name = 'a @for with no @end'; Template = '{{ @for x in [1] }}'; Message = "The '@for' block on line 1 has no '@end'." }
            @{ Name = 'a @do with a value'; Template = '{{ @do true }}{{ @until true }}'; Message = "The '@do' statement on line 1 can't have anything after it: '@do true'." }
            @{ Name = 'a @do with no @until'; Template = "a`n{{ @do }}"; Message = "The '@do' block on line 2 has no '@until'." }
            @{ Name = 'a @do closed by @end'; Template = "{{ @do }}`n{{ @end }}"; Message = "The '@do' block on line 1 must end with '@until', not '@end' (line 2)." }
            @{ Name = 'an @until with no block'; Template = '{{ @until true }}'; Message = "The '@until' statement on line 1 has no '@do' block to end." }
            @{ Name = 'an @until closing another block'; Template = "{{ @do }}`n{{ @if true }}`n{{ @until true }}"; Message = "The '@if' block on line 2 must end with '@end', not '@until' (line 3)." }
            @{ Name = 'an @until with no condition'; Template = '{{ @do }}{{ @until }}'; Message = "The '@until' statement on line 1 needs an argument." }
            @{ Name = 'an @if with no condition'; Template = '{{ @if }}{{ @end }}'; Message = "The '@if' statement on line 1 needs an argument." }
            @{ Name = 'an @foreach with no value'; Template = '{{ @foreach }}{{ @end }}'; Message = "The '@foreach' statement on line 1 needs an argument." }
            @{ Name = 'a condition with no space'; Template = '{{ @if(true) }}{{ @end }}'; Message = "The '@if' statement on line 1 needs a space after '@if': '@if(true)'." }
            @{ Name = 'an @else if'; Template = '{{ @if true }}{{ @else if true }}{{ @end }}'; Message = "The '@else if' statement on line 1 isn't valid. Use '@elseif' instead." }
            @{ Name = 'an @end with text after it'; Template = '{{ @if true }}{{ @end if }}'; Message = "The '@end' statement on line 1 can't have anything after it: '@end if'." }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage $Message
        }

        It 'gives the line of a statement inside a multi-line block' {
            { Invoke-Loom -Template "a`n{{ @if true;`n  'x';`n@end;`n@end }}" } | Should-Throw -ExceptionMessage "The '@end' statement on line 5 has no block to end."
        }

        It 'throws for blocks nested deeper than -Depth' {
            Invoke-Loom -Template '{{ @if true }}{{ @if true }}x{{ @end }}{{ @end }}' -Depth 2 | Should-BeString -CaseSensitive 'x'
            { Invoke-Loom -Template '{{ @if true }}{{ @if true }}{{ @if true }}x{{ @end }}{{ @end }}{{ @end }}' -Depth 2 } | Should-Throw -ExceptionMessage "The '@if' block on line 1 is nested deeper than the maximum depth of 2."
        }
    }

    Context 'Break and continue' {
        It 'leaves <Name> with @break, keeping the text before it' -ForEach @(
            @{ Name = '@for'; Template = '{{ @for x in [1, 2, 3] }}a{{ @break var:x | eq(2) }}b{{ @end }}c' }
            @{ Name = '@foreach'; Template = '{{ @foreach [1, 2, 3] }}a{{ @break each:value | eq(2) }}b{{ @end }}c' }
            @{ Name = '@while'; Template = '{{ @while true }}a{{ @break each:index | eq(1) }}b{{ @end }}c' }
            @{ Name = '@do'; Template = '{{ @do }}a{{ @break each:index | eq(1) }}b{{ @until false }}c' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive 'abac'
        }

        It 'moves on to the next pass of <Name> with @continue' -ForEach @(
            @{ Name = '@for'; Template = '{{ @for x in [0, 1, 2] }}{{ var:x }}{{ @continue var:x | eq(1) }}b{{ @end }}' }
            @{ Name = '@foreach'; Template = '{{ @foreach [0, 1, 2] }}{{ each:index }}{{ @continue each:value | eq(1) }}b{{ @end }}' }
            @{ Name = '@while'; Template = '{{ 0 | var("n") }}{{ @while var:n | lt(3) }}{{ each:index }}{{ var:n | int:add(1) | var("n") }}{{ @continue each:index | eq(1) }}b{{ @end }}' }
            @{ Name = '@do'; Template = '{{ @do }}{{ each:index }}{{ @continue each:index | eq(1) }}b{{ @until each:index | eq(2) }}' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive '0b12b'
        }

        It 'always applies without a condition' {
            Invoke-Loom -Template '{{ @foreach [1, 2] }}a{{ @break }}b{{ @end }}' | Should-BeString -CaseSensitive 'a'
            Invoke-Loom -Template '{{ @foreach [1, 2] }}a{{ @Continue }}b{{ @end }}' | Should-BeString -CaseSensitive 'aa'
        }

        It 'ignores @<_> when the condition is false or null' -ForEach @('break', 'continue') {
            Invoke-Loom -Template "{{ @foreach [1, 2] }}a{{ @$_ false }}b{{ @$_ null }}c{{ @end }}" | Should-BeString -CaseSensitive 'abcabc'
        }

        It 'throws for a condition that is not a bool' {
            { Invoke-Loom -Template "{{ @foreach [1] }}`n{{ @break 1 }}{{ @end }}" } | Should-Throw -ExceptionMessage "The '@break' argument on line 2 must be ``[bool``], but got ``[int``]."
        }

        It 'goes through @if blocks, skipping the rest of them' {
            Invoke-Loom -Template '{{ @foreach [1, 2, 3] }}{{ @if true }}{{ @if each:value | eq(2) }}x{{ @break }}y{{ @end }}z{{ @end }}w{{ @end }}v' | Should-BeString -CaseSensitive 'zwxv'
            Invoke-Loom -Template '{{ @foreach [1, 2] }}{{ @if each:value | eq(1) }}{{ @continue }}{{ @else }}x{{ @end }}y{{ @end }}' | Should-BeString -CaseSensitive 'xy'
        }

        It 'only applies to the innermost loop' {
            Invoke-Loom -Template '{{ @for x in [1, 2] }}{{ @for y in [1, 2, 3] }}{{ @break var:y | eq(2) }}{{ var:x }}{{ var:y }} {{ @end }}; {{ @end }}' | Should-BeString -CaseSensitive '11 ; 21 ; '
            Invoke-Loom -Template '{{ @for x in [1, 2, 3] }}{{ @foreach [1] }}a{{ @end }}{{ @break var:x | eq(2) }}b{{ @end }}' | Should-BeString -CaseSensitive 'aba'
        }

        It 'does not evaluate @until after @break, but does after @continue' {
            Invoke-Loom -Template '{{ @do }}a{{ @break }}{{ @until throw("no") }}' | Should-BeString -CaseSensitive 'a'
            { Invoke-Loom -Template '{{ @do }}a{{ @continue }}{{ @until throw("yes") }}' } | Should-Throw -ExceptionMessage 'yes'
        }

        It 'removes the variables of the pass' {
            Invoke-Loom -Template '{{ @foreach [1] }}{{ 1 | var("x") }}{{ @break }}{{ @end }}{{ hasvar("x") }}' | Should-BeString -CaseSensitive 'false'
        }

        It 'removes its line when it stands alone, and works in a script' {
            Invoke-Loom -Template "{{ @foreach [1, 2] }}`n  {{ @continue each:value | eq(1) }}`n- {{ each:value }}`n{{ @end }}" | Should-BeString -CaseSensitive "- 2`n"
            Invoke-Loom -Template '@foreach [1, 2, 3]; @break each:value | eq(3); each:value; @end' -AsScript | Should-BeString -CaseSensitive '12'
        }

        It 'counts a pass that is cut short towards MaxIterations' {
            { Invoke-Loom -Template '{{ @while true }}{{ @continue }}{{ @end }}' -MaxIterations 10 } | Should-Throw -ExceptionMessage 'The template ran more than 10 loop iterations (MaxIterations).'
        }

        It 'throws outside a loop, before rendering: <Template>' -ForEach @(
            @{ Template = "a`n{{ @break }}"; Message = "The '@break' statement on line 2 isn't inside a loop." }
            @{ Template = '{{ @if false }}{{ @continue }}{{ @end }}'; Message = "The '@continue' statement on line 1 isn't inside a loop." }
            @{ Template = '{{ @foreach [] }}{{ @end }}{{ @break }}'; Message = "The '@break' statement on line 1 isn't inside a loop." }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage $Message
        }

        It 'is the same the next time a context is used' {
            $context = New-LoomContext
            $template = '{{ @foreach [1, 2] }}a{{ @break }}{{ @end }}b'
            Invoke-Loom -Template $template -Context $context | Should-BeString -CaseSensitive 'ab'
            Invoke-Loom -Template $template -Context $context | Should-BeString -CaseSensitive 'ab'
        }
    }

    Context 'For action' {
        BeforeAll {
            $variables = @{ users = @('ann', 'bob'); sizes = @('S', 'M'); colours = @('red', 'blue'); user = 'outer' }
        }

        It 'gives <Expected> for <Template>' -ForEach @(
            @{ Template = 'var:users | for("user", var:user | string:upper) | array:join(",")'; Expected = 'ANN,BOB' }
            @{ Template = 'for(var:users, "u", var:u) | array:join(",")'; Expected = 'ann,bob' }
            @{ Template = 'var:users | for("name", each:index | as:string | string:append(each:value)) | array:join(",")'; Expected = '0ann,1bob' }
            @{ Template = '[] | for("n", var:n) | array:length'; Expected = '0' }

            # a nested loop can read the outer item
            @{ Template = 'var:sizes | for("size", var:colours | for("colour", var:colour | string:append(var:size)) | array:join(",")) | array:join(";")'; Expected = 'redS,blueS;redM,blueM' }
            @{ Template = 'var:sizes | for("size", var:colours | foreach(each:value | string:append(var:size)) | array:join(",")) | array:join(";")'; Expected = 'redS,blueS;redM,blueM' }

            @{ Template = '[1, 2, 3] | for("n", var:n | eq(2) | break(var:n)) | array:join(",")'; Expected = '1' }
            @{ Template = '[1, 2, 3] | for("n", var:n | eq(2) | continue(var:n)) | array:join(",")'; Expected = '1,3' }
        ) {
            Invoke-Loom -Template "{{ $Template }}" -Variables $variables | Should-BeString -CaseSensitive $Expected
        }

        It 'hides an outer variable with the same name, without changing it' {
            Invoke-Loom -Template '{{ var:users | for("user", var:user) | array:join(",") }}|{{ var:user }}' -Variables $variables | Should-BeString -CaseSensitive 'ann,bob|outer'
            Invoke-Loom -Template '{{ @for x in [1, 2] }}{{ [5] | for("x", var:x) | array:get(0) }}{{ var:x }} {{ @end }}' | Should-BeString -CaseSensitive '51 52 '
        }

        It 'removes the variables of each pass' {
            Invoke-Loom -Template '{{ [1] | for("n", "x" | var("made", true)) | array:length }}{{ hasvar("n") }}{{ hasvar("made") }}' | Should-BeString -CaseSensitive '1falsefalse'
        }

        It 'throws for <Template>' -ForEach @(
            @{ Template = '[1] | for("bad-name", 1)'; Message = 'Invalid variable name: ''bad-name''. Names can only have letters, digits and ''_''.' }
            @{ Template = '[1] | for(5, 1)'; Message = 'The ''core:for'' action argument 1 must be `[string`], but got `[int`].' }
            @{ Template = '[1] | for("n")'; Message = 'The ''core:for'' action requires exactly 2 arguments, but got 1.' }
            @{ Template = '"x" | for("n", 1)'; Message = 'The ''core:for'' action value must be `[array`], but got `[string`].' }
        ) {
            { Invoke-Loom -Template "{{ $Template }}" } | Should-Throw -ExceptionMessage $Message
        }

        It 'counts each pass towards MaxIterations' {
            { Invoke-Loom -Template '{{ int:range(20) | for("n", 1) }}' -MaxIterations 10 } | Should-Throw -ExceptionMessage 'The template ran more than 10 loop iterations (MaxIterations).'
        }
    }

    Context 'Break and continue actions' {
        It 'ends or moves on a foreach or where action: <Template>' -ForEach @(
            @{ Template = '{{ var:nums | foreach(each:value | gt(5) | ternary(break(), each:value)) | array:join(",") }}'; Expected = '1,4' }
            @{ Template = '{{ var:nums | foreach(each:value | gt(5) | ternary(continue(), each:value)) | array:join(",") }}'; Expected = '1,4,2' }
            @{ Template = '{{ var:nums | foreach(each:value | gt(5) | break(each:value) | int:multiply(2)) | array:join(",") }}'; Expected = '2,8' }
            @{ Template = '{{ var:nums | foreach(each:value | gt(5) | continue(each:value) | int:multiply(2)) | array:join(",") }}'; Expected = '2,8,4' }
            @{ Template = '{{ var:nums | foreach(each:value | as:string | switch(var:cases, continue())) | array:join(",") }}'; Expected = 'one,two' }
            @{ Template = '{{ var:nums | foreach(each:value | as:string | switch(<"4": "four", "8": break()>, "other")) | array:join(",") }}'; Expected = 'other,four' }
            @{ Template = '{{ var:nums | where(each:value | gt(5) | break(each:value | gt(1))) | array:join(",") }}'; Expected = '4' }
            @{ Template = '{{ var:nums | where(each:value | gt(5) | continue(each:value | gt(1))) | array:join(",") }}'; Expected = '4,2' }
            @{ Template = '{{ var:nums | foreach(break()) | array:length }}'; Expected = '0' }
        ) {
            Invoke-Loom -Template $Template -Variables @{ nums = @(1, 4, 8, 2); cases = @{ '1' = 'one'; '2' = 'two' } } | Should-BeString -CaseSensitive $Expected
        }

        It 'accepts a piped condition, and gives null when it is not true' {
            Invoke-Loom -Template '{{ @foreach [1, 2, 3] }}{{ each:value | eq(2) | break }}{{ each:value }}{{ @end }}' | Should-BeString -CaseSensitive '1'
            Invoke-Loom -Template '{{ [1, 2] | foreach(break(false) | isnull) | array:join(",") }}' | Should-BeString -CaseSensitive 'true,true'
            Invoke-Loom -Template '{{ [1, 2] | foreach(break(null, each:value)) | array:join(",") }}' | Should-BeString -CaseSensitive '1,2'
        }

        It 'keeps a value that is a single-item array' {
            Invoke-Loom -Template '{{ [1] | foreach(false | break([5]) | is:array) | array:join(",") }}' | Should-BeString -CaseSensitive 'true'
        }

        It 'applies to a statement loop: <Template>' -ForEach @(
            @{ Template = '{{ @foreach [1, 2, 3] }}a{{ break(each:value | eq(2)) }}b{{ @end }}c'; Expected = 'abac' }
            @{ Template = '{{ @foreach [1, 2, 3] }}a{{ continue(each:value | eq(2)) }}b{{ @end }}c'; Expected = 'abaabc' }
            @{ Template = '{{ @foreach [1, 2] }}a{{ @if true }}b{{ break() }}c{{ @end }}d{{ @end }}e'; Expected = 'abe' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive $Expected
        }

        It 'stops the rest of its expression: <Expression>' -ForEach @(
            @{ Expression = 'break() | throw("no")' }
            @{ Expression = '[1, break(), throw("no")]' }
            @{ Expression = '["a", break()]' }
            @{ Expression = '{0}a: break(), b: throw("no"){1}' }
            @{ Expression = 'string:repeat("a", break())' }
            @{ Expression = 'string:upper(break())' }
            @{ Expression = 'break() | foreach(throw("no"))' }
            @{ Expression = 'coalesce(null, break(), throw("no"))' }
            @{ Expression = 'null | default(break()) | throw("no")' }
            @{ Expression = 'and(true, break(), throw("no"))' }
            @{ Expression = 'or(false, break(), throw("no"))' }
            @{ Expression = 'true | ternary(false | ternary(1, break()), 2)' }
            @{ Expression = 'break(break())' }
        ) {
            $text = $Expression -replace '\{0\}', '<' -replace '\{1\}', '>'
            Invoke-Loom -Template "{{ @foreach [1, 2] }}a{{ $text }}b{{ @end }}c" | Should-BeString -CaseSensitive 'ac'
        }

        It 'does not run a statement whose argument breaks: <Template>' -ForEach @(
            @{ Template = '{{ @foreach [1, 2] }}a{{ @if break() }}b{{ @else }}c{{ @end }}d{{ @end }}e'; Expected = 'ae' }
            @{ Template = '{{ @foreach [1, 2] }}a{{ @if false }}b{{ @elseif break() }}c{{ @elseif throw("no") }}d{{ @else }}e{{ @end }}f{{ @end }}g'; Expected = 'ag' }
            @{ Template = '{{ @foreach [1, 2] }}a{{ @for x in break() }}b{{ @end }}c{{ @end }}d'; Expected = 'ad' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive $Expected
        }

        It 'applies to the loop outside in @while and @until, keeping their text' {
            Invoke-Loom -Template '{{ @foreach [1, 2] }}a{{ 0 | var("n") }}{{ @while var:n | eq(2) | ternary(break(), true) }}b{{ var:n | int:add(1) | var("n") }}{{ @end }}c{{ @end }}d' | Should-BeString -CaseSensitive 'abbd'
            Invoke-Loom -Template '{{ @foreach [1, 2] }}a{{ @do }}b{{ @until continue() }}c{{ @end }}d' | Should-BeString -CaseSensitive 'ababd'
        }

        It 'only applies to the innermost loop' {
            Invoke-Loom -Template '{{ [1, 2] | foreach([1, 2, 3] | foreach(each:value | eq(3) | break(each:value)) | array:join("")) | array:join(",") }}' | Should-BeString -CaseSensitive '12,12'
            Invoke-Loom -Template '{{ @foreach [1, 2] }}{{ [1] | foreach(break()) }}x{{ @end }}' | Should-BeString -CaseSensitive 'xx'
            Invoke-Loom -Template '{{ [1, 2] | foreach(break() | foreach(1)) | array:length }}' | Should-BeString -CaseSensitive '0'
        }

        It 'throws outside a loop: <Template>' -ForEach @(
            @{ Template = '{{ break() }}'; Action = 'break' }
            @{ Template = '{{ true | continue }}'; Action = 'continue' }
            @{ Template = '{{ @foreach [1] }}{{ [1] | foreach(1) }}{{ @end }}{{ break() }}'; Action = 'break' }
            @{ Template = '{{ [1] | array:length | eq(1) | break(2) }}'; Action = 'break' }
            @{ Template = '{{ @do }}{{ @until break() }}'; Action = 'break' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "The 'core:$($Action)' action can only be used inside a loop."
        }

        It 'throws for a condition that is not a bool' {
            { Invoke-Loom -Template '{{ [1] | foreach(break(1)) }}' } | Should-Throw -ExceptionMessage "The 'core:break' action argument 1 must be ``[bool``], but got ``[int``]."
            { Invoke-Loom -Template '{{ ["a"] | foreach(each:value | continue) }}' } | Should-Throw -ExceptionMessage "The 'core:continue' action argument 1 must be ``[bool``], but got ``[string``]."
        }

        It 'only evaluates the value when the loop is not left' {
            Invoke-Loom -Template '{{ ["a", "", "b"] | foreach(each:value | string:isempty | continue(each:value | string:isempty | ternary(throw("no"), each:value | string:upper))) | array:join(",") }}' | Should-BeString -CaseSensitive 'A,B'
            Invoke-Loom -Template '{{ [1, 2] | foreach(break(true, throw("no"))) | array:length }}' | Should-BeString -CaseSensitive '0'
        }

        It 'can leave the loop from the value' {
            Invoke-Loom -Template '{{ [1, 2, 3, 4] | foreach(each:value | eq(1) | continue(each:value | eq(4) | break(each:value))) | array:join(",") }}' | Should-BeString -CaseSensitive '2,3'
        }

        It 'can not leave a loop from an included template' {
            $path = Join-Path (Join-Path $fixtures 'include') 'break.txt'
            { Invoke-Loom -Template '{{ @foreach [1] }}{{ template:include(var:path) }}{{ @end }}' -Variables @{ path = $path } -IncludePath (Join-Path $fixtures 'include') } | Should-Throw -ExceptionMessage '*can only be used inside a loop.'
        }

        It 'removes the variables of the pass' {
            Invoke-Loom -Template '{{ [1] | foreach(["a" | var("x", true), break()]) }}{{ hasvar("x") }}' | Should-BeString -CaseSensitive 'false'
        }

        It 'counts each pass towards MaxIterations' {
            { Invoke-Loom -Template '{{ int:range(20) | foreach(continue()) }}' -MaxIterations 10 } | Should-Throw -ExceptionMessage 'The template ran more than 10 loop iterations (MaxIterations).'
        }
    }

    Context 'Void' {
        It 'outputs nothing for <Expression>, and removes its line' -ForEach @(
            @{ Expression = '"text"' }
            @{ Expression = 'null' }
            @{ Expression = '[1, 2]' }
            @{ Expression = '1 | var("n")' }
            @{ Expression = 'true | assert("no")' }
        ) {
            Invoke-Loom -Template "a`n  {{ @void $Expression }}`nb" | Should-BeString -CaseSensitive "a`nb"
        }

        It 'runs the expression' {
            Invoke-Loom -Template '{{ @void 1 | var("n"); @void var:n | int:add(1) | var("n") }}{{ var:n }}' | Should-BeString -CaseSensitive '2'
            { Invoke-Loom -Template '{{ @void throw("stop") }}' } | Should-Throw -ExceptionMessage 'stop'
            { Invoke-Loom -Template '{{ @void var:missing }}' } | Should-Throw
        }

        It 'leaves the rest of its line alone' {
            Invoke-Loom -Template "a {{ @void 1 }} b`nc" | Should-BeString -CaseSensitive "a  b`nc"
        }

        It 'works in a script, and in a loop' {
            Invoke-Loom -Template '@void 5 | var("n"); var:n' -AsScript | Should-BeString -CaseSensitive '5'
            Invoke-Loom -Template '{{ @foreach [1, 2, 3] }}{{ @void each:value | eq(2) | break }}{{ each:value }}{{ @end }}' | Should-BeString -CaseSensitive '1'
        }

        It 'needs an expression' {
            { Invoke-Loom -Template '{{ @void }}' } | Should-Throw -ExceptionMessage "The '@void' statement on line 1 needs an argument."
        }
    }

    Context 'MaxIterations' {
        It 'allows loops within the default limit' {
            Invoke-Loom -Template '{{ @foreach int:range(500) }}{{ @end }}{{ int:range(500) | foreach(each:value) | array:length }}' | Should-BeString -CaseSensitive '500'
        }

        It 'throws for a @while that never ends' {
            { Invoke-Loom -Template '{{ @while true }}{{ @end }}' -MaxIterations 50 } | Should-Throw -ExceptionMessage 'The template ran more than 50 loop iterations (MaxIterations).'
        }

        It 'counts the passes of @for and @do' {
            Invoke-Loom -Template '{{ @for x in [1, 2] }}x{{ @end }}{{ @do }}y{{ @until true }}' -MaxIterations 3 | Should-BeString -CaseSensitive 'xxy'
            { Invoke-Loom -Template '{{ @for x in [1, 2] }}x{{ @end }}{{ @do }}y{{ @until true }}' -MaxIterations 2 } | Should-Throw -ExceptionMessage 'The template ran more than 2 loop iterations (MaxIterations).'
        }

        It 'counts every pass of nested loops against one budget' {
            $template = '{{ @foreach [1, 2, 3] }}{{ @foreach [1, 2, 3] }}x{{ @end }}{{ @end }}'
            Invoke-Loom -Template $template -MaxIterations 12 | Should-BeString -CaseSensitive 'xxxxxxxxx'
            { Invoke-Loom -Template $template -MaxIterations 11 } | Should-Throw -ExceptionMessage 'The template ran more than 11 loop iterations (MaxIterations).'
        }

        It 'counts the passes of the <_> action' -ForEach @('foreach', 'where') {
            Invoke-Loom -Template "{{ [1, 2, 3] | $($_)(true) | array:length }}" -MaxIterations 3 | Should-BeString -CaseSensitive '3'
            { Invoke-Loom -Template "{{ [1, 2, 3, 4] | $($_)(true) }}" -MaxIterations 3 } | Should-Throw -ExceptionMessage 'The template ran more than 3 loop iterations (MaxIterations).'
        }

        It 'counts loops in included templates' {
            $path = Join-Path $fixtures 'statements/partials/loop.txt'
            Invoke-Loom -Template '{{ template:include(var:p) }}' -IncludePath (Join-Path $fixtures 'statements') -Variables @{ p = $path } -MaxIterations 2 | Should-BeString -CaseSensitive '..'
            { Invoke-Loom -Template '{{ template:include(var:p) }}' -IncludePath (Join-Path $fixtures 'statements') -Variables @{ p = $path } -MaxIterations 1 } | Should-Throw -ExceptionMessage 'The template ran more than 1 loop iterations (MaxIterations).'
        }

        It 'starts a new budget for each call' {
            $context = New-LoomContext -MaxIterations 3
            Invoke-Loom -Template '{{ @foreach [1, 2, 3] }}x{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'xxx'
            Invoke-Loom -Template '{{ @foreach [1, 2, 3] }}x{{ @end }}' -Context $context | Should-BeString -CaseSensitive 'xxx'
        }

        It 'uses the limit of a supplied context' {
            $context = New-LoomContext -MaxIterations 2
            { Invoke-Loom -Template '{{ @foreach [1, 2, 3] }}{{ @end }}' -Context $context } | Should-Throw -ExceptionMessage 'The template ran more than 2 loop iterations (MaxIterations).'
        }

        It 'uses -MaxIterations over a supplied context, without changing the context' {
            $context = New-LoomContext -MaxIterations 2
            Invoke-Loom -Template '{{ @foreach [1, 2, 3] }}x{{ @end }}' -Context $context -MaxIterations 3 | Should-BeString -CaseSensitive 'xxx'
            $context.Defaults.MaxIterations | Should-Be 2
        }

        It 'uses the default limit for a supplied context without one' {
            $context = New-LoomContext
            $context.Defaults.Remove('MaxIterations')
            Invoke-Loom -Template '{{ @foreach [1, 2, 3] }}x{{ @end }}{{ [1, 2] | foreach(each:value) | array:length }}' -Context $context | Should-BeString -CaseSensitive 'xxx2'
        }

        It 'throws for a limit less than 1' {
            { Invoke-Loom -Template 'x' -MaxIterations 0 } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
        }
    }

    Context 'Errors' {
        It 'throws for an empty pipeline stage: <Template>' -ForEach @(
            @{ Template = '{{ "a" || string:upper }}'; Expression = '"a" || string:upper' }
            @{ Template = '{{ "a" | }}'; Expression = '"a" |' }
            @{ Template = '{{ | string:upper }}'; Expression = '| string:upper' }
            @{ Template = '{{ | }}'; Expression = '|' }
            @{ Template = '{{ "a" | str:append(string:lower("b") |) }}'; Expression = 'string:lower("b") |' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "The expression has an empty pipeline stage: '$($Expression)'"
        }

        It 'does not treat || inside a string as an empty pipeline stage' {
            Invoke-Loom -Template '{{ "a||b" | string:upper }}' | Should-BeString -CaseSensitive 'A||B'
        }

        It 'throws for an unquoted string: <Template>' -ForEach @(
            @{ Template = '{{ hello world }}'; Expression = 'hello world' }
            @{ Template = '{{ var:user.name }}'; Expression = 'var:user.name' }
            @{ Template = '{{ env:MY-VAR }}'; Expression = 'env:MY-VAR' }
            @{ Template = '{{ upper( }}'; Expression = 'upper(' }
            @{ Template = '{{ .5 }}'; Expression = '.5' }
            @{ Template = '{{ +1 }}'; Expression = '+1' }
            @{ Template = '{{ "x" | array:join(-) }}'; Expression = '-' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "Unrecognised expression: '$($Expression)'. Strings must be in quotes, such as `"$($Expression)`"."
        }

        It 'throws for text outside a string: <Template>' -ForEach @(
            @{ Template = '{{ "a" "b" }}'; Expression = '"a" "b"' }
            @{ Template = '{{ "a"b }}'; Expression = '"a"b' }
            @{ Template = "{{ 'a' 'b' }}"; Expression = "'a' 'b'" }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "Unrecognised expression: '$($Expression)'. Strings must be in quotes."
        }

        It 'throws for an unclosed string: <Template>' -ForEach @(
            @{ Template = '{{ "abc }}'; Expression = '"abc' }
            @{ Template = '{{ "a" | str:append("b) }}'; Expression = '"b' }
            @{ Template = '{{ "a"" }}'; Expression = '"a""' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "The expression has an unclosed string: '$($Expression)'"
        }

        It 'makes a doubled quote a single quote: <Template>' -ForEach @(
            @{ Template = '{{ "say ""hi""" }}'; Expected = 'say "hi"' }
            @{ Template = "{{ 'it''s' }}"; Expected = "it's" }
            @{ Template = '{{ """" }}'; Expected = '"' }
            @{ Template = "{{ '''' }}"; Expected = "'" }
            @{ Template = '[{{ "" }}]'; Expected = '[]' }
            @{ Template = '{{ "it''s" }}'; Expected = "it's" }
            @{ Template = '{{ ["a""b", ''c''''d''] | array:join("|") }}'; Expected = 'a"b|c''d' }
            @{ Template = '{{ "x" | string:append("""; |,") }}'; Expected = 'x"; |,' }
            @{ Template = '{{ <"say ""hi""": 1> | dict:keys | array:join }}'; Expected = 'say "hi"' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive $Expected
        }

        It 'keeps backslashes as they are: <Template>' -ForEach @(
            @{ Template = '{{ "C:\temp\" }}'; Expected = 'C:\temp\' }
            @{ Template = "{{ 'C:\temp\' }}"; Expected = 'C:\temp\' }
            @{ Template = '{{ "\\server\share\new" }}'; Expected = '\\server\share\new' }
            @{ Template = '{{ "a\nb\t" }}'; Expected = 'a\nb\t' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive $Expected
        }

        It "throws for a backslash before a quote, as backslashes don't escape: <Template>" -ForEach @(
            @{ Template = '{{ "say \"hi\"" }}'; Expression = '"say \"hi\""' }
            @{ Template = "{{ 'it\'s' }}"; Expression = "'it\'s'" }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "Unrecognised expression: '$($Expression)'. Backslashes don't escape quotes in strings; double the quote instead, such as `"say `"`"hi`"`"`" or 'it''s'."
        }

        It 'throws for an unknown namespace' {
            { Invoke-Loom -Template '{{ nope:thing }}' } | Should-Throw -ExceptionMessage "Unknown namespace: 'nope'"
        }

        It 'throws for an unknown action' {
            { Invoke-Loom -Template '{{ string:nope }}' } | Should-Throw -ExceptionMessage "Unknown action: 'string:nope'"
        }

        It 'throws for an unknown action in the default namespace' {
            { Invoke-Loom -Template '{{ nope }}' } | Should-Throw -ExceptionMessage "Unknown action: 'core:nope'"
        }

        It 'throws when a property is used in a pipeline' {
            { Invoke-Loom -Template '{{ var:x | var:y }}' -Variables @{ x = 1 } } | Should-Throw -ExceptionMessage "Cannot use property action 'var:y' in a pipeline."
        }

        It 'throws when a property is given arguments' {
            { Invoke-Loom -Template '{{ var:x(1) }}' } | Should-Throw -ExceptionMessage "Cannot provide arguments to property action 'var:x'."
        }

        It 'throws when a filter is given a value of the wrong type' {
            { Invoke-Loom -Template '{{ var:x | int:add(1) }}' -Variables @{ x = 'a' } } | Should-Throw -ExceptionMessage "The 'int:add' action value must be ``[int``], but got ``[string``]."
        }

        It 'throws the action error from inside a nested argument' {
            { Invoke-Loom -Template '{{ int:range(2) | foreach(each:value | as:string | string:repeat) }}' } | Should-Throw -ExceptionMessage "The 'string:repeat' action requires exactly 1 argument, but got 0."
        }
    }

    Context 'DefaultNamespace' {
        It 'resolves actions without a namespace from the default namespace' {
            Invoke-Loom -Template '{{ random(5) | length }}' -DefaultNamespace 'string' | Should-BeString -CaseSensitive '5'
        }

        It 'throws for an empty default namespace' {
            { Invoke-Loom -Template 'x' -DefaultNamespace '' } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
        }
    }

    Context 'Depth' {
        BeforeAll {
            function Get-NestedTemplate([int]$Depth) {
                return "{{ $(('string:upper(' * $Depth) + '"a"' + (')' * $Depth)) }}"
            }
        }

        It 'allows expressions nested 10 deep by default' {
            Invoke-Loom -Template (Get-NestedTemplate 10) | Should-BeString -CaseSensitive 'A'
        }

        It 'throws for expressions nested deeper than 10 by default' {
            { Invoke-Loom -Template (Get-NestedTemplate 11) } | Should-Throw -ExceptionMessage 'The expression exceeds the maximum nesting depth of 10.'
        }

        It 'respects -Depth' {
            Invoke-Loom -Template '{{ string:upper("a") }}' -Depth 1 | Should-BeString -CaseSensitive 'A'
            { Invoke-Loom -Template '{{ string:upper(string:lower("a")) }}' -Depth 1 } | Should-Throw -ExceptionMessage 'The expression exceeds the maximum nesting depth of 1.'
        }

        It 'allows deeper expressions with a higher -Depth' {
            Invoke-Loom -Template (Get-NestedTemplate 15) -Depth 15 | Should-BeString -CaseSensitive 'A'
        }

        It 'counts the deepest argument, not the number of arguments' {
            Invoke-Loom -Template '{{ coalesce(null, string:upper("a"), string:lower("B")) }}' -Depth 2 | Should-BeString -CaseSensitive 'A'
        }

        It 'counts nesting inside later arguments' {
            { Invoke-Loom -Template '{{ coalesce(null, string:upper(string:lower("a"))) }}' -Depth 2 } | Should-Throw -ExceptionMessage 'The expression exceeds the maximum nesting depth of 2.'
        }

        It 'does not count pipeline stages' {
            Invoke-Loom -Template '{{ "a" | string:upper | string:lower | string:upper | string:lower | string:upper }}' -Depth 1 | Should-BeString -CaseSensitive 'A'
        }

        It 'does not count brackets inside string literals' {
            Invoke-Loom -Template '{{ string:upper("((((a))))") }}' -Depth 1 | Should-BeString -CaseSensitive '((((A))))'
        }

        It 'fails quickly for very deeply nested expressions' {
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            { Invoke-Loom -Template (Get-NestedTemplate 400) } | Should-Throw -ExceptionMessage 'The expression exceeds the maximum nesting depth of 10.'
            $watch.Elapsed.TotalSeconds | Should-BeLessThan 5
        }

        It 'throws for a depth less than 1' {
            { Invoke-Loom -Template 'x' -Depth 0 } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
        }
    }

    Context 'RegexTimeout' {
        BeforeAll {
            # catastrophic backtracking: each extra "a" roughly doubles the time a failed match takes
            $slowValue = ('a' * 30) + '!'
            $slowPattern = '^(a+)+$'
        }

        It 'matches normally within the timeout' {
            Invoke-Loom -Template '{{ "John" | string:matches("^J\w+") }}' | Should-BeString -CaseSensitive 'true'
            Invoke-Loom -Template '{{ var:x | array:matches("^c") }}' -Variables @{ x = @('a', 'cat') } | Should-BeString -CaseSensitive 'true'
        }

        It 'throws when string:matches exceeds the default timeout' {
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            { Invoke-Loom -Template '{{ var:x | string:matches(var:p) }}' -Variables @{ x = $slowValue; p = $slowPattern } } | Should-Throw -ExceptionMessage "The 'string:matches' action timed out after 1000ms."
            $watch.Elapsed.TotalSeconds | Should-BeLessThan 5
        }

        It 'respects -RegexTimeout' {
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            { Invoke-Loom -Template '{{ var:x | string:matches(var:p) }}' -Variables @{ x = $slowValue; p = $slowPattern } -RegexTimeout 100 } | Should-Throw -ExceptionMessage "The 'string:matches' action timed out after 100ms."
            $watch.Elapsed.TotalSeconds | Should-BeLessThan 3
        }

        It 'throws when array:matches exceeds the timeout' {
            { Invoke-Loom -Template '{{ var:x | array:matches(var:p) }}' -Variables @{ x = @('b', $slowValue); p = $slowPattern } -RegexTimeout 100 } | Should-Throw -ExceptionMessage "The 'array:matches' action timed out after 100ms."
        }

        It 'applies one timeout across all items of array:matches' {
            # each item takes well under 200ms alone, but all 50 together take far longer, so only a shared timeout throws
            $items = @(1..50 | ForEach-Object { ('a' * 18) + '!' })
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            { Invoke-Loom -Template '{{ var:x | array:matches(var:p) }}' -Variables @{ x = $items; p = $slowPattern } -RegexTimeout 200 } | Should-Throw -ExceptionMessage "The 'array:matches' action timed out after 200ms."
            $watch.Elapsed.TotalSeconds | Should-BeLessThan 3
        }

        It 'does not take a timeout argument' {
            { Invoke-Loom -Template '{{ "a" | string:matches("a", 100) }}' } | Should-Throw -ExceptionMessage "The 'string:matches' action requires exactly 1 argument, but got 2."
        }

        It 'throws for an invalid pattern' {
            { Invoke-Loom -Template '{{ "abc" | string:matches("[") }}' } | Should-Throw -ExceptionMessage "The 'string:matches' action pattern is not a valid regex: *"
            { Invoke-Loom -Template '{{ var:x | array:matches("(") }}' -Variables @{ x = @('a') } } | Should-Throw -ExceptionMessage "The 'array:matches' action pattern is not a valid regex: *"
        }

        It 'throws for a timeout less than 1' {
            { Invoke-Loom -Template 'x' -RegexTimeout 0 } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
        }
    }

    Context 'Size limits' {
        It 'allows strings up to the default limit of 500000 characters' -ForEach @(
            @{ Name = 'string:repeat'; Template = '{{ "ab" | string:repeat(250000) | string:length }}' }
            @{ Name = 'string:indent'; Template = '{{ "a" | string:indent(499999) | string:length }}' }
            @{ Name = 'string:random'; Template = '{{ string:random(500000) | string:length }}' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive '500000'
        }

        It 'throws for strings over the default limit for <Name>' -ForEach @(
            @{ Name = 'string:repeat'; Template = '{{ "ab" | string:repeat(250001) }}'; Size = 500002 }
            @{ Name = 'string:indent'; Template = '{{ "a" | string:indent(500000) }}'; Size = 500001 }
            @{ Name = 'string:random'; Template = '{{ string:random(500001) }}'; Size = 500001 }
            @{ Name = 'string:random'; Template = '{{ string:random(1, 500001) }}'; Size = 500001 }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "The '$($Name)' action result would be $($Size) characters, over the limit of 500000."
        }

        It 'checks the size of string:repeat from the length of its value' {
            { Invoke-Loom -Template '{{ var:x | string:repeat(3) }}' -Variables @{ x = 'a' * 200000 } } | Should-Throw -ExceptionMessage "The 'string:repeat' action result would be 600000 characters, over the limit of 500000."
        }

        It 'checks the size of string:indent from the number of lines' {
            { Invoke-Loom -Template '{{ var:x | string:indent(100000) }}' -Variables @{ x = "a`nb`nc`nd`ne" } } | Should-Throw -ExceptionMessage "The 'string:indent' action result would be 500009 characters, over the limit of 500000."
        }

        It 'allows ranges up to the default limit of 5000 items' -ForEach @(
            @{ Name = 'int:range'; Template = '{{ int:range(5000) | array:length }}' }
            @{ Name = 'decimal:range'; Template = '{{ decimal:range(5000) | array:length }}' }
            @{ Name = 'int:range'; Template = '{{ int:range(-2499, 2500) | array:length }}' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive '5000'
        }

        It 'throws for ranges over the default limit for <Name>' -ForEach @(
            @{ Name = 'int:range'; Template = '{{ int:range(5001) }}'; Size = 5001 }
            @{ Name = 'decimal:range'; Template = '{{ decimal:range(5001) }}'; Size = 5001 }
            @{ Name = 'int:range'; Template = '{{ int:range(-2500, 2500) }}'; Size = 5001 }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "The '$($Name)' action result would be $($Size) items, over the limit of 5000."
        }

        It 'counts decimal:range items exactly' {
            Invoke-Loom -Template '{{ decimal:range(0.5, 2.5) | array:join(",") }}' -MaxRangeSize 3 | Should-BeString -CaseSensitive '0.5,1.5,2.5'
        }

        It 'fails quickly for the largest sizes, without building them' -ForEach @(
            @{ Template = '{{ "ab" | string:repeat(2147483647) }}'; Message = "The 'string:repeat' action result would be 4294967294 characters, over the limit of 500000." }
            @{ Template = '{{ "a" | string:indent(2147483647) }}'; Message = "The 'string:indent' action result would be 2147483648 characters, over the limit of 500000." }
            @{ Template = '{{ string:random(2147483647) }}'; Message = "The 'string:random' action result would be 2147483647 characters, over the limit of 500000." }
            @{ Template = '{{ int:range(-2147483648, 2147483647) }}'; Message = "The 'int:range' action result would be 4294967296 items, over the limit of 5000." }
        ) {
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage $Message
            $watch.Elapsed.TotalSeconds | Should-BeLessThan 2
        }

        It 'respects -MaxStringLength' {
            Invoke-Loom -Template '{{ "ab" | string:repeat(5) }}' -MaxStringLength 10 | Should-BeString -CaseSensitive 'ababababab'
            { Invoke-Loom -Template '{{ "ab" | string:repeat(6) }}' -MaxStringLength 10 } | Should-Throw -ExceptionMessage "The 'string:repeat' action result would be 12 characters, over the limit of 10."
        }

        It 'respects -MaxRangeSize' {
            Invoke-Loom -Template '{{ int:range(3) | array:join(",") }}' -MaxRangeSize 3 | Should-BeString -CaseSensitive '1,2,3'
            { Invoke-Loom -Template '{{ int:range(4) }}' -MaxRangeSize 3 } | Should-Throw -ExceptionMessage "The 'int:range' action result would be 4 items, over the limit of 3."
        }

        It 'throws for limits less than 1' {
            { Invoke-Loom -Template 'x' -MaxStringLength 0 } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
            { Invoke-Loom -Template 'x' -MaxRangeSize 0 } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
        }
    }

    Context 'Negative and zero sizes' {
        It 'throws for a negative count in <Name>' -ForEach @(
            @{ Name = 'string:repeat'; Template = '{{ "ab" | string:repeat(-1) }}'; Message = "The 'string:repeat' action argument must be zero or more." }
            @{ Name = 'string:indent'; Template = '{{ "ab" | string:indent(-2) }}'; Message = "The 'string:indent' action argument must be zero or more." }
            @{ Name = 'string:random'; Template = '{{ string:random(-1) }}'; Message = "The 'string:random' action length must be zero or more." }
            @{ Name = 'string:random'; Template = '{{ string:random(-1, 5) }}'; Message = "The 'string:random' action length must be zero or more." }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage $Message
        }

        It 'returns an empty string from string:repeat(0)' {
            Invoke-Loom -Template '{{ "ab" | string:repeat(0) | string:length }}' | Should-BeString -CaseSensitive '0'
        }

        It 'returns the value unchanged from string:indent(0)' {
            Invoke-Loom -Template '{{ "ab" | string:indent(0) }}' | Should-BeString -CaseSensitive 'ab'
        }

        It 'returns an empty string from string:random(0)' {
            Invoke-Loom -Template '{{ string:random(0) | string:length }}' | Should-BeString -CaseSensitive '0'
        }

        It 'returns only lower-case letters from string:random, within the length range' {
            $results = 1..50 | ForEach-Object { Invoke-Loom -Template '{{ string:random(2, 4) }}' }
            $results | ForEach-Object { $_ | Should-MatchString '^[a-z]{2,4}$' -CaseSensitive }
        }
    }

    Context 'Context' {
        It 'uses the variables of a supplied context' {
            $context = New-LoomContext -Variables @{ name = 'John' }
            Invoke-Loom -Template '{{ var:name }}' -Context $context | Should-BeString -CaseSensitive 'John'
        }

        It 'throws for a collection as the context' {
            $collection = New-TestContext 'custom' | Get-LoomCollection -Name 'acme'
            { Invoke-Loom -Template 'x' -Context $collection } | Should-Throw -ExceptionMessage 'Expected a context from New-LoomContext, but got a collection.'
        }

        It 'merges -Variables into a supplied context, replacing existing values' {
            $context = New-LoomContext -Variables @{ a = '1'; b = '2' }
            Invoke-Loom -Template '{{ var:a }}{{ var:b }}{{ var:c }}' -Context $context -Variables @{ b = '9'; c = '3' } | Should-BeString -CaseSensitive '193'
        }

        It 'keeps variables set by a template in the supplied context' {
            $context = New-LoomContext
            Invoke-Loom -Template '{{ "John" | var("name") }}' -Context $context | Out-Null
            $context.Variables['name'] | Should-BeString -CaseSensitive 'John'
        }

        It 'uses custom actions registered on a supplied context' {
            $context = New-TestContext 'greet'
            $context | Get-LoomNamespace -Collection 'acme' -Name 'greet' | Register-LoomAction -Name 'hello' -Type Filter -ScriptBlock { "Hello, $($Loom.Value)!" }
            Invoke-Loom -Template '{{ var:name | acme.greet:hello }}' -Context $context -Variables @{ name = 'John' } | Should-BeString -CaseSensitive 'Hello, John!'
        }

        It 'uses the default namespace of a supplied context when -DefaultNamespace is not supplied' {
            $context = New-LoomContext -DefaultNamespace 'string'
            Invoke-Loom -Template '{{ random(5) | length }}' -Context $context | Should-BeString -CaseSensitive '5'
            $context.Defaults.Namespace | Should-BeString -CaseSensitive 'string'
        }

        It 'uses -DefaultNamespace over the default namespace of a supplied context, without changing the context' {
            $context = New-LoomContext -DefaultNamespace 'string'
            Invoke-Loom -Template '{{ add(1, 2) }}' -Context $context -DefaultNamespace 'int' | Should-BeString -CaseSensitive '3'
            $context.Defaults.Namespace | Should-BeString -CaseSensitive 'string'
        }

        It 'uses -DefaultNamespace over a supplied context that uses core, without changing the context' {
            $context = New-LoomContext
            Invoke-Loom -Template '{{ random(5) | length }}' -Context $context -DefaultNamespace 'string' | Should-BeString -CaseSensitive '5'
            $context.Defaults.Namespace | Should-BeString -CaseSensitive 'core'
        }

        It 'keeps the default namespace of a supplied context for later calls' {
            $context = New-LoomContext -DefaultNamespace 'string'
            Invoke-Loom -Template '{{ add(1, 2) }}' -Context $context -DefaultNamespace 'int' | Out-Null
            Invoke-Loom -Template '{{ random(5) | length }}' -Context $context | Should-BeString -CaseSensitive '5'
        }

        It 'uses the depth of a supplied context' {
            $context = New-LoomContext -Depth 1
            Invoke-Loom -Template '{{ string:upper("a") }}' -Context $context | Should-BeString -CaseSensitive 'A'
            { Invoke-Loom -Template '{{ string:upper(string:lower("a")) }}' -Context $context } | Should-Throw -ExceptionMessage 'The expression exceeds the maximum nesting depth of 1.'
        }

        It 'uses -Depth over the depth of a supplied context, without changing the context' {
            $context = New-LoomContext -Depth 1
            Invoke-Loom -Template '{{ string:upper(string:lower("a")) }}' -Context $context -Depth 2 | Should-BeString -CaseSensitive 'A'
            $context.Defaults.Depth | Should-Be 1
        }

        It 'uses the regex timeout of a supplied context' {
            $context = New-LoomContext -RegexTimeout 100
            { Invoke-Loom -Template '{{ var:x | string:matches("^(a+)+$") }}' -Context $context -Variables @{ x = ('a' * 30) + '!' } } | Should-Throw -ExceptionMessage "The 'string:matches' action timed out after 100ms."
        }

        It 'uses -RegexTimeout over the regex timeout of a supplied context, without changing the context' {
            $context = New-LoomContext -RegexTimeout 5000
            { Invoke-Loom -Template '{{ var:x | string:matches("^(a+)+$") }}' -Context $context -Variables @{ x = ('a' * 30) + '!' } -RegexTimeout 100 } | Should-Throw -ExceptionMessage "The 'string:matches' action timed out after 100ms."
            $context.Defaults.RegexTimeout | Should-Be 5000
        }

        It 'uses a regex timeout of 1000ms for a supplied context without one' {
            $context = New-LoomContext
            $context.Defaults.Remove('RegexTimeout')
            { Invoke-Loom -Template '{{ var:x | string:matches("^(a+)+$") }}' -Context $context -Variables @{ x = ('a' * 30) + '!' } } | Should-Throw -ExceptionMessage "The 'string:matches' action timed out after 1000ms."
        }

        It 'uses the size limits of a supplied context' {
            $context = New-LoomContext -MaxStringLength 4 -MaxRangeSize 2
            { Invoke-Loom -Template '{{ "ab" | string:repeat(3) }}' -Context $context } | Should-Throw -ExceptionMessage "The 'string:repeat' action result would be 6 characters, over the limit of 4."
            { Invoke-Loom -Template '{{ int:range(3) }}' -Context $context } | Should-Throw -ExceptionMessage "The 'int:range' action result would be 3 items, over the limit of 2."
        }

        It 'uses -MaxStringLength and -MaxRangeSize over a supplied context, without changing the context' {
            $context = New-LoomContext -MaxStringLength 4 -MaxRangeSize 2
            Invoke-Loom -Template '{{ "ab" | string:repeat(3) }}' -Context $context -MaxStringLength 6 | Should-BeString -CaseSensitive 'ababab'
            Invoke-Loom -Template '{{ int:range(3) | array:join(",") }}' -Context $context -MaxRangeSize 3 | Should-BeString -CaseSensitive '1,2,3'
            $context.Defaults.MaxStringLength | Should-Be 4
            $context.Defaults.MaxRangeSize | Should-Be 2
        }

        It 'uses the default size limits for a supplied context without them' {
            $context = New-LoomContext
            $context.Defaults.Remove('MaxStringLength')
            $context.Defaults.Remove('MaxRangeSize')
            { Invoke-Loom -Template '{{ "ab" | string:repeat(250001) }}' -Context $context } | Should-Throw -ExceptionMessage "The 'string:repeat' action result would be 500002 characters, over the limit of 500000."
            { Invoke-Loom -Template '{{ int:range(5001) }}' -Context $context } | Should-Throw -ExceptionMessage "The 'int:range' action result would be 5001 items, over the limit of 5000."
        }

        It 'uses the trim mode of a supplied context' {
            $context = New-LoomContext -TrimMode Space
            Invoke-Loom -Template "a`n {{- 1 }}" -Context $context | Should-BeString -CaseSensitive "a`n1"
        }

        It 'uses -TrimMode over the trim mode of a supplied context, without changing the context' {
            $context = New-LoomContext -TrimMode Space
            Invoke-Loom -Template "a`n {{- 1 }}" -Context $context -TrimMode All | Should-BeString -CaseSensitive 'a1'
            $context.Defaults.TrimMode | Should-BeString -CaseSensitive 'Space'
        }

        It 'trims all whitespace for a supplied context without a trim mode' {
            $context = New-LoomContext
            $context.Defaults.Remove('TrimMode')
            Invoke-Loom -Template "a`n {{- 1 }}" -Context $context | Should-BeString -CaseSensitive 'a1'
        }

        It 'uses the missing variable setting of a supplied context' {
            $context = New-LoomContext -MissingVariable Null
            Invoke-Loom -Template '[{{ var:missing }}]' -Context $context | Should-BeString -CaseSensitive '[]'
        }

        It 'uses -MissingVariable over the setting of a supplied context, without changing the context' {
            $context = New-LoomContext -MissingVariable Null
            { Invoke-Loom -Template '{{ var:missing }}' -Context $context -MissingVariable Error } | Should-Throw -ExceptionMessage "Variable 'missing' doesn't exist.*"
            $context.Defaults.MissingVariable | Should-BeString -CaseSensitive 'Null'
        }

        It 'throws for a missing variable with a supplied context without the setting' {
            $context = New-LoomContext
            $context.Defaults.Remove('MissingVariable')
            { Invoke-Loom -Template '{{ var:missing }}' -Context $context } | Should-Throw -ExceptionMessage "Variable 'missing' doesn't exist.*"
        }

        It 'uses the include folders of a supplied context' {
            $context = New-LoomContext -IncludePath (Join-Path $fixtures 'shared')
            $path = [System.IO.Path]::GetFullPath((Join-Path $fixtures 'shared/footer.txt')).Replace('\', '/')
            Invoke-Loom -Template '{{ template:include(var:p, vars) }}' -Context $context -Variables @{ p = $path; title = 'T' } | Should-BeString -CaseSensitive 'Shared T'
        }

        It 'uses -IncludePath over the include folders of a supplied context, without changing the context' {
            $context = New-LoomContext -IncludePath (Join-Path $fixtures 'include')
            $path = [System.IO.Path]::GetFullPath((Join-Path $fixtures 'shared/footer.txt')).Replace('\', '/')
            Invoke-Loom -Template '{{ template:include(var:p, vars) }}' -Context $context -IncludePath (Join-Path $fixtures 'shared') -Variables @{ p = $path; title = 'T' } | Should-BeString -CaseSensitive 'Shared T'
            $context.Defaults.IncludePath | Should-BeString -CaseSensitive ([System.IO.Path]::GetFullPath((Join-Path $fixtures 'include')))
        }

        It 'has no include folders for a supplied context without them' {
            $context = New-LoomContext
            $context.Defaults.Remove('IncludePath')
            $path = [System.IO.Path]::GetFullPath((Join-Path $fixtures 'shared/footer.txt')).Replace('\', '/')
            { Invoke-Loom -Template '{{ template:include(var:p) }}' -Context $context -Variables @{ p = $path } } | Should-Throw -ExceptionMessage "*there are no include folders*"
            Invoke-Loom -Path (Join-Path $fixtures 'include/nested.txt') -Context $context | Should-BeString -CaseSensitive 'Inner+Sibling'
        }

        It 'uses a depth of 10 for a supplied context without one' {
            $context = New-LoomContext
            $context.Defaults.Remove('Depth')
            Invoke-Loom -Template "{{ $(('string:upper(' * 10) + '"a"' + (')' * 10)) }}" -Context $context | Should-BeString -CaseSensitive 'A'
            { Invoke-Loom -Template "{{ $(('string:upper(' * 11) + '"a"' + (')' * 11)) }}" -Context $context } | Should-Throw -ExceptionMessage 'The expression exceeds the maximum nesting depth of 10.'
        }
    }

    Context 'OutFile' {
        BeforeAll {
            Mock -ModuleName Loom -CommandName Write-LoomFile -MockWith {}
            $outFile = Join-Path $TestDrive 'output.txt'
        }

        It 'writes the output to the file instead of returning it' {
            $result = Invoke-Loom -Template 'Hi {{ var:name }}' -Variables @{ name = 'John' } -OutFile $outFile

            $result | Should-BeNull
            Should-Invoke -CommandName Write-LoomFile -ModuleName Loom -Times 1 -Exactly -ParameterFilter {
                ($Path -eq $outFile) -and ($Value -ceq 'Hi John')
            }
        }

        It 'resolves a relative path from the current location, and takes [ and ] literally' {
            Invoke-Loom -Template 'x' -OutFile 'out[1].txt'
            $expected = Join-Path (Get-Location).ProviderPath 'out[1].txt'

            Should-Invoke -CommandName Write-LoomFile -ModuleName Loom -Times 1 -Exactly -ParameterFilter { $Path -eq $expected }
        }

        It 'writes the output of a -Path template to the file' {
            $expected = Get-Content -Path (Join-Path $fixtures 'expected.txt') -Raw
            Invoke-Loom -Path (Join-Path $fixtures 'template.txt') -Variables @{ name = 'John'; items = @('a', 'b', 'c') } -OutFile $outFile

            Should-Invoke -CommandName Write-LoomFile -ModuleName Loom -Times 1 -Exactly -ParameterFilter {
                ($Path -eq $outFile) -and ($Value -ceq $expected)
            }
        }

        It "doesn't write the file when the template throws" {
            { Invoke-Loom -Template 'a{{ throw("stop") }}b' -OutFile $outFile } | Should-Throw -ExceptionMessage 'stop'
            Should-Invoke -CommandName Write-LoomFile -ModuleName Loom -Times 0 -Exactly
        }

        It 'does not write to the file when -OutFile is not supplied' {
            Invoke-Loom -Template 'x' | Out-Null
            Should-NotInvoke -CommandName Write-LoomFile -ModuleName Loom
        }

        It 'does not create a file' {
            Invoke-Loom -Template 'x' -OutFile $outFile
            Test-Path -Path $outFile | Should-BeFalse
        }
    }
}

Describe 'New-LoomContext' {
    It 'returns a context with variables, actions, aliases and defaults' {
        $context = New-LoomContext

        $context | Should-HaveType ([hashtable])
        $context.Variables | Should-HaveType ([hashtable])
        $context.Collections | Should-HaveType ([hashtable])
        $context.Defaults.Namespace | Should-BeString -CaseSensitive 'core'
        $context.Defaults.Depth | Should-Be 10
        $context.Defaults.RegexTimeout | Should-Be 1000
        $context.Defaults.MaxStringLength | Should-Be 500000
        $context.Defaults.MaxRangeSize | Should-Be 5000
        $context.Defaults.MaxIterations | Should-Be 100000
        $context.Defaults.TrimMode | Should-BeString -CaseSensitive 'All'
        $context.Defaults.MissingVariable | Should-BeString -CaseSensitive 'Error'
        $context.Defaults.IncludePath.Length | Should-Be 0
    }

    It 'stores a copy of the supplied variables' {
        $variables = @{ name = 'John' }
        $context = New-LoomContext -Variables $variables
        $context.Variables.name | Should-BeString -CaseSensitive 'John'
        $context.Variables | Should-NotBeSame $variables
    }

    It 'uses an empty variables hashtable when none are supplied' {
        (New-LoomContext).Variables.Count | Should-Be 0
    }

    It 'sets the default namespace' {
        (New-LoomContext -DefaultNamespace 'string').Defaults.Namespace | Should-BeString -CaseSensitive 'string'
    }

    It 'throws for an empty default namespace' {
        { New-LoomContext -DefaultNamespace '' } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
    }

    It 'sets the depth' {
        (New-LoomContext -Depth 25).Defaults.Depth | Should-Be 25
    }

    It 'throws for a depth less than 1' {
        { New-LoomContext -Depth 0 } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
    }

    It 'sets the regex timeout' {
        (New-LoomContext -RegexTimeout 250).Defaults.RegexTimeout | Should-Be 250
    }

    It 'throws for a regex timeout less than 1' {
        { New-LoomContext -RegexTimeout 0 } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
    }

    It 'sets the size limits' {
        $context = New-LoomContext -MaxStringLength 100 -MaxRangeSize 10
        $context.Defaults.MaxStringLength | Should-Be 100
        $context.Defaults.MaxRangeSize | Should-Be 10
    }

    It 'sets the loop limit' {
        (New-LoomContext -MaxIterations 20).Defaults.MaxIterations | Should-Be 20
    }

    It 'throws for a loop limit less than 1' {
        { New-LoomContext -MaxIterations 0 } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
    }

    It 'sets the trim mode' {
        (New-LoomContext -TrimMode Line).Defaults.TrimMode | Should-BeString -CaseSensitive 'Line'
    }

    It 'sets the include folders as full paths' {
        Push-Location $fixtures
        try {
            $context = New-LoomContext -IncludePath './include', (Join-Path $fixtures 'shared')
        }
        finally {
            Pop-Location
        }

        Should-BeCollection -Actual $context.Defaults.IncludePath -Expected @(
            [System.IO.Path]::GetFullPath((Join-Path $fixtures 'include'))
            [System.IO.Path]::GetFullPath((Join-Path $fixtures 'shared'))
        )
    }

    It 'sets what happens for a missing variable' {
        (New-LoomContext -MissingVariable Null).Defaults.MissingVariable | Should-BeString -CaseSensitive 'Null'
        { New-LoomContext -MissingVariable 'Some' } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
    }

    It 'throws for an unknown trim mode' {
        { New-LoomContext -TrimMode 'Some' } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
    }

    It 'throws for size limits less than 1' {
        { New-LoomContext -MaxStringLength 0 } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
        { New-LoomContext -MaxRangeSize 0 } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
    }

    It 'has no collections in the context, not even the built-in one' {
        (New-LoomContext).Collections.Count | Should-Be 0
    }

    It 'can use the built-in <_> namespace' -ForEach @('core', 'var', 'env', 'each', 'string', 'int', 'decimal', 'bool', 'array', 'dict', 'as', 'is', 'template') {
        # the access functions throw for a namespace that doesn't exist
        $context = New-LoomContext | Deny-LoomNamespace -Namespace $_ -PassThru
        $context.Access.Namespaces.Deny | Should-BeCollection @($_)
    }

    It 'can use the built-in <Alias> alias for <Namespace>' -ForEach @(
        @{ Alias = 'c'; Namespace = 'core' }
        @{ Alias = 'v'; Namespace = 'var' }
        @{ Alias = 'str'; Namespace = 'string' }
        @{ Alias = 'dec'; Namespace = 'decimal' }
        @{ Alias = 'bl'; Namespace = 'bool' }
        @{ Alias = 'arr'; Namespace = 'array' }
        @{ Alias = 'dct'; Namespace = 'dict' }
        @{ Alias = 'tpl'; Namespace = 'template' }
    ) {
        $context = New-LoomContext | Deny-LoomNamespace -Namespace $Alias -PassThru
        $context.Access.Namespaces.Deny | Should-BeCollection @($Namespace)
    }

    It "doesn't let a context edited by hand replace a built-in" {
        $context = New-LoomContext
        $fake = @{ Type = 'Filter'; ScriptBlock = { 'replaced' } }
        $namespace = @{ LoomType = 'Namespace'; Name = 'string'; Collection = 'loom'; FullName = 'string'; Actions = @{ upper = $fake } }
        $context.Collections['loom'] = @{ LoomType = 'Collection'; Name = 'loom'; Namespaces = @{ string = $namespace }; Aliases = @{ str = 'string' } }
        Invoke-Loom -Template '{{ "a" | string:upper }}{{ "b" | loom.str:upper }}{{ "c" | string:upper }}' -Context $context | Should-BeString -CaseSensitive 'ABC'
    }

    It "doesn't give a custom action the built-ins" {
        $context = New-TestContext 'custom'
        $context | Get-LoomNamespace -Collection 'acme' -Name 'custom' | Register-LoomAction -Name 'names' -Type Property -ScriptBlock { , @($Loom.Context.Collections.Keys) }
        Invoke-Loom -Template '{{ acme.custom:names | array:join(",") }}' -Context $context | Should-BeString -CaseSensitive 'acme'
    }

    It 'uses the built-ins with a context built by hand' {
        Invoke-Loom -Template '{{ "a" | string:upper }}' -Context @{ Variables = @{}; Defaults = @{ Namespace = 'core' } } | Should-BeString -CaseSensitive 'A'
    }

    It 'returns independent contexts' {
        $first = New-LoomContext
        $second = New-LoomContext
        $first | Register-LoomCollection -Name 'acme'

        $second.Collections.ContainsKey('acme') | Should-BeFalse
    }
}
