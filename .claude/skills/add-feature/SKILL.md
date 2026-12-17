---
name: add-feature
description: Workflow and checklist for designing and adding a Loom feature (new syntax, an action or namespace, a context setting, an engine change) - the design step, where code, tests, docs and notes go, verifying with Invoke-Build Check, and recording release-note changes. Use when starting or finishing any feature or behaviour change.
---

# Add a feature

## 1. Design first

- Propose the syntax, behaviour, edge cases, errors (with their messages) and any security concerns. Give options with a recommendation, and list open questions.
- Don't write code until the user says to go ahead. A "still designing" message means answer only.
- Mention anything it breaks, such as changed output or syntax that no longer works.

## 2. Code

- An action or namespace: follow the `write-action` skill. A context setting: follow the `add-context-setting` skill.
- Engine or syntax changes: `src/Private/Ast.ps1` and `Resolvers.ps1` (parsing), `Template.ps1` (tokens and rendering), and `Output.ps1` (how values are written). Reuse `Split-LoomExpression` for any splitting.
- Put a feature's design rules in a header comment at the top of its private file, like `Include.ps1`. Only rules the whole codebase relies on go in CLAUDE.md, as a line or two.

## 3. Tests

- In `tests/unit/Loom.Tests.ps1` through `Invoke-Loom`, in a `Context` named after the feature (or the test file matching a public function): the behaviour, each error message, and edge cases such as `$null`, empty input and nesting.
- Static input files go in `tests/unit/fixtures/<feature>/`. Tests never write files.

## 4. Docs

Update each page that applies:

| Change | Page |
|---|---|
| A new topic | a new `docs/Tutorials/<Topic>.md`, plus the `nav` in `mkdocs.yml` |
| Syntax, a namespace, or a new error | `docs/Tutorials/Template-Syntax.md` |
| An action | its page in `docs/Tutorials/Namespaces/`, and the tutorial that uses it (such as `Logic.md` or `Loops.md`) |
| A public function or parameter | its comment-based help (`docs/Functions/` is regenerated), plus the `nav` for a new function |
| Security | `docs/Tutorials/Security.md` |
| A headline feature | the feature lists in `docs/index.md` and `README.md` |
| Something worth a runnable demo | `examples/<Name>.ps1` (ASCII, prints its output), with files in `examples/files/` |

Run every example before writing its output into the docs.

## 5. Verify

Run `Invoke-Build Check` under `pwsh`, and fix anything it reports. If it says `docs/Functions` pages changed, that's expected after a help change.

## 6. Release notes

Add each change users will notice to the pending release notes in memory (`release-notes-pending.md`), marking breaking changes. Don't commit unless asked.
