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

!!! note
    `{{-` and `-}}` are reserved for trimming whitespace, but don't do anything yet. To start an expression with a negative number, add a space: `{{ -1 }}`.

## Literals

| Literal | Example | Type |
|---|---|---|
| String | `'text'` or `"text"` | `[string]` |
| Integer | `42`, `-7` | `[int]` |
| Decimal | `3.14` | `[double]` |
| Boolean | `true`, `false` | `[bool]` |
| Null | `null` | `$null` |

```powershell
'{{ "hello" }} {{ 42 }} {{ true }}' | Invoke-Loom
# hello 42 True
```

Literals can only start a pipeline, or be used as arguments.

## Pipelines

`|` passes a value from one step to the next:

```powershell
'{{ var:name | trim | lower }}' | Invoke-Loom -Variables @{ name = '  JOHN  ' }
# john
```

A `|` inside quotes or brackets doesn't count, so `{{ "a | b" }}` outputs `a | b`.

## Actions

Every other step is an **action**, written as `namespace:name`, with optional arguments in brackets. Each argument can be a pipeline of its own:

```powershell
'{{ var:greeting | str:append(var:name | upper) }}' | Invoke-Loom -Variables @{ greeting = 'Hi '; name = 'john' }
# Hi JOHN
```

Without a namespace, an action comes from `loom`, the default, so `upper` is `loom:upper`. Change the default with `-DefaultNamespace` on [Invoke-Loom](../Functions/Invoke-Loom.md).

There are three kinds of action:

| Kind | Used | Value | Example |
|---|---|---|---|
| **Property** | Only at the start, with no arguments | Reads a value | `var:name` |
| **Function** | Anywhere | A piped value becomes the first argument | `5 | string:random` = `string:random(5)` |
| **Filter** | Anywhere | Works on the piped value; if nothing's piped, the first argument is the value | `var:name | upper` = `upper(var:name)` |

## Namespaces

| Namespace | Alias | For |
|---|---|---|
| `loom` | `l` | [Logic](Logic.md), [loops](Loops.md), and general actions |
| `var` | `v` | [Variables](Variables.md) |
| `env` | | [Environment variables](Variables.md#environment-variables) |
| `each` | | The current item in a [loop](Loops.md) |
| `string` | `str` | [Strings](Namespaces/String.md) |
| `int` | | [Whole numbers](Namespaces/Int.md) |
| `double` | `dbl` | [Decimals](Namespaces/Double.md) |
| `bool` | `bl` | [Booleans](Namespaces/Bool.md) |
| `array` | `arr` | [Arrays](Namespaces/Array.md) |
| `dict` | `dct` | [Dictionaries](Namespaces/Dict.md) |
| `as` | | [Converting types](Namespaces/As.md) |
| `is` | | [Checking types](Namespaces/Is.md) |

The general actions `upper`, `lower`, `trim`, `length`, `split`, `join`, `contains`, `matches`, `get` and `isempty` pick the right namespace for the value's type. So `upper` works on a string or an array of strings.

## Nesting Depth

Arguments can hold expressions of their own, up to a depth of 10 by default. `upper(var:name)` has a depth of 1, and `upper(lower(var:name))` a depth of 2. Pipeline stages don't add depth. Anything nested deeper throws an error:

```powershell
'{{ upper(lower("a")) }}' | Invoke-Loom -Depth 1
# The expression exceeds the maximum nesting depth of 1.
```

Change the limit with `-Depth` on [Invoke-Loom](../Functions/Invoke-Loom.md) or [New-LoomContext](../Functions/New-LoomContext.md).

## Types

Loom is type-strict: values keep their type, and aren't converted for you. `int:add` only accepts an `[int]`, so the string `'8080'` has to be converted first:

```powershell
'{{ var:port | as:int | int:add(1) }}' | Invoke-Loom -Variables @{ port = '8080' }
# 8081
```

Use [as](Namespaces/As.md) to convert and [is](Namespaces/Is.md) to check.

## Errors

Loom throws a clear error when an expression can't be evaluated:

- `{{ nope:thing }}`: `Unknown namespace: 'nope'`
- `{{ string:nope }}`: `Unknown action: 'string:nope'`
- `{{ var:a | var:b }}`: `Cannot use property action 'var:b' in a pipeline.`
- `{{ "a" | int:add(1) }}`: the value isn't an `[int]`
