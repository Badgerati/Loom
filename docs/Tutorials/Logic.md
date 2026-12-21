# Logic

These actions are all in the default `core` namespace, so they don't need a prefix. The examples use:

```powershell
$variables = @{ count = 7; env = 'prod'; flag = $true; empty = '' }
```

## Comparisons

| Action | Meaning | Example | Result |
|---|---|---|---|
| `eq(x)` | Equal | `var:count | eq(7)` | `True` |
| `ne(x)` | Not equal | `var:count | ne(7)` | `False` |
| `ceq(x)`, `cne(x)` | The same as `eq` and `ne`, but case must match | `var:env | ceq("PROD")` | `False` |
| `gt(x)` | Greater than | `var:count | gt(5)` | `True` |
| `ge(x)` | Greater than or equal | `var:count | ge(7)` | `True` |
| `lt(x)` | Less than | `var:count | lt(5)` | `False` |
| `le(x)` | Less than or equal | `var:count | le(6)` | `False` |
| `between(low, high)` | Between, inclusive | `var:count | between(1, 10)` | `True` |

!!! note
    String comparisons ignore case, so `var:env | eq("PROD")` is `True`. Use `ceq` or `cne` when case matters, including for strings and keys inside arrays and dictionaries.

Values are never converted, but different kinds of number can be compared, so `1 | eq(1.0)` is `True`.

- `eq` and `ne` work on anything. Values of different types aren't equal, so convert them first with [as](Namespaces/As.md). Environment variables are always strings: `env:PORT | as:int | eq(8080)`.
- Arrays are equal when they have equal items in the same order, and dictionaries when they have the same keys and values, in any order.
- The others need two values of the same type that have an order, such as numbers, strings or dates. Anything else throws an error, including `null`:

```powershell
'{{ [1, 2] | eq([1, 2]) }}, {{ [1, 2] | eq(1) }}' | Invoke-Loom
# True, False

'{{ "10" | gt(9) }}' | Invoke-Loom
# The 'core:gt' action can't compare [string] with [int].

'{{ [1, 2] | gt(1) }}' | Invoke-Loom
# The 'core:gt' action value must be [comparable], but got [array].
```

## And, Or, Not

| Action | True when |
|---|---|
| `and(...)` | The piped value and every argument are true |
| `or(...)` | The piped value or any argument is true |
| `not` | The piped value is false |

They only accept booleans, with `null` counting as false, and stop at the first value that decides the result. Compare or [convert](Namespaces/As.md) anything else first, such as `var:count | gt(0)` or `env:DEBUG | as:bool(false)`.

```powershell
'{{ var:count | gt(5) | and(var:flag) }}' | Invoke-Loom -Variables $variables
# True

'{{ and(var:count | gt(5), var:env | eq("prod")) }}' | Invoke-Loom -Variables $variables
# True
```

!!! tip
    To output whole sections of a template based on a condition, use the [@if statement](Statements.md#if).

## Ternary

`ternary(a, b)` returns `a` if the piped value is `True`, otherwise `b`. Only the chosen one is evaluated:

```powershell
'{{ var:env | eq("prod") | ternary("Production", "Development") }}' | Invoke-Loom -Variables $variables
# Production
```

Nest them for more than two choices:

```powershell
'{{ var:count | gt(10) | ternary("many", var:count | gt(1) | ternary("some", "one")) }}' |
    Invoke-Loom -Variables $variables
# some
```

## Switch

`switch(cases, default)` picks a case by the piped string, from a [dictionary](Template-Syntax.md#dictionaries) of cases. Keys match ignoring case, and only the chosen case is evaluated:

```powershell
'{{ var:env | switch(<dev: "Development", prod: "Production">, "Unknown") }}' | Invoke-Loom -Variables @{ env = 'PROD' }
# Production
```

The default is optional, and only evaluated when no case matches. Without one, a missing case throws an error:

```powershell
'{{ var:env | switch(<dev: "Development", prod: "Production">) }}' | Invoke-Loom -Variables @{ env = 'qa' }
# The 'core:switch' action has no case for 'qa', and no default.
```

Use [throw](#errors) as the default for your own error:

```powershell
'{{ var:env | switch(<dev: "Development", prod: "Production">, throw("env must be dev or prod")) }}' |
    Invoke-Loom -Variables @{ env = 'qa' }
# env must be dev or prod
```

- The value must be a string, so convert others first: `var:code | as:string | switch(<"200": "OK", "404": "Not Found">, "Error")`.
- A `null` value matches no case, so it gets the default.
- The cases can come from a variable holding a hashtable, like `switch(var:names, "Unknown")`. Its values are all evaluated already, so only a dictionary written in the template is lazy.

## Missing Values

| Action | Description |
|---|---|
| `default(x)` | The piped value, or `x` if it's `$null` |
| `coalesce(a, b, ...)` | The piped value, or the first argument that isn't `$null` |
| `isnull` | Whether the value is `$null` |

```powershell
'{{ var:missing | coalesce(var:alsoMissing, "third") }}' | Invoke-Loom
# third
```

`default` and `coalesce` also accept a variable that doesn't exist; anything else throws for one, including `isnull`. See [Missing Variables](Variables.md#missing-variables).

They only replace `$null`, not empty strings. For those, use `string:isempty`, which is also `True` for `$null`:

```powershell
'{{ var:empty | string:isempty | ternary("fallback", var:empty) }}' | Invoke-Loom -Variables $variables
# fallback
```

## Errors

| Action | Description |
|---|---|
| `throw(message)` | Stops the template with `message` as an error |
| `assert(message)` | Stops the template with `message` unless the piped value is `True`; outputs nothing otherwise |

Put `throw` in a branch, such as with `ternary` or `default`, so it only runs when that branch is taken:

```powershell
'{{ var:env | eq("prod") | ternary("live", throw("env must be prod")) }}' | Invoke-Loom -Variables @{ env = 'dev' }
# env must be prod

'{{ var:apiKey | default(throw("apiKey is required")) }}' | Invoke-Loom
# apiKey is required
```

`assert` checks a value up front, without outputting anything:

```powershell
'{{ var:port | is:int | assert("port must be a whole number") }}Port: {{ var:port }}' | Invoke-Loom -Variables @{ port = 80 }
# Port: 80
```

Either one stops the whole template, including from an [included](Includes.md) template, and nothing is written to `-OutFile`. Their errors have the ID `LoomTemplateThrow`, so they can be told apart from Loom's own errors:

```powershell
try {
    '{{ throw("stop") }}' | Invoke-Loom
}
catch {
    if ($_.FullyQualifiedErrorId -eq 'LoomTemplateThrow') {
        "Template error: $($_.Exception.Message)"
    }
    else {
        throw
    }
}
# Template error: stop
```

## Debugging

`debug` writes the value to the debug stream and passes it on unchanged:

```powershell
$DebugPreference = 'Continue'

'{{ var:count | debug | int:add(1) }}' | Invoke-Loom -Variables $variables
# DEBUG: Loom Debug: 7
# 8
```

In PowerShell 7 you can pass `-Debug` to [Invoke-Loom](../Functions/Invoke-Loom.md) instead. In Windows PowerShell 5.1, `-Debug` prompts at every message.
