# Template Syntax

## Expressions

Anything between `{{` and `}}` is an expression. Loom replaces it with its result, and leaves everything else as it is:

```powershell
'Name: {{ var:name }}, Age: {{ var:age }}' | Invoke-Loom -Variables @{ name = 'John'; age = 42 }
# Name: John, Age: 42
```

- Whitespace inside the braces is ignored, and expressions can span several lines.
- A `$null` result outputs nothing.
- An array outputs one item per line.

## Multiple Expressions

Separate expressions in one block with `;`. Their results are joined with nothing between them, and expressions that return nothing, like setting a [variable](Variables.md), add nothing:

```powershell
'{{ var:items | array:length | var("count"); "Items: "; var:count }}' | Invoke-Loom -Variables @{ items = @('a', 'b', 'c') }
# Items: 3
```

- The `;` is optional: a block without one holds a single expression.
- A trailing `;`, or an empty expression, is ignored.
- `;`, `{{` and `}}` inside a string don't count, so `"a;b"` and `"}}"` are safe.

For files made only of expressions, see [Scripts](Scripts.md).

## Statements

Blocks starting with `@` are control statements, which choose or repeat whole sections of the template, ending with `@end`. See [Statements](Statements.md):

```powershell
'{{ @foreach var:tags }}[{{ each:value }}]{{ @end }}' | Invoke-Loom -Variables @{ tags = @('web', 'api') }
# [web][api]
```

## Whitespace Control

Add a `-` inside the braces to trim the template's whitespace around an expression, like Jinja:

| Marker | Trims |
|---|---|
| `{{- ... }}` | Whitespace before the expression |
| `{{ ... -}}` | Whitespace after the expression |
| `{{- ... -}}` | Both |

```powershell
$template = @'
<tags>
    {{- var:tags | array:join(",") -}}
</tags>
'@

$template | Invoke-Loom -Variables @{ tags = @('web', 'api') }
# <tags>web,api</tags>
```

- Only the template's text is trimmed, never the expression's result.
- The `-` must touch the braces: `{{-1 }}` trims and outputs `1`, while `{{ -1 }}` is the number -1.
- An empty `{{- -}}` outputs nothing, so it can join two lines.

### Trim Mode

By default, everything is trimmed, including any number of line breaks. Choose how much with `-TrimMode` on [Invoke-Loom](../Functions/Invoke-Loom.md) or [New-LoomContext](../Functions/New-LoomContext.md):

| Mode | Trims |
|---|---|
| `All` | Spaces, tabs and every line break (the default) |
| `Line` | Spaces and tabs, plus one line break |
| `Space` | Spaces and tabs only |

```powershell
$template = @'
Items:

    {{- var:items | array:join(", ") }}
'@

$template | Invoke-Loom -Variables @{ items = @('a', 'b') } -TrimMode All
# Items:a, b

$template | Invoke-Loom -Variables @{ items = @('a', 'b') } -TrimMode Line
# Items:
# a, b

$template | Invoke-Loom -Variables @{ items = @('a', 'b') } -TrimMode Space
# Items:
#
# a, b
```

## Literals

| Literal | Example | Type |
|---|---|---|
| String | `'text'` or `"text"` | `[string]` |
| Integer | `42`, `-7` | `[int]`, or `[long]` if it's too big for one |
| Decimal | `3.14` | `[double]` |
| Boolean | `true`, `false` | `[bool]` |
| Null | `null` | `$null` |
| Array | `[1, 2, 3]` | `[object[]]` |
| Dictionary | `<name: "John", age: 42>` | Ordered dictionary |

```powershell
'{{ "hello" }} {{ 42 }} {{ true }}' | Invoke-Loom
# hello 42 true
```

Literals can only start a pipeline, or be used as arguments.

Strings must be in quotes. Anything that isn't a literal or an action throws an error, rather than being output as text:

```powershell
'{{ hello world }}' | Invoke-Loom
# Unrecognised expression: 'hello world'. Strings must be in quotes, such as "hello world".
```

### Strings

Strings are literal: a backslash is just a character, so Windows paths work as they are. To put a quote inside a string, use the other kind of quote, or double it:

