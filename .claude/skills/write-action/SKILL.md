---
name: write-action
description: How to add or change a Loom action or namespace (built-in actions in src/Private/Actions, or the custom-action docs and examples) - registering it, declaring its arguments with MinArguments, MaxArguments and New-LoomArgumentType, lazy arguments, return values, tests and docs. Use when adding, changing or reviewing an action.
---

# Write an action

Built-in actions live in `src/Private/Actions/<Namespace>.ps1`, one file per namespace. Look at a similar action in the same file first and match it.

## Register it

Built-in actions use the private `Add-LoomAction` and `Add-LoomNamespace` (`src/Private/Collections.ps1`). Custom ones use the public `Register-LoomAction`, with the same settings, on a namespace from `Get-LoomNamespace`.

```powershell
Add-LoomAction @Parameters -Name 'pad' -MinArguments 1 -MaxArguments 2 -ArgumentType @(
    New-LoomArgumentType -Type ([int])
    New-LoomArgumentType -Type ([string]) -Default ' '
) -ScriptBlock {
    $Loom.Value.PadLeft($Loom.Arguments[0], [char]$Loom.Arguments[1])
}
```

- **Type:** `Property` (starts a pipeline, no arguments, such as `var:*`), `Function` (a piped value becomes argument 1), or `Filter` (works on `$Loom.Value`; when not piped, argument 1 becomes the value). Filters can set `-ValueType`, built with `New-LoomValueType` (`-Type`, `-AllowNull`, and a `-Default` used only when there's no value at all). Without `-AllowNull`, a `$null` value throws. In the namespace files, the type and `ValueType` come from `$Parameters`, set once per `Register-LoomAction<Namespace><Type>` helper.
- **Count:** `-MinArguments` and `-MaxArguments` both default to 0, so declare any arguments. Use `([int]::MaxValue)` for no limit. The count is checked before anything is evaluated.
- **Rules:** `-ArgumentType` takes one `New-LoomArgumentType` entry per position, and **the last entry repeats** for any arguments after it. Options:
  - `-Type`: the allowed types (any of them), such as `([int]), ([string])`. Left out, any type is allowed. Number types are converted, so `([decimal])` alone also accepts whole numbers and doubles, as decimals. Built-in actions never ask for a `[double]`. A count, length or position takes `([int]), ([decimal])` and goes through `ConvertTo-LoomCount`, which drops the remainder. Stay type-strict: don't accept a `[string]` and parse it.
  - `-AllowNull`: otherwise `$null` throws. Needed for comparisons (`eq(null)`) and arguments passed through to another action.
  - `-Default`: makes the argument optional, and its value is added to `$Loom.Arguments`. Defaults must come last, after `-MinArguments`. Don't use defaults when the number of arguments changes what they mean (such as `range(end)` versus `range(start, end)`). Declare the types, then branch on `$Loom.Arguments.Count`.
  - `-Lazy`: the argument stays `@{ Ast = ... }`. Use it when the argument is evaluated per item (`foreach`, `where`), or only sometimes (`ternary`, `default`, `coalesce`, `and`, `or`). Evaluate it with `Invoke-LoomArgument -Loom $Loom -Index $i`, which uses the current `$Loom.Metadata` and applies the same checks. Lazy arguments usually need `-AllowNull`.
  - **Loops:** set `$Loom.Metadata = $Loom.Metadata.Clone()` before the loop, so its `Value`/`Index` don't replace an outer loop's, and evaluate each item with `Invoke-LoomArgument ... -NewScope -Loop` (or `-Variables @{ name = $item }` instead of `-NewScope`, for a named item, as in `for`), so variables created for an item don't outlive it, the pass counts towards `MaxIterations`, and `break()`/`continue()` apply to this loop. Check `$Loom.Break` and `$Loom.Continue` before using the result (see `foreach` and `where` in `Core.ps1`).
- **Output:** `-OutputType`, built with `New-LoomOutputType` (`-Type` and `-AllowNull`), on any action type. Always set it on a built-in action whose type is fixed; leave it off when the output depends on the input (`ternary`, `default`, `get`). It never converts.
- Share an entry or a splat between actions with the same arguments (see `$intArgument` in `Int.ps1`).

## The script block

- Read everything from `$Loom`: `Value`, `Arguments` (values), `Context`, `Namespace`, `Action` (`'ns:name'`, or `'collection.ns:name'` for a custom one), `Metadata`, and `Name` for wildcards. It's the only variable passed in.
- Don't re-check what the declaration covers (count, types, null). Only check value ranges (zero or more, min ≤ max, not zero for division). Throw a message that names the action: `"The 'string:repeat' action argument must be zero or more."`
- Return collections with the comma operator (`return , $result`, `return , $Loom.Value`).
- Return `int` maths through `ConvertTo-LoomInt`, and `long` maths, done with `[bigint]`, through `ConvertTo-LoomLong`: PowerShell turns an overflow into a `[double]`, and these throw instead. `int` and `long` have the same actions, so change both. Return `decimal` maths through `Invoke-LoomDecimalOperation`.
- Build ranges with `Get-LoomRange`, which avoids rounding errors in a step.
- Read and write variables with `Get-LoomVariable`/`Set-LoomVariable -Context $Loom.Context`, never `$Loom.Context.Variables`, which skips the scopes. `Get-LoomVariable` returns `$null` for a missing variable; use `Test-LoomVariable` to check for one.
- Use `Test-LoomArray` for "is this an array" (true for collections, not strings or dictionaries).
- **Regex:** match through `Test-LoomRegexMatch` (`src/Private/Actions.ps1`), never `[regex]` or `-match` directly. `Defaults.RegexTimeout` (milliseconds, default 1000) is one budget across all values, and templates can't set it.
- **Size limits:** when the output's size comes from an argument (`string:repeat`, `string:indent`, `string:random`, `int:range`, `decimal:range`), call `Assert-LoomSizeLimit` with the calculated size **before** building anything, using `[double]` arithmetic so it can't overflow. `-Kind String` checks `Defaults.MaxStringLength` (default 500000); `-Kind Range` checks `Defaults.MaxRangeSize` (default 5000). Counts must also be zero or more.
- **Errors for the template's author** (like `core:throw`) go through `Invoke-LoomThrow`, which gives the `LoomTemplateThrow` error ID. Other errors are a plain `throw` with a message.
- **Access:** actions run through `Invoke-LoomResolverAction` are access-checked for you. Don't run another action from an action, as that would be a dispatch path without a check (see the header of `src/Private/Access.ps1`).
- Put an action for one type in that type's namespace, not in `core`. Conditions are `[bool]`, with `-AllowNull` so `null` counts as false.

## A new namespace

1. Create `src/Private/Actions/<Namespace>.ps1` with a `Register-LoomAction<Namespace>` function that calls `Add-LoomNamespace` (optionally with `-Alias`), then one `Register-LoomAction<Namespace><Type>` helper per action type.
2. Call it from `Register-LoomActionInbuilt` in `src/Private/Builtin.ps1`.
3. Add it to the namespace list in CLAUDE.md and `docs/Tutorials/Template-Syntax.md`, and give it a page in `docs/Tutorials/Namespaces/` and the mkdocs nav.

## Tests and docs

- Test in `tests/unit/Loom.Tests.ps1` through `Invoke-Loom`:
  - the result;
  - the count error, if the action takes arguments;
  - each argument's type and null errors;
  - any defaults;
  - your own range errors.
- Verify with `Invoke-Build Check` under `pwsh` (tests and examples in PowerShell 7, the analyzer, line endings and docs).
- Document the action on its namespace page in `docs/Tutorials/Namespaces/`, with a run-checked example.
- For a change to how custom actions are written, update `docs/Tutorials/Custom-Actions.md`, `examples/Custom-Actions.ps1`, and the `Register-LoomAction`, `New-LoomArgumentType`, `New-LoomValueType`, `New-LoomOutputType` and `Invoke-LoomArgument` help.
