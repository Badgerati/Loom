# Security

Templates can't run PowerShell code, only Loom's actions and any [custom actions](Custom-Actions.md) you add. For templates you don't fully trust, Loom can also limit which actions they use and how much work they do.

## Access Rules

Access rules live on a context from [New-LoomContext](../Functions/New-LoomContext.md). Pipe the context through any of these, then pass it to [Invoke-Loom](../Functions/Invoke-Loom.md) with `-Context`:

| Function | Does |
|---|---|
| [Approve-LoomCollection](../Functions/Approve-LoomCollection.md) | Allows every namespace in the approved collections |
| [Deny-LoomCollection](../Functions/Deny-LoomCollection.md) | Blocks every namespace in a collection |
| [Approve-LoomNamespace](../Functions/Approve-LoomNamespace.md) | Allows only the approved namespaces |
| [Deny-LoomNamespace](../Functions/Deny-LoomNamespace.md) | Blocks namespaces |
| [Approve-LoomAction](../Functions/Approve-LoomAction.md) | Allows only the approved actions within a namespace |
| [Deny-LoomAction](../Functions/Deny-LoomAction.md) | Blocks actions within a namespace |

Each takes `-PassThru` to return the context, so they can be chained:

```powershell
$context = New-LoomContext |
    Deny-LoomNamespace -Namespace 'dict' -PassThru |
    Approve-LoomAction -Namespace 'int' -Name 'random' -PassThru |
    Deny-LoomAction -Namespace 'string' -Name 'random' -PassThru

'{{ int:random(10) | is:int }}' | Invoke-Loom -Context $context
# True

'{{ string:random(10) }}' | Invoke-Loom -Context $context
# Access to 'string:random' is not allowed.
```

### Rules

* 🟢 With nothing approved or denied, everything is allowed.
* ✅ Once any namespace or collection is approved, only approved ones are allowed. The same goes for the actions in a namespace.
* ⛔ Anything denied is blocked, even if it's also approved.
* 🧩 A call must pass both levels: its namespace, then its action.
* 🎯 Action rules only affect their own namespace, so `int:random` and `string:random` can have different rules.
* ➕ Calls add to the rules, so several can be chained.

The namespace must already be registered, so a typo throws straight away. Aliases work too, and templates can't use an alias to get around a rule.

### Collections

Rules are for the built-in collection, `loom`, unless you give another with `-Collection`. To allow the built-in actions and some of your [custom ones](Custom-Actions.md):

```powershell
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
$context | Get-LoomCollection -Name 'acme' |
    Register-LoomNamespace -Name 'text' -PassThru |
    Register-LoomNamespace -Name 'admin'

$context | Approve-LoomCollection -Name 'loom'
$context | Approve-LoomNamespace -Collection 'acme' -Namespace 'text'

'{{ acme.admin:reset }}' | Invoke-Loom -Context $context
# Access to 'acme.admin:reset' is not allowed.
```

Rules apply to where an action comes from. If `acme.text` [extends](Custom-Actions.md#extending) `string`, denying `string` also blocks the actions `acme.text` gets from it. Replacing a built-in action doesn't block the original, which a template can still run as `loom.string:upper`: deny that one too if it matters. `-DefaultCollection` doesn't change which collection a rule is for.

[Custom statements](Custom-Statements.md), such as `@acme.retry`, need their whole collection to be allowed: denying `acme` blocks them, and once anything is approved, `acme` itself has to be. Denying `loom` blocks the [built-in statements](Statements.md), such as `@if`, along with the built-in actions, but they don't need approving.

Rules stay when a collection, namespace or action is removed, and apply again if it's registered again.

### Names

The name is what a template writes after `namespace:`:

| Namespace | Name is | Example |
|---|---|---|
| `env` | The environment variable | `HOME` in `env:HOME` |
| `var` | The variable | `name` in `var:name` |
| Any other | The action | `random` in `string:random` |

Names can use wildcards and are matched without case, which helps with environment variables:

```powershell
$context = New-LoomContext |
    Approve-LoomAction -Namespace 'env' -Name 'APP_*' -PassThru |
    Deny-LoomAction -Namespace 'env' -Name '*TOKEN*', '*SECRET*' -PassThru

'{{ env:PATH }}' | Invoke-Loom -Context $context
# Access to 'env:PATH' is not allowed.
```

### Variables

Rules for the `var` namespace use variable names, and [vars](Variables.md#all-variables) follows them too, leaving out any that are blocked. Asking for a blocked one by name throws, including with `hasvar` or a `default`:

```powershell
$context = New-LoomContext | Deny-LoomAction -Namespace 'var' -Name '*secret*' -PassThru

'{{ vars }}' | Invoke-Loom -Context $context -Variables @{ name = 'John'; dbSecret = 'abc' }
# {"name":"John"}

'{{ vars(["dbSecret"]) }}' | Invoke-Loom -Context $context
# Access to 'var:dbSecret' is not allowed.
```

### Generic Actions

Rules apply to what templates write. Generic `core` actions, such as `upper` or `join`, pass their work to `string`, `array` or `dict` behind the scenes, and that still works when those namespaces aren't approved:

```powershell
$context = New-LoomContext | Approve-LoomNamespace -Namespace 'core' -PassThru

'{{ "abc" | upper }}' | Invoke-Loom -Context $context
# ABC
```

To block one completely, deny it in both namespaces, for example `string:upper` and `core:upper`.

## Limits

These are set with parameters on [New-LoomContext](../Functions/New-LoomContext.md), or on [Invoke-Loom](../Functions/Invoke-Loom.md) for a single call:

| Parameter | Limits | Default |
|---|---|---|
| `-Depth` | How deeply arguments can be [nested](Template-Syntax.md#nesting-depth) | 10 |
| `-RegexTimeout` | Milliseconds a regex [match](Namespaces/String.md#inspecting) can take | 1000 |
| `-MaxStringLength` | Characters built by `repeat`, `indent` and `string:random` | 500,000 |
| `-MaxRangeSize` | Items built by `int:range` and `double:range` | 5,000 |
| `-MaxIterations` | Loop passes in one call, across every `@for`, `@foreach`, `@while`, `@do`, `foreach` and `where` | 100,000 |

Going over a limit throws an error.

## Includes

[template:include](Includes.md) only reads files from the template's own folder, when it's loaded with `-Path`, and the `-IncludePath` folders, along with their sub-folders. Links, `..` outside those folders, alternate data streams and device paths all throw. A template supplied as a string can't include anything without `-IncludePath`.

An included template only sees the [variables passed to it](Includes.md#variables). It isn't otherwise restricted: it can use any action the context allows, such as reading environment variables, and the same access rules apply to its variables' names.

To block includes completely:

```powershell
$context = New-LoomContext | Deny-LoomNamespace -Namespace 'template' -PassThru
```

## Untrusted Templates

A good starting point is to block environment variables and includes, allow only the variables the template needs, and tighten the limits:

```powershell
$context = New-LoomContext -RegexTimeout 250 -MaxStringLength 10000 -MaxRangeSize 100 -MaxIterations 1000 |
    Deny-LoomNamespace -Namespace 'env', 'template' -PassThru |
    Approve-LoomAction -Namespace 'var' -Name 'name', 'items' -PassThru

'Hello, {{ var:name }}!' | Invoke-Loom -Context $context -Variables @{ name = 'John' }
# Hello, John!
```

!!! tip
    Errors include the template's own text, so take care when showing them to someone other than the template's author.
