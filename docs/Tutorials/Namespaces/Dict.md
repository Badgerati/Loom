# dict

Actions for hashtables and other dictionaries. Alias: `dct`.

The examples use:

```powershell
$variables = @{ user = @{ name = 'John'; email = 'john@example.com'; age = 42 } }
```

## Creating

Pass hashtables in with `-Variables`, or write a [dictionary literal](../Template-Syntax.md#dictionaries):

```powershell
'{{ <"first name": "John", age: 42> | dict:get("first name") }}' | Invoke-Loom
# John
```

## Output

Dictionaries are output as compact JSON. Use `[ordered]@{}` to keep the keys' order, as `@{}` doesn't:

```powershell
'{{ var:user }}' | Invoke-Loom -Variables @{ user = [ordered]@{ name = 'John'; age = 42 } }
# {"name":"John","age":42}
```

## Actions

| Action | Description | Example | Result |
|---|---|---|---|
| `get(key)` | Value for a key, or `$null` | `var:user | dict:get("email")` | `john@example.com` |
| `get(key, default)` | The same, with a default for a missing key, or a `null` value | `var:user | dict:get("phone", "n/a")` | `n/a` |
| `contains(key)` | Whether the key exists | `var:user | dict:contains("age")` | `true` |
| `ccontains(key)` | The same, but case must match | `var:user | dict:ccontains("AGE")` | `false` |
| `length` | Number of entries | `var:user | dict:length` | `3` |
| `isempty` | Whether it's empty, or `null` | `var:user | dict:isempty` | `false` |
| `keys` | All keys, as an array | `var:user | dict:keys | array:length` | `3` |
| `values` | All values, as an array | `var:user | dict:values | array:length` | `3` |

The default is only evaluated when it's needed, so it can also [throw](../Logic.md#errors):

```powershell
'{{ var:user | dict:get("phone", throw("The user needs a phone number")) }}' | Invoke-Loom -Variables $variables
# The user needs a phone number
```
