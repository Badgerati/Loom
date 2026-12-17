# CLAUDE.md

Guidance for Claude Code when working in this repository.

## Project

`Loom` is a PowerShell module for string templating and expansion. Strings to template are found between `{{` and `}}`, and then run through an Ast and Expression engine.

Statements within the template using `namespace:func` or `namespace:func(..)` - everything is a function and aiming to be type strong. Logic for these functions/actions are found in `/src/Private/Actions`, and the default namespace when not provided is `loom`.

## Layout

- `src/Loom.psd1`: module manifest. Public Functions and Aliases are exported explicitly in `FunctionsToExport` and `AliasesToExport` (no wildcards).
- `src/Loom.psm1`: dot-sources `src/Private/*.ps1`, then `src/Public/*.ps1`, and exports any public Functions and/or Aliases.
- `src/Public/`: exported functions. `src/Private/`: internal helpers.
- `src/Private/Template.ps1`: splits a template into `Text` and `Expression` tokens. It scans for the `}}` that closes a block, skipping any inside strings (falling back to the first `}}` for an unclosed quote, such as `{{ don't }}`), and applies trim markers. `Get-LoomTemplateToken` and `Invoke-LoomTemplate` tokenise and render a template; `Invoke-Loom` and `template:include` both use them, so a template and a partial render the same way.
- `src/Private/Include.ps1`: `template:include`'s path rules, include state and rendering.
- `src/Private/Ast.ps1`, `src/Private/Resolvers.ps1`: split an expression on top-level `|` into a pipeline, parse each stage into a `Literal` or `Resolver`, and invoke actions. All splitting (`;` statements, `|` pipelines, `,` arguments) goes through `Split-LoomExpression -Separator`, which ignores separators inside strings and `()`/`[]`/`<>` brackets; don't write another scanner.
- `src/Private/Actions/<Namespace>.ps1`: the inbuilt actions, one file per namespace.
- `examples/`: runnable, commented example scripts, each importing `src/Loom.psd1` relative to `$PSScriptRoot`. Their template and `.loom` files live in `examples/files/`. Keep examples ASCII: templates are read as UTF-8, but Windows PowerShell 5.1 reads `.ps1` files without a BOM as ANSI. Examples print their output rather than writing files.
- `tests/unit/`: Pester 6 unit tests, one `<Name>.Tests.ps1` per `src/Public/<Name>.ps1` file. Static fixture files live in `tests/unit/fixtures/`.
- `tests/compliance/Contract.Tests.ps1`: checks that the manifest exports match `src/Public`, function verbs are approved in 5.1, there are no duplicate function names, and public functions have complete comment-based help above the `function` keyword.
- `.build.ps1`: InvokeBuild build script. Tool and module versions are pinned in the `$Versions` hashtable at the top. `TestDeps` installs the expected Pester for the current user if it is missing. `Test` (also the default) runs `TestDeps`, then the Pester tests, and fails the build if any test, block or container fails. `DocsDeps` installs platyPS (`Install-Module`), pip if it's missing (`ensurepip`, else Python with `Invoke-LoomBuildInstall`), and mkdocs and mkdocs-material (with the pip found, so they share a Python), when the installed version differs; the docs CI workflow relies on it rather than installing them itself. `Invoke-LoomBuildInstall` (choco, brew, apt-get or yum) is there for tools pip can't install. `DocsHelp` runs `DocsDeps`, then regenerates `docs/Functions/` with platyPS, `Docs` runs `DocsHelp` and then `mkdocs build`, and `DocsDeploy` runs `DocsHelp` and then `mike deploy --push --update-aliases` with the manifest's `ModuleVersion`, aliased `dev` on the `develop` branch and `latest` otherwise (fetching `gh-pages` first when it exists on origin). `Package` copies `src/` into a fresh `Loom/` folder (git-ignored), and `Deploy` runs `Package` and then `Publish-Module` to the PSGallery with the script's `-ApiPassword` parameter (`Invoke-Build Deploy -ApiPassword <key>`).
- `docs/`: mkdocs documentation (see [Documentation](#documentation)).

## Development

- Load the module with `Import-Module ./src/Loom.psd1 -Force`.
- Run the tests with `Invoke-Build Test` (or just `Invoke-Build`), which needs InvokeBuild (Pester is installed if missing). Run them under both `pwsh` and `powershell.exe`.
- Run PSScriptAnalyzer with the repo settings: `'./src', './tests' | ForEach-Object { Invoke-ScriptAnalyzer -Path $_ -Recurse -Settings ./PSScriptAnalyzerSettings.psd1 }`.

## Documentation

- `docs/` is mkdocs (Material theme), configured by `mkdocs.yml` at the root:
  - `index.md` and `Getting-Started.md`.
  - `Tutorials/`: one page per topic (syntax, variables, logic, loops, files, scripts, security, custom actions).
  - `Tutorials/Namespaces/`: one page per built-in namespace's actions.
  - `Functions/`: one page per public function, generated from comment-based help by `Invoke-Build DocsHelp` and committed. Don't edit these by hand; change the help and regenerate.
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

Full syntax is in `docs/Tutorials/Template-Syntax.md`; these are the rules the code relies on.

- **Literals:** `'text'`/`"text"`, `12`/`-3` as `[int]`, `3.14` as `[double]`, `true`/`false`/`null` (case-insensitive), arrays `[item, ...]`, and dictionaries `<key: value, ...>`. Array items are full pipelines (each array is a nesting level), checked by `Assert-LoomArrayType`: no `$null`, and all the same `Get-LoomTypeName` category (`int` and `double` don't mix). Nested arrays are never flattened. Strings must be quoted (`Test-LoomQuoted`: the whole stage is one string): anything that isn't a literal or a resolver throws (`Unrecognised expression`, or `unclosed string` via `Test-LoomUnclosedQuote`), never falls back to text. Strings are literal: a doubled quote of the string's own kind is one quote (`ConvertFrom-LoomQuoted`), and backslashes are plain characters, never escapes, so the scanners only track whether they're inside a string. An empty argument, array item or dictionary entry (`a,, b`) throws; a trailing comma is ignored.
- **Dictionaries:** `Split-LoomResolverDictionary` parses `<key: value, ...>` into a `Dictionary` resolver: the key is everything before the first `:` outside a string (`Find-LoomDictionaryKeyEnd`), bare keys match `^[A-Za-z0-9_.\-]+$` and anything else must be quoted, duplicate keys throw (case-insensitive), and each value is a full pipeline that can be `$null`. It evaluates to an `[ordered]@{}` (case-insensitive, keeps order), so `dict:*` actions must use `IDictionary` and `.Contains()`, not `[hashtable]` or `.ContainsKey()`. Each dictionary is a nesting level, like an array.
- **Output:** `ConvertTo-LoomString` writes dictionaries as compact JSON with `ConvertTo-LoomJson` (`src/Private/Output.ps1`), not `ConvertTo-Json`, which differs in 5.1. An array holding a dictionary is one item per line. Compare characters by code (`[int]$char`), not with string `switch` cases: PowerShell 7 compares strings by culture, where control characters are all equal.
- **Resolvers:** `ns:name` or `ns:name(arg, ...)`. Without `ns:`, the context's default namespace (`loom`) is used. Each argument can be a full pipeline of its own.
- **Pipelines:** each stage's output is passed to the next stage. A literal can only appear at the start of a pipeline.
- **Multiple expressions:** a block can hold several expressions separated by top-level `;`. `Invoke-Loom` renders each in a fresh pipeline and joins their results with nothing between (`$null` outputs nothing). Variables persist across expressions and blocks.
- **Scripts:** `-AsScript`, or a `-Path` ending in `.loom` (unless `-AsScript:$false`), treats the whole template as one block: no `{{ }}`, no trim markers.
- **Action types:** each action is registered as one of:
  - `Property`: only at the start of a pipeline, with no arguments (for example `var:name`, `env:PATH`, `each:value`).
  - `Function`: when piped, the piped value becomes the first argument (`10 | string:random` is the same as `string:random(10)`).
  - `Filter`: works on the piped value. When not piped, its first argument becomes the value (`upper(var:x)` is the same as `var:x | upper`). An optional `ValueType` (from `New-LoomArgumentType`, never lazy) is enforced like an argument's rules: a mismatch, or `$null` without `-AllowNull`, throws; its default is used only when there's no value at all.
- **Arguments:** declared on `Register-LoomAction` with `-MinArguments`/`-MaxArguments` (both default 0) and `-ArgumentType` (entries from `New-LoomArgumentType`: `-Type` (any of), `-AllowNull`, `-Default`, `-Lazy`; the last entry repeats). `Invoke-LoomResolverAction` checks the count before evaluating anything, then evaluates and checks each argument (`src/Private/Arguments.ps1`) and adds defaults, so `$Loom.Arguments` holds values. Lazy arguments stay `@{ Ast = ... }` and are evaluated with `Invoke-LoomArgument`, which applies the same checks. Generic `loom` filters route with `Resolve-LoomActionByType -ArgumentValues`, so arguments are never evaluated twice and the target's rules still apply.
- **Variable scopes:** `$context.Variables` is the outermost scope, and `$context.Scopes` is a stack of inner scopes (a fresh list per `Invoke-Loom` call). `Invoke-LoomArgument -NewScope` pushes a scope around one evaluation (`foreach`/`where` do this per item) and pops it in `finally`. Reads look innermost first; `var("x")`/`Set-LoomVariable` update `x` in the scope that holds it, otherwise create it in the innermost scope. Always go through `Get-`/`Set-LoomVariable` (`src/Public/Variables.ps1`) or `Find-LoomVariableScope` (`src/Private/Variables.ps1`), never `$context.Variables` directly. Loops copy `$Loom.Metadata` before setting `Value`/`Index`, so nested loops keep their own.
- **Type strictness:** values are not converted implicitly. Use `as:*` to convert and `is:*` to test (for example `int:add` only accepts an `[int]`).
- **Generic `loom` filters** (`upper`, `length`, `join`, `contains` and others) send the value to the namespace that matches its type (`string`, `array` or `dict`) through `Resolve-LoomActionByType`.
- **Switch:** `loom:switch` declares both arguments lazy, and when argument 1's AST is a single `Dictionary` stage it evaluates only the matching item's AST (keys compared `OrdinalIgnoreCase`), and the default only when nothing matches. Any other cases expression is evaluated as a whole. A single-stage AST may be one hashtable rather than an array, so wrap it in `@()` before indexing stages.
- **Template errors:** `loom:throw` and `loom:assert` raise errors through `Invoke-LoomThrow` (`src/Private/Actions.ps1`), an `ErrorRecord` with the ID `LoomTemplateThrow`, so callers can tell a template's own error from Loom's. `Invoke-LoomResolverAction` rethrows an action's inner exception, which keeps the error record, so the ID survives lazy arguments, loops and includes; keep it that way when changing how action errors are rethrown.
- **Namespaces and aliases:** `loom` (`l`), `var` (`v`), `env`, `each`, `string` (`str`), `int`, `double` (`dbl`), `bool` (`bl`), `array` (`arr`), `dict` (`dct`), `as`, `is`, `template` (`tpl`).
- **Context settings:** `DefaultNamespace`, `Depth`, `RegexTimeout`, `MaxStringLength`, `MaxRangeSize`, `TrimMode` and `IncludePath` are parameters on both `New-LoomContext` and `Invoke-Loom`, stored in `$context.Defaults`. With `-Context`, `Invoke-Loom` overrides a setting only when the parameter is supplied (`$PSBoundParameters.ContainsKey`), on a copy of the context and its `Defaults`, so the supplied context isn't changed. `-Variables` are still merged into the supplied context. To add a setting, follow the `add-context-setting` skill.
- **Nesting depth:** `Defaults.Depth` (default 10, minimum 1) limits argument and array nesting. It's checked while parsing, via the `-Level` passed down from `ConvertTo-LoomAst -MaxDepth`. Pipeline stages and brackets inside strings don't count.
- **Regex timeout:** regex actions match through `Test-LoomRegexMatch` (`src/Private/Actions.ps1`), never `[regex]` or `-match` directly. `Defaults.RegexTimeout` (milliseconds, default 1000) is one budget across all values. Templates can't set the timeout, so an untrusted template can't raise it.
- **Size limits:** actions whose output size comes from an argument (`string:repeat`, `string:indent`, `string:random`, `int:range`, `double:range`) call `Assert-LoomSizeLimit` with the calculated size **before** building anything, using `[double]` arithmetic so it can't overflow. `-Kind String` checks `Defaults.MaxStringLength` (default 500000); `-Kind Range` checks `Defaults.MaxRangeSize` (default 5000). Counts must also be zero or more.
- **Access rules:** `$context.Access` holds approve/deny lists for namespaces and, per namespace, action names, set with the public `Approve-`/`Deny-LoomNamespace` and `Approve-`/`Deny-LoomAction` (`src/Public/Access.ps1`); there are no `Invoke-Loom` parameters for them. `Invoke-LoomResolverAction` calls `Assert-LoomAccess` after resolving aliases and before running the action. Deny wins; an empty approve list allows everything; names use `-like` wildcards; for `env` and `var` the name is the variable name. Internal routing (`Resolve-LoomActionByType`) passes `-Internal` to skip the check. New dispatch paths must be checked, or pass `-Internal` only when routing.
- **Includes:** `template:include(path)` renders another file via `Invoke-LoomInclude`. Per-call state is in `$context.Includes` (`New-LoomIncludeState`, set by `Invoke-Loom`): the allowed roots (the `-Path` template's folder, plus `Defaults.IncludePath`, stored as full paths), the including template's folder (relative paths resolve from it; none for a string template, so relative paths throw), the stack of templates being rendered (loop detection), the level (each include is one level of `Defaults.Depth`), and a cache of tokens per file (ASTs are cached on the tokens). `Resolve-LoomIncludePath` rejects device paths and any `:` but a drive letter's, checks the `GetFullPath` result is inside a root (with a trailing separator), and rejects any `LinkType` (symlink, junction, hard link) from the file up to the root. A partial renders in a new variable scope with new metadata, so it sees variables but not `each:value`; the optional second argument, a dictionary, is written straight into that new scope (not with `Set-LoomVariable`), so passed values hide the parent's variables of the same name without changing them. Files are read as UTF-8. Link checks can't be unit tests (tests don't write files), so check them by hand when changing them.
- **Trim markers:** `{{-` and `-}}` trim the neighbouring template text (never the expression's output) in `ConvertFrom-LoomTemplate`, by `Defaults.TrimMode`: `All` (default, like Jinja), `Line` or `Space`. The `-` must touch the braces, so `{{ -1 }}` is a negative number. An empty expression outputs nothing.

## Writing actions

Use the `write-action` skill to add or change an action or namespace. Rules for any code that runs actions:

- Actions run with `ScriptBlock.InvokeWithContext`, so `$Loom` is the only variable passed in (`Value`, `Arguments`, `ArgumentTypes`, `Context`, `Namespace`, `Action`, `Metadata`, and `Name` for wildcards). Don't rely on local variables of `Invoke-LoomResolverAction`.
- **Return collections with the comma operator** (`return , $collection`, `return , @(...)`, `return , $Loom.Value`). PowerShell unrolls collections on return, so without the comma a single-item collection becomes its item. The engine passes each stage's result on as one object, and `Invoke-LoomAst` and `Invoke-LoomArgument` return it the same way.
- **Arrays:** use `Test-LoomArray` for "is this an array". It's true for collections, but not strings or dictionaries, which are also `IEnumerable`.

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
- **Line endings:** every text file uses CRLF (`.gitattributes` sets `* text=auto eol=crlf`). Write new and edited files with CRLF, and check with `git ls-files --eol` that none are `w/lf` or `w/mixed` before finishing.
