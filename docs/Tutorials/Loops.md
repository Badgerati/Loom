# Loops

`foreach` and `where` run an expression for each item in a list, and return the results. To repeat a section of the template instead, use the [@for, @foreach, @while and @do statements](Statements.md).

Inside the expression:

- `each:value` is the current item.
- `each:index` is its position, starting at 0.

Both throw outside a loop, even with `default`.

Each item gets its own [variable scope](Variables.md#scopes), and in nested loops `each:value` and `each:index` are the innermost loop's.

`foreach` and `where` only accept an array, and throw for anything else, including `null`; use `default([])` for an optional list. Every pass of every loop counts towards the [loop limit](Statements.md#loop-limit).

The examples use:

```powershell
$variables = @{ tags = @('web', 'api', 'prod'); nums = @(3, 8, 1, 6) }
```

## Foreach

Transforms every item, and returns a new array:

```powershell
'{{ var:tags | foreach(each:value | upper) | join(", ") }}' | Invoke-Loom -Variables $variables
# WEB, API, PROD
```

`each:index` is an `[int]`, so convert it before using string actions:

```powershell
'{{ var:tags | foreach(each:index | as:string | str:append(". ") | str:append(each:value)) | join(", ") }}' |
    Invoke-Loom -Variables $variables
# 0. web, 1. api, 2. prod
```

## Where

Keeps the items where the expression is `True`:

```powershell
'{{ var:nums | where(each:value | gt(4)) | join(",") }}' | Invoke-Loom -Variables $variables
# 8,6
```

The expression has to return a real boolean `True`; anything else counts as `False`.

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
    foreach(each:value | dict:get("name") | upper) |
    join(", ") }}
'@

$template | Invoke-Loom -Variables @{ items = $items }
# ALPHA, GAMMA
```

## Ranges

Loop over numbers with [int:range](Namespaces/Int.md#range):

```powershell
'{{ int:range(5) | where(each:value | int:mod(2) | eq(0)) | join(",") }}' | Invoke-Loom
# 2,4
```
