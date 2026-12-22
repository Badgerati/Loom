# Getting Started

## Requirements

- Windows PowerShell 5.1, or PowerShell 7+
- Windows, Linux or macOS

## Installation

From the PowerShell Gallery:

```powershell
Install-Module -Name Loom -Scope CurrentUser
Import-Module -Name Loom
```

Or from source:

```powershell
git clone https://github.com/Badgerati/Loom.git
Import-Module ./Loom/src/Loom.psd1
```

## First Template

Expressions go between `{{` and `}}`; everything else is left as it is. Pass the template to [Invoke-Loom](Functions/Invoke-Loom.md), or its alias `loom`:

```powershell
'Hello, {{ "World" }}!' | Invoke-Loom
# Hello, World!
```

## Variables

Pass values in with `-Variables`, and read them with `var:<name>`:

```powershell
'Hello, {{ var:name }}!' | loom -Variables @{ name = 'John' }
# Hello, John!
```

Missing variables output nothing. Use `default` for a fallback:

```powershell
'Hello, {{ var:name | default("stranger") }}!' | loom
# Hello, stranger!
```

## Pipelines

Chain actions with `|`. Each one receives the result of the one before:

```powershell
'{{ var:name | string:trim | string:upper }}' | loom -Variables @{ name = '  john  ' }
# JOHN
```

Arguments go in brackets, and can be pipelines too:

```powershell
'{{ var:first | string:append(" ") | string:append(var:last | string:upper) }}' |
    loom -Variables @{ first = 'John'; last = 'Smith' }
# John SMITH
```

## Files

Given `greeting.txt`:

```text
Dear {{ var:name }},
Your order of {{ var:items | array:length }} items has shipped: {{ var:items | array:join(", ") }}.
```

Expand it with `-Path`, and optionally save the result with `-OutFile`:

```powershell
$variables = @{ name = 'John'; items = @('book', 'lamp') }

Invoke-Loom -Path ./greeting.txt -Variables $variables
# Dear John,
# Your order of 2 items has shipped: book, lamp.

Invoke-Loom -Path ./greeting.txt -Variables $variables -OutFile ./greeting.out.txt
```

## Next Steps

- 📖 [Template Syntax](Tutorials/Template-Syntax.md): literals, pipelines and actions.
- 🧰 [Namespaces](Tutorials/Namespaces/String.md): every built-in action, by namespace.
- 🔌 [Custom Actions](Tutorials/Custom-Actions.md) and [Custom Statements](Tutorials/Custom-Statements.md): add your own.
