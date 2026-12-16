# Includes

`template:include` renders another template file, and outputs its text where it's called. Use it to share parts between templates, such as a header or footer.

## Including

Given `templates/partials/header.txt`:

```text
Hi {{ var:name }},
```

`templates/partials/footer.txt`:

```text
Thanks,
{{ var:company }}
```

And `templates/email.txt`:

```text
{{ template:include("partials/header.txt") }}
Your order has shipped.

{{ template:include("partials/footer.txt") }}
```

```powershell
Invoke-Loom -Path ./templates/email.txt -Variables @{ name = 'John'; company = 'Acme' }
```

```text
Hi John,

Your order has shipped.

Thanks,
Acme
```

- The alias `tpl` works too: `tpl:include("partials/footer.txt")`.
- The path can come from a pipeline, such as `var:theme | string:append(".txt") | template:include`.
- The output is text, so it can be piped on: `template:include("footer.txt") | upper`.
- A `.loom` file is rendered as a [script](Scripts.md).
- Included templates are read as UTF-8, and use the same [trim mode](Template-Syntax.md#whitespace-control).

## Paths

A relative path is from the folder of the template doing the including, so a partial can include its own neighbours.

Templates can only be included from:

| Folder | When |
|---|---|
| The template's own folder, and its sub-folders | The template was loaded with `-Path` on [Invoke-Loom](../Functions/Invoke-Loom.md) |
| The `-IncludePath` folders, and their sub-folders | Always |

Anything else throws, even through `..`:

```powershell
# templates/escape.txt: {{ template:include("../shared/legal.txt") }}
Invoke-Loom -Path ./templates/escape.txt
# The template '...\shared\legal.txt' can't be included: it's outside the include folders.
```

## Shared Folders

`-IncludePath`, on [Invoke-Loom](../Functions/Invoke-Loom.md) or [New-LoomContext](../Functions/New-LoomContext.md), allows more folders, such as templates shared on a file share. Relative folders are from the current location:

```powershell
Invoke-Loom -Path ./templates/escape.txt -IncludePath ./shared -Variables @{ company = 'Acme' }
# Copyright Acme
```

Absolute and UNC paths work too, when they're inside an allowed folder:

```powershell
'{{ template:include("\\fileserver\templates\legal.txt") }}' | Invoke-Loom -IncludePath '\\fileserver\templates'
```

A template supplied as a string has no folder of its own, so it can only include from `-IncludePath`, using absolute paths.

## Variables

An included template sees all the variables of the template including it, and can update them. Variables it creates stay inside it, like a [loop](Variables.md#scopes):

```powershell
# templates/greeting.txt: {{ "Hello" | var("word"); var:word }}, {{ var:name }}!
# templates/page.txt: {{ template:include("greeting.txt") }} ({{ var:word | default("no word") }})
Invoke-Loom -Path ./templates/page.txt -Variables @{ name = 'John' }
# Hello, John! (no word)
```

Loop values, `each:value` and `each:index`, aren't passed to an included template; [pass them as values](#passing-values) instead.

## Passing Values

A [dictionary](Template-Syntax.md#dictionaries) as the second argument sets variables in the included template only, such as the current item of a loop:

```powershell
# templates/user.txt: {{ var:user | dict:get("name") }} <{{ var:user | dict:get("email") }}>
# templates/users.txt: {{ var:users | foreach(template:include("user.txt", <user: each:value>)) | join(", ") }}
$users = @(
    @{ name = 'John'; email = 'john@example.com' }
    @{ name = 'Ann'; email = 'ann@example.com' }
)

Invoke-Loom -Path ./templates/users.txt -Variables @{ users = $users }
# John <john@example.com>, Ann <ann@example.com>
```

A passed value hides a variable of the same name for the included template only, and is gone afterwards:

```powershell
# templates/badge.txt: [{{ var:label }}]
# templates/page.txt: {{ template:include("badge.txt", <label: "new">) }} {{ var:label }}
Invoke-Loom -Path ./templates/page.txt -Variables @{ label = 'parent' }
# [new] parent
```

The values can also come from a variable holding a hashtable, such as `template:include("user.txt", var:values)`.

## Errors

- A path outside the allowed folders, or one that doesn't exist.
- A path with a `:` anywhere but after a drive letter, such as `header.txt:stream`, or a device path, such as `\\?\C:\file.txt`.
- A symbolic link, junction or hard link anywhere between the allowed folder and the file.
- A template that includes itself, directly or through others: `a.txt -> b.txt -> a.txt`.
- Includes nested deeper than `-Depth`, where each include is one level.

Includes can be blocked completely with `Deny-LoomNamespace -Namespace 'template'`; see [Security](Security.md).
