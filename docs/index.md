# Loom

[![MIT licensed](https://img.shields.io/badge/license-MIT-blue.svg)](https://raw.githubusercontent.com/Badgerati/Loom/master/LICENSE.txt)
[![Documentation](https://img.shields.io/github/v/release/badgerati/loom?label=docs&logo=readthedocs&logoColor=white)](https://badgerati.github.io/Loom)
[![GitHub Actions](https://img.shields.io/endpoint.svg?url=https%3A%2F%2Factions-badge.atrox.dev%2Fbadgerati%2Floom%2Fbadge&style=flat&label=GitHub)](https://actions-badge.atrox.dev/badgerati/loom/goto)
[![PowerShell](https://img.shields.io/powershellgallery/dt/loom.svg?label=PowerShell&colorB=085298&logo=powershell&logoColor=white)](https://www.powershellgallery.com/packages/Loom)

[![GitHub Sponsors](https://img.shields.io/github/sponsors/Badgerati?color=%23ff69b4&logo=github&style=flat&label=Sponsers)](https://github.com/sponsors/Badgerati)
[![Ko-fi](https://img.shields.io/static/v1?logo=kofi&label=Ko-fi&logoColor=white&message=Buy+me+a+coffee&color=ff5f5f)](https://ko-fi.com/badgerati)
[![PayPal](https://img.shields.io/static/v1?logo=paypal&label=PayPal&logoColor=white&message=Donate&color=00457C)](https://paypal.me/badgerati)

Loom is a type-strict, sandboxed template language for PowerShell. Put expressions between `{{` and `}}`, and Loom fills them in:

```powershell
'Hello, {{ var:name | string:upper }}!' | Invoke-Loom -Variables @{ name = 'John' }
# Hello, JOHN!
```

Values are never converted behind your back, and templates can only run Loom's actions, never PowerShell code. It runs on Windows PowerShell 5.1 and PowerShell 7+, on Windows, Linux and macOS.

!!! warning
    Loom is in early development (0.x), so expect some breaking changes between releases until 1.0. They're listed in each release's notes.

## Features

- 🧩 **Variables:** insert values you pass in, or environment variables.
- 🔗 **Pipelines:** chain actions together, like `var:name | string:trim | string:lower`.
- 🧰 **Built-in actions:** for strings, numbers, arrays and dictionaries.
- 🔀 **Logic:** comparisons, `and`/`or`/`not`, `ternary` and defaults.
- 🔁 **Loops:** transform and filter lists with `foreach`, `for` and `where`.
- 🚦 **Statements:** repeat or choose whole sections with [`@for`, `@while`, `@if` and more](Tutorials/Statements.md).
- 🧱 **Includes:** share headers, footers and other parts between [template files](Tutorials/Includes.md).
- 📜 **Scripts:** separate expressions with `;`, or write whole [.loom files](Tutorials/Scripts.md) of them.
- ✂️ **Whitespace control:** trim around expressions with `{{-` and `-}}`, like [Jinja](Tutorials/Template-Syntax.md#whitespace-control).
- 🛡️ **Type-strict:** values aren't converted behind your back.
- 🔌 **Extensible:** add your own [actions](Tutorials/Custom-Actions.md) and [statements](Tutorials/Custom-Statements.md).

## Examples

Fill in a config file, with defaults for anything missing:

```powershell
$template = @'
{
    "name": "{{ var:name | string:lower }}",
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
'{{ var:tags | where(each:value | ne("internal")) | array:upper | array:join(", ") }}' |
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
