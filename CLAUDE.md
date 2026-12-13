# CLAUDE.md

Guidance for Claude Code when working in this repository.

## Project

`Loom` is a PowerShell module for string templating and expansion. Strings to template are found between `{{` and `}}`, and then run through an Ast and Expression engine.

Statements within the template using `namespace:func` or `namespace:func(..)` - everything is a function and aiming to be type strong. Logic for these functions/actions are found in `/src/Private/Actions`, and the default namespace when not provided is `loom`.

## Layout

- `src/Loom.psd1`: module manifest. Public Functions and Aliases are exported explicitly in `FunctionsToExport` and `AliasesToExport` (no wildcards).
- `src/Loom.psm1`: dot-sources `src/Private/*.ps1`, then `src/Public/*.ps1`, and exports any public Functions and/or Aliases.
- `src/Public/`: exported functions. `src/Private/`: internal helpers.
- `src/Private/Template.ps1`: splits a template into `Text` and `Expression` tokens. It scans for the `}}` that closes a block, skipping any inside strings (falling back to the first `}}` for an unclosed quote, such as `{{ don't }}`), and applies trim markers.
- `src/Private/Ast.ps1`, `src/Private/Resolvers.ps1`: split an expression on top-level `|` into a pipeline, parse each stage into a `Literal` or `Resolver`, and invoke actions. All splitting (`;` statements, `|` pipelines, `,` arguments) goes through `Split-LoomExpression -Separator`, which ignores separators inside strings and `()`/`[]` brackets; don't write another scanner.
- `src/Private/Actions/<Namespace>.ps1`: the inbuilt actions, one file per namespace.
- `examples/`: runnable, commented example scripts, each importing `src/Loom.psd1` relative to `$PSScriptRoot`. Their template and `.loom` files live in `examples/files/`, and must stay ASCII, because Windows PowerShell 5.1 reads UTF-8 files without a BOM as ANSI. Examples print their output rather than writing files.
- `tests/unit/`: Pester 6 unit tests, one `<Name>.Tests.ps1` per `src/Public/<Name>.ps1` file. Static fixture files live in `tests/unit/fixtures/`.
- `tests/compliance/Contract.Tests.ps1`: checks that the manifest exports match `src/Public`, function verbs are approved in 5.1, there are no duplicate function names, and public functions have complete comment-based help above the `function` keyword.
- `.build.ps1`: InvokeBuild build script. `TestDeps` installs the expected Pester version (`$PesterVersion`) for the current user if it is missing. `Test` (also the default) runs `TestDeps`, then the Pester tests, and fails the build if any test, block or container fails. `DocsHelp` regenerates `docs/Functions/` with platyPS (`$PlatyPSVersion`), and `Docs` runs `DocsHelp` and then `mkdocs build`.
- `docs/`: mkdocs (Material theme) documentation, configured by `mkdocs.yml` at the root:
  - `index.md` and `Getting-Started.md`.
  - `Tutorials/`: one page per topic (syntax, variables, logic, loops, files, custom actions).
  - `Tutorials/Namespaces/`: one page per built-in namespace's actions (`string`, `int`, `double`, `bool`, `array`, `dict`, `as`, `is`).
  - `Functions/`: one page per public function, generated from comment-based help by `Invoke-Build DocsHelp` and committed. Don't edit these by hand; change the help and regenerate.

## Development

- Load the module with `Import-Module ./src/Loom.psd1 -Force`.
- Run the tests with `Invoke-Build Test` (or just `Invoke-Build`), which needs InvokeBuild (Pester is installed if missing). Run them under both `pwsh` and `powershell.exe`.
- Run PSScriptAnalyzer with the repo settings: `'./src', './tests' | ForEach-Object { Invoke-ScriptAnalyzer -Path $_ -Recurse -Settings ./PSScriptAnalyzerSettings.psd1 }`.

## Documentation

