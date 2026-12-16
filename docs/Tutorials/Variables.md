# Variables

## Passing Variables

Pass a hashtable to `-Variables` on [Invoke-Loom](../Functions/Invoke-Loom.md), and read values with `var:<name>`, or `v:<name>` for short:

```powershell
'{{ var:first }} {{ v:last }}' | Invoke-Loom -Variables @{ first = 'John'; last = 'Smith' }
# John Smith
```

Variables keep their type, so numbers, booleans, arrays and hashtables all work:

```powershell
$variables = @{
    name  = 'John'
    tags  = @('admin', 'dev')
    owner = @{ email = 'john@example.com' }
}

'{{ var:name }}: {{ var:tags | join(", ") }} ({{ var:owner | dict:get("email") }})' |
    Invoke-Loom -Variables $variables
# John: admin, dev (john@example.com)
```

## Missing Variables

A missing variable is `$null`, and outputs nothing. Use `default` for a fallback:

```powershell
'{{ var:missing | default("fallback") }}' | Invoke-Loom
# fallback
```

## Environment Variables

Read them with `env:<name>`. Unset or empty ones are `$null`:

```powershell
$env:APP_HOME = '/opt/app'

'{{ env:APP_HOME }}' | Invoke-Loom
# /opt/app

'{{ env:APP_PORT | default("8080") }}' | Invoke-Loom
# 8080
```

Environment variables are always strings; use [as:int](Namespaces/As.md) and friends to convert them.

## Setting Variables

`var("name")` stores the piped value for later expressions. It outputs nothing, unless you pass `true` as a second argument:

```powershell
'{{ var:name | split | get(0) | var("firstName") }}Hello, {{ var:firstName }}!' |
    Invoke-Loom -Variables @{ name = 'John Smith' }
# Hello, John!
```

## Scopes

Each item of a loop, such as `foreach` or `where`, gets its own scope. A variable created inside the loop only exists for that item, so it's gone once the loop ends:

```powershell
'{{ var:tags | foreach(each:value | upper | var("tag", true)) | join(", ") }} [{{ var:tag }}]' |
    Invoke-Loom -Variables @{ tags = @('web', 'api') }
# WEB, API []
```

A variable that already exists outside the loop is updated instead, so totals and counters work:

```powershell
'{{ 0 | var("total"); var:nums | foreach(var:total | int:add(each:value) | var("total")); var:total }}' |
    Invoke-Loom -Variables @{ nums = @(3, 8, 1) }
# 12
```

## Sharing Variables

To share variables between templates, create a context with [New-LoomContext](../Functions/New-LoomContext.md) and pass it to each call. Variables set by one template are available to the next:

```powershell
$context = New-LoomContext -Variables @{ app = 'orders' }

'{{ "v2" | var("version") }}' | Invoke-Loom -Context $context
'{{ var:app }}-{{ var:version }}' | Invoke-Loom -Context $context
# orders-v2
```

`-Variables` can still be used with `-Context`; they're added to the context, replacing any with the same name.
