# as

Converts a value to another type. Loom only converts [between number types](../Template-Syntax.md#types) for you, so these are how you fix a type mismatch.

## Actions

| Action | Converts to | Notes |
|---|---|---|
| `as:string` | `[string]` | Arrays become one item per line, and booleans `true` or `false` |
| `as:int` | `[int]` | Rounds decimals, with halves to the nearest even number |
| `as:long` | `[long]` | The same, for bigger numbers |
| `as:decimal` | `[decimal]` | Up to 28 digits |
| `as:bool` | `[bool]` | Accepts `true`/`false` (any case) and `1`/`0` |
| `as:array` | An array | Collections become arrays, `$null` becomes empty, anything else becomes a one-item array |

## Defaults

`as:int`, `as:long`, `as:decimal` and `as:bool` throw an error for a value they can't convert, including `null` and an empty string. Give them a default to use instead:

```powershell
'{{ var:port | as:int }}' | Invoke-Loom -Variables @{ port = 'abc' }
# The 'as:int' action can't convert 'abc' to [int]. Give it a default, such as 'as:int(0)', to avoid this error.

'{{ env:PORT | as:int(8080) }}' | Invoke-Loom
# 8080
```

The default is only evaluated when it's needed, so it can also [throw](../Logic.md#errors) an error of your own:

```powershell
'{{ var:port | as:int(throw("port must be a number")) }}' | Invoke-Loom -Variables @{ port = 'abc' }
# port must be a number
```

Numbers in strings use `.` for decimals, whatever the computer's language, and can have a sign or an exponent (`-2.5`, `1e3`). Separators and units, such as `1,000` and `1kb`, can't be converted.

## Examples

```powershell
'{{ var:port | as:int | int:add(1) }}' | Invoke-Loom -Variables @{ port = '8080' }
# 8081

'{{ var:count | as:string | string:append(" items") }}' | Invoke-Loom -Variables @{ count = 3 }
# 3 items

'{{ env:FEATURE_ENABLED | as:bool(false) | ternary("on", "off") }}' | Invoke-Loom
# off
```
