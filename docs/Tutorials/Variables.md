# Variables

## Passing Variables

Pass a hashtable to `-Variables` on [Invoke-Loom](../Functions/Invoke-Loom.md), and read values with `var:<name>`, or `v:<name>` for short:

```powershell
'{{ var:first }} {{ v:last }}' | Invoke-Loom -Variables @{ first = 'John'; last = 'Smith' }
# John Smith
```

Variables keep their type, so numbers, booleans, arrays and hashtables all work:

```powershell
$variables = @{
    name  = 'John'
    tags  = @('admin', 'dev')
    owner = @{ email = 'john@example.com' }
}

'{{ var:name }}: {{ var:tags | array:join(", ") }} ({{ var:owner | dict:get("email") }})' |
    Invoke-Loom -Variables $variables
# John: admin, dev (john@example.com)
```

## Names

Names can have letters, digits and `_`, and ignore case. Any other name throws wherever it's created: in `-Variables`, with [var](#setting-variables), or passed to an [included template](Includes.md#variables):

```powershell
'Hi' | Invoke-Loom -Variables @{ 'first-name' = 'John' }
# Invalid variable name: 'first-name'. Names can only have letters, digits and '_'.
```

## Missing Variables

Reading a variable that doesn't exist throws, so a typo can't go unnoticed. Use `default` for a fallback:

```powershell
'{{ var:missing }}' | Invoke-Loom
# Variable 'missing' doesn't exist. Use 'default' for a fallback, or 'hasvar' to check for it.

'{{ var:missing | default("fallback") }}' | Invoke-Loom
# fallback
```

`default` and [coalesce](Logic.md#missing-values) are the only actions that accept a missing variable, and it has to be given to them directly:

| Expression | Result |
|---|---|
| `var:missing | default("x")`, `default(var:missing, "x")` | `x` |
| `coalesce(var:missing, var:other, "x")` | `x` |
| `var:missing | default(null)` | `null`, for an optional variable |
| `var:missing | string:upper | default("x")` | Throws |
| `var:missing | isnull` | Throws |

`hasvar` checks whether a variable exists:

```powershell
'Hi{{ @if hasvar("name") }} {{ var:name }}{{ @end }}!' | Invoke-Loom -Variables @{ name = 'John' }
# Hi John!
```

- A variable set to `$null` exists: `hasvar` is `true`, and reading it gives `null`.
- Only what runs can throw, so a missing variable in an `@if` branch that isn't taken is fine.
- A variable blocked by the [access rules](Security.md#variables) always throws, even with `default` or `hasvar`.

To use `null` for missing variables instead, set `-MissingVariable` on [Invoke-Loom](../Functions/Invoke-Loom.md) or [New-LoomContext](../Functions/New-LoomContext.md). Templates can't change it:

```powershell
'[{{ var:missing }}]' | Invoke-Loom -MissingVariable Null
# []
```

## All Variables

`vars` returns a dictionary of every variable the template can see, sorted by name. Give it an array of names to get only those, in that order:

```powershell
$variables = @{ name = 'John'; age = 42; city = 'Leeds' }

'{{ vars }}' | Invoke-Loom -Variables $variables
# {"age":42,"city":"Leeds","name":"John"}

'{{ vars(["name", "age"]) }}' | Invoke-Loom -Variables $variables
# {"name":"John","age":42}
```

It's useful for debugging, for passing variables to an [included template](Includes.md#variables), and for reading one by a name that isn't known up front:

```powershell
'{{ vars | dict:get(var:key) }}' | Invoke-Loom -Variables @{ key = 'city'; city = 'Leeds' }
# Leeds
```

- The dictionary is a copy, so setting a variable later doesn't change it.
- It includes variables set by the template, from every [scope](#scopes).
- A named variable that doesn't exist throws, like `var:name`.
- Variables blocked by the [access rules](Security.md#variables) are left out, or throw when asked for by name.

## Environment Variables

Read them with `env:<name>`. Unset or empty ones are `$null`, rather than an error:

```powershell
$env:APP_HOME = '/opt/app'

'{{ env:APP_HOME }}' | Invoke-Loom
# /opt/app

'{{ env:APP_PORT | default("8080") }}' | Invoke-Loom
# 8080
```

Environment variables are always strings; use [as:int](Namespaces/As.md) and friends to convert them.

## Setting Variables

`var("name")` stores the piped value for later expressions. It outputs nothing, unless you pass `true` as a second argument. On a line of its own, use it with [@void](Statements.md#void), so it leaves no empty line:

```powershell
'{{ var:name | string:split | array:get(0) | var("firstName") }}Hello, {{ var:firstName }}!' |
    Invoke-Loom -Variables @{ name = 'John Smith' }
# Hello, John!
```

Setting a variable never changes the hashtable passed to `-Variables`.

## Scopes

Each item of a loop, such as `foreach`, `for` or `where`, gets its own scope. A variable created inside the loop only exists for that item, so it's gone once the loop ends:

```powershell
'{{ var:tags | foreach(each:value | string:upper | var("tag", true)) | array:join(", ") }} [{{ hasvar("tag") }}]' |
    Invoke-Loom -Variables @{ tags = @('web', 'api') }
# WEB, API [false]
```

A variable that already exists outside the loop is updated instead, so totals and counters work:

```powershell
'{{ 0 | var("total"); var:nums | foreach(var:total | int:add(each:value) | var("total")); var:total }}' |
    Invoke-Loom -Variables @{ nums = @(3, 8, 1) }
# 12
```

An [included template](Includes.md#variables) doesn't share any of these scopes: it only has the variables passed to it.

## Sharing Variables

To share variables between templates, create a context with [New-LoomContext](../Functions/New-LoomContext.md) and pass it to each call. Variables set by one template are available to the next:

```powershell
$context = New-LoomContext -Variables @{ app = 'orders' }

'{{ "v2" | var("version") }}' | Invoke-Loom -Context $context
'{{ var:app }}-{{ var:version }}' | Invoke-Loom -Context $context
# orders-v2
```

`-Variables` can still be used with `-Context`; they're added to the context, replacing any with the same name.
