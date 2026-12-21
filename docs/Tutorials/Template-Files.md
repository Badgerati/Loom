# Template Files

## Reading Files

Pass a path to `-Path` on [Invoke-Loom](../Functions/Invoke-Loom.md). Any text file works, read as UTF-8 (unless it has a byte order mark for another encoding). Given `appsettings.template.json`:

```json
{
    "name": "{{ var:name | string:lower }}",
    "environment": "{{ env:APP_ENV | default("dev") }}",
    "replicas": {{ var:replicas | default(1) }},
    "debug": {{ var:debug | default(false) | ternary("true", "false") }}
}
```

```powershell
Invoke-Loom -Path ./appsettings.template.json -Variables @{ name = 'Orders-API'; replicas = 3 }
```

```json
{
    "name": "orders-api",
    "environment": "dev",
    "replicas": 3,
    "debug": false
}
```

!!! tip
    Booleans output as `True` and `False`. For lower case, like JSON needs, use `ternary("true", "false")`.

!!! tip
    Use `{{-` and `-}}` to keep expressions on their own lines in a file without leaving extra line breaks in the output. See [Whitespace Control](Template-Syntax.md#whitespace-control).

!!! tip
    Share parts between templates, such as a header or footer, with [template:include](Includes.md).

## Writing Files

`-OutFile` writes the result to a file instead of returning it, as UTF-8 with no trailing newline:

```powershell
Invoke-Loom -Path ./appsettings.template.json -Variables @{ name = 'Orders-API' } -OutFile ./appsettings.json
```

## Multiple Files

Share one context, from [New-LoomContext](../Functions/New-LoomContext.md), across several templates:

```powershell
$context = New-LoomContext -Variables @{ name = 'Orders-API'; replicas = 3 }

Get-ChildItem -Path ./templates -Filter '*.template.*' | ForEach-Object {
    $outFile = Join-Path ./output ($_.Name -replace '\.template', '')
    Invoke-Loom -Path $_.FullName -Context $context -OutFile $outFile
}
```

## Per Environment

One template, different variables:

```powershell
$environments = @{
    dev  = @{ name = 'Orders-API'; replicas = 1; debug = $true }
    prod = @{ name = 'Orders-API'; replicas = 5; debug = $false }
}

foreach ($environment in $environments.Keys) {
    Invoke-Loom -Path ./appsettings.template.json -Variables $environments[$environment] -OutFile "./appsettings.$environment.json"
}
```
