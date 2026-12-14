# Contributing to Loom

- [👋 Welcome](#-welcome)
- [🐛 Issues](#-issues)
- [🔧 Setup](#-setup)
- [🧪 Tests](#-tests)
- [📐 Code Style](#-code-style)
- [🧩 Adding Actions](#-adding-actions)
- [📘 Documentation](#-documentation)
- [🚀 Pull Requests](#-pull-requests)

## 👋 Welcome

Thanks for taking the time to contribute! Bug fixes, new actions, documentation and ideas are all welcome.

## 🐛 Issues

Before raising an issue, please check it hasn't already been raised. When reporting a bug, include:

- The template, and the variables passed in.
- What you expected, and what actually happened (including any error).
- Your PowerShell version (`$PSVersionTable.PSVersion`) and OS.

For features and new actions, describe what you'd like to do, and a template showing how you'd use it.

## 🔧 Setup

You'll need:

- Windows PowerShell 5.1 and/or PowerShell 7+.
- The [`InvokeBuild`](https://github.com/nightroman/Invoke-Build) module: `Install-Module -Name InvokeBuild`.
- The [`PSScriptAnalyzer`](https://github.com/PowerShell/PSScriptAnalyzer) module: `Install-Module -Name PSScriptAnalyzer`.

Then import the module from source:

```powershell
Import-Module ./src/Loom.psd1 -Force
```

## 🧪 Tests

Tests use [Pester](https://pester.dev) 6, which is installed for you if it's missing. Run them from the root of the repository:

```powershell
Invoke-Build Test
```

Loom supports both Windows PowerShell 5.1 and PowerShell 7+, so please run the tests in both `powershell.exe` and `pwsh` where you can.

- 🧪 Unit tests live in `tests/unit`, one file per public `.ps1` file.
- 📋 Compliance tests in `tests/compliance` check exports, verbs and help.
- 🚫 Tests mustn't write files: mock `Out-File`, and read inputs from `tests/unit/fixtures`.

Code must also pass PSScriptAnalyzer with no findings:

```powershell
'./src', './tests' | ForEach-Object { Invoke-ScriptAnalyzer -Path $_ -Recurse -Settings ./PSScriptAnalyzerSettings.psd1 }
```

## 📐 Code Style

- **Compatibility:** code must run on Windows PowerShell 5.1, so avoid PowerShell 7-only features like `??`, `?.`, ternaries and `ValidateNotNullOrWhiteSpace`.
- **Names:** use approved verbs that exist in 5.1 (so not `Build` or `Deploy`), and prefix nouns with `Loom`, like `Invoke-Loom`.
- **Files:** group functions into one file per capability, rather than one file per function.
- **Functions:** a plain `param()` block followed by the body, with no `begin`/`process`/`end` blocks.
- **`[CmdletBinding()]`:** on public functions, but not private ones.
- **Help:** public functions need comment-based help above the `function` keyword, with `.SYNOPSIS`, `.DESCRIPTION`, a `.PARAMETER` for each parameter, and at least one `.EXAMPLE`. This is used to generate the docs.
- **Errors:** throw, with a clear message.
- **Exports:** public functions and aliases must be listed in `src/Loom.psd1`.

## 🧩 Adding Actions

Built-in actions live in `src/Private/Actions`, with one file per namespace. Each action's script block receives a `$Loom` variable holding the piped value, its arguments, and the context.

- **Arguments:** these aren't evaluated for you. Use `Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata`.
- **Validation:** check the number and types of arguments, and throw errors that name the action, like `"The 'string:repeat' action requires exactly one argument."`.
- **Collections:** return them with the comma operator (`return , $array`), or a one-item array becomes just its item.
- **New namespaces:** register them from `Register-LoomActionInbuilt` in `src/Private/Actions.ps1`.

The [Custom Actions](https://badgerati.github.io/Loom/Tutorials/Custom-Actions/) tutorial covers how actions work in more detail.

## 📘 Documentation

Documentation lives in `docs`, and is built with [MkDocs](https://www.mkdocs.org) and [Material for MkDocs](https://squidfunk.github.io/mkdocs-material/). To build it, you'll need PowerShell 7. The build installs `pip` if it's missing (and Python, with Chocolatey, brew, apt-get or yum, if there's none), and the pinned versions of [`platyPS`](https://github.com/PowerShell/platyPS), MkDocs and Material for MkDocs (with `pip`) if they're missing. Then:

```powershell
Invoke-Build Docs
```

- 🧩 When adding or changing an action, update its page in `docs/Tutorials/Namespaces`.
- 🤖 Pages in `docs/Functions` are generated from comment-based help, so update the help and rebuild rather than editing them.
- 🗺️ New pages need adding to the `nav` in `mkdocs.yml`.
- ✏️ Keep pages short and friendly, with examples you've run yourself.

## 🚀 Pull Requests

1. Fork the repository, and create a branch for your change.
2. Make your change, with tests and documentation.
3. Make sure the tests and PSScriptAnalyzer pass.
4. Open a Pull Request against `master`, describing the change and linking any related issue.
