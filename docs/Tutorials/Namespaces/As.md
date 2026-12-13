# as

Converts a value to another type. Loom never converts types for you, so these are how you fix a type mismatch.

## Actions

| Action | Converts to | Notes |
|---|---|---|
| `as:string` | `[string]` | Arrays become one item per line |
| `as:int` | `[int]` | `0` if it can't be converted |
| `as:double` | `[double]` | `0` if it can't be converted |
| `as:bool` | `[bool]` | Accepts `true`/`false` (any case) and `1`/`0`; anything else throws an error |
| `as:array` | An array | Collections become arrays, `$null` becomes empty, anything else becomes a one-item array |

## Examples

```powershell
'{{ var:port | as:int | int:add(1) }}' | Invoke-Loom -Variables @{ port = '8080' }
# 8081

'{{ var:count | as:string | str:append(" items") }}' | Invoke-Loom -Variables @{ count = 3 }
# 3 items

'{{ env:FEATURE_ENABLED | default("false") | as:bool | ternary("on", "off") }}' | Invoke-Loom
# off
```
