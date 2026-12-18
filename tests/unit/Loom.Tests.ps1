[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Pester shares variables between setup and test blocks')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingCmdletAliases', 'loom', Justification = 'A test calls Invoke-Loom by its loom alias')]
param()

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../../src/Loom.psd1') -Force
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
            $template = "{{ var:x |`n    upper }}"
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
            Invoke-Loom -Template "a`n{{- int:range(3) |`n    join(`",`") -}}`nb" | Should-BeString -CaseSensitive 'a1,2,3b'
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
            Invoke-Loom -Template '{{ <> | is:dict }}' | Should-BeString -CaseSensitive 'True'
            Invoke-Loom -Template '{{ <> }}' | Should-BeString -CaseSensitive '{}'
        }

        It 'keeps the order of its keys' {
            Invoke-Loom -Template '{{ <z: 1, a: 2, m: 3> }}' | Should-BeString -CaseSensitive '{"z":1,"a":2,"m":3}'
        }

        It 'allows expressions and pipelines as values' {
            Invoke-Loom -Template '{{ <name: var:name | upper, count: var:items | length> }}' -Variables @{ name = 'john'; items = @(1, 2) } | Should-BeString -CaseSensitive '{"name":"JOHN","count":2}'
        }

        It 'allows separators and brackets inside values' {
            Invoke-Loom -Template '{{ <a: "x" | string:append(",|;:<>")> }}' | Should-BeString -CaseSensitive '{"a":"x,|;:<>"}'
        }

        It 'allows values of each type, including null' {
            Invoke-Loom -Template '{{ <s: "a", i: 1, d: 1.5, b: true, n: null, list: [1, 2], dict: <x: "y">> }}' | Should-BeString -CaseSensitive '{"s":"a","i":1,"d":1.5,"b":true,"n":null,"list":[1,2],"dict":{"x":"y"}}'
        }

        It 'keeps a single-item array as a value' {
            Invoke-Loom -Template '{{ <list: ["a"]> | dict:get("list") | is:array }}' | Should-BeString -CaseSensitive 'True'
        }

        It 'works with the dict actions, with case-insensitive keys' {
            Invoke-Loom -Template '{{ <name: "John"> | dict:get("NAME") }}' | Should-BeString -CaseSensitive 'John'
            Invoke-Loom -Template '{{ <name: "John"> | contains("name") }}' | Should-BeString -CaseSensitive 'True'
            Invoke-Loom -Template '{{ <a: 1, b: 2> | length }}' | Should-BeString -CaseSensitive '2'
        }

        It 'can be an array item, and set as a variable' {
            Invoke-Loom -Template '{{ [<a: 1>, <a: 2>] | foreach(each:value | dict:get("a")) | join(",") }}' | Should-BeString -CaseSensitive '1,2'
            Invoke-Loom -Template '{{ <a: 1> | var("d"); var:d | dict:get("a") }}' | Should-BeString -CaseSensitive '1'
        }

        It 'can be an argument' {
            Invoke-Loom -Template '{{ eq(<a: 1>, null) }}' | Should-BeString -CaseSensitive 'False'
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
            Invoke-Loom -Template '{{ [1, 2, 3] | join(",") }}' | Should-BeString -CaseSensitive '1,2,3'
        }

        It 'returns a real array, even for one or no items' {
            Invoke-Loom -Template '{{ [5] | is:array }}' | Should-BeString -CaseSensitive 'True'
            Invoke-Loom -Template '{{ [] | is:array }}' | Should-BeString -CaseSensitive 'True'
            Invoke-Loom -Template '{{ [] | length }}' | Should-BeString -CaseSensitive '0'
        }

        It 'allows expressions and pipelines as items' {
            Invoke-Loom -Template '{{ [1, 2, var:count] | join(",") }}' -Variables $variables | Should-BeString -CaseSensitive '1,2,3'
            Invoke-Loom -Template '{{ ["a", var:name | upper] | join(" ") }}' -Variables $variables | Should-BeString -CaseSensitive 'a JOHN'
        }

        It 'allows items of each type' -ForEach @(
            @{ Template = '{{ ["a", "b"] | join }}'; Expected = 'a b' }
            @{ Template = '{{ [1.5, 2.5] | join }}'; Expected = '1.5 2.5' }
            @{ Template = '{{ [true, false] | join }}'; Expected = 'True False' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive $Expected
        }

        It 'works with array actions' {
            Invoke-Loom -Template '{{ [1, 2] | contains(2) }}' | Should-BeString -CaseSensitive 'True'
            Invoke-Loom -Template '{{ ["a", "b"] | where(each:value | eq("b")) | join }}' | Should-BeString -CaseSensitive 'b'
        }

        It 'can be used as an argument' {
            Invoke-Loom -Template '{{ coalesce(null, [1, 2]) | length }}' | Should-BeString -CaseSensitive '2'
        }

        It 'can use each:value inside a loop' {
            Invoke-Loom -Template '{{ int:range(3) | foreach([each:value, 0] | join("-")) | join(",") }}' | Should-BeString -CaseSensitive '1-0,2-0,3-0'
        }

        It 'allows nested arrays, without flattening them' {
            Invoke-Loom -Template '{{ [[1, 2], [3]] | length }}' | Should-BeString -CaseSensitive '2'
            Invoke-Loom -Template '{{ [[1, 2], [3]] | get(0) | join("+") }}' | Should-BeString -CaseSensitive '1+2'
            Invoke-Loom -Template '{{ [var:list, var:other] | get(1) | is:array }}' -Variables $variables | Should-BeString -CaseSensitive 'True'
        }

        It 'does not split on | , [ or ] inside strings' {
            Invoke-Loom -Template '{{ ["a|b", "c,d", "]["] | join(";") }}' | Should-BeString -CaseSensitive 'a|b;c,d;]['
        }

        It 'ignores a trailing comma' {
            Invoke-Loom -Template '{{ [1, 2,] | length }}' | Should-BeString -CaseSensitive '2'
        }

        It 'throws for more than one bracketed group' {
            { Invoke-Loom -Template '{{ [1][2] }}' } | Should-Throw -ExceptionMessage 'Unrecognised expression: ''`[1`]`[2`]''.*'
        }

        It 'throws for items of different types: <Template>' -ForEach @(
            @{ Template = '{{ [1, 2.5] }}'; Message = 'item 2 is `[double`], but item 1 is `[int`]' }
            @{ Template = '{{ [1, "a"] }}'; Message = 'item 2 is `[string`], but item 1 is `[int`]' }
            @{ Template = '{{ ["a", "b", true] }}'; Message = 'item 3 is `[bool`], but item 1 is `[string`]' }
            @{ Template = '{{ [[1], 1] }}'; Message = 'item 2 is `[int`], but item 1 is `[array`]' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "Array items must all be the same type: $($Message)."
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
            Invoke-Loom -Template '{{ [[1]] | length }}' -Depth 2 | Should-BeString -CaseSensitive '1'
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
            @{ Name = 'true'; Template = '{{ true }}'; Expected = 'True' }
            @{ Name = 'false'; Template = '{{ FALSE }}'; Expected = 'False' }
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
            @{ Template = '{{ var:missing | upper }}' }
            @{ Template = '{{ upper(var:missing) }}' }
            @{ Template = '{{ var:missing | isnull }}' }
            @{ Template = '{{ var:missing | isempty }}' }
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
            @{ Template = '{{ v:missing | l:default("x") }}' }
            @{ Template = '{{ default(var:missing, "x") }}' }
            @{ Template = '{{ var:missing | coalesce("x") }}' }
            @{ Template = '{{ coalesce(var:missing, v:other, "x") }}' }
            @{ Template = '{{ null | coalesce(var:missing, "x", var:other) }}' }
            @{ Template = '{{ var:missing | default("X") | lower }}' }
            @{ Template = '{{ lower(var:missing | default("X")) }}' }
            @{ Template = '{{ coalesce(var:missing | default(null), "x") }}' }
            @{ Template = '{{ @if var:missing | default(true) }}x{{ @end }}' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive 'x'
        }

        It 'returns null for an optional variable' {
            Invoke-Loom -Template '{{ var:missing | default(null) | isnull }},{{ coalesce(var:missing, var:other) | isnull }}' | Should-BeString -CaseSensitive 'True,True'
        }

        It 'throws for one not given directly to default or coalesce: <Template>' -ForEach @(
            @{ Template = '{{ var:missing | upper | default("x") }}' }
            @{ Template = '{{ default(var:missing | upper, "x") }}' }
            @{ Template = '{{ coalesce(upper(var:missing), "x") }}' }
            @{ Template = '{{ null | default(var:missing) }}' }
            @{ Template = '{{ var:other | default(var:missing) }}' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "Variable 'missing' doesn't exist.*"
        }

        It 'still throws for other mistakes before default: <Template>' -ForEach @(
            @{ Template = '{{ var:missing(1) | default("x") }}'; Message = "Cannot provide arguments to property action 'var:missing'." }
            @{ Template = '{{ var:missing | default }}'; Message = "The 'loom:default' action *" }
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
            $context = New-LoomContext | Deny-LoomAction -Namespace 'loom' -Name 'default' -PassThru
            { Invoke-Loom -Template '{{ var:missing | default("x") }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'loom:default' is not allowed."
        }

        It "doesn't treat another namespace's default as a fallback" {
            $context = New-LoomContext | Register-LoomNamespace -Namespace 'custom'
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'default' -Type Filter -ScriptBlock { 'custom' } -NoPassThru
            { Invoke-Loom -Template '{{ var:missing | custom:default }}' -Context $context } | Should-Throw -ExceptionMessage "Variable 'missing' doesn't exist.*"
            { Invoke-Loom -Template '{{ custom:default(var:missing) }}' -Context $context } | Should-Throw -ExceptionMessage "Variable 'missing' doesn't exist.*"
            { Invoke-Loom -Template '{{ var:missing | default }}' -Context $context -DefaultNamespace 'custom' } | Should-Throw -ExceptionMessage "Variable 'missing' doesn't exist.*"
        }

        It "reads a custom action in the var namespace" {
            $context = New-LoomContext
            Register-LoomAction -Context $context -Namespace 'var' -Name 'special' -Type Property -ScriptBlock { 'custom' } -NoPassThru
            Invoke-Loom -Template '{{ var:special | default("x") }}' -Context $context | Should-BeString -CaseSensitive 'custom'
        }
    }

    Context 'MissingVariable' {
        It 'uses null for a missing variable' {
            Invoke-Loom -Template '[{{ var:missing }}]{{ vars(["missing"]) }}{{ var:missing | upper | default("x") }}{{ hasvar("missing") }}' -MissingVariable Null | Should-BeString -CaseSensitive '[]{"missing":null}xFalse'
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
            Invoke-Loom -Template '{{ hasvar("a") }},{{ "A" | hasvar }},{{ hasvar("n") }},{{ hasvar("b") }}' -Variables @{ a = 1; n = $null } | Should-BeString -CaseSensitive 'True,True,True,False'
        }

        It 'can be used as a condition' {
            Invoke-Loom -Template '{{ @if hasvar("a") }}{{ var:a }}{{ @end }}{{ @if hasvar("b") | not }}none{{ @end }}' -Variables @{ a = 1 } | Should-BeString -CaseSensitive '1none'
        }

        It 'looks in every scope' {
            Invoke-Loom -Template '{{ @foreach [1] }}{{ 1 | var("in"); hasvar("in"); hasvar("out") }}{{ @end }}{{ hasvar("in") }}' -Variables @{ out = 1 } | Should-BeString -CaseSensitive 'TrueTrueFalse'
        }

        It 'throws for <Name>' -ForEach @(
            @{ Name = 'no name'; Template = '{{ hasvar }}'; Message = "The 'loom:hasvar' action *" }
            @{ Name = 'null'; Template = '{{ hasvar(null) }}'; Message = "The 'loom:hasvar' action argument 1 can't be null." }
            @{ Name = 'a number'; Template = '{{ hasvar(1) }}'; Message = "The 'loom:hasvar' action argument 1 must be *" }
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

        It 'throws for each:value in a @while, even inside a @foreach' -ForEach @(
            @{ Template = '{{ @while true }}{{ each:value }}{{ @end }}' }
            @{ Template = '{{ @foreach [1] }}{{ @while true }}{{ each:value }}{{ @end }}{{ @end }}' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "'each:value' can't be used in a '@while' loop, which only has 'each:index'."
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
            Invoke-Loom -Template '[{{ ["a", "b"] | foreach(each:value | var("last")); hasvar("last") }}]' | Should-BeString -CaseSensitive '[False]'
        }

        It 'removes a variable created inside where once the loop ends' {
            Invoke-Loom -Template '[{{ ["a", "b"] | where(each:value | var("last", true) | eq("a")) | var("kept"); hasvar("last") }}]' | Should-BeString -CaseSensitive '[False]'
        }

        It 'gives each item a new scope' {
            Invoke-Loom -Template '{{ ["a", "b"] | foreach(var:seen | default("none") | string:append(each:value | var("seen", true))) | join(",") }}' | Should-BeString -CaseSensitive 'nonea,noneb'
        }

        It 'updates a variable that exists outside the loop' {
            Invoke-Loom -Template '{{ 0 | var("total"); [3, 8, 1] | foreach(var:total | int:add(each:value) | var("total")); var:total }}' | Should-BeString -CaseSensitive '12'
        }

        It 'updates a variable supplied with -Variables' {
            Invoke-Loom -Template '{{ ["a", "b"] | foreach(each:value | var("last")); var:last }}' -Variables @{ last = '' } | Should-BeString -CaseSensitive 'b'
        }

        It 'reads outer variables inside a loop' {
            Invoke-Loom -Template '{{ ["a", "b"] | foreach(each:value | string:append(var:suffix)) | join(",") }}' -Variables @{ suffix = '!' } | Should-BeString -CaseSensitive 'a!,b!'
        }

        It 'keeps the outer item in nested loops' {
            Invoke-Loom -Template '{{ var:a | foreach(var:b | foreach(each:value) | join("") | string:append(each:value)) | join(",") }}' -Variables @{ a = @('x', 'y'); b = @('1', '2') } | Should-BeString -CaseSensitive '12x,12y'
        }

        It 'keeps the outer index in nested loops' {
            Invoke-Loom -Template '{{ ["x", "y"] | foreach(["1", "2"] | foreach(each:index) | length | int:add(each:index)) | join(",") }}' | Should-BeString -CaseSensitive '2,3'
        }

        It 'closes the scope when the loop throws' {
            $context = New-LoomContext
            { Invoke-Loom -Template '{{ [1] | foreach(each:value | var("x") | int:add(1)) }}' -Context $context } | Should-Throw
            Invoke-Loom -Template '[{{ hasvar("x") }}]' -Context $context | Should-BeString -CaseSensitive '[False]'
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
            { Invoke-Loom -Template '{{ vars("a") }}' } | Should-Throw -ExceptionMessage "The 'loom:vars' action argument 1 must be ``[array``], but got ``[string``]."
        }

        It 'throws for an item that is not a name' -ForEach @(
            @{ Names = '[1]' }
            @{ Names = '[""]' }
        ) {
            { Invoke-Loom -Template "{{ vars($Names) }}" } | Should-Throw -ExceptionMessage "The 'loom:vars' action argument 1 must be an array of variable names, but item 1 isn't a name."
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
            Invoke-Loom -Template '{{ int:range(3) | foreach(template:include(var:p)) | join(",") }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'partials/footer.txt') } | Should-BeString -CaseSensitive 'Footer,Footer,Footer'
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
            Invoke-Loom -Template "{{ $Call }}|{{ var:existing }}|{{ hasvar('created') }}" -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'vars.txt'); existing = 'old' } | Should-BeString -CaseSensitive '[inner]|old|False'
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
            Invoke-Loom -Template '{{ template:include(var:p, <item: "a", index: 1>) }}[{{ hasvar("item") }}]' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'values/row.txt') } | Should-BeString -CaseSensitive '[a:1][False]'
        }

        It 'allows null and an empty dictionary for the values' {
            Invoke-Loom -Template '{{ template:include(var:p, null) }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'partials/footer.txt') } | Should-BeString -CaseSensitive 'Footer'
            Invoke-Loom -Template '{{ template:include(var:p, <>) }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'partials/footer.txt') } | Should-BeString -CaseSensitive 'Footer'
        }

        It 'throws for values that are not a dictionary' {
            { Invoke-Loom -Template '{{ template:include(var:p, "x") }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'partials/footer.txt') } } | Should-Throw -ExceptionMessage "The 'template:include' action argument 2 must be ``[dict``], but got ``[string``]."
        }

        It "doesn't give the included template the loop's values" {
            { Invoke-Loom -Template '{{ ["a", "b"] | foreach(template:include(var:p)) | join(",") }}' -IncludePath $include -Variables @{ p = (Get-IncludeFixture 'each.txt') } } | Should-Throw -ExceptionMessage "'each:value' can only be used inside a loop."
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
            Invoke-Loom -Template '{{ var:x | trim | upper }}' -Variables @{ x = '  abc  ' } | Should-BeString -CaseSensitive 'ABC'
        }

        It 'treats the first argument of a filter as its value when not piped' {
            Invoke-Loom -Template '{{ upper(var:x) }}' -Variables @{ x = 'abc' } | Should-BeString -CaseSensitive 'ABC'
        }

        It 'treats a piped value as the first argument of a function' {
            Invoke-Loom -Template '{{ 3 | int:range | join(",") }}' | Should-BeString -CaseSensitive '1,2,3'
        }

        It 'calls an action through a namespace alias' {
            Invoke-Loom -Template '{{ var:x | str:upper }}' -Variables @{ x = 'abc' } | Should-BeString -CaseSensitive 'ABC'
        }

        It 'evaluates pipelines inside arguments' {
            Invoke-Loom -Template '{{ var:x | str:append(var:y | upper) }}' -Variables @{ x = 'a'; y = 'b' } | Should-BeString -CaseSensitive 'aB'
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
            Invoke-Loom -Template '{{ var:items | foreach(each:value | upper) | join("") }}' -Variables @{ items = @('a', 'b') } | Should-BeString -CaseSensitive 'AB'
        }

        It 'exposes the loop index with each:index' {
            Invoke-Loom -Template '{{ int:range(4) | foreach(each:index) | join(",") }}' | Should-BeString -CaseSensitive '0,1,2,3'
        }

        It 'filters items with where' {
            Invoke-Loom -Template '{{ int:range(6) | where(each:value | int:mod(2) | eq(0)) | join(",") }}' | Should-BeString -CaseSensitive '2,4,6'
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
            @{ Name = 'a variable'; Template = '{{ var:one | length }}' }
            @{ Name = 'where'; Template = '{{ var:tags | where(each:value | eq("api")) | length }}' }
            @{ Name = 'foreach'; Template = '{{ var:one | foreach(each:value) | length }}' }
            @{ Name = 'split'; Template = '{{ "abc" | split(",") | length }}' }
            @{ Name = 'int:range'; Template = '{{ int:range(1) | length }}' }
            @{ Name = 'upper'; Template = '{{ var:one | upper | length }}' }
            @{ Name = 'default'; Template = '{{ var:one | default("x") | length }}' }
            @{ Name = 'coalesce'; Template = '{{ var:missing | coalesce(var:one) | length }}' }
            @{ Name = 'setting a variable'; Template = '{{ var:one | var("copy") }}{{ var:copy | length }}' }
        ) {
            Invoke-Loom -Template $Template -Variables $variables | Should-BeString -CaseSensitive '1'
        }

        It 'returns an empty collection when where matches nothing' {
            Invoke-Loom -Template '{{ var:tags | where(each:value | eq("x")) | length }}' -Variables $variables | Should-BeString -CaseSensitive '0'
        }

        It 'keeps nested collections' {
            Invoke-Loom -Template '{{ var:nested | foreach(each:value | length) | join(",") }}' -Variables $variables | Should-BeString -CaseSensitive '2,1'
            Invoke-Loom -Template '{{ var:nested | get(0) | join("+") }}' -Variables $variables | Should-BeString -CaseSensitive '1+2'
        }

        It 'joins any list, not just arrays' {
            Invoke-Loom -Template '{{ var:list | join("-") }}' -Variables $variables | Should-BeString -CaseSensitive 'x-y'
        }

        It 'uses the dict actions for dictionaries in <Name>' -ForEach @(
            @{ Name = 'contains'; Template = '{{ var:user | contains("age") }}'; Expected = 'True' }
            @{ Name = 'length'; Template = '{{ var:user | length }}'; Expected = '2' }
            @{ Name = 'isempty'; Template = '{{ var:user | isempty }}'; Expected = 'False' }
        ) {
            Invoke-Loom -Template $Template -Variables $variables | Should-BeString -CaseSensitive $Expected
        }

        It 'returns dictionary keys as a collection' {
            Invoke-Loom -Template '{{ var:user | dict:keys | is:array }}' -Variables $variables | Should-BeString -CaseSensitive 'True'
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
            @{ Name = 'an integer'; Template = '{{ 7 | as:array | length }}'; Expected = '1' }
            @{ Name = 'a string'; Template = '{{ "abc" | as:array | length }}'; Expected = '1' }
            @{ Name = 'a dictionary'; Template = '{{ var:user | as:array | length }}'; Expected = '1' }
            @{ Name = 'null'; Template = '{{ null | as:array | length }}'; Expected = '0' }
            @{ Name = 'an array'; Template = '{{ var:tags | as:array | length }}'; Expected = '2' }
            @{ Name = 'a single-item array'; Template = '{{ var:one | as:array | length }}'; Expected = '1' }
            @{ Name = 'a list'; Template = '{{ var:list | as:array | length }}'; Expected = '2' }
        ) {
            Invoke-Loom -Template $Template -Variables $variables | Should-BeString -CaseSensitive $Expected
        }

        It 'as:array returns an array' {
            Invoke-Loom -Template '{{ 7 | as:array | is:array }}' | Should-BeString -CaseSensitive 'True'
        }

        It 'is:array is <Expected> for <Name>' -ForEach @(
            @{ Name = 'an array'; Template = '{{ var:tags | is:array }}'; Expected = 'True' }
            @{ Name = 'a single-item array'; Template = '{{ var:one | is:array }}'; Expected = 'True' }
            @{ Name = 'a list'; Template = '{{ var:list | is:array }}'; Expected = 'True' }
            @{ Name = 'a string'; Template = '{{ "abc" | is:array }}'; Expected = 'False' }
            @{ Name = 'a dictionary'; Template = '{{ var:user | is:array }}'; Expected = 'False' }
            @{ Name = 'an integer'; Template = '{{ 7 | is:array }}'; Expected = 'False' }
            @{ Name = 'null'; Template = '{{ null | is:array }}'; Expected = 'False' }
        ) {
            Invoke-Loom -Template $Template -Variables $variables | Should-BeString -CaseSensitive $Expected
        }
    }

    Context 'Multiple expressions' {
        It 'joins the results of expressions separated by ;' {
            Invoke-Loom -Template '{{ "a"; "b"; "c" }}' | Should-BeString -CaseSensitive 'abc'
        }

        It 'outputs nothing for expressions that return null, such as setting a variable' {
            Invoke-Loom -Template '{{ var:items | length | var("count"); "Items: "; var:count }}' -Variables @{ items = @(1, 2, 3) } | Should-BeString -CaseSensitive 'Items: 3'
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
            Invoke-Loom -Template '{{ "a;b" | upper }}' | Should-BeString -CaseSensitive 'A;B'
            Invoke-Loom -Template "{{ 'a;b' | upper }}" | Should-BeString -CaseSensitive 'A;B'
        }

        It 'does not split on ; inside brackets' {
            Invoke-Loom -Template '{{ "a" | str:append(";") | str:append(";b") }}' | Should-BeString -CaseSensitive 'a;;b'
        }

        It 'allows expressions on separate lines' {
            Invoke-Loom -Template "{{`n    `"a`" | upper;`n    `"b`";`n}}" | Should-BeString -CaseSensitive 'Ab'
        }

        It 'starts a fresh pipeline for each expression' {
            Invoke-Loom -Template '{{ int:range(2) | foreach(each:value); "|"; int:range(3) | foreach(each:index) | join(",") }}' | Should-BeString -CaseSensitive "1$([System.Environment]::NewLine)2|0,1,2"
        }

        It 'applies the depth limit to each expression' {
            Invoke-Loom -Template '{{ upper("a"); lower("B") }}' -Depth 1 | Should-BeString -CaseSensitive 'Ab'
        }

        It 'trims around a block of several expressions' {
            Invoke-Loom -Template "x`n{{- `"a`"; `"b`" -}}`ny" | Should-BeString -CaseSensitive 'xaby'
        }
    }

    Context 'Blocks' {
        It 'does not end a block at }} inside a string' {
            Invoke-Loom -Template "{{ '}}' }}" | Should-BeString -CaseSensitive '}}'
            Invoke-Loom -Template '{{ "}}" | length }} after' | Should-BeString -CaseSensitive '2 after'
        }

        It 'does not start a block at {{ inside a string' {
            Invoke-Loom -Template '{{ "{{" }}' | Should-BeString -CaseSensitive '{{'
        }

        It 'handles doubled quotes inside a string' {
            Invoke-Loom -Template '{{ "a""}}" | length }}' | Should-BeString -CaseSensitive '4'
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
            Invoke-Loom -Template '"a"; "b" | upper; ' -AsScript | Should-BeString -CaseSensitive 'aB'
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
            { Invoke-Loom -Template '{{ str:newline("2") }}' } | Should-Throw -ExceptionMessage "The 'string:newline' action argument 1 must be ``[int``], but got ``[string``]."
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
            @{ Name = 'get'; Template = '{{ "abc" | get(-1) | is:string }}' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive 'True'
        }

        It 'can use string actions on a character from get' {
            Invoke-Loom -Template '{{ "abc" | get(0) | str:upper | str:append("!") }}' | Should-BeString -CaseSensitive 'A!'
        }

        It 'returns null from get for an index out of range' {
            Invoke-Loom -Template '{{ "abc" | get(5) | isnull }}' | Should-BeString -CaseSensitive 'True'
        }

        It 'double:range returns whole numbers as doubles' {
            Invoke-Loom -Template '{{ double:range(3) | join(",") }}' | Should-BeString -CaseSensitive '1,2,3'
            Invoke-Loom -Template '{{ double:range(2, 4) | foreach(each:value | is:double) | join(",") }}' | Should-BeString -CaseSensitive 'True,True,True'
        }

        It 'double:range items can be used with double actions' {
            Invoke-Loom -Template '{{ double:range(2) | foreach(each:value | double:add(0.5)) | join(",") }}' | Should-BeString -CaseSensitive '1.5,2.5'
        }

        It 'double:range returns an array for a single item' {
            Invoke-Loom -Template '{{ double:range(1) | is:array }}' | Should-BeString -CaseSensitive 'True'
        }
    }

    Context 'Random numbers' {
        It 'double:random stays at or above min and below max' {
            $context = New-LoomContext
            $results = 1..200 | ForEach-Object { [double](Invoke-Loom -Template '{{ double:random(1.0, 2.0) }}' -Context $context) }

            ($results | Measure-Object -Minimum).Minimum | Should-BeGreaterThanOrEqual 1.0
            ($results | Measure-Object -Maximum).Maximum | Should-BeLessThan 2.0
        }

        It 'double:random returns min when min and max are equal' {
            Invoke-Loom -Template '{{ double:random(2.5, 2.5) | eq(2.5) }}' | Should-BeString -CaseSensitive 'True'
        }

        It 'int:random stays between min and max, inclusive' {
            $context = New-LoomContext
            $results = 1..200 | ForEach-Object { [int](Invoke-Loom -Template '{{ int:random(1, 3) }}' -Context $context) }

            ($results | Measure-Object -Minimum).Minimum | Should-BeGreaterThanOrEqual 1
            ($results | Measure-Object -Maximum).Maximum | Should-BeLessThanOrEqual 3
        }
    }

    Context 'Arguments' {
        It 'passes each:value to a generic action inside a loop' {
            Invoke-Loom -Template '{{ ["a", "z"] | foreach(var:s | contains(each:value)) | join(",") }}' -Variables @{ s = 'abc' } | Should-BeString -CaseSensitive 'True,False'
            Invoke-Loom -Template '{{ [0, 2] | foreach(var:s | get(each:value)) | join(",") }}' -Variables @{ s = 'abc' } | Should-BeString -CaseSensitive 'a,c'
        }

        It 'evaluates the arguments of a generic action once' {
            $context = New-LoomContext -Variables @{ calls = 0 } | Register-LoomNamespace -Namespace 'custom'
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'tick' -Type Property -ScriptBlock {
                $Loom.Context.Variables.calls++
                'b'
            } -NoPassThru

            Invoke-Loom -Template '{{ "abc" | contains(custom:tick) }}:{{ var:calls }}' -Context $context | Should-BeString -CaseSensitive 'True:1'
        }

        It 'throws for arguments to an action that takes none: <Template>' -ForEach @(
            @{ Template = '{{ "a" | upper("x") }}'; Action = 'loom:upper' }
            @{ Template = '{{ "a" | string:upper("x") }}'; Action = 'string:upper' }
            @{ Template = '{{ 1 | is:int(2) }}'; Action = 'is:int' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "The '$($Action)' action requires no arguments, but got 1."
        }

        It 'throws when default has no argument, even for a value' {
            { Invoke-Loom -Template '{{ "a" | default }}' } | Should-Throw -ExceptionMessage "The 'loom:default' action requires exactly 1 argument, but got 0."
        }

        It 'throws for an argument of the wrong type: <Template>' -ForEach @(
            @{ Template = '{{ int:random("5") }}'; Action = 'int:random'; Expected = '`[int`]'; Actual = 'string' }
            @{ Template = '{{ "x" | str:wrap(1) }}'; Action = 'string:wrap'; Expected = '`[string`]'; Actual = 'int' }
            @{ Template = '{{ "x" | str:append(true) }}'; Action = 'string:append'; Expected = '`[string`]'; Actual = 'bool' }
            @{ Template = '{{ "x" | str:prepend(1.5) }}'; Action = 'string:prepend'; Expected = '`[string`]'; Actual = 'double' }
            @{ Template = '{{ 1.5 | double:round("1") }}'; Action = 'double:round'; Expected = '`[int`]'; Actual = 'string' }
            @{ Template = '{{ 1.5 | double:add("1") }}'; Action = 'double:add'; Expected = '`[double`] or `[int`]'; Actual = 'string' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "The '$($Action)' action argument 1 must be $($Expected), but got ``[$($Actual)``]."
        }

        It 'throws for a null argument: <Template>' -ForEach @(
            @{ Template = '{{ "x" | str:append(null) }}'; Action = 'string:append' }
            @{ Template = '{{ "x" | contains(null) }}'; Action = 'string:contains' }
            @{ Template = '{{ 1 | int:add(null) }}'; Action = 'int:add' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "The '$($Action)' action argument 1 can't be null."
        }

        It 'accepts null where an action allows it' {
            Invoke-Loom -Template '{{ null | eq(null) }}|{{ var:x | contains(null) }}' -Variables @{ x = @('a', $null) } | Should-BeString -CaseSensitive 'True|True'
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
            { Invoke-Loom -Template '{{ "yes" | ternary("a", "b") }}' } | Should-Throw -ExceptionMessage "The 'loom:ternary' action value must be ``[bool``], but got ``[string``]."
        }

        It 'does not treat a string as an array' {
            { Invoke-Loom -Template '{{ "abc" | array:length }}' } | Should-Throw -ExceptionMessage "The 'array:length' action value must be ``[array``], but got ``[string``]."
        }

        It 'accepts an int for a double argument' {
            Invoke-Loom -Template '{{ 1.5 | double:add(1) }}|{{ double:range(1, 3) | join(",") }}' | Should-BeString -CaseSensitive '2.5|1,2,3'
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
            Invoke-Loom -Template '{{ var:env | switch(<list: ["a"]>) | is:array }}' -Variables @{ env = 'list' } | Should-BeString -CaseSensitive 'True'
            Invoke-Loom -Template '{{ var:env | switch(<n: 2>) | int:add(1) }}' -Variables @{ env = 'n' } | Should-BeString -CaseSensitive '3'
        }

        It 'uses the loop values in a case' {
            Invoke-Loom -Template '{{ ["a", "b", "c"] | foreach(each:value | switch(<a: "first", b: each:index | as:string>, "?")) | join(",") }}' | Should-BeString -CaseSensitive 'first,1,?'
        }

        It 'works without a pipe' {
            Invoke-Loom -Template '{{ switch(var:env, <dev: "D">, "x") }}' -Variables @{ env = 'dev' } | Should-BeString -CaseSensitive 'D'
        }

        It 'uses a dictionary from a variable' {
            Invoke-Loom -Template '{{ var:env | switch(var:cases, "none") }}' -Variables @{ env = 'B'; cases = @{ a = 1; b = 2 } } | Should-BeString -CaseSensitive '2'
            Invoke-Loom -Template '{{ var:env | switch(var:cases, "none") }}' -Variables @{ env = 'z'; cases = @{ a = 1 } } | Should-BeString -CaseSensitive 'none'
        }

        It 'throws when no case matches and there is no default' {
            { Invoke-Loom -Template '{{ var:env | switch(<dev: 1>) }}' -Variables @{ env = 'qa' } } | Should-Throw -ExceptionMessage "The 'loom:switch' action has no case for 'qa', and no default."
            { Invoke-Loom -Template '{{ null | switch(<dev: 1>) }}' } | Should-Throw -ExceptionMessage "The 'loom:switch' action has no case for a null value, and no default."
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
            { Invoke-Loom -Template '{{ 1 | switch(<"1": "one">) }}' } | Should-Throw -ExceptionMessage "The 'loom:switch' action value must be ``[string``], but got ``[int``]."
        }

        It 'throws for cases that are not a dictionary' {
            { Invoke-Loom -Template '{{ "a" | switch("nope") }}' } | Should-Throw -ExceptionMessage "The 'loom:switch' action argument 1 must be ``[dict``], but got ``[string``]."
        }

        It 'throws for a duplicate case' {
            { Invoke-Loom -Template '{{ "a" | switch(<a: 1, A: 2>) }}' } | Should-Throw -ExceptionMessage "Dictionary item 2 has a duplicate key: 'A'."
        }

        It 'throws for no or too many arguments' {
            { Invoke-Loom -Template '{{ "a" | switch }}' } | Should-Throw -ExceptionMessage "The 'loom:switch' action requires 1 to 2 arguments, but got 0."
            { Invoke-Loom -Template '{{ "a" | switch(<a: 1>, 2, 3) }}' } | Should-Throw -ExceptionMessage "The 'loom:switch' action requires 1 to 2 arguments, but got 3."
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
            { Invoke-Loom -Template '{{ throw(1) }}' } | Should-Throw -ExceptionMessage "The 'loom:throw' action argument 1 must be ``[string``], but got ``[int``]."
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
            { Invoke-Loom -Template '{{ "yes" | assert("x") }}' } | Should-Throw -ExceptionMessage "The 'loom:assert' action value must be ``[bool``], but got ``[string``]."
        }

        It 'throws for an assert without a message' {
            { Invoke-Loom -Template '{{ true | assert }}' } | Should-Throw -ExceptionMessage "The 'loom:assert' action requires exactly 1 argument, but got 0."
        }

        It 'can be denied with the access rules' {
            $context = New-LoomContext | Deny-LoomAction -Namespace 'loom' -Name 'throw' -PassThru
            { Invoke-Loom -Template '{{ throw("x") }}' -Context $context } | Should-Throw -ExceptionMessage "Access to 'loom:throw' is not allowed."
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
            @{ Name = 'null'; Value = 'null'; Type = 'null' }
        ) {
            { Invoke-Loom -Template "{{ @foreach $Value }}x{{ @end }}" } | Should-Throw -ExceptionMessage "The '@foreach' statement on line 1 must loop over an ``[array``], but got ``[$Type``]."
        }

        It 'throws when the <_> action is given a value that is not an array' -ForEach @('foreach', 'where') {
            { Invoke-Loom -Template "{{ 'abc' | $($_)(true) }}" } | Should-Throw -ExceptionMessage "The 'loom:$($_)' action value must be ``[array``], but got ``[string``]."
            { Invoke-Loom -Template "{{ null | $($_)(true) }}" } | Should-Throw -ExceptionMessage "The 'loom:$($_)' action value*"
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
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "The '@$Keyword' condition on line 1 must be ``[bool``], but got ``[*``]."
        }

        It 'only evaluates the branch that matches' {
            Invoke-Loom -Template '{{ @if true }}a{{ @elseif loom:throw("no") }}b{{ @else }}{{ loom:throw("no") }}{{ @end }}' | Should-BeString -CaseSensitive 'a'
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
            Invoke-Loom -Template '{{ [1, 2] | foreach(each:value | int:add(1)) | join(",") }}' | Should-BeString -CaseSensitive '2,3'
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
            Mock -CommandName Out-File -ModuleName Loom -RemoveParameterType 'Encoding' -MockWith {}
            { Invoke-Loom -Template '{{ "x" }}{{ @end }}' -OutFile 'out.txt' } | Should-Throw -ExceptionMessage "The '@end' statement on line 1 has no block to end."
            Should-Invoke -CommandName Out-File -ModuleName Loom -Times 0 -Exactly
        }

        It 'throws for <Name>' -ForEach @(
            @{ Name = 'an @end with no block'; Template = "a`n{{ @end }}"; Message = "The '@end' statement on line 2 has no block to end." }
            @{ Name = 'an @else outside @if'; Template = '{{ @foreach [1] }}{{ @else }}{{ @end }}'; Message = "The '@else' statement on line 1 isn't inside an '@if' block." }
            @{ Name = 'an @elseif outside @if'; Template = '{{ @elseif true }}'; Message = "The '@elseif' statement on line 1 isn't inside an '@if' block." }
            @{ Name = 'a second @else'; Template = "{{ @if true }}`n{{ @else }}`n{{ @else }}`n{{ @end }}"; Message = "The '@if' block on line 1 has more than one '@else' (line 3)." }
            @{ Name = 'an @elseif after @else'; Template = "{{ @if true }}{{ @else }}`n{{ @elseif true }}{{ @end }}"; Message = "The '@elseif' statement on line 2 comes after the '@else' of the '@if' block on line 1." }
            @{ Name = 'a block with no @end'; Template = "a`n`n{{ @while false }}"; Message = "The '@while' block on line 3 has no '@end'." }
            @{ Name = 'an unknown statement'; Template = '{{ @for [1] }}'; Message = "Unknown statement '@for' on line 1. Statements are @foreach, @while, @if, @elseif, @else and @end." }
            @{ Name = 'an @if with no condition'; Template = '{{ @if }}{{ @end }}'; Message = "The '@if' statement on line 1 needs a condition." }
            @{ Name = 'an @foreach with no value'; Template = '{{ @foreach }}{{ @end }}'; Message = "The '@foreach' statement on line 1 needs a value to loop over." }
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

    Context 'MaxIterations' {
        It 'allows loops within the default limit' {
            Invoke-Loom -Template '{{ @foreach int:range(500) }}{{ @end }}{{ int:range(500) | foreach(each:value) | length }}' | Should-BeString -CaseSensitive '500'
        }

        It 'throws for a @while that never ends' {
            { Invoke-Loom -Template '{{ @while true }}{{ @end }}' -MaxIterations 50 } | Should-Throw -ExceptionMessage 'The template ran more than 50 loop iterations (MaxIterations).'
        }

        It 'counts every pass of nested loops against one budget' {
            $template = '{{ @foreach [1, 2, 3] }}{{ @foreach [1, 2, 3] }}x{{ @end }}{{ @end }}'
            Invoke-Loom -Template $template -MaxIterations 12 | Should-BeString -CaseSensitive 'xxxxxxxxx'
            { Invoke-Loom -Template $template -MaxIterations 11 } | Should-Throw -ExceptionMessage 'The template ran more than 11 loop iterations (MaxIterations).'
        }

        It 'counts the passes of the <_> action' -ForEach @('foreach', 'where') {
            Invoke-Loom -Template "{{ [1, 2, 3] | $($_)(true) | length }}" -MaxIterations 3 | Should-BeString -CaseSensitive '3'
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
            Invoke-Loom -Template '{{ @foreach [1, 2, 3] }}x{{ @end }}{{ [1, 2] | foreach(each:value) | length }}' -Context $context | Should-BeString -CaseSensitive 'xxx2'
        }

        It 'throws for a limit less than 1' {
            { Invoke-Loom -Template 'x' -MaxIterations 0 } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
        }
    }

    Context 'Errors' {
        It 'throws for an empty pipeline stage: <Template>' -ForEach @(
            @{ Template = '{{ "a" || upper }}'; Expression = '"a" || upper' }
            @{ Template = '{{ "a" | }}'; Expression = '"a" |' }
            @{ Template = '{{ | upper }}'; Expression = '| upper' }
            @{ Template = '{{ | }}'; Expression = '|' }
            @{ Template = '{{ "a" | str:append(lower("b") |) }}'; Expression = 'lower("b") |' }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "The expression has an empty pipeline stage: '$($Expression)'"
        }

        It 'does not treat || inside a string as an empty pipeline stage' {
            Invoke-Loom -Template '{{ "a||b" | upper }}' | Should-BeString -CaseSensitive 'A||B'
        }

        It 'throws for an unquoted string: <Template>' -ForEach @(
            @{ Template = '{{ hello world }}'; Expression = 'hello world' }
            @{ Template = '{{ var:user.name }}'; Expression = 'var:user.name' }
            @{ Template = '{{ env:MY-VAR }}'; Expression = 'env:MY-VAR' }
            @{ Template = '{{ upper( }}'; Expression = 'upper(' }
            @{ Template = '{{ .5 }}'; Expression = '.5' }
            @{ Template = '{{ +1 }}'; Expression = '+1' }
            @{ Template = '{{ "x" | join(-) }}'; Expression = '-' }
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
            @{ Template = '{{ ["a""b", ''c''''d''] | join("|") }}'; Expected = 'a"b|c''d' }
            @{ Template = '{{ "x" | string:append("""; |,") }}'; Expected = 'x"; |,' }
            @{ Template = '{{ <"say ""hi""": 1> | dict:keys | join }}'; Expected = 'say "hi"' }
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
            { Invoke-Loom -Template '{{ nope }}' } | Should-Throw -ExceptionMessage "Unknown action: 'loom:nope'"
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
                return "{{ $(('upper(' * $Depth) + '"a"' + (')' * $Depth)) }}"
            }
        }

        It 'allows expressions nested 10 deep by default' {
            Invoke-Loom -Template (Get-NestedTemplate 10) | Should-BeString -CaseSensitive 'A'
        }

        It 'throws for expressions nested deeper than 10 by default' {
            { Invoke-Loom -Template (Get-NestedTemplate 11) } | Should-Throw -ExceptionMessage 'The expression exceeds the maximum nesting depth of 10.'
        }

        It 'respects -Depth' {
            Invoke-Loom -Template '{{ upper("a") }}' -Depth 1 | Should-BeString -CaseSensitive 'A'
            { Invoke-Loom -Template '{{ upper(lower("a")) }}' -Depth 1 } | Should-Throw -ExceptionMessage 'The expression exceeds the maximum nesting depth of 1.'
        }

        It 'allows deeper expressions with a higher -Depth' {
            Invoke-Loom -Template (Get-NestedTemplate 15) -Depth 15 | Should-BeString -CaseSensitive 'A'
        }

        It 'counts the deepest argument, not the number of arguments' {
            Invoke-Loom -Template '{{ coalesce(null, upper("a"), lower("B")) }}' -Depth 2 | Should-BeString -CaseSensitive 'A'
        }

        It 'counts nesting inside later arguments' {
            { Invoke-Loom -Template '{{ coalesce(null, upper(lower("a"))) }}' -Depth 2 } | Should-Throw -ExceptionMessage 'The expression exceeds the maximum nesting depth of 2.'
        }

        It 'does not count pipeline stages' {
            Invoke-Loom -Template '{{ "a" | upper | lower | upper | lower | upper }}' -Depth 1 | Should-BeString -CaseSensitive 'A'
        }

        It 'does not count brackets inside string literals' {
            Invoke-Loom -Template '{{ upper("((((a))))") }}' -Depth 1 | Should-BeString -CaseSensitive '((((A))))'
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
            Invoke-Loom -Template '{{ "John" | matches("^J\w+") }}' | Should-BeString -CaseSensitive 'True'
            Invoke-Loom -Template '{{ var:x | matches("^c") }}' -Variables @{ x = @('a', 'cat') } | Should-BeString -CaseSensitive 'True'
        }

        It 'throws when string:matches exceeds the default timeout' {
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            { Invoke-Loom -Template '{{ var:x | matches(var:p) }}' -Variables @{ x = $slowValue; p = $slowPattern } } | Should-Throw -ExceptionMessage "The 'string:matches' action timed out after 1000ms."
            $watch.Elapsed.TotalSeconds | Should-BeLessThan 5
        }

        It 'respects -RegexTimeout' {
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            { Invoke-Loom -Template '{{ var:x | matches(var:p) }}' -Variables @{ x = $slowValue; p = $slowPattern } -RegexTimeout 100 } | Should-Throw -ExceptionMessage "The 'string:matches' action timed out after 100ms."
            $watch.Elapsed.TotalSeconds | Should-BeLessThan 3
        }

        It 'throws when array:matches exceeds the timeout' {
            { Invoke-Loom -Template '{{ var:x | matches(var:p) }}' -Variables @{ x = @('b', $slowValue); p = $slowPattern } -RegexTimeout 100 } | Should-Throw -ExceptionMessage "The 'array:matches' action timed out after 100ms."
        }

        It 'applies one timeout across all items of array:matches' {
            # each item takes well under 200ms alone, but all 50 together take far longer, so only a shared timeout throws
            $items = @(1..50 | ForEach-Object { ('a' * 18) + '!' })
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            { Invoke-Loom -Template '{{ var:x | matches(var:p) }}' -Variables @{ x = $items; p = $slowPattern } -RegexTimeout 200 } | Should-Throw -ExceptionMessage "The 'array:matches' action timed out after 200ms."
            $watch.Elapsed.TotalSeconds | Should-BeLessThan 3
        }

        It 'does not take a timeout argument' {
            { Invoke-Loom -Template '{{ "a" | matches("a", 100) }}' } | Should-Throw -ExceptionMessage "The 'loom:matches' action requires exactly 1 argument, but got 2."
            { Invoke-Loom -Template '{{ "a" | string:matches("a", 100) }}' } | Should-Throw -ExceptionMessage "The 'string:matches' action requires exactly 1 argument, but got 2."
        }

        It 'throws for an invalid pattern' {
            { Invoke-Loom -Template '{{ "abc" | matches("[") }}' } | Should-Throw -ExceptionMessage "The 'string:matches' action pattern is not a valid regex: *"
            { Invoke-Loom -Template '{{ var:x | matches("(") }}' -Variables @{ x = @('a') } } | Should-Throw -ExceptionMessage "The 'array:matches' action pattern is not a valid regex: *"
        }

        It 'throws for a timeout less than 1' {
            { Invoke-Loom -Template 'x' -RegexTimeout 0 } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
        }
    }

    Context 'Size limits' {
        It 'allows strings up to the default limit of 500000 characters' -ForEach @(
            @{ Name = 'string:repeat'; Template = '{{ "ab" | string:repeat(250000) | length }}' }
            @{ Name = 'string:indent'; Template = '{{ "a" | string:indent(499999) | length }}' }
            @{ Name = 'string:random'; Template = '{{ string:random(500000) | length }}' }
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
            @{ Name = 'int:range'; Template = '{{ int:range(5000) | length }}' }
            @{ Name = 'double:range'; Template = '{{ double:range(5000) | length }}' }
            @{ Name = 'int:range'; Template = '{{ int:range(-2499, 2500) | length }}' }
        ) {
            Invoke-Loom -Template $Template | Should-BeString -CaseSensitive '5000'
        }

        It 'throws for ranges over the default limit for <Name>' -ForEach @(
            @{ Name = 'int:range'; Template = '{{ int:range(5001) }}'; Size = 5001 }
            @{ Name = 'double:range'; Template = '{{ double:range(5001) }}'; Size = 5001 }
            @{ Name = 'int:range'; Template = '{{ int:range(-2500, 2500) }}'; Size = 5001 }
        ) {
            { Invoke-Loom -Template $Template } | Should-Throw -ExceptionMessage "The '$($Name)' action result would be $($Size) items, over the limit of 5000."
        }

        It 'counts double:range items after rounding, like the range operator' {
            Invoke-Loom -Template '{{ double:range(0.5, 2.5) | join(",") }}' -MaxRangeSize 3 | Should-BeString -CaseSensitive '0,1,2'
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
            Invoke-Loom -Template '{{ int:range(3) | join(",") }}' -MaxRangeSize 3 | Should-BeString -CaseSensitive '1,2,3'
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
            Invoke-Loom -Template '{{ "ab" | string:repeat(0) | length }}' | Should-BeString -CaseSensitive '0'
        }

        It 'returns the value unchanged from string:indent(0)' {
            Invoke-Loom -Template '{{ "ab" | string:indent(0) }}' | Should-BeString -CaseSensitive 'ab'
        }

        It 'returns an empty string from string:random(0)' {
            Invoke-Loom -Template '{{ string:random(0) | length }}' | Should-BeString -CaseSensitive '0'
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
            $context = New-LoomContext | Register-LoomNamespace -Namespace 'greet'
            $context | Register-LoomAction -Namespace 'greet' -Name 'hello' -Type Filter -ScriptBlock { "Hello, $($Loom.Value)!" } -NoPassThru
            Invoke-Loom -Template '{{ var:name | greet:hello }}' -Context $context -Variables @{ name = 'John' } | Should-BeString -CaseSensitive 'Hello, John!'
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

        It 'uses -DefaultNamespace over a supplied context that uses loom, without changing the context' {
            $context = New-LoomContext
            Invoke-Loom -Template '{{ random(5) | length }}' -Context $context -DefaultNamespace 'string' | Should-BeString -CaseSensitive '5'
            $context.Defaults.Namespace | Should-BeString -CaseSensitive 'loom'
        }

        It 'keeps the default namespace of a supplied context for later calls' {
            $context = New-LoomContext -DefaultNamespace 'string'
            Invoke-Loom -Template '{{ add(1, 2) }}' -Context $context -DefaultNamespace 'int' | Out-Null
            Invoke-Loom -Template '{{ random(5) | length }}' -Context $context | Should-BeString -CaseSensitive '5'
        }

        It 'uses the depth of a supplied context' {
            $context = New-LoomContext -Depth 1
            Invoke-Loom -Template '{{ upper("a") }}' -Context $context | Should-BeString -CaseSensitive 'A'
            { Invoke-Loom -Template '{{ upper(lower("a")) }}' -Context $context } | Should-Throw -ExceptionMessage 'The expression exceeds the maximum nesting depth of 1.'
        }

        It 'uses -Depth over the depth of a supplied context, without changing the context' {
            $context = New-LoomContext -Depth 1
            Invoke-Loom -Template '{{ upper(lower("a")) }}' -Context $context -Depth 2 | Should-BeString -CaseSensitive 'A'
            $context.Defaults.Depth | Should-Be 1
        }

        It 'uses the regex timeout of a supplied context' {
            $context = New-LoomContext -RegexTimeout 100
            { Invoke-Loom -Template '{{ var:x | matches("^(a+)+$") }}' -Context $context -Variables @{ x = ('a' * 30) + '!' } } | Should-Throw -ExceptionMessage "The 'string:matches' action timed out after 100ms."
        }

        It 'uses -RegexTimeout over the regex timeout of a supplied context, without changing the context' {
            $context = New-LoomContext -RegexTimeout 5000
            { Invoke-Loom -Template '{{ var:x | matches("^(a+)+$") }}' -Context $context -Variables @{ x = ('a' * 30) + '!' } -RegexTimeout 100 } | Should-Throw -ExceptionMessage "The 'string:matches' action timed out after 100ms."
            $context.Defaults.RegexTimeout | Should-Be 5000
        }

        It 'uses a regex timeout of 1000ms for a supplied context without one' {
            $context = New-LoomContext
            $context.Defaults.Remove('RegexTimeout')
            { Invoke-Loom -Template '{{ var:x | matches("^(a+)+$") }}' -Context $context -Variables @{ x = ('a' * 30) + '!' } } | Should-Throw -ExceptionMessage "The 'string:matches' action timed out after 1000ms."
        }

        It 'uses the size limits of a supplied context' {
            $context = New-LoomContext -MaxStringLength 4 -MaxRangeSize 2
            { Invoke-Loom -Template '{{ "ab" | string:repeat(3) }}' -Context $context } | Should-Throw -ExceptionMessage "The 'string:repeat' action result would be 6 characters, over the limit of 4."
            { Invoke-Loom -Template '{{ int:range(3) }}' -Context $context } | Should-Throw -ExceptionMessage "The 'int:range' action result would be 3 items, over the limit of 2."
        }

        It 'uses -MaxStringLength and -MaxRangeSize over a supplied context, without changing the context' {
            $context = New-LoomContext -MaxStringLength 4 -MaxRangeSize 2
            Invoke-Loom -Template '{{ "ab" | string:repeat(3) }}' -Context $context -MaxStringLength 6 | Should-BeString -CaseSensitive 'ababab'
            Invoke-Loom -Template '{{ int:range(3) | join(",") }}' -Context $context -MaxRangeSize 3 | Should-BeString -CaseSensitive '1,2,3'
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
            Invoke-Loom -Template "{{ $(('upper(' * 10) + '"a"' + (')' * 10)) }}" -Context $context | Should-BeString -CaseSensitive 'A'
            { Invoke-Loom -Template "{{ $(('upper(' * 11) + '"a"' + (')' * 11)) }}" -Context $context } | Should-Throw -ExceptionMessage 'The expression exceeds the maximum nesting depth of 10.'
        }
    }

    Context 'OutFile' {
        BeforeAll {
            # in PowerShell 7, the mock loses the attribute that converts 'UTF8' to an [Encoding], so the type is removed
            Mock -ModuleName Loom -CommandName Out-File -MockWith {} -RemoveParameterType 'Encoding'
            $outFile = Join-Path $TestDrive 'output.txt'
        }

        It 'writes the output to the file instead of returning it' {
            $result = Invoke-Loom -Template 'Hi {{ var:name }}' -Variables @{ name = 'John' } -OutFile $outFile

            $result | Should-BeNull
            Should-Invoke -CommandName Out-File -ModuleName Loom -Times 1 -Exactly -ParameterFilter {
                ($FilePath -eq $outFile) -and ($InputObject -ceq 'Hi John')
            }
        }

        It 'writes UTF-8 without a trailing newline, replacing any existing file' {
            Invoke-Loom -Template 'x' -OutFile $outFile

            Should-Invoke -CommandName Out-File -ModuleName Loom -Times 1 -Exactly -ParameterFilter {
                ($Encoding -match 'UTF8|UTF-8') -and $NoNewline -and $Force
            }
        }

        It 'writes the output of a -Path template to the file' {
            $expected = Get-Content -Path (Join-Path $fixtures 'expected.txt') -Raw
            Invoke-Loom -Path (Join-Path $fixtures 'template.txt') -Variables @{ name = 'John'; items = @('a', 'b', 'c') } -OutFile $outFile

            Should-Invoke -CommandName Out-File -ModuleName Loom -Times 1 -Exactly -ParameterFilter {
                ($FilePath -eq $outFile) -and ($InputObject -ceq $expected)
            }
        }

        It "doesn't write the file when the template throws" {
            { Invoke-Loom -Template 'a{{ throw("stop") }}b' -OutFile $outFile } | Should-Throw -ExceptionMessage 'stop'
            Should-Invoke -CommandName Out-File -ModuleName Loom -Times 0 -Exactly
        }

        It 'does not write to the file when -OutFile is not supplied' {
            Invoke-Loom -Template 'x' | Out-Null
            Should-NotInvoke -CommandName Out-File -ModuleName Loom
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
        $context.Actions | Should-HaveType ([hashtable])
        $context.Aliases | Should-HaveType ([hashtable])
        $context.Defaults.Namespace | Should-BeString -CaseSensitive 'loom'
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

    It 'registers the inbuilt <_> namespace' -ForEach @('loom', 'var', 'env', 'each', 'string', 'int', 'double', 'bool', 'array', 'dict', 'as', 'is') {
        (New-LoomContext).Actions.ContainsKey($_) | Should-BeTrue
    }

    It 'registers the inbuilt <Alias> alias for <Namespace>' -ForEach @(
        @{ Alias = 'l'; Namespace = 'loom' }
        @{ Alias = 'v'; Namespace = 'var' }
        @{ Alias = 'str'; Namespace = 'string' }
        @{ Alias = 'dbl'; Namespace = 'double' }
        @{ Alias = 'bl'; Namespace = 'bool' }
        @{ Alias = 'arr'; Namespace = 'array' }
        @{ Alias = 'dct'; Namespace = 'dict' }
    ) {
        (New-LoomContext).Aliases[$Alias] | Should-BeString -CaseSensitive $Namespace
    }

    It 'returns independent contexts' {
        $first = New-LoomContext
        $second = New-LoomContext
        $first | Register-LoomNamespace -Namespace 'custom' -NoPassThru

        $second.Actions.ContainsKey('custom') | Should-BeFalse
    }
}

Describe 'Register-LoomNamespace' {
    BeforeEach {
        $context = New-LoomContext
    }

    It 'adds an empty namespace' {
        Register-LoomNamespace -Context $context -Namespace 'custom' -NoPassThru

        $context.Actions['custom'] | Should-HaveType ([hashtable])
        $context.Actions['custom'].Count | Should-Be 0
    }

    It 'returns the context by default' {
        Register-LoomNamespace -Context $context -Namespace 'custom' | Should-BeSame $context
    }

    It 'returns nothing with -NoPassThru' {
        Register-LoomNamespace -Context $context -Namespace 'custom' -NoPassThru | Should-BeNull
    }

    It 'accepts the context from the pipeline' {
        $context | Register-LoomNamespace -Namespace 'custom' -NoPassThru
        $context.Actions.ContainsKey('custom') | Should-BeTrue
    }

    It 'adds an alias for the namespace' {
        Register-LoomNamespace -Context $context -Namespace 'custom' -Alias 'cst' -NoPassThru
        $context.Aliases['cst'] | Should-BeString -CaseSensitive 'custom'
    }

    It 'throws when the namespace already exists' {
        { Register-LoomNamespace -Context $context -Namespace 'string' } | Should-Throw -ExceptionMessage "Namespace 'string' already exists."
    }

    It 'throws when the alias already exists' {
        { Register-LoomNamespace -Context $context -Namespace 'custom' -Alias 'str' } | Should-Throw -ExceptionMessage "Alias 'str' already exists."
    }

    It 'does not add the namespace when the alias already exists' {
        { Register-LoomNamespace -Context $context -Namespace 'custom' -Alias 'str' } | Should-Throw
        $context.Actions.ContainsKey('custom') | Should-BeFalse
        $context.Aliases['str'] | Should-BeString -CaseSensitive 'string'
    }

    It 'does not change the aliases when the namespace already exists' {
        { Register-LoomNamespace -Context $context -Namespace 'string' -Alias 'new' } | Should-Throw
        $context.Aliases.ContainsKey('new') | Should-BeFalse
    }

    It 'can register the namespace after a failed attempt' {
        { Register-LoomNamespace -Context $context -Namespace 'custom' -Alias 'str' } | Should-Throw
        Register-LoomNamespace -Context $context -Namespace 'custom' -Alias 'cst' -NoPassThru
        $context.Aliases['cst'] | Should-BeString -CaseSensitive 'custom'
    }
}

Describe 'Register-LoomAction' {
    BeforeEach {
        $context = New-LoomContext | Register-LoomNamespace -Namespace 'custom' -Alias 'cst'
    }

    Context 'Registration' {
        It 'adds a named action with its settings' {
            $sb = { 'x' }
            $argumentType = New-LoomArgumentType -Type ([int])
            $valueType = New-LoomArgumentType -Type ([string])
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Filter -ValueType $valueType -MinArguments 1 -MaxArguments 2 -ArgumentType $argumentType -ScriptBlock $sb -NoPassThru

            $action = $context.Actions['custom']['thing']
            $action.Type | Should-BeString -CaseSensitive 'Filter'
            $action.ValueType | Should-BeSame $valueType
            $action.MinArguments | Should-Be 1
            $action.MaxArguments | Should-Be 2
            $action.ArgumentType.Length | Should-Be 1
            $action.ArgumentType[0] | Should-BeSame $argumentType
            $action.ScriptBlock | Should-BeSame $sb
        }

        It 'takes no arguments by default' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Filter -ScriptBlock { 'x' } -NoPassThru

            $action = $context.Actions['custom']['thing']
            $action.MinArguments | Should-Be 0
            $action.MaxArguments | Should-Be 0
            $action.ArgumentType.Length | Should-Be 0
        }

        It 'adds a wildcard action when no name is supplied' {
            Register-LoomAction -Context $context -Namespace 'custom' -Type Property -ScriptBlock { 'x' } -NoPassThru
            $context.Actions['custom'].ContainsKey('*') | Should-BeTrue
        }

        It 'replaces an existing action with the same name' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Property -ScriptBlock { 'old' } -NoPassThru
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Property -ScriptBlock { 'new' } -NoPassThru

            Invoke-Loom -Template '{{ custom:thing }}' -Context $context | Should-BeString -CaseSensitive 'new'
        }

        It 'returns the context by default' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Property -ScriptBlock { 'x' } | Should-BeSame $context
        }

        It 'returns nothing with -NoPassThru' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Property -ScriptBlock { 'x' } -NoPassThru | Should-BeNull
        }

        It 'accepts the context from the pipeline' {
            $context | Register-LoomAction -Namespace 'custom' -Name 'thing' -Type Property -ScriptBlock { 'x' } -NoPassThru
            $context.Actions['custom'].ContainsKey('thing') | Should-BeTrue
        }
    }

    Context 'Validation' {
        It 'throws when the namespace does not exist' {
            { Register-LoomAction -Context $context -Namespace 'missing' -Name 'thing' -Type Property -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage "Namespace 'missing' does not exist.*"
        }

        It 'throws for an unknown type' {
            { Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type 'Nope' -ScriptBlock { 'x' } } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
        }

        It 'throws when ValueType is supplied for a <_> action' -ForEach @('Property', 'Function') {
            { Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type $_ -ValueType (New-LoomArgumentType -Type ([string])) -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'ValueType can only be specified for Filter type actions.'
        }

        It 'throws for a ValueType not created with New-LoomArgumentType' {
            { Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Filter -ValueType @{ Type = [string] } -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'ValueType was not created with New-LoomArgumentType.'
        }

        It 'throws for a lazy ValueType' {
            { Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Filter -ValueType (New-LoomArgumentType -Lazy) -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'ValueType cannot be lazy, as the value is always evaluated.'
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

            { Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Property @Splat -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'Property type actions cannot take arguments*'
        }

        It 'throws for a negative <_>' -ForEach @('MinArguments', 'MaxArguments') {
            $splat = @{ $_ = -1 }
            { Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Filter @splat -ScriptBlock { 'x' } } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'
        }

        It 'throws when MinArguments is more than MaxArguments' {
            { Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Filter -MinArguments 2 -MaxArguments 1 -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'MinArguments (2) cannot be more than MaxArguments (1).'
        }

        It 'throws when there are more ArgumentType entries than MaxArguments' {
            { Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Filter -ArgumentType (New-LoomArgumentType) -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'There are more ArgumentType entries (1) than MaxArguments (0).'
        }

        It 'throws for an ArgumentType entry not created with New-LoomArgumentType' {
            { Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Filter -MaxArguments 1 -ArgumentType @{ Type = [int] } -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'ArgumentType entry 1 was not created with New-LoomArgumentType.'
        }

        It 'throws when an argument without a default comes after one with a default' {
            $types = @((New-LoomArgumentType -Default 'a'), (New-LoomArgumentType))
            { Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Filter -MaxArguments 2 -ArgumentType $types -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'ArgumentType entry 2 has no default, but comes after entry 1, which has one.*'
        }

        It 'throws when MinArguments means a default would never be used' {
            { Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Default 'a') -ScriptBlock { 'x' } } | Should-Throw -ExceptionMessage 'MinArguments (1) means argument 1 is always supplied, so its default would never be used.'
        }
    }

    Context 'Invoking registered actions' {
        It 'invokes a Property action' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'answer' -Type Property -ScriptBlock { 42 } -NoPassThru
            Invoke-Loom -Template '{{ custom:answer }}' -Context $context | Should-BeString -CaseSensitive '42'
        }

        It 'invokes an action through the namespace alias' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'answer' -Type Property -ScriptBlock { 42 } -NoPassThru
            Invoke-Loom -Template '{{ cst:answer }}' -Context $context | Should-BeString -CaseSensitive '42'
        }

        It 'passes the requested name to a wildcard action as $Loom.Name' {
            Register-LoomAction -Context $context -Namespace 'custom' -Type Property -ScriptBlock { "name=$($Loom.Name)" } -NoPassThru
            Invoke-Loom -Template '{{ custom:anything }}' -Context $context | Should-BeString -CaseSensitive 'name=anything'
        }

        It 'passes the piped value to a Filter action as $Loom.Value' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'shout' -Type Filter -ScriptBlock { "$($Loom.Value)!" } -NoPassThru
            Invoke-Loom -Template '{{ "hi" | custom:shout }}' -Context $context | Should-BeString -CaseSensitive 'hi!'
        }

        It 'uses the first argument as the value of a Filter action that is not piped' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'shout' -Type Filter -ScriptBlock { "$($Loom.Value)!$($Loom.Arguments.Count)" } -NoPassThru
            Invoke-Loom -Template '{{ custom:shout("hi") }}' -Context $context | Should-BeString -CaseSensitive 'hi!0'
        }

        It 'passes evaluated arguments' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'greet' -Type Filter -MinArguments 1 -MaxArguments 1 -ScriptBlock {
                "$($Loom.Arguments[0]), $($Loom.Value)!"
            } -NoPassThru
            Invoke-Loom -Template '{{ var:name | custom:greet(var:greeting | upper) }}' -Context $context -Variables @{ name = 'John'; greeting = 'hi' } | Should-BeString -CaseSensitive 'HI, John!'
        }

        It 'passes a piped value to a Function action as its first argument' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'sum' -Type Function -MaxArguments ([int]::MaxValue) -ArgumentType (New-LoomArgumentType -Type ([int])) -ScriptBlock {
                $total = 0
                foreach ($arg in $Loom.Arguments) {
                    $total += $arg
                }
                $total
            } -NoPassThru
            Invoke-Loom -Template '{{ 1 | custom:sum(2, 3) }}|{{ custom:sum(2, 3) }}|{{ custom:sum }}' -Context $context | Should-BeString -CaseSensitive '6|5|0'
        }

        It 'passes the action name as $Loom.Action' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'name' -Type Filter -ScriptBlock { $Loom.Action } -NoPassThru
            Invoke-Loom -Template '{{ "x" | cst:name }}' -Context $context | Should-BeString -CaseSensitive 'custom:name'
        }

        It 'passes a collection argument as one argument' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'count' -Type Function -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([array])) -ScriptBlock {
                "$($Loom.Arguments.Count):$($Loom.Arguments[0].Count)"
            } -NoPassThru
            Invoke-Loom -Template '{{ custom:count([1, 2, 3]) }}|{{ custom:count(["a"]) }}' -Context $context | Should-BeString -CaseSensitive '1:3|1:1'
        }

        It 'throws for the wrong number of arguments: <Template>' -ForEach @(
            @{ Min = 0; Max = 0; Template = '{{ "x" | custom:thing(1) }}'; Message = "The 'custom:thing' action requires no arguments, but got 1." }
            @{ Min = 1; Max = 1; Template = '{{ "x" | custom:thing }}'; Message = "The 'custom:thing' action requires exactly 1 argument, but got 0." }
            @{ Min = 2; Max = 2; Template = '{{ "x" | custom:thing(1) }}'; Message = "The 'custom:thing' action requires exactly 2 arguments, but got 1." }
            @{ Min = 1; Max = [int]::MaxValue; Template = '{{ "x" | custom:thing }}'; Message = "The 'custom:thing' action requires at least 1 argument, but got 0." }
            @{ Min = 2; Max = [int]::MaxValue; Template = '{{ "x" | custom:thing(1) }}'; Message = "The 'custom:thing' action requires at least 2 arguments, but got 1." }
            @{ Min = 0; Max = 1; Template = '{{ "x" | custom:thing(1, 2) }}'; Message = "The 'custom:thing' action requires at most 1 argument, but got 2." }
            @{ Min = 0; Max = 2; Template = '{{ "x" | custom:thing(1, 2, 3) }}'; Message = "The 'custom:thing' action requires at most 2 arguments, but got 3." }
            @{ Min = 1; Max = 2; Template = '{{ "x" | custom:thing(1, 2, 3) }}'; Message = "The 'custom:thing' action requires 1 to 2 arguments, but got 3." }
        ) {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Filter -MinArguments $Min -MaxArguments $Max -ScriptBlock { 'x' } -NoPassThru
            { Invoke-Loom -Template $Template -Context $context } | Should-Throw -ExceptionMessage $Message
        }

        It 'checks the number of arguments before evaluating any' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Filter -ScriptBlock { 'x' } -NoPassThru
            { Invoke-Loom -Template '{{ "x" | custom:thing(nope:fail) }}' -Context $context } | Should-Throw -ExceptionMessage "The 'custom:thing' action requires no arguments, but got 1."
        }

        It 'throws for an argument of the wrong type' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Filter -MinArguments 2 -MaxArguments 2 -ArgumentType @(
                New-LoomArgumentType -Type ([string])
                New-LoomArgumentType -Type ([int])
            ) -ScriptBlock { 'x' } -NoPassThru
            { Invoke-Loom -Template '{{ "x" | custom:thing("a", "b") }}' -Context $context } | Should-Throw -ExceptionMessage "The 'custom:thing' action argument 2 must be ``[int``], but got ``[string``]."
        }

        It 'accepts any one of several types' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([int]), ([double])) -ScriptBlock { $Loom.Arguments[0] } -NoPassThru
            Invoke-Loom -Template '{{ "x" | custom:thing(1) }}|{{ "x" | custom:thing(1.5) }}' -Context $context | Should-BeString -CaseSensitive '1|1.5'
            { Invoke-Loom -Template '{{ "x" | custom:thing("1") }}' -Context $context } | Should-Throw -ExceptionMessage "The 'custom:thing' action argument 1 must be ``[int``] or ``[double``], but got ``[string``]."
        }

        It 'throws for a null argument, unless it allows null' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'strict' -Type Filter -MinArguments 1 -MaxArguments 1 -ScriptBlock { 'x' } -NoPassThru
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'loose' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -AllowNull) -ScriptBlock { $null -eq $Loom.Arguments[0] } -NoPassThru

            { Invoke-Loom -Template '{{ "x" | custom:strict(null) }}' -Context $context } | Should-Throw -ExceptionMessage "The 'custom:strict' action argument 1 can't be null."
            Invoke-Loom -Template '{{ "x" | custom:loose(null) }}' -Context $context | Should-BeString -CaseSensitive 'True'
        }

        It 'applies the last ArgumentType entry to any arguments after it' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'thing' -Type Filter -MaxArguments ([int]::MaxValue) -ArgumentType @(
                New-LoomArgumentType -Type ([string])
                New-LoomArgumentType -Type ([int])
            ) -ScriptBlock { $Loom.Arguments -join ',' } -NoPassThru

            Invoke-Loom -Template '{{ "x" | custom:thing("a", 1, 2, 3) }}' -Context $context | Should-BeString -CaseSensitive 'a,1,2,3'
            { Invoke-Loom -Template '{{ "x" | custom:thing("a", 1, 2, "b") }}' -Context $context } | Should-Throw -ExceptionMessage "The 'custom:thing' action argument 4 must be ``[int``], but got ``[string``]."
        }

        It 'adds the defaults of arguments that are not supplied' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'say' -Type Filter -MinArguments 1 -MaxArguments 3 -ArgumentType @(
                New-LoomArgumentType -Type ([string])
                New-LoomArgumentType -Type ([string]) -Default '!'
                New-LoomArgumentType -Type ([int]) -Default 1
            ) -ScriptBlock { "$($Loom.Arguments.Count):$($Loom.Arguments[0]), $($Loom.Value)$($Loom.Arguments[1] * $Loom.Arguments[2])" } -NoPassThru

            Invoke-Loom -Template '{{ "John" | custom:say("Hi") }}' -Context $context | Should-BeString -CaseSensitive '3:Hi, John!'
            Invoke-Loom -Template '{{ "John" | custom:say("Hi", "?") }}' -Context $context | Should-BeString -CaseSensitive '3:Hi, John?'
            Invoke-Loom -Template '{{ "John" | custom:say("Hi", "?", 3) }}' -Context $context | Should-BeString -CaseSensitive '3:Hi, John???'
        }

        It 'leaves lazy arguments unevaluated, for Invoke-LoomArgument' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'twice' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
                $Loom.Arguments[0].ContainsKey('Ast')
                $Loom.Metadata.Value = 'a'
                Invoke-LoomArgument -Loom $Loom -Index 0
                $Loom.Metadata.Value = 'b'
                Invoke-LoomArgument -Loom $Loom -Index 0
            } -NoPassThru

            Invoke-Loom -Template '{{ "x" | custom:twice(each:value | upper) | join(",") }}' -Context $context | Should-BeString -CaseSensitive 'True,A,B'
        }

        It 'does not evaluate a lazy argument that is not used' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'first' -Type Filter -MinArguments 2 -MaxArguments 2 -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
                Invoke-LoomArgument -Loom $Loom -Index 0
            } -NoPassThru

            Invoke-Loom -Template '{{ "x" | custom:first("a", nope:fail) }}' -Context $context | Should-BeString -CaseSensitive 'a'
        }

        It 'passes a piped value to a lazy first argument of a Function action' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'echo' -Type Function -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
                return , (Invoke-LoomArgument -Loom $Loom -Index 0)
            } -NoPassThru

            Invoke-Loom -Template '{{ [1, 2] | custom:echo | length }}' -Context $context | Should-BeString -CaseSensitive '2'
        }

        It 'throws when a Filter action is piped a value that is not its ValueType' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'shout' -Type Filter -ValueType (New-LoomArgumentType -Type ([string])) -ScriptBlock { "$($Loom.Value)!" } -NoPassThru
            { Invoke-Loom -Template '{{ 5 | custom:shout }}' -Context $context } | Should-Throw -ExceptionMessage "The 'custom:shout' action value must be ``[string``], but got ``[int``]."
            { Invoke-Loom -Template '{{ custom:shout(5) }}' -Context $context } | Should-Throw -ExceptionMessage "The 'custom:shout' action value must be ``[string``], but got ``[int``]."
        }

        It 'accepts a value of any one of several types' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'half' -Type Filter -ValueType (New-LoomArgumentType -Type ([int]), ([double])) -ScriptBlock { $Loom.Value / 2 } -NoPassThru
            Invoke-Loom -Template '{{ 5 | custom:half }}|{{ 5.0 | custom:half }}' -Context $context | Should-BeString -CaseSensitive '2.5|2.5'
            { Invoke-Loom -Template '{{ "5" | custom:half }}' -Context $context } | Should-Throw -ExceptionMessage "The 'custom:half' action value must be ``[int``] or ``[double``], but got ``[string``]."
        }

        It 'throws for a null value, unless it allows null' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'strict' -Type Filter -ValueType (New-LoomArgumentType -Type ([string])) -ScriptBlock { 'x' } -NoPassThru
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'loose' -Type Filter -ValueType (New-LoomArgumentType -Type ([string]) -AllowNull) -ScriptBlock { $null -eq $Loom.Value } -NoPassThru

            { Invoke-Loom -Template '{{ null | custom:strict }}' -Context $context } | Should-Throw -ExceptionMessage "The 'custom:strict' action value can't be null."
            Invoke-Loom -Template '{{ null | custom:loose }}' -Context $context | Should-BeString -CaseSensitive 'True'
        }

        It 'allows a null value without a ValueType' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'any' -Type Filter -ScriptBlock { $null -eq $Loom.Value } -NoPassThru
            Invoke-Loom -Template '{{ null | custom:any }}' -Context $context | Should-BeString -CaseSensitive 'True'
        }

        It 'uses the ValueType default only when there is no value at all' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'greet' -Type Filter -MaxArguments 1 -ValueType (New-LoomArgumentType -Type ([string]) -Default 'World') -ScriptBlock { "Hello, $($Loom.Value)!" } -NoPassThru

            Invoke-Loom -Template '{{ custom:greet }}|{{ "John" | custom:greet }}|{{ custom:greet("Jane") }}' -Context $context | Should-BeString -CaseSensitive 'Hello, World!|Hello, John!|Hello, Jane!'
            { Invoke-Loom -Template '{{ null | custom:greet }}' -Context $context } | Should-Throw -ExceptionMessage "The 'custom:greet' action value can't be null."
        }

        It 'keeps a single-item collection returned with the comma operator' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'wrap' -Type Filter -ScriptBlock { return , @($Loom.Value) } -NoPassThru
            Invoke-Loom -Template '{{ "a" | custom:wrap | is:array }}' -Context $context | Should-BeString -CaseSensitive 'True'
        }

        It 'throws the error thrown by an action' {
            Register-LoomAction -Context $context -Namespace 'custom' -Name 'fail' -Type Property -ScriptBlock { throw 'Custom action failed.' } -NoPassThru
            { Invoke-Loom -Template '{{ custom:fail }}' -Context $context } | Should-Throw -ExceptionMessage 'Custom action failed.'
        }
    }
}
