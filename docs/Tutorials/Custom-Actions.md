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
$context | Register-LoomAction -Namespace 'text' -Name 'reverse' -Type Filter -ValueType (New-LoomArgumentType -Type ([string])) -ScriptBlock {
    $chars = $Loom.Value.ToCharArray()
    [array]::Reverse($chars)
    -join $chars
} -NoPassThru

'{{ var:name | txt:reverse }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }
# nhoJ
```

`-ValueType` is optional. It takes the same rules as an argument, from [New-LoomArgumentType](../Functions/New-LoomArgumentType.md) (see [Arguments](#arguments)): a value of another type, or `$null` without `-AllowNull`, throws an error. A `-Default` is used when there's no value at all (nothing piped, and no arguments).

## Arguments

Actions take no arguments unless you declare them. `-MinArguments` and `-MaxArguments` set how many (use `[int]::MaxValue` for no limit), and `-ArgumentType` sets the rules for each one, created with [New-LoomArgumentType](../Functions/New-LoomArgumentType.md). Loom checks the count, evaluates each argument, and checks its type before the script block runs, so `$Loom.Arguments` holds the values:

```powershell
$context | Register-LoomAction -Namespace 'text' -Name 'pad' -Type Filter -ValueType (New-LoomArgumentType -Type ([string])) -MinArguments 1 -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Type ([int])
) -ScriptBlock {
    $Loom.Value.PadLeft($Loom.Arguments[0])
} -NoPassThru

'[{{ var:name | text:pad(8) }}]' | Invoke-Loom -Context $context -Variables @{ name = 'John' }
# [    John]

'{{ var:name | text:pad("8") }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }
# The 'text:pad' action argument 1 must be [int], but got [string].
```

[New-LoomArgumentType](../Functions/New-LoomArgumentType.md) options:

| Option | Effect |
|---|---|
| `-Type` | The types allowed, such as `([int])` or `([double]), ([int])`. Any type when left out |
| `-AllowNull` | Allows `$null`, which otherwise throws |
| `-Default` | Makes the argument optional, with this value when it's left out |
| `-Lazy` | Doesn't evaluate the argument first; see [Lazy Arguments](#lazy-arguments) |

`-ArgumentType` takes one entry per position, and the last entry also applies to any arguments after it. Arguments with a default must come last.

## Functions

A piped value becomes a function's first argument. Here the argument is optional, with a default of 3:

```powershell
$context | Register-LoomAction -Namespace 'text' -Name 'lorem' -Type Function -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Type ([int]) -Default 3
) -ScriptBlock {
    (@('lorem', 'ipsum', 'dolor', 'sit', 'amet') | Select-Object -First $Loom.Arguments[0]) -join ' '
} -NoPassThru

'{{ text:lorem }} | {{ text:lorem(2) }} | {{ 4 | text:lorem }}' | Invoke-Loom -Context $context
# lorem ipsum dolor | lorem ipsum | lorem ipsum dolor sit
```

## Lazy Arguments

A `-Lazy` argument isn't evaluated until the action asks for it with [Invoke-LoomArgument](../Functions/Invoke-LoomArgument.md), so it can be skipped, or evaluated more than once, such as for each item in a loop. Its rules are still checked:

```powershell
$context | Register-LoomAction -Namespace 'text' -Name 'orelse' -Type Filter -ValueType (New-LoomArgumentType -Type ([string])) -MinArguments 1 -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Type ([string]) -Lazy
) -ScriptBlock {
    if ($Loom.Value.Length -gt 0) {
        return $Loom.Value
    }

    Invoke-LoomArgument -Loom $Loom -Index 0
} -NoPassThru

'{{ var:title | text:orelse("(no title)") }}' | Invoke-Loom -Context $context -Variables @{ title = '' }
# (no title)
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
$context | Register-LoomAction -Namespace 'text' -Name 'words' -Type Filter -ValueType (New-LoomArgumentType -Type ([string])) -ScriptBlock {
    return , @($Loom.Value -split '\s+')
} -NoPassThru

'{{ "hello" | text:words | length }}' | Invoke-Loom -Context $context
# 1
```

## $Loom

| Key | Description |
|---|---|
| `Value` | The piped value (functions get it as their first argument instead) |
| `Arguments` | The evaluated arguments, plus the defaults of any left out (lazy ones are evaluated with [Invoke-LoomArgument](../Functions/Invoke-LoomArgument.md)) |
| `Context` | The context: `Variables`, `Actions`, `Aliases` and `Defaults` |
| `Namespace` | The namespace the action was called from |
| `Action` | The action's full name, such as `text:pad` |
| `Metadata` | Pipeline state, like the current loop item |
| `Name` | The name used, for wildcard actions |

[ConvertTo-LoomString](../Functions/ConvertTo-LoomString.md) turns any value into the text Loom would output.

## Tips

- 💬 Throw errors that name your action; Loom passes them on as they are.
- ✅ Declare argument types with `-ArgumentType`, rather than checking them in the script block.
- ♻️ Register an action again with the same name to replace it.