```powershell
'{{ "say ""hi""" }}, {{ "it''s" }}, {{ "C:\temp\" }}' | Invoke-Loom
# say "hi", it's, C:\temp\
```

| Write | For |
|---|---|
| `"say ""hi"""` or `'say "hi"'` | `say "hi"` |
| `'it''s'` or `"it's"` | `it's` |
| `"C:\temp\"` | `C:\temp\` |
| `"\\server\share"` | `\\server\share` |

There are no escape sequences, so `"a\nb"` is `a\nb`, not a line break; use [string:newline](Namespaces/String.md) for those.

### Arrays

Each item in an array is an expression of its own, so it can be a literal, a variable, or a whole pipeline:

```powershell
'{{ [1, 2, var:count] | array:join(", ") }}' | Invoke-Loom -Variables @{ count = 3 }
# 1, 2, 3
```

- Items must all be the same type, and can't be `null`.
- Number types can be mixed, and the array uses the widest: any `[double]` makes them all doubles, otherwise any `[long]` makes them all longs. So `[1, 2.5]` is the same as `[1.0, 2.5]`.
- Arrays can be nested, like `[[1, 2], [3]]`, and are never flattened.
- Each level counts towards the [nesting depth](#nesting-depth).

```powershell
'{{ [1, "two"] }}' | Invoke-Loom
# Array items must all be the same type: item 2 is [string], but item 1 is [int].
```

### Dictionaries

Each entry is `key: value`, and each value is an expression of its own, like an array item. Dictionaries are output as compact JSON:

```powershell
'{{ <name: var:name | string:upper, tags: ["web", "api"]> }}' | Invoke-Loom -Variables @{ name = 'john' }
# {"name":"JOHN","tags":["web","api"]}
```

- Keys are strings, without quotes. They can have letters, digits and `_`, like [variable names](Variables.md#names); put any other key in quotes, like `<"first-name": "John">`.
- Keys keep their order, and are case-insensitive, so a duplicate, even in another case, throws.
- Values can be any type, including `null`, and dictionaries can be nested.
- `<>` is an empty dictionary, and each level counts towards the [nesting depth](#nesting-depth).

```powershell
'{{ <a: 1, A: 2> }}' | Invoke-Loom
# Dictionary item 2 has a duplicate key: 'A'.
```

Use the [dict](Namespaces/Dict.md) actions to read them.

## Pipelines

`|` passes a value from one step to the next:

```powershell
'{{ var:name | string:trim | string:lower }}' | Invoke-Loom -Variables @{ name = '  JOHN  ' }
# john
```

A `|` inside quotes or brackets doesn't count, so `{{ "a | b" }}` outputs `a | b`.

## Actions

Every other step is an **action**, written as `namespace:name`, with optional arguments in brackets. Each argument can be a pipeline of its own:

```powershell
'{{ var:greeting | string:append(var:name | string:upper) }}' | Invoke-Loom -Variables @{ greeting = 'Hi '; name = 'john' }
# Hi JOHN
```

Without a namespace, an action comes from `core`, the default, so `default` is `core:default`. Change the default with `-DefaultNamespace` on [Invoke-Loom](../Functions/Invoke-Loom.md).

There are three kinds of action:

| Kind | Used | Value | Example |
|---|---|---|---|
| **Property** | Only at the start, with no arguments | Reads a value | `var:name` |
| **Function** | Anywhere | A piped value becomes the first argument | `5 | string:random` = `string:random(5)` |
| **Filter** | Anywhere | Works on the piped value; if nothing's piped, the first argument is the value | `var:name | string:upper` = `string:upper(var:name)` |

## Namespaces

| Namespace | Alias | For |
|---|---|---|
| `core` | `c` | [Logic](Logic.md), [comparisons](Logic.md#comparisons), [loops](Loops.md) and setting [variables](Variables.md) |
| `var` | `v` | [Variables](Variables.md) |
| `env` | | [Environment variables](Variables.md#environment-variables) |
| `each` | | The current item in a [loop](Loops.md) |
| `template` | `tpl` | [Including other templates](Includes.md) |
| `string` | `str` | [Strings](Namespaces/String.md) |
| `int` | | [Whole numbers](Namespaces/Int.md) |
| `long` | | [Bigger whole numbers](Namespaces/Long.md) |
| `double` | `dbl` | [Decimals](Namespaces/Double.md) |
| `bool` | `bl` | [Booleans](Namespaces/Bool.md) |
| `array` | `arr` | [Arrays](Namespaces/Array.md) |
| `dict` | `dct` | [Dictionaries](Namespaces/Dict.md) |
| `as` | | [Converting types](Namespaces/As.md) |
| `is` | | [Checking types](Namespaces/Is.md) |

Actions for a type are in its namespace, so there's a `string:length`, an `array:length` and a `dict:length`. Only `core` actions can be written without a namespace.

### Collections

Namespaces belong to a collection. The ones above are all in `loom`, so `string:upper` is short for `loom.string:upper`. [Custom](Custom-Actions.md) namespaces are in a collection of their own, which is needed too: `acme.text:reverse`. To use another collection by default, set `-DefaultCollection` on [Invoke-Loom](../Functions/Invoke-Loom.md) (see [Replacing Built-in Actions](Custom-Actions.md#replacing-built-in-actions)).

## Nesting Depth

Arguments can hold expressions of their own, up to a depth of 10 by default. `string:upper(var:name)` has a depth of 1, and `string:upper(string:lower(var:name))` a depth of 2. Pipeline stages don't add depth. Anything nested deeper throws an error:

```powershell
'{{ string:upper(string:lower("a")) }}' | Invoke-Loom -Depth 1
# The expression exceeds the maximum nesting depth of 1.
```

Change the limit with `-Depth` on [Invoke-Loom](../Functions/Invoke-Loom.md) or [New-LoomContext](../Functions/New-LoomContext.md).

## Types

Loom is type-strict: values keep their type, and aren't converted for you. `int:add` only accepts an `[int]`, so the string `'8080'` has to be converted first:

```powershell
'{{ var:port | as:int | int:add(1) }}' | Invoke-Loom -Variables @{ port = '8080' }
# 8081
```

The exception is number types, when nothing is lost:

| An action for | Also accepts |
|---|---|
| `[int]` | A `[long]` that fits |
| `[long]` | An `[int]` |
| `[double]` | An `[int]`, or a `[long]` if it can hold every digit |

So `5 | double:add(1.5)` is `6.5`, but `1.5 | int:add(1)` throws. Counts, lengths and positions, such as in `string:repeat` and `array:get`, also accept a `[double]`, and drop its remainder.

Use [as](Namespaces/As.md) to convert and [is](Namespaces/Is.md) to check.

## Errors

Loom throws a clear error when an expression can't be evaluated:

- `{{ nope:thing }}`: `Unknown namespace: 'nope'`
- `{{ text:reverse }}`: `Unknown namespace: 'text'. Did you mean 'acme.text'?`
- `{{ string:nope }}`: `Unknown action: 'string:nope'`
- `{{ var:name | upper }}`: `Unknown action: 'core:upper'. Did you mean 'array:upper' or 'string:upper'?`
- `{{ var:nope }}`: `Variable 'nope' doesn't exist. Use 'default' for a fallback, or 'hasvar' to check for it.`
- `{{ each:value }}`: `'each:value' can only be used inside a loop.`
- `{{ "a" | var:b }}`: `Cannot use property action 'var:b' in a pipeline.`
- `{{ "a" | int:add(1) }}`: the value isn't an `[int]`
- `{{ "a" || string:upper }}`: `The expression has an empty pipeline stage: '"a" || string:upper'`
- `{{ var:user.name }}`: `Unrecognised expression: 'var:user.name'. Strings must be in quotes, ...`
- `{{ don't }}`: `The expression has an unclosed string: 'don't'`
- `{{ "say \"hi\"" }}`: `Backslashes don't escape quotes in strings; double the quote instead, ...`
- `{{ <first name: "John"> }}`: `Dictionary item 1 has an invalid key: 'first name'. Keys without quotes can only have ...`
- `{{ coalesce(null,, "z") }}`: `Argument 2 of 'coalesce' is empty. Use null for no value, or remove the extra comma.`
- `{{ @end }}`: `The '@end' statement on line 1 has no block to end.` See [Statements](Statements.md#errors) for the others.