- Build the docs with `Invoke-Build Docs` under `pwsh`. This needs platyPS, mkdocs and mkdocs-material; it isn't supported in Windows PowerShell 5.1. Don't use `mkdocs build --strict`.
- The `nav` in `mkdocs.yml` lists every page explicitly. Add new tutorial pages, and new public functions' pages, to it.
- Outside `docs/Functions/`, link a public function's name to its page whenever it's mentioned in prose (for example `[Invoke-Loom](../Functions/Invoke-Loom.md)` from a tutorial).
- Check examples by running them before documenting their output. Templates go inside code spans or code blocks, so `{{ }}` is never parsed as markdown.
- When an action's behaviour changes, update the tutorial that documents it.
- Writing style: short headings (for example "Features", not "What it can do"), brief prose, and tables or examples over explanation. Use emojis only where they add impact, such as feature, use-case or tip lists.

## Tests

- Use Pester 6 `Should-*` assertions (for example `Should-BeString -CaseSensitive`, `Should-Throw -ExceptionMessage`), not the legacy `Should -Be` syntax. `Should-Be` is case-insensitive, and `-ExceptionMessage` is a `-like` pattern, so escape or wildcard any `[` or `]`.
- Tests must not write files. Mock `Out-File` with `-ModuleName Loom` (and `-RemoveParameterType 'Encoding'` for PowerShell 7). Read inputs from committed fixtures.
- Import the module in `BeforeAll` from `src/Loom.psd1`, and remove it in `AfterAll`.
- Test files that share variables between setup and test blocks suppress `PSUseDeclaredVarsMoreThanAssignments` at the top of the file.

## Expression engine

