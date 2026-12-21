[![MIT licensed](https://img.shields.io/badge/license-MIT-blue.svg)](https://raw.githubusercontent.com/Badgerati/Loom/master/LICENSE.txt)
[![Documentation](https://img.shields.io/github/v/release/badgerati/loom?label=docs&logo=readthedocs&logoColor=white)](https://badgerati.github.io/Loom)
[![GitHub Actions](https://img.shields.io/endpoint.svg?url=https%3A%2F%2Factions-badge.atrox.dev%2Fbadgerati%2Floom%2Fbadge&style=flat&label=GitHub)](https://actions-badge.atrox.dev/badgerati/loom/goto)
[![PowerShell](https://img.shields.io/powershellgallery/dt/loom.svg?label=PowerShell&colorB=085298&logo=powershell&logoColor=white)](https://www.powershellgallery.com/packages/Loom)

[![GitHub Sponsors](https://img.shields.io/github/sponsors/Badgerati?color=%23ff69b4&logo=github&style=flat&label=Sponsers)](https://github.com/sponsors/Badgerati)
[![Ko-fi](https://img.shields.io/static/v1?logo=kofi&label=Ko-fi&logoColor=white&message=Buy+me+a+coffee&color=ff5f5f)](https://ko-fi.com/badgerati)
[![PayPal](https://img.shields.io/static/v1?logo=paypal&label=PayPal&logoColor=white&message=Donate&color=00457C)](https://paypal.me/badgerati)

- [📘 Documentation](#-documentation)
- [🚀 Features](#-features)
- [📦 Install](#-install)
- [🙌 Contributing](#-contributing)
- [📅 In Planning](#-in-planning)

Loom is a cross-platform, type-strict, sandboxed template language for PowerShell. Put expressions between `{{` and `}}` in any string or file, and Loom fills them in, using [variables](https://badgerati.github.io/Loom/Tutorials/Variables/), [pipelines of actions](https://badgerati.github.io/Loom/Tutorials/Template-Syntax/), [logic](https://badgerati.github.io/Loom/Tutorials/Logic/), [loops](https://badgerati.github.io/Loom/Tutorials/Loops/) and [control statements](https://badgerati.github.io/Loom/Tutorials/Statements/) like `@if` and `@foreach`.

Values are never converted behind your back, and templates can't run PowerShell code, only Loom's actions and any [custom actions](https://badgerati.github.io/Loom/Tutorials/Custom-Actions/) you add.

> [!WARNING]
> Loom is in early development (0.x), so expect some breaking changes between releases until 1.0. They're listed in each release's notes.

```powershell
$template = @'
{
    "name": "{{ var:name | string:lower }}",
    "environment": "{{ env:APP_ENV | default("dev") }}",
    "tags": {{ var:tags | where(each:value | ne("internal")) | array:join('", "') | string:wrap('["', '"]') }}
}
'@

$template | Invoke-Loom -Variables @{ name = 'Orders-API'; tags = @('web', 'internal', 'api') }
```

```json
{
    "name": "orders-api",
    "environment": "dev",
    "tags": ["web", "api"]
}
```

See [here](https://badgerati.github.io/Loom/Getting-Started/) to write your first template!

## 📘 Documentation

All documentation and tutorials for Loom can be [found here](https://badgerati.github.io/Loom).

To build the documentation locally, you'll need PowerShell 7 and the [`InvokeBuild`](https://github.com/nightroman/Invoke-Build) module. The build installs these if they're missing - `pip` (and Python, with Chocolatey, brew, apt-get or yum, if there's none), then the pinned versions of:

- The [`platyPS`](https://github.com/PowerShell/platyPS) module.
- [MkDocs](https://www.mkdocs.org) and [Material for MkDocs](https://squidfunk.github.io/mkdocs-material/), with `pip`.

Then run:

```powershell
Invoke-Build Docs
```

This regenerates the function reference and builds the site into `./site`. To preview it as you edit, run `mkdocs serve` and open `http://127.0.0.1:8000` in your browser.

## 🚀 Features

* Cross-platform, on Windows PowerShell 5.1 and PowerShell 7+
* Expand templates from strings or files, and write the output to files
* Include shared templates, such as headers and footers, from allowed folders only
* Variables, environment variables, and defaults for missing values, with clear errors for typos
* Pipelines of actions, such as `var:name | string:trim | string:lower`
* Jinja-style whitespace control, with `{{-` and `-}}`
* Several expressions per block with `;`, and `.loom` script files made only of expressions
* Built-in actions for strings, integers, decimals, booleans, arrays and dictionaries
* Comparisons, `and`/`or`/`not`, `ternary` and `coalesce`
* Loop and filter lists with `foreach`, `for` and `where`
* Type-strict values, with `as:*` to convert and `is:*` to check
* Reusable contexts to share variables across templates
* Add your own namespaces and actions
* Approve or deny namespaces and actions, and limit nesting, regex time and sizes, for [templates you don't trust](https://badgerati.github.io/Loom/Tutorials/Security/)

## 📦 Install

You can install Loom from the PowerShell Gallery:

```powershell
Install-Module -Name Loom
```

Or clone the repository, and import it from source:

```powershell
git clone https://github.com/Badgerati/Loom.git
Import-Module ./Loom/src/Loom.psd1
```

## 🙌 Contributing

> The full contributing guide can be [found here](./.github/CONTRIBUTING.md)

Pull Requests, Bug Reports and Feature Requests are welcome! Feel free to help out with Issues.

To run the tests, run the following from the root of the repository (this will install Pester if needed):

```powershell
Invoke-Build Test
```

## 📅 In Planning

Ideas for the next release, 0.3:

* Lookups on variables, such as `var:user.name`
* Consistent output for dates, GUIDs and objects, and fixed decimal places
* `[pscustomobject]`, such as from `ConvertFrom-Json`, working as a dictionary
* Comments in templates
* Looping over dictionaries, with `each:key`
* A `date` namespace, and `as:json`
* Optional output escaping, such as for HTML
* Reusing a parsed template, for faster repeated rendering
