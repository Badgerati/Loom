# Custom Actions

## Collections and Namespaces

An action lives in a namespace, and a namespace in a collection of your own. Both live on a context, so start with [New-LoomContext](../Functions/New-LoomContext.md):

```powershell
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru

$context | Get-LoomCollection -Name 'acme' |
    Register-LoomNamespace -Name 'text' -Alias 'txt' -PassThru |
    Register-LoomNamespace -Name 'count' -PassThru |
    Register-LoomNamespace -Name 'config'
```

Templates write all three names, such as `acme.text:reverse`. A name without a collection means a built-in one (unless you [change the default](#replacing-built-in-actions)), so your names never conflict with Loom's, even if a new version adds the same namespace:

| Template | Runs |
|---|---|
| `string:upper`, `loom.string:upper` | The built-in action |
| `acme.string:upper` | Yours |

Each function takes its parent from the pipeline, and `-PassThru` returns that parent, so calls can be chained:

| To add or remove | Pipe in | Functions |
|---|---|---|
| A collection | The context | [Register-LoomCollection](../Functions/Register-LoomCollection.md), [Unregister-LoomCollection](../Functions/Unregister-LoomCollection.md) |
| A namespace | [Get-LoomCollection](../Functions/Get-LoomCollection.md) | [Register-LoomNamespace](../Functions/Register-LoomNamespace.md), [Unregister-LoomNamespace](../Functions/Unregister-LoomNamespace.md) |
| An action | [Get-LoomNamespace](../Functions/Get-LoomNamespace.md) | [Register-LoomAction](../Functions/Register-LoomAction.md), [Unregister-LoomAction](../Functions/Unregister-LoomAction.md) |

- Names start with a letter, and can only have letters, digits and `_`.
- Registering a name that already exists throws an error. Remove it first to replace it.
- The built-in collection, `loom`, can't be changed, but yours can [extend it](#extending).
- A collection or namespace can't be removed while another extends it.

The examples below add actions to these namespaces:

```powershell
$text = $context | Get-LoomNamespace -Collection 'acme' -Name 'text'
$count = $context | Get-LoomNamespace -Collection 'acme' -Name 'count'
$config = $context | Get-LoomNamespace -Collection 'acme' -Name 'config'
```

## Filters

Add actions with [Register-LoomAction](../Functions/Register-LoomAction.md). The script block reads `$Loom`, and its output is the result. For a filter, the piped value is `$Loom.Value`:

```powershell
$text | Register-LoomAction -Name 'reverse' -Type Filter -ValueType (New-LoomValueType -Type ([string])) -ScriptBlock {
    $chars = $Loom.Value.ToCharArray()
    [array]::Reverse($chars)
    -join $chars
}

'{{ var:name | acme.txt:reverse }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }
# nhoJ
```

`-ValueType` is optional, and sets the rules for the value with [New-LoomValueType](../Functions/New-LoomValueType.md). A value that isn't one of its `-Type`s, or is `$null` without `-AllowNull`, throws an error. A `-Default` is used when there's no value at all (nothing piped, and no arguments).

## Arguments

Actions take no arguments unless you declare them. `-MinArguments` and `-MaxArguments` set how many (use `[int]::MaxValue` for no limit), and `-ArgumentType` sets the rules for each one, created with [New-LoomArgumentType](../Functions/New-LoomArgumentType.md). Loom checks the count, evaluates each argument, and checks its type before the script block runs, so `$Loom.Arguments` holds the values:

```powershell
$text | Register-LoomAction -Name 'pad' -Type Filter -ValueType (New-LoomValueType -Type ([string])) -MinArguments 1 -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Type ([int])
) -ScriptBlock {
    $Loom.Value.PadLeft($Loom.Arguments[0])
}

'[{{ var:name | acme.text:pad(8) }}]' | Invoke-Loom -Context $context -Variables @{ name = 'John' }
# [    John]

'{{ var:name | acme.text:pad("8") }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }
# The 'acme.text:pad' action argument 1 must be [int], but got [string].
```

[New-LoomArgumentType](../Functions/New-LoomArgumentType.md) options:

| Option | Effect |
|---|---|
| `-Type` | The types allowed, such as `([int])` or `([int]), ([string])`. Any type when left out |
| `-AllowNull` | Allows `$null`, which otherwise throws |
| `-Default` | Makes the argument optional, with this value when it's left out |
| `-Lazy` | Doesn't evaluate the argument first; see [Lazy Arguments](#lazy-arguments) |

`-ArgumentType` takes one entry per position, and the last entry also applies to any arguments after it. Arguments with a default must come last.

Number types can [stand in for each other](Template-Syntax.md#types), for values as well as arguments, and the script block always gets the type it asked for. Decimals in a template are a `[decimal]`; use `-Type ([double])` if your script needs a `[double]` instead.

## Functions

A piped value becomes a function's first argument. Here the argument is optional, with a default of 3:

```powershell
$text | Register-LoomAction -Name 'lorem' -Type Function -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Type ([int]) -Default 3
) -ScriptBlock {
    (@('lorem', 'ipsum', 'dolor', 'sit', 'amet') | Select-Object -First $Loom.Arguments[0]) -join ' '
}

'{{ acme.text:lorem }} | {{ acme.text:lorem(2) }} | {{ 4 | acme.text:lorem }}' | Invoke-Loom -Context $context
# lorem ipsum dolor | lorem ipsum | lorem ipsum dolor sit
```

## Lazy Arguments

A `-Lazy` argument isn't evaluated until the action asks for it with [Invoke-LoomArgument](../Functions/Invoke-LoomArgument.md), so it can be skipped, or evaluated more than once, such as for each item in a loop. Its rules are still checked:

```powershell
$text | Register-LoomAction -Name 'orelse' -Type Filter -ValueType (New-LoomValueType -Type ([string])) -MinArguments 1 -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Type ([string]) -Lazy
) -ScriptBlock {
    if ($Loom.Value.Length -gt 0) {
        return $Loom.Value
    }

    Invoke-LoomArgument -Loom $Loom -Index 0
}

'{{ var:title | acme.text:orelse("(no title)") }}' | Invoke-Loom -Context $context -Variables @{ title = '' }
# (no title)
```

If the template [leaves a loop](Loops.md#break-and-continue) in a lazy argument, such as with `break()`, your action ends there, so it doesn't need to check.

### Loops

To write a loop:

- Copy `$Loom.Metadata` first, so your loop's `each:value` and `each:index` don't replace an outer loop's.
- Pass `-NewScope`, so each item gets its own [variable scope](Variables.md#scopes).
- Pass `-Loop`, so `break` and `continue` apply to your action, and each pass counts towards the [loop limit](Statements.md#loop-limit). Check `$Loom.Break` and `$Loom.Continue` before using the result.

```powershell
$count | Register-LoomAction -Name 'times' -Type Filter -ValueType (New-LoomValueType -Type ([int])) -MinArguments 1 -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Lazy -AllowNull
) -ScriptBlock {
    $Loom.Metadata = $Loom.Metadata.Clone()
    $results = [System.Collections.Generic.List[object]]::new()

    for ($i = 0; $i -lt $Loom.Value; $i++) {
        $Loom.Metadata.Index = $i

        $result = Invoke-LoomArgument -Loom $Loom -Index 0 -NewScope -Loop
        if ($Loom.Break) { break }
        if ($Loom.Continue) { continue }

        $results.Add($result)
    }

    return , $results.ToArray()
}

'{{ 3 | acme.count:times(each:index | int:multiply(10)) | array:join(", ") }}' | Invoke-Loom -Context $context
# 0, 10, 20

'{{ 9 | acme.count:times(each:index | eq(2) | break(each:index)) | array:join(", ") }}' | Invoke-Loom -Context $context
# 0, 1
```

To give each item a variable of its own, as `for` does, pass it with `-Variables @{ $name = $item }` instead of `-NewScope`.

Without `-Loop`, they apply to the loop around your action instead. Your own actions can do the same as `break` and `continue`, with [Exit-LoomLoop](../Functions/Exit-LoomLoop.md) and [Step-LoomLoop](../Functions/Step-LoomLoop.md).

## Variables

Read and set variables with [Get-LoomVariable](../Functions/Get-LoomVariable.md) and [Set-LoomVariable](../Functions/Set-LoomVariable.md), which follow the [scope](Variables.md#scopes) rules. `$Loom.Context.Variables` only holds the outermost variables. In an [included template](Includes.md#variables), only its own variables are found:

```powershell
$count | Register-LoomAction -Name 'next' -Type Property -ScriptBlock {
    $count = Get-LoomVariable -Context $Loom.Context -Name 'count'
    if ($null -eq $count) {
        $count = 0
    }

    Set-LoomVariable -Context $Loom.Context -Name 'count' -Value ($count + 1)
    return ($count + 1)
}

'{{ acme.count:next }}, {{ acme.count:next }}, {{ acme.count:next }}' | Invoke-Loom -Context $context
# 1, 2, 3
```

[Get-LoomVariable](../Functions/Get-LoomVariable.md) returns `$null` for a variable that doesn't exist, rather than throwing. To tell that from one set to `$null`, use [Test-LoomVariable](../Functions/Test-LoomVariable.md).

## Properties

Properties take no arguments and only start a pipeline. Leave out `-Name` to handle every name in the namespace; the name used is in `$Loom.Name`:

```powershell
$settings = @{ region = 'uk-south'; tier = 'standard' }

$config | Register-LoomAction -Type Property -ScriptBlock {
    $settings[$Loom.Name]
}.GetNewClosure()

'{{ acme.config:region }} ({{ acme.config:tier }})' | Invoke-Loom -Context $context
# uk-south (standard)
```

`GetNewClosure()` captures `$settings`, so it's still there when the action runs.

## Extending

With `-Extends`, a namespace gets any action it doesn't have itself from another one. Name it as a template would: `string` is built in, and `acme.text` is yours:

```powershell
$context | Get-LoomCollection -Name 'acme' | Register-LoomNamespace -Name 'words' -Extends 'string'

$context | Get-LoomNamespace -Collection 'acme' -Name 'words' | Register-LoomAction -Name 'shout' -Type Filter -ScriptBlock {
    "$($Loom.Value)!"
}

'{{ var:name | acme.words:upper | acme.words:shout }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }
# JOHN!
```

### Replacing Built-in Actions

A collection can extend another too, for every namespace in it. Make it the default with `-DefaultCollection`, on [New-LoomContext](../Functions/New-LoomContext.md) or [Invoke-Loom](../Functions/Invoke-Loom.md), and templates use your actions first and the built-in ones for the rest:

```powershell
$v2 = New-LoomContext -DefaultCollection 'loomv2' | Register-LoomCollection -Name 'loomv2' -Extends 'loom' -PassThru
$v2 | Get-LoomCollection -Name 'loomv2' | Register-LoomNamespace -Name 'string'

$v2 | Get-LoomNamespace -Collection 'loomv2' -Name 'string' | Register-LoomAction -Name 'upper' -Type Filter -ScriptBlock {
    "$($Loom.Value.ToUpperInvariant()) (v2)"
}

'{{ var:name | string:upper }}, {{ var:name | string:lower }}' | Invoke-Loom -Context $v2 -Variables @{ name = 'John' }
# JOHN (v2), john

'{{ var:name | loom.string:upper }}' | Invoke-Loom -Context $v2 -Variables @{ name = 'John' }
# JOHN
```

- An action is looked for in the namespace itself, then the namespace it extends, then the same namespace in the collection its own collection extends.
- Without `-Extends`, only the default collection's own actions are found, and built-in ones need their full name, such as `loom.string:upper`.
- `default` is short for `core:default`, so to replace it, add `default` to a namespace called `core` in your collection.

## Returning Collections

PowerShell unrolls collections on return, so a one-item array would arrive as just the item. Use the comma operator:

```powershell
$text | Register-LoomAction -Name 'words' -Type Filter -ValueType (New-LoomValueType -Type ([string])) -ScriptBlock {
    return , @($Loom.Value -split '\s+')
}

'{{ "hello" | acme.text:words | array:length }}' | Invoke-Loom -Context $context
# 1
```

## Output Types

`-OutputType` sets the rules for what any type of action outputs, with [New-LoomOutputType](../Functions/New-LoomOutputType.md). It takes one or more `-Type`s, and `-AllowNull`. Output that breaks them throws an error, and is never converted, so a mistake in an action is caught where it happens:

```powershell
$count | Register-LoomAction -Name 'letters' -Type Filter -ValueType (New-LoomValueType -Type ([string])) -OutputType (New-LoomOutputType -Type ([int])) -ScriptBlock {
    "$($Loom.Value.Length)"
}

'{{ "hello" | acme.count:letters }}' | Invoke-Loom -Context $context
# The 'acme.count:letters' action output must be [int], but got [string].
```

It also catches an array that was unrolled, or extra output from the script block. Without it, an action can output anything, including `$null`.

## $Loom

| Key | Description |
|---|---|
| `Value` | The piped value (functions get it as their first argument instead) |
| `Arguments` | The evaluated arguments, plus the defaults of any left out (lazy ones are evaluated with [Invoke-LoomArgument](../Functions/Invoke-LoomArgument.md)) |
| `Context` | The context: `Variables`, `Defaults`, and the custom `Collections` (use [Get-LoomVariable](../Functions/Get-LoomVariable.md) and [Set-LoomVariable](../Functions/Set-LoomVariable.md) for variables) |
| `Namespace` | The action's namespace, such as `acme.text` |
| `Action` | The action's full name, such as `acme.text:pad` |
| `Metadata` | Pipeline state, like the current loop item |
| `Name` | The name used, for wildcard actions |
| `Break`, `Continue` | Whether the template used `break` or `continue` in the last pass, with [-Loop](#loops) |

[ConvertTo-LoomString](../Functions/ConvertTo-LoomString.md) turns any value into the text Loom would output.

## Tips

- 🚦 To work on whole sections of a template, add a [custom statement](Custom-Statements.md) instead.
- 💬 Throw errors that name your action; Loom passes them on as they are.
- ✅ Declare types with `-ValueType`, `-ArgumentType` and `-OutputType`, rather than checking them in the script block.
- 🔒 Limit which collections a template can use with [access rules](Security.md#collections).
