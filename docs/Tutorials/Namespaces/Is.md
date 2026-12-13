# is

Checks a value's type, returning `True` or `False`.

## Actions

| Action | True for |
|---|---|
| `is:string` | Strings |
| `is:int` | Whole numbers |
| `is:double` | Decimals |
| `is:bool` | Booleans |
| `is:array` | Arrays and lists, but not strings or dictionaries |
| `is:dict` | Hashtables and other dictionaries |

## Example

```powershell
'{{ var:port | is:int | ternary(var:port, "invalid port") }}' | Invoke-Loom -Variables @{ port = 'abc' }
# invalid port
```
