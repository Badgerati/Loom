# array

Actions for arrays and lists. Alias: `arr`. Actions marked \* also work without a prefix.

The examples use:

```powershell
$variables = @{ tags = @('web', 'api', 'prod') }
```

Arrays can also be written in a template, as [array literals](../Template-Syntax.md#arrays):

```powershell
'{{ ["web", "api"] | foreach(each:value | upper) | join(", ") }}' | Invoke-Loom
# WEB, API
```

## Actions

| Action | Description | Example | Result |
|---|---|---|---|
| `join`\* | Joins with a space | `var:tags | join` | `web api prod` |
| `join(separator)`\* | Joins with a separator | `var:tags | join(", ")` | `web, api, prod` |
| `length`\* | Number of items | `var:tags | length` | `3` |
| `isempty`\* | Whether it's empty | `var:tags | isempty` | `False` |
| `get(index)`\* | Item at an index; negative counts from the end | `var:tags | get(-1)` | `prod` |
| `contains(item)`\* | Contains an item that's [equal](../Logic.md#comparisons), ignoring case | `var:tags | contains("api")` | `True` |
| `ccontains(item)`\* | The same, but case must match | `var:tags | ccontains("API")` | `False` |
| `matches(pattern)`\* | Any item matches a regex | `var:tags | matches("^pr")` | `True` |
| `upper`, `lower`\* | Changes the case of every item | `var:tags | upper | join(",")` | `WEB,API,PROD` |

An array output directly puts each item on its own line, so use `join` to control the format.

`matches` shares one timeout across all items, 1 second by default. Change it with `-RegexTimeout`, as for [strings](String.md#inspecting).

To loop over items, see [Loops](../Loops.md).
