# template

Renders other template files. Alias: `tpl`. See [Includes](../Includes.md) for the folders templates can be included from.

## Actions

| Action | Does |
|---|---|
| `template:include(path)` | Renders the template at `path`, and outputs its text |

## Example

```powershell
Invoke-Loom -Path ./templates/email.txt -Variables @{ name = 'John'; company = 'Acme' }
```

Where `templates/email.txt` includes `partials/header.txt` and `partials/footer.txt`:

```text
{{ template:include("partials/header.txt") }}
Your order has shipped.

{{ template:include("partials/footer.txt") }}
```
