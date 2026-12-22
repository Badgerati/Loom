# Loops

`foreach`, `for` and `where` run an expression for each item in a list, and return the results. To repeat a section of the template instead, use the [@for, @foreach, @while and @do statements](Statements.md).

Inside the expression:

- `each:value` is the current item.
- `each:index` is its position, starting at 0.

Both throw outside a loop, even with `default`.

Each item gets its own [variable scope](Variables.md#scopes), and in nested loops `each:value` and `each:index` are the innermost loop's.

`foreach`, `for` and `where` only accept an array, and throw for anything else, including `null`; use `default([])` for an optional list. Every pass of every loop counts towards the [loop limit](Statements.md#loop-limit).

The examples use:

```powershell
$variables = @{ tags = @('web', 'api', 'prod'); nums = @(3, 8, 1, 6) }
```

## Foreach

Transforms every item, and returns a new array:

```powershell
'{{ var:tags | foreach(each:value | string:upper) | array:join(", ") }}' | Invoke-Loom -Variables $variables
# WEB, API, PROD
```

`each:index` is an `[int]`, so convert it before using string actions:

```powershell
'{{ var:tags | foreach(each:index | as:string | string:append(". ") | string:append(each:value)) | array:join(", ") }}' |
    Invoke-Loom -Variables $variables
# 0. web, 1. api, 2. prod
```

## For

Like `foreach`, but the item is also in a variable of its own, named by the first argument, as in [@for](Statements.md#for):

```powershell
'{{ var:tags | for("tag", var:tag | string:upper) | array:join(", ") }}' | Invoke-Loom -Variables $variables
# WEB, API, PROD
```

This helps in nested loops, where `each:value` is always the innermost loop's item:

```powershell
$template = '{{ var:sizes | for("size", var:colours | foreach(each:value | string:append(" ") | string:append(var:size)) | array:join(", ")) | array:join("; ") }}'
$template | Invoke-Loom -Variables @{ sizes = @('S', 'M'); colours = @('red', 'blue') }
# red S, blue S; red M, blue M
```

The name must be a string of letters, digits and `_`. The variable only exists in the loop, and hides any variable outside it with the same name, without changing it. `each:value` and `each:index` work too.

## Where

Keeps the items where the expression is `true`:

```powershell
'{{ var:nums | where(each:value | gt(4)) | array:join(",") }}' | Invoke-Loom -Variables $variables
# 8,6
```

The expression has to return a boolean, with `null` counting as `false`. Anything else throws.

## Combined

Filter, then transform:

```powershell
$items = @(
    @{ name = 'alpha'; enabled = $true }
    @{ name = 'beta'; enabled = $false }
    @{ name = 'gamma'; enabled = $true }
)

$template = @'
{{ var:items |
    where(each:value | dict:get("enabled")) |
    foreach(each:value | dict:get("name") | string:upper) |
    array:join(", ") }}
'@

$template | Invoke-Loom -Variables @{ items = $items }
# ALPHA, GAMMA
```

## Break and Continue

`break` leaves the innermost loop, and `continue` moves on to its next item. The current item is left out either way. Pipe in a condition, and they only apply when it's `true`; otherwise, they return their argument:

```powershell
'{{ var:nums | foreach(each:value | eq(1) | break(each:value) | int:multiply(2)) | array:join(",") }}' | Invoke-Loom -Variables $variables
# 6,16

'{{ var:nums | foreach(each:value | eq(1) | continue(each:value) | int:multiply(2)) | array:join(",") }}' | Invoke-Loom -Variables $variables
# 6,16,12
```

| Written as | Does |
|---|---|
| `break()` | Always breaks |
| `condition | break` | Breaks if `true`, otherwise returns `null` |
| `condition | break(value)` | Breaks if `true`, otherwise returns `value` |

`continue` takes the same forms, and `break(condition, value)` is the same as piping the condition in. The value is only evaluated when it's returned, so the condition can guard it:

```powershell
'{{ var:names | foreach(each:value | isnull | continue(each:value | string:upper)) | array:join(", ") }}' | Invoke-Loom -Variables @{ names = @('Ann', $null, 'Bob') }
# ANN, BOB
```

They also work inside other actions, such as `ternary` or `switch`:

```powershell
'{{ var:tags | foreach(each:value | switch(<web: "Website", prod: break()>, "Other")) | array:join(", ") }}' | Invoke-Loom -Variables $variables
# Website, Other
```

- The condition must be a boolean; `null` counts as `false`.
- Nothing after it in the expression is run, and the expression outputs nothing.
- In a statement loop, such as `@foreach`, they do the same as [@break and @continue](Statements.md#break-and-continue).
- Outside a loop, they throw when they're used. An [included template](Includes.md) can't leave a loop in the template that includes it.

## Ranges

Loop over numbers with [int:range](Namespaces/Int.md#range):

```powershell
'{{ int:range(5) | where(each:value | int:mod(2) | eq(0)) | array:join(",") }}' | Invoke-Loom
# 2,4
```