- **Literals:** `'text'` or `"text"`, integers (`12`, `-3`) as `[int]`, decimals (`3.14`) as `[double]`, and `true`, `false` and `null` (case-insensitive). Arrays are `[item, ...]`: each item is a full pipeline (parsed like an argument, so it counts as a nesting level), evaluated in `Invoke-LoomResolver` (`Type = 'Array'`), and checked by `Assert-LoomArrayType` - no `$null` items, and every item the same `Get-LoomTypeName` category (`string`, `int`, `double`, `bool`, `array`, `dict`, else the .NET type); `int` and `double` don't mix. Nested arrays are allowed and never flattened. Anything that doesn't parse as a literal or a resolver is treated as a raw string literal.
- **Resolvers:** `ns:name` or `ns:name(arg, ...)`. Without `ns:`, the context's default namespace (`loom`) is used. Each argument can be a full pipeline of its own.
- **Pipelines:** each stage's output is passed to the next stage. A literal can only appear at the start of a pipeline.
- **Multiple expressions:** a `{{ }}` block can hold several expressions separated by top-level `;` (optional, a trailing `;` and empty expressions are ignored). `Invoke-Loom` renders each with its own fresh pipeline and joins their string results with nothing between; `$null` results (such as `var("x")`) output nothing. Variables persist across expressions and blocks.
- **Scripts:** `Invoke-Loom -AsScript`, or a `-Path` ending in `.loom` (unless `-AsScript:$false`), treats the whole template as one block: no `{{ }}`, no trim markers. `string:newline` (the platform's line break, optional count) adds line breaks, since Loom strings have no escape sequences.
- **Action types:** each action is registered as one of:
  - `Property`: only at the start of a pipeline, with no arguments (for example `var:name`, `env:PATH`, `each:value`).
  - `Function`: when piped, the piped value becomes the first argument (`10 | string:random` is the same as `string:random(10)`).
  - `Filter`: works on the piped value. When not piped, its first argument becomes the value (`upper(var:x)` is the same as `var:x | upper`). An optional `ValueType` is enforced, and a mismatch throws.
- **Type strictness:** values are not converted implicitly. Use `as:*` to convert and `is:*` to test (for example `int:add` only accepts an `[int]`).
- **Generic `loom` filters** (`upper`, `length`, `join`, `contains` and others) send the value to the namespace that matches its type (`string`, `array` or `dict`) through `Resolve-LoomActionByType`.
- **Namespaces and aliases:** `loom` (`l`), `var` (`v`), `env`, `each`, `string` (`str`), `int`, `double` (`dbl`), `bool` (`bl`), `array` (`arr`), `dict` (`dct`), `as`, `is`.
- **Nesting depth:** argument nesting is limited by `Defaults.Depth` on the context (`-Depth` on `New-LoomContext` and `Invoke-Loom`, default 10, minimum 1). It's checked while parsing: `ConvertTo-LoomAst -MaxDepth` passes a `-Level` down through `ConvertTo-LoomResolver` and `Split-LoomResolverArgument`, which throws once `Level` exceeds `MaxDepth`. Pipeline stages and brackets inside strings don't count.
- **Context overrides:** with `-Context`, `Invoke-Loom` uses the context's `DefaultNamespace`, `Depth`, `RegexTimeout`, `MaxStringLength`, `MaxRangeSize` and `TrimMode` unless the parameter is explicitly supplied (`$PSBoundParameters.ContainsKey`), and then only for that call: it works on a copy of the context and its `Defaults`, so the supplied context isn't changed. `-Variables` are still merged into the supplied context.
- **Regex timeout:** regex actions match through `Test-LoomRegexMatch` (`src/Private/Actions.ps1`), never `[regex]` or `-match` directly. It applies the context's `Defaults.RegexTimeout` (`-RegexTimeout` on `New-LoomContext` and `Invoke-Loom`, in milliseconds, default 1000) as one budget across all values, and throws a clear message for a timeout or an invalid pattern. Templates can't set the timeout themselves, so an untrusted template can't raise it.
- **Size limits:** actions whose output size comes from an argument (`string:repeat`, `string:indent`, `string:random`, `int:range`, `double:range`) call `Assert-LoomSizeLimit` (`src/Private/Actions.ps1`) with the calculated size **before** building anything, using `[double]` arithmetic so a large size can't overflow. `-Kind String` checks `Defaults.MaxStringLength` (`-MaxStringLength`, default 500000 characters); `-Kind Range` checks `Defaults.MaxRangeSize` (`-MaxRangeSize`, default 5000 items). Counts must also be zero or more.
- **Access rules:** `$context.Access` holds approve/deny lists for namespaces (`Namespaces`) and, per namespace, action names (`Actions`), set with the public `Approve-LoomNamespace`, `Deny-LoomNamespace`, `Approve-LoomAction` and `Deny-LoomAction` (`src/Public/Access.ps1`, `-PassThru` returns the context). There are no `Invoke-Loom` parameters for them. `Invoke-LoomResolverAction` calls `Assert-LoomAccess` (`src/Private/Access.ps1`) after resolving aliases and before finding or running the action. Deny wins; an empty approve list allows everything; action names use `-like` wildcards and ignore case; for `env` and `var` the name is the variable name. Internal routing (`Resolve-LoomActionByType`) passes `-Internal` to skip the check, so rules apply only to what templates write. New dispatch paths must either be checked or pass `-Internal` only when routing.
- **Trim markers:** `{{-` trims the template text before an expression and `-}}` the text after it, never the expression's output. `ConvertFrom-LoomTemplate` applies them to neighbouring `Text` tokens while tokenising (`Remove-LoomTemplateWhitespace`), and drops text left empty. How much is trimmed is `Defaults.TrimMode` (`-TrimMode` on `New-LoomContext` and `Invoke-Loom`): `All` (default, like Jinja: all whitespace), `Line` (spaces, tabs and one line break) or `Space` (spaces and tabs only). The `-` must touch the braces, so `{{-1 }}` trims and `{{ -1 }}` is a negative number. An empty expression (`{{ }}`, `{{- -}}`) outputs nothing.

## Writing actions

- Actions run with `ScriptBlock.InvokeWithContext`, so `$Loom` is the only variable passed in. Don't rely on local variables of `Invoke-LoomResolverAction`.
- An action's scriptblock reads everything from a `$Loom` hashtable:
  - `Value`: the piped value. It is removed for `Function` actions.
  - `Arguments`: an array of `@{ Ast = ... }`. Arguments are **unevaluated**: evaluate one with `Invoke-LoomAst -Ast $Loom.Arguments[i].Ast -Context $Loom.Context -Metadata $Loom.Metadata`.
  - `Context`: the context, holding `Variables`, `Actions`, `Aliases` and `Defaults`.
  - `Namespace`: the resolved namespace.
  - `Metadata`: per-pipeline state, such as `Value` and `Index` set by `foreach` and `where` for `each:*`.
  - `Name`: the requested action name, set only for wildcard (`*`) actions such as `var:*` and `env:*`.
- **Return collections with the comma operator** (`return , $collection`, or `return , @(...)` for collected results), and pass values through the same way (`return , $Loom.Value`). PowerShell unrolls collections on return, so without the comma a single-item collection becomes its item. The engine passes each stage's result on as one object, and `Invoke-LoomAst` returns it the same way.
- **Arrays:** use `Test-LoomArray` for "is this an array". It's true for collections, but not strings or dictionaries, which are also `IEnumerable`.
- Validate the argument count and the type of each evaluated argument, and throw a clear message that names the action (for example `"The 'string:repeat' action requires exactly one argument."`).
- To add a namespace:
  1. Create `src/Private/Actions/<Namespace>.ps1` with a `Register-LoomAction<Namespace>` function that calls `Register-LoomNamespace` (optionally with `-Alias`), then one `Register-LoomAction<Namespace><Type>` helper per action type.
  2. Call it from `Register-LoomActionInbuilt` in `src/Private/Actions.ps1`.
- Users add their own namespaces and actions with the public `Register-LoomNamespace` and `Register-LoomAction` on a context from `New-LoomContext`, and pass it with `Invoke-Loom -Context`.

## Compatibility

- The module must support **Windows PowerShell 5.1 and PowerShell 7+** (`PowerShellVersion = '5.1'`, `CompatiblePSEditions = 'Desktop','Core'`).
- Verify changes under both `pwsh` and `powershell.exe`. The tests must pass in both.
- Don't use attributes, types, operators or cmdlets that exist only in PowerShell 7. For example, use `ValidateNotNullOrEmpty` (not `ValidateNotNullOrWhiteSpace`), and don't use `??`, `?.`, the ternary operator, or `&&` and `||`.

## Code conventions

- **Function names:** use approved verbs that exist in **Windows PowerShell 5.1** (for example `Deploy` and `Build` are not available in 5.1). Prefix the noun with `Loom` (for example `Invoke-Loom` or `New-LoomContext`).
- **Files:** group functions into one `.ps1` file per capability (for example `Public/Loom.ps1` or `Private/Ast.ps1`). Don't create one file per function.
- **Function shape:** plain `param()` block followed by the body. Don't add `begin`/`process`/`end` blocks.
- **`[CmdletBinding()]`:** use by default on public functions, omit by default on private functions.
- **Comment-based help:** put it directly **above** the `function` keyword, not inside the body, and only for public functions. Include `.SYNOPSIS`, `.DESCRIPTION`, a `.PARAMETER` entry for each parameter, and at least one `.EXAMPLE`. This help is the source of the generated docs.
- **Errors:** throw on failure with a clear message.
- **Linting:** code must pass PSScriptAnalyzer with no findings.

## Examples

The following are some examples of what the Loom module parses.

```powershell
# running
'{ "name" : "{{ var:name | lower }}" }' | loom -variables @{ name = 'John' }

# will return
'{ "name": "john" }'
```

Or a fuller example, here's fizzbuzz:

```powershell
"{{ int:range(20) |
    foreach(
        and(each:value | int:mod(3) | eq(0), each:value | int:mod(5) | eq(0)) | ternary('fizzbuzz',
            each:value | int:mod(3) | eq(0) | ternary('fizz',
                each:value | int:mod(5) | eq(0) | ternary('buzz', each:value)
            )
        )
    )
}}" | loom
```