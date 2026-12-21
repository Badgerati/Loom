# array

Actions for arrays and lists. Alias: `arr`.

The examples use:

```powershell
$variables = @{ tags = @('web', 'api', 'prod') }
```

Arrays can also be written in a template, as [array literals](../Template-Syntax.md#arrays):

```powershell
'{{ ["web", "api"] | foreach(each:value | string:upper) | array:join(", ") }}' | Invoke-Loom
# WEB, API
```

## Actions

| Action | Description | Example | Result |
|---|---|---|---|
| `join` | Joins with a space | `var:tags | array:join` | `web api prod` |
| `join(separator)` | Joins with a separator | `var:tags | array:join(", ")` | `web, api, prod` |
| `length` | Number of items | `var:tags | array:length` | `3` |
| `isempty` | Whether it's empty, or `null` | `var:tags | array:isempty` | `false` |
| `get(index)` | Item at an index; negative counts from the end | `var:tags | array:get(-1)` | `prod` |
| `get(index, default)` | The same, with a default for an index out of range, or a `null` item | `var:tags | array:get(9, "none")` | `none` |
| `contains(item)` | Contains an item that's [equal](../Logic.md#comparisons), ignoring case | `var:tags | array:contains("api")` | `true` |
| `ccontains(item)` | The same, but case must match | `var:tags | array:ccontains("API")` | `false` |
| `matches(pattern)` | Any item matches a regex | `var:tags | array:matches("^pr")` | `true` |
| `upper`, `lower` | Changes the case of every item, which must all be strings | `var:tags | array:upper | array:join(",")` | `WEB,API,PROD` |

An array output directly puts each item on its own line, so use `join` to control the format.

`matches` shares one timeout across all items, 1 second by default. Change it with `-RegexTimeout`, as for [strings](String.md#inspecting).

To loop over items, see [Loops](../Loops.md).
