---
name: add-context-setting
description: Checklist for adding a new context setting to Loom (a value in $context.Defaults with a matching parameter on New-LoomContext and Invoke-Loom, like Depth, RegexTimeout, MaxStringLength, MaxRangeSize or TrimMode). Use when adding, renaming or removing one.
---

# Add a context setting

A context setting is a value in `$context.Defaults`, with a parameter of the same name on both `New-LoomContext` and `Invoke-Loom`. Follow an existing one end to end: `MaxRangeSize` (a number) or `TrimMode` (a `ValidateSet` string). Search for it with `Grep` to find each touch point.

## Code: `src/Public/Loom.ps1`

1. **`Invoke-Loom` parameter.** Add it with `[Parameter()]`, a validation attribute (`ValidateRange`, `ValidateSet`; 5.1-compatible only), and the default value.
2. **`Invoke-Loom` help.** Add a `.PARAMETER` entry: what it controls, the default, and the sentence about a supplied Context ("When a Context is supplied, the value overrides ... for this call only; the context itself is not changed.").
3. **`Invoke-Loom` new context.** Pass the parameter through on the `New-LoomContext` call used when no `-Context` is given.
4. **`Invoke-Loom` override.** In the `else` branch, after the context and `Defaults` are cloned, add:
   ```powershell
   if ($PSBoundParameters.ContainsKey('<Name>')) {
       $Context.Defaults.<Name> = $<Name>
   }
   ```
   Never write to `$Context.Defaults` before the clone.
5. **Missing value.** A hand-built context may not have the key. Fall back to the default, either in the "a context built by hand" block in `Invoke-Loom` or where the value is read (as `Assert-LoomSizeLimit` does).
6. **`New-LoomContext` parameter and help.** Same parameter, attribute and default as `Invoke-Loom`, plus a `.PARAMETER` entry (without the override sentence).
7. **`New-LoomContext` Defaults.** Add the key to the `Defaults` hashtable.
8. **Read it** from `$Context.Defaults.<Name>` (or `$Loom.Context.Defaults.<Name>` in an action), never from a script variable.

## Tests: `tests/unit/Loom.Tests.ps1`

- A `Context '<Name>'` block in the `Invoke-Loom` tests: the default behaviour, a supplied value changing it, and invalid values rejected (`Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError*'`).
- In `Context 'Context'`: the context's value is used; the `Invoke-Loom` parameter overrides it **without changing the context** (assert `$context.Defaults.<Name>` afterwards); a context with the key removed uses the default.
- In the `New-LoomContext` tests: the default value, a supplied value, and validation.
- Verify with `Invoke-Build Check` under `pwsh` (tests and examples in PowerShell 7, the analyzer, line endings and docs).

## Docs

- `Invoke-Build Check` (or `Invoke-Build DocsHelp`) regenerates `docs/Functions/Invoke-Loom.md` and `New-LoomContext.md` from the help. Don't edit them by hand.
- Document the setting on the tutorial for the feature it controls, with a run-checked example using `-<Name>`, linking `Invoke-Loom` and `New-LoomContext` to their function pages.
- If it's a safety limit, add a row to the limits table in `docs/Tutorials/Security.md`.
- Add it to the **Context settings** bullet in `CLAUDE.md`, plus a bullet for any rule the code relies on.
