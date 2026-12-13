# Custom Actions

## Namespaces

Actions live on a context, so start with [New-LoomContext](../Functions/New-LoomContext.md), then add a namespace with [Register-LoomNamespace](../Functions/Register-LoomNamespace.md):

```powershell
$context = New-LoomContext | Register-LoomNamespace -Namespace 'text' -Alias 'txt'
```

Registering a namespace or alias that already exists throws an error.

## Filters

Add actions with [Register-LoomAction](../Functions/Register-LoomAction.md). The script block reads `$Loom`, and its output is the result. For a filter, the piped value is `$Loom.Value`:

```powershell
$context | Register-LoomAction -Namespace 'text' -Name 'reverse' -Type Filter -ValueType ([string]) -ScriptBlock {
    $chars = $Loom.Value.ToCharArray()
    [array]::Reverse($chars)
    -join $chars
} -NoPassThru

'{{ var:name | txt:reverse }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }
# nhoJ
```

`-ValueType` is optional; when set, any other type throws an error.

## Arguments

Arguments aren't evaluated for you, since each one could be a pipeline. Use [Invoke-LoomAst](../Functions/Invoke-LoomAst.md):

```powershell
$context | Register-LoomAction -Namespace 'text' -Name 'pad' -Type Filter -ValueType ([string]) -ScriptBlock {
    if ($Loom.Arguments.Count -ne 1) {
        throw "The 'text:pad' action requires exactly one argument."
    }

    $width = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
    $Loom.Value.PadLeft($width)
} -NoPassThru

'[{{ var:name | text:pad(8) }}]' | Invoke-Loom -Context $context -Variables @{ name = 'John' }
# [    John]
```

Passing `$Loom.Metadata` keeps `each:value` working inside loops.

## Functions

A piped value becomes a function's first argument:

```powershell
$context | Register-LoomAction -Namespace 'text' -Name 'lorem' -Type Function -ScriptBlock {
    $words = 3
    if ($Loom.Arguments.Count -gt 0) {
        $words = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
    }

    (@('lorem', 'ipsum', 'dolor', 'sit', 'amet') | Select-Object -First $words) -join ' '
} -NoPassThru

'{{ text:lorem }} | {{ text:lorem(2) }} | {{ 4 | text:lorem }}' | Invoke-Loom -Context $context
# lorem ipsum dolor | lorem ipsum | lorem ipsum dolor sit
```

## Properties

Properties take no arguments and only start a pipeline. Leave out `-Name` to handle every name in the namespace; the name used is in `$Loom.Name`:

```powershell
$settings = @{ region = 'uk-south'; tier = 'standard' }

$context | Register-LoomNamespace -Namespace 'config' -NoPassThru
$context | Register-LoomAction -Namespace 'config' -Type Property -ScriptBlock {
    $settings[$Loom.Name]
}.GetNewClosure() -NoPassThru

'{{ config:region }} ({{ config:tier }})' | Invoke-Loom -Context $context
# uk-south (standard)
```

`GetNewClosure()` captures `$settings`, so it's still there when the action runs.

## Returning Collections

PowerShell unrolls collections on return, so a one-item array would arrive as just the item. Use the comma operator:

```powershell
$context | Register-LoomAction -Namespace 'text' -Name 'words' -Type Filter -ValueType ([string]) -ScriptBlock {
    return , @($Loom.Value -split '\s+')
} -NoPassThru

'{{ "hello" | text:words | length }}' | Invoke-Loom -Context $context
# 1
```

## $Loom

| Key | Description |
|---|---|
| `Value` | The piped value (functions get it as their first argument instead) |
| `Arguments` | The unevaluated arguments |
| `Context` | The context: `Variables`, `Actions`, `Aliases` and `Defaults` |
| `Namespace` | The namespace the action was called from |
| `Metadata` | Pipeline state, like the current loop item |
| `Name` | The name used, for wildcard actions |

[ConvertTo-LoomString](../Functions/ConvertTo-LoomString.md) turns any value into the text Loom would output.

## Tips

- 💬 Throw errors that name your action; Loom passes them on as they are.
- ✅ Check argument types after evaluating them.
- ♻️ Register an action again with the same name to replace it.
