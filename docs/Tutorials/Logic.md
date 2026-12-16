# Logic

These actions are all in the default `loom` namespace, so they don't need a prefix. The examples use:

```powershell
$variables = @{ count = 7; env = 'prod'; flag = $true; empty = '' }
```

## Comparisons

| Action | Meaning | Example | Result |
|---|---|---|---|
| `eq(x)` | Equal | `var:count | eq(7)` | `True` |
| `ne(x)` | Not equal | `var:count | ne(7)` | `False` |
| `gt(x)` | Greater than | `var:count | gt(5)` | `True` |
| `ge(x)` | Greater than or equal | `var:count | ge(7)` | `True` |
| `lt(x)` | Less than | `var:count | lt(5)` | `False` |
| `le(x)` | Less than or equal | `var:count | le(6)` | `False` |
| `between(low, high)` | Between, inclusive | `var:count | between(1, 10)` | `True` |

!!! note
    String comparisons ignore case, so `var:env | eq("PROD")` is `True`.

## And, Or, Not

| Action | True when |
|---|---|
| `and(...)` | The piped value and every argument are true |
| `or(...)` | The piped value or any argument is true |
| `not` | The piped value is false |

```powershell
'{{ var:count | gt(5) | and(var:flag) }}' | Invoke-Loom -Variables $variables
# True

'{{ and(var:count | gt(5), var:env | eq("prod")) }}' | Invoke-Loom -Variables $variables
# True
```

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

## Missing Values

| Action | Description |
|---|---|
| `default(x)` | The piped value, or `x` if it's `$null` |
| `coalesce(a, b, ...)` | The piped value, or the first argument that isn't `$null` |
| `isnull` | Whether the value is `$null` |
| `isempty` | Whether the value is `$null`, or an empty string, array or dictionary |

```powershell
'{{ var:missing | coalesce(var:alsoMissing, "third") }}' | Invoke-Loom
# third
```

`default` and `coalesce` only replace `$null`, not empty strings. For those, use `isempty`:

```powershell
'{{ var:empty | isempty | ternary("fallback", var:empty) }}' | Invoke-Loom -Variables $variables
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
