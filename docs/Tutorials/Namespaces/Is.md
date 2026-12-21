# is

Checks a value's type, returning `true` or `false`.

## Actions

| Action | True for |
|---|---|
| `is:string` | Strings |
| `is:int` | Whole numbers that are an `[int]` |
| `is:long` | Whole numbers that are a `[long]` |
| `is:decimal` | Decimals: a `[decimal]` or `[double]` |
| `is:bool` | Booleans |
| `is:array` | Arrays and lists, but not strings or dictionaries |
| `is:dict` | Hashtables and other dictionaries |

## Example

```powershell
'{{ var:port | is:int | ternary(var:port, "invalid port") }}' | Invoke-Loom -Variables @{ port = 'abc' }
# invalid port
```
