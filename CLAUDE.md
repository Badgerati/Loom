# CLAUDE.md

Guidance for Claude Code when working in this repository.

## Project

`Loom` is a PowerShell module for string templating and expansion. Expressions between `{{` and `}}` are parsed into an AST of `namespace:func` or `namespace:func(..)` actions, which aim to be type-strong. The inbuilt actions are in `src/Private/Actions`, and the default namespace is `core`.

## Layout

- `src/Loom.psd1`: module manifest. Public Functions and Aliases are exported explicitly in `FunctionsToExport` and `AliasesToExport` (no wildcards).
- `src/Loom.psm1`: dot-sources `src/Private/*.ps1`, then `src/Public/*.ps1`.
- `src/Public/`: exported functions. `src/Private/`: internal helpers. Several private files start with a header comment holding their design rules (`Template.ps1`, `Statements.ps1`, `Include.ps1`, `Output.ps1`, `Access.ps1`, `Variables.ps1`, `Builtin.ps1`, `Collections.ps1`, `StatementDefinitions.ps1`, `Arguments.ps1`, `Compare.ps1`): read it before changing that file.
- `src/Private/Template.ps1`: splits a template into `Text` and `Expression` tokens (skipping `}}` inside strings, falling back to the first `}}` for an unclosed quote), with the line each block starts on, and applies trim markers. `Invoke-Loom` and `template:include` both parse with `Get-LoomTemplateNode` and render with `Invoke-LoomTemplate`.
- `src/Private/Statements.ps1`: control statements. Builds the tokens into a tree, checking the structure and parsing every AST before anything renders, and renders the tree into a `StringBuilder`. `src/Private/StatementDefinitions.ps1`: `Add-LoomStatement`, which registers both built-in and custom statements, plus finding and running them.
- `src/Private/Statements/`: the built-in statements (`Loops.ps1`, `If.ps1`, `Void.ps1`). Each is a script block using the same public functions as a custom one, so a built-in can't do anything a custom one can't.
- `src/Private/Ast.ps1`, `src/Private/Resolvers.ps1`: split an expression into a pipeline, parse each stage into a `Literal` or `Resolver`, and invoke actions. All splitting (`;`, `|`, `,`) goes through `Split-LoomExpression -Separator`, which ignores separators inside strings and `()`/`[]`/`<>`; don't write another scanner.
- `src/Private/Builtin.ps1`: holds the inbuilt `loom` collection in the module. `src/Private/Collections.ps1`: the collection, namespace and action tables, and finding them. Read both headers before touching lookup or registration.
- `src/Private/Actions/<Namespace>.ps1`: the inbuilt actions, one file per namespace.
- `examples/`: runnable example scripts importing `src/Loom.psd1` relative to `$PSScriptRoot`, with their templates in `examples/files/`. Keep examples ASCII (5.1 reads `.ps1` files without a BOM as ANSI). Examples print their output rather than writing files.
- `tests/unit/`: Pester 6 tests, one `<Name>.Tests.ps1` per `src/Public/<Name>.ps1`. Fixtures in `tests/unit/fixtures/`.
- `tests/compliance/Contract.Tests.ps1`: manifest exports match `src/Public`, verbs are approved in 5.1, no duplicate names, and public functions have complete help.
- `.build.ps1`: InvokeBuild script, with tool versions pinned in `$Versions`. Each task's `# Synopsis:` comment says what it does: `Test` (default), `Check`, `Docs`, `DocsHelp`, `DocsDeploy`, `Package` and `Deploy` (`-ApiPassword <key>`).
- `docs/`: mkdocs documentation (see [Documentation](#documentation)).

## Development

- Load the module with `Import-Module ./src/Loom.psd1 -Force`.
- **Verify with `Invoke-Build Check` under `pwsh`.** It runs the tests and examples in `pwsh`, PSScriptAnalyzer, the CRLF check and the docs build, regenerates `docs/Functions/`, and prints only a summary and failures. Use it instead of running each check by hand. `Invoke-Build Test` runs only the tests, with full output.
- For a new feature, follow the `add-feature` skill.

## Documentation

- `docs/` is mkdocs (Material theme), configured by `mkdocs.yml`: `index.md`, `Getting-Started.md`, `Tutorials/` (one page per topic), `Tutorials/Namespaces/` (one page per inbuilt namespace), and `Functions/`, generated from comment-based help by `Invoke-Build DocsHelp`. Don't edit `Functions/` by hand; change the help and regenerate.
- The docs build needs `pwsh` (not 5.1). Don't use `mkdocs build --strict`.
- The `nav` in `mkdocs.yml` lists every page explicitly: add new tutorial and function pages to it.
- Outside `docs/Functions/`, link a public function's name to its page when it's mentioned in prose (for example `[Invoke-Loom](../Functions/Invoke-Loom.md)`).
- Run examples before documenting their output. Templates go inside code spans or blocks, so `{{ }}` isn't parsed as markdown.
- When an action's behaviour changes, update the tutorial that documents it.
- Style: short headings, brief prose, and tables or examples over explanation. Emojis only where they add impact, such as feature or tip lists.

## Tests

- Use Pester 6 `Should-*` assertions (for example `Should-BeString -CaseSensitive`, `Should-Throw -ExceptionMessage`), not legacy `Should -Be`. `Should-Be` is case-insensitive.
- `-ExceptionMessage` is a `-like` pattern: escape `[` and `]` (with doubled backticks inside double-quoted strings), or use `*`.
- Pester expands `<name>` in test names, so don't put `<...>` (such as dictionary syntax) in a name. `-ForEach` data is evaluated at discovery, not in `BeforeAll`. `Should-BeString` can't take an empty expected value.
- Tests must not write files. Mock `Write-LoomFile` with `-ModuleName Loom`. Read inputs from committed fixtures.
- Import the module in `BeforeAll` from `src/Loom.psd1`, and remove it in `AfterAll`.
- Test files that share variables between setup and test blocks suppress `PSUseDeclaredVarsMoreThanAssignments` at the top of the file.

## Expression engine

Full syntax is in `docs/Tutorials/Template-Syntax.md`; these are the rules the code relies on.

- **Literals:** `'text'`/`"text"`, `12`/`-3` as `[int]` (`[long]` if it doesn't fit), `3.14` as `[decimal]`, `true`/`false`/`null` (case-insensitive), arrays `[item, ...]` and dictionaries `<key: value, ...>`. Items and values are full pipelines, and each array or dictionary is one nesting level. Arrays can't hold `$null` and must be one `Get-LoomTypeName` category, except that mixed numbers become the widest type (`[1, 2.5]` is all decimals); they're checked as they're evaluated in `Invoke-LoomResolver`, and never flattened. Anything that isn't a literal or a resolver throws (`Unrecognised expression`, or `unclosed string`), never falls back to text. An empty argument, item or entry (`a,, b`) throws; a trailing comma is ignored.
- **Strings are literal:** a doubled quote of the string's own kind is one quote (`ConvertFrom-LoomQuoted`), and backslashes are plain characters, so scanners only track whether they're inside a string.
- **Dictionaries** (`Split-LoomResolverDictionary`): the key is everything before the first `:` outside a string, bare keys are letters, digits and `_` (`Test-LoomName`) and any other key must be quoted, duplicates throw (case-insensitive), and values can be `$null`. They evaluate to `[ordered]@{}`, so `dict:*` actions must use `IDictionary` and `.Contains()`, not `[hashtable]` or `.ContainsKey()`. They're output as compact JSON (see `src/Private/Output.ps1`).
- **ASTs:** a single-stage AST may be one hashtable rather than an array, so wrap it in `@()` before indexing stages.
- **Resolvers and pipelines:** `ns:name` or `ns:name(arg, ...)`, where each argument is a full pipeline. Each stage's output is passed to the next. A literal can only start a pipeline.
- **Action types:**
  - `Property`: only at the start of a pipeline, with no arguments (`var:name`, `env:PATH`, `each:value`).
  - `Function`: a piped value becomes the first argument (`10 | string:random` is `string:random(10)`).
  - `Filter`: works on the piped value; when not piped, its first argument becomes the value (`string:upper(var:x)` is `var:x | string:upper`). An optional `ValueType` (`New-LoomValueType`) is enforced like an argument's rules.
- **Arguments:** declared with `-MinArguments`/`-MaxArguments` and `-ArgumentType` (`New-LoomArgumentType`). `Invoke-LoomResolverAction` checks the count, then evaluates and checks each argument and adds defaults, so `$Loom.Arguments` holds values. Lazy arguments stay `@{ Ast = ... }` and are evaluated with `Invoke-LoomArgument`. Details are in the `write-action` skill.
- **Output:** `-OutputType` (`New-LoomOutputType`), on any action type, is checked after the action runs, unless it left a loop's pass. Built-in actions declare it wherever their type is fixed. The three type functions share `New-LoomTypeRule`, and each parameter only accepts its own kind (header of `src/Private/Arguments.ps1`).
- **Variable scopes:** `$context.Variables` is the outermost scope, and `$context.Scopes` a stack of inner scopes (fresh per `Invoke-Loom` call). `Invoke-LoomArgument -NewScope` pushes one around an evaluation. Reads look innermost first; writes update the scope that holds the name, otherwise create it innermost. Always go through `Get-`/`Set-LoomVariable` or `Find-LoomVariableScope`, never `$context.Variables` directly. Names are letters, digits and `_` (what `var:name` can read), checked wherever a variable is created (`Assert-LoomVariableName`, `ConvertTo-LoomVariableTable`). `New-LoomContext` copies `-Variables`, so templates never change the caller's hashtable. An included template is isolated: `Invoke-LoomInclude` swaps in new `Variables` and `Scopes` holding only the passed values.
- **Missing variables:** `var:x` and `vars(["x"])` throw for a variable that doesn't exist (`Read-LoomVariable`), unless `Defaults.MissingVariable` is `Null`. One set to `$null` exists. Only `core:default` and `core:coalesce` accept one, given directly (`Test-LoomMissingVariable`, see the header of `src/Private/Variables.ps1`). `each:*` always throws outside a loop, checked by whether `Value`/`Index` is in the metadata. `env:x`, `dict:get` and `Get-LoomVariable` still give `$null`.
- **Type strictness:** values are not converted implicitly, except between number types (`Resolve-LoomTypeRule`: `[int]` accepts a `[long]` that fits, `[long]` an `[int]`, `[decimal]` both). `is:*` always checks the exact type, with `[double]` and `[single]` counting as decimal. Use `as:*` to convert and `is:*` to test.
- **Decimals:** a template's own are `[decimal]`, but values from PowerShell are usually `[double]`, and `ConvertFrom-Json` gives either, depending on the version. Test for one with `Test-LoomDecimal`, convert with `ConvertTo-LoomDecimal` (null if it doesn't fit) and never a cast, which differs between versions, and output with `ConvertTo-LoomDecimalText`. Do `decimal` maths with `Invoke-LoomDecimalOperation`.
- **Comparisons:** never use `-eq`, `-gt` and so on directly on template values, as they filter arrays and convert types: use `src/Private/Compare.ps1` (`Test-LoomEqual`, `Get-LoomComparablePair`).
- **Which namespace:** `core` only holds logic, comparisons, loops and variables. An action for one type lives in that type's namespace (`string:upper`, `array:join`), with no unprefixed version in `core`. An unknown action's error suggests the namespaces that have it (`Get-LoomUnknownActionMessage`).
- **Conditions:** `and`, `or`, `not`, `where`, `ternary` and `assert` only accept `[bool]`, with `$null` as false.
- **Conversions:** `as:int`, `as:long`, `as:decimal` and `as:bool` throw for what they can't convert, unless given a (lazy) default. Parse numbers with `ConvertTo-LoomNumber`, not a cast, which differs between PowerShell versions.
- **Statements:** a `;`-separated statement starting with `@` is a control statement, in templates and scripts. `@` can't start an expression. Custom ones (`@acme.retry`) belong to a collection, have one script block that renders sections with `Invoke-LoomBody`, and their branches and end are matched by the innermost block. `@break`/`@continue` (`Exit-`/`Step-LoomLoop`) set a flag, `$context.LoopSignal`, that stops rendering up to the innermost `-Type Loop`; they never throw. The `break`/`continue` actions set the same flag part-way through an expression: code that evaluates an AST must check it before using the result (see the header of `StatementDefinitions.ps1`). Loops count every pass, in statements and in the `foreach`/`for`/`where` actions, against one per-call budget (`$context.Iterations`, `Defaults.MaxIterations`, `Add-LoomIteration`). `Invoke-LoomStatement` and `Invoke-LoomBody` run for every statement and loop pass, so keep them free of extra function calls.
- **Template errors:** `core:throw` and `core:assert` raise an `ErrorRecord` with the ID `LoomTemplateThrow` (`Invoke-LoomThrow`). `Invoke-LoomResolverAction` rethrows an action's inner exception so the ID survives; keep it that way.
- **Namespaces and aliases:** `core` (`c`), `var` (`v`), `env`, `each`, `string` (`str`), `int`, `long`, `decimal` (`dec`), `bool` (`bl`), `array` (`arr`), `dict` (`dct`), `as`, `is`, `template` (`tpl`). These are the built-in `loom` collection, kept in the module (`Get-LoomBuiltinCollection`) and never in a context, so nothing can change them.
- **Collections:** custom namespaces are written `acme.text:name`, and live in `$context.Collections`. A name without a collection means `Defaults.Collection` (`loom` by default, and always `loom` in access functions); other collections are never searched. Collections and namespaces can extend another (`-Extends`), so find what a template runs with `Find-LoomAction`, and compare and check access by the `FullName` (`string`, `acme.text`) of the namespace it returns, which is the one holding the action. Built-in code that runs another built-in must name it in full (`loom.string`). The public `Register-`/`Unregister-` functions take the parent from the pipeline (context, then collection, then namespace), and `-PassThru` returns it.
- **Context settings:** `DefaultCollection`, `DefaultNamespace`, `Depth`, `RegexTimeout`, `MaxStringLength`, `MaxRangeSize`, `MaxIterations`, `TrimMode`, `MissingVariable` and `IncludePath`, in `$context.Defaults`, are parameters on both `New-LoomContext` and `Invoke-Loom`. With `-Context`, `Invoke-Loom` overrides only supplied settings, on a copy. To add one, follow the `add-context-setting` skill.
- **Nesting depth:** `Defaults.Depth` (default 10) limits argument, array and dictionary nesting while parsing (`ConvertTo-LoomAst -MaxDepth`, passed down as `-Level`). Each include is one level, and so is each statement block (checked per file, when the tree is built).
- **Security:** access rules (`src/Private/Access.ps1`), the regex timeout, size limits and loop budget (`write-action` skill), and include path rules (`src/Private/Include.ps1`) protect against untrusted templates. Templates can't change any of these settings.

## Writing actions

Use the `write-action` skill to add or change an action or namespace. Rules for any code that runs actions:

- Actions run with `ScriptBlock.InvokeWithContext`, so `$Loom` is the only variable passed in (`Value`, `Arguments`, `ArgumentTypes`, `Context`, `Namespace`, `Action`, `Metadata`, and `Name` for wildcards).
- **Return collections with the comma operator** (`return , $collection`). PowerShell unrolls collections on return, so a single-item collection would become its item.
- Use `Test-LoomArray` for "is this an array": strings and dictionaries are also `IEnumerable`.

## Compatibility

- The module must support **Windows PowerShell 5.1 and PowerShell 7+**, and the tests must pass in both. `Check` only runs `pwsh`, and CI runs the tests in both, so watch for 5.1 problems while writing code. If a change relies on something that differs between them (encoding, JSON, .NET types, `switch`, strings), run the affected test file in `powershell.exe` too.
- Don't use anything PowerShell 7-only: `ValidateNotNullOrWhiteSpace`, `??`, `?.`, the ternary operator, `&&`/`||`. 5.1 also has no `[short]` accelerator: check numeric types with `GetTypeCode()`.
- PowerShell 7 compares strings in `switch` by culture, where control characters are all equal: compare characters by code (`[int]$char`).

## Code conventions

- **Function names:** approved verbs that exist in **Windows PowerShell 5.1** (not `Deploy` or `Build`), with the noun prefixed `Loom`.
- **Files:** one `.ps1` file per capability, not one per function.
- **Function shape:** plain `param()` block, then the body; no `begin`/`process`/`end`.
- **`[CmdletBinding()]`:** by default on public functions, not on private ones.
- **Comment-based help:** directly **above** the `function` keyword, only for public functions, with `.SYNOPSIS`, `.DESCRIPTION`, a `.PARAMETER` per parameter, and at least one `.EXAMPLE`. It generates the docs.
- **Errors:** throw on failure with a clear message.
- **Linting:** no PSScriptAnalyzer findings.
- **Line endings:** every text file uses CRLF (`.gitattributes` sets `eol=crlf`).

## Editing files

- Prefer the Edit and Write tools. Edit keeps a file's line endings, but Write saves LF, so convert a written file to CRLF afterwards (`Check` reports any that aren't). Python `"""`/`'''` strings break on PowerShell content with doubled quotes; if a script is needed, put it in a file in the scratchpad.
- `sed -i` in Git Bash can strip CR, so don't use it on repo files. A Python edit must read and write with `newline=''` (or normalise to `\n` and write `\r\n`).
- When the PowerShell tool refuses a command it can't parse, put the command in a script file in the scratchpad and run that.
