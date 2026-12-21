# dict

Actions for hashtables and other dictionaries. Alias: `dct`. Actions marked \* also work without a prefix.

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
| `contains(key)`\* | Whether the key exists | `var:user | contains("age")` | `True` |
| `ccontains(key)`\* | The same, but case must match | `var:user | ccontains("AGE")` | `False` |
| `length`\* | Number of entries | `var:user | length` | `3` |
| `isempty`\* | Whether it's empty | `var:user | isempty` | `False` |
| `keys` | All keys, as an array | `var:user | dict:keys | length` | `3` |
| `values` | All values, as an array | `var:user | dict:values | length` | `3` |

`get` needs the `dict:` prefix, as the general `get` takes a numeric index.

Pair `get` with `default` for optional keys:

```powershell
'{{ var:user | dict:get("phone") | default("n/a") }}' | Invoke-Loom -Variables $variables
# n/a
```
