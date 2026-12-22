# template

Renders other template files. Alias: `tpl`. See [Includes](../Includes.md) for the folders templates can be included from.

## Actions

| Action | Does |
|---|---|
| `template:include(path)` | Renders the template at `path` with no variables, and outputs its text |
| `template:include(path, values)` | The same, with a dictionary of variables for it, such as `<user: each:value>` or [vars](../Variables.md#all-variables) |

## Example

```powershell
Invoke-Loom -Path ./templates/email.txt -Variables @{ name = 'John'; company = 'Acme' }
```

Where `templates/email.txt` includes `partials/header.txt` and `partials/footer.txt`:

```text
{{ template:include("partials/header.txt", <name: var:name>) }}
Your order has shipped.

{{ template:include("partials/footer.txt", <company: var:company>) }}
```
