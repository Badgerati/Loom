# Loom

Loom is a templating engine for PowerShell. Put expressions between `{{` and `}}`, and Loom fills them in:

```powershell
'Hello, {{ var:name | upper }}!' | Invoke-Loom -Variables @{ name = 'John' }
# Hello, JOHN!
```

It runs on Windows PowerShell 5.1 and PowerShell 7+, on Windows, Linux and macOS.

## Features

- 🧩 **Variables:** insert values you pass in, or environment variables.
- 🔗 **Pipelines:** chain actions together, like `var:name | trim | lower`.
- 🧰 **Built-in actions:** for strings, numbers, arrays and dictionaries.
- 🔀 **Logic:** comparisons, `and`/`or`/`not`, `ternary` and defaults.
- 🔁 **Loops:** transform and filter lists with `foreach` and `where`.
- 📜 **Scripts:** separate expressions with `;`, or write whole [.loom files](Tutorials/Scripts.md) of them.
- ✂️ **Whitespace control:** trim around expressions with `{{-` and `-}}`, like [Jinja](Tutorials/Template-Syntax.md#whitespace-control).
- 🛡️ **Type-strict:** values aren't converted behind your back.
- 🔌 **Extensible:** add your own namespaces and actions.

## Examples

Fill in a config file, with defaults for anything missing:

```powershell
$template = @'
{
    "name": "{{ var:name | lower }}",
    "environment": "{{ env:APP_ENV | default("dev") }}",
    "replicas": {{ var:replicas | default(1) }}
}
'@

$template | Invoke-Loom -Variables @{ name = 'Orders-API'; replicas = 3 }
```

```json
{
    "name": "orders-api",
    "environment": "dev",
    "replicas": 3
}
```

Filter and transform a list:

```powershell
'{{ var:tags | where(each:value | ne("internal")) | upper | join(", ") }}' |
    Invoke-Loom -Variables @{ tags = @('web', 'internal', 'api') }
# WEB, API
```

## Use Cases

- ⚙️ **Config files:** generate JSON, YAML or `.env` files per environment.
- 🚀 **CI/CD:** fill in parameter files, manifests and scripts during deployments.
- 🏗️ **Scaffolding:** create new projects and files from templates.
- 📨 **Messages and reports:** build emails, release notes or chat messages from data.

!!! warning
    Templates can only call Loom's actions, not PowerShell code. But they can read any environment variable through `env:`, so be careful expanding templates you don't trust.

## Next Steps

- [Getting Started](Getting-Started.md): install Loom and write your first template.
- [Template Syntax](Tutorials/Template-Syntax.md): how expressions work.
- [Security](Tutorials/Security.md): limits and access rules for templates you don't trust.
- [Invoke-Loom](Functions/Invoke-Loom.md): the main command.
