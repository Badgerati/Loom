# Statements

Control statements choose or repeat parts of a template: whole lines and sections, not just values. They start with `@`, and each block ends with `@end`, or `@until` for `@do`:

| Statement | Does |
|---|---|
| `@if <condition>` | Outputs its section when the condition is `true` |
| `@elseif <condition>` | Checked when the conditions before it were all `false` |
| `@else` | Outputs its section when no condition was `true` |
| `@for <name> in <array>` | Outputs its section once for each item, as a named variable |
| `@foreach <array>` | The same, without a name |
| `@while <condition>` | Outputs its section while the condition is `true` |
| `@do` | Outputs its section at least once, until the condition of its `@until` is `true` |
| `@until <condition>` | Ends the innermost `@do` |
| `@break`, `@continue` | Leaves the innermost loop, or moves on to its next pass |
| `@void <expression>` | Runs an expression, and outputs nothing |
| `@end` | Ends the innermost `@if`, `@for`, `@foreach` or `@while` |

Statements work in templates and [scripts](Scripts.md), and can be nested. Keywords ignore case, so `@IF` works too. You can also add [your own](Custom-Statements.md).

## If

```powershell
$template = @'
{{ @if var:count | gt(5) }}
Count is greater than 5
{{ @else }}
Count is 5 or less
{{ @end }}
'@

$template | Invoke-Loom -Variables @{ count = 7 }
# Count is greater than 5
```

Add `@elseif` for more choices. Only the first matching section is output, and later conditions aren't evaluated:

```powershell
$template = @'
{{ @if var:env | eq("prod") }}
level: warning
{{ @elseif var:env | eq("test") }}
level: info
{{ @else }}
level: debug
{{ @end }}
'@

$template | Invoke-Loom -Variables @{ env = 'test' }
# level: info
```

- A condition must be a `[bool]`, such as from a [comparison](Logic.md#comparisons). `null` counts as `false`, and anything else throws, so use [is](Namespaces/Is.md) or [isempty](Logic.md#missing-values) to test other values. To check whether a variable exists, use [hasvar](Variables.md#missing-variables).
- Use `@elseif`, not `@else if`.
- Variables set inside an `@if` section are kept after it.

## For

Outputs its section once for each item of an array, with the item in a variable:

```powershell
$template = @'
{{ @for team in var:teams }}
{{ var:team | dict:get("name") }}:
{{ @for person in var:team | dict:get("people") }}
- {{ var:person }} ({{ var:team | dict:get("name") }})
{{ @end }}
{{ @end }}
'@

$template | Invoke-Loom -Variables @{
    teams = @(
        @{ name = 'ops'; people = @('Ann', 'Bob') }
        @{ name = 'web'; people = @('Cat') }
    )
}
# ops:
# - Ann (ops)
# - Bob (ops)
# web:
# - Cat (web)
```

- Everything below for `@foreach` applies too, including `each:value` and `each:index`.
- The variable only exists inside the loop. One outside with the same name is hidden, not changed.
- The name can only have letters, digits and `_`.

## Foreach

Outputs its section once for each item of an array. Inside it, `each:value` is the current item and `each:index` its position, starting at 0, as in the [foreach action](Loops.md):

```powershell
$template = @'
Services:
{{ @foreach var:services }}
- {{ each:index }}: {{ each:value }}
{{ @end }}
'@

$template | Invoke-Loom -Variables @{ services = @('orders', 'billing', 'search') }
# Services:
# - 0: orders
# - 1: billing
# - 2: search
```

- The value must be an array: an empty one outputs nothing, and anything else throws, including `null`. For an optional list, use `var:items | default([])`.
- Each item gets its own [variable scope](Variables.md#scopes): variables created inside are removed after the item, while existing ones are updated.
- In nested loops, `each:value` and `each:index` are the innermost loop's.

## While

Outputs its section while the condition is `true`, checking it before each pass. Change something inside, or the loop never ends:

```powershell
$template = @'
{{ @while var:n | lt(100) }}
{{ var:n }}{{ var:n | int:multiply(2) | var("n") }}
{{ @end }}
'@

$template | Invoke-Loom -Variables @{ n = 1 }
# 1
# 2
# 4
# 8
# 16
# 32
# 64
```

- `each:index` is the pass number, starting at 0. There's no item, so `each:value` throws.
- Each pass gets its own variable scope, like `@foreach`, so update a variable that already exists, as `n` above.

## Do

Outputs its section, then checks the condition of its `@until`, and repeats until that's `true`. So it always runs at least once:

```powershell
$template = @'
{{ @do }}
{{ var:n }}{{ var:n | int:multiply(2) | var("n") }}
{{ @until var:n | gt(5) }}
'@

$template | Invoke-Loom -Variables @{ n = 1 }
# 1
# 2
# 4

$template | Invoke-Loom -Variables @{ n = 100 }
# 100
```

- It ends with `@until`, not `@end`.
- `each:index`, `each:value` and the variable scope work as in `@while`, but `@until` can also read variables created during the pass.

## Break and Continue

`@break` leaves the innermost loop, and `@continue` moves on to its next pass. With a condition, they only apply when it's `true`:

```powershell
$template = @'
{{ @for user in var:users }}
{{ @continue var:user | dict:get("hidden") }}
- {{ var:user | dict:get("name") }}
{{ @break var:user | dict:get("last") }}
{{ @end }}
'@

$template | Invoke-Loom -Variables @{
    users = @(
        @{ name = 'Ann' }
        @{ name = 'Bob'; hidden = $true }
        @{ name = 'Cat'; last = $true }
        @{ name = 'Dan' }
    )
}
# - Ann
# - Cat
```

- The condition follows the same rules as `@if`, and `null` counts as `false`.
- They work from inside an `@if` in the loop, and text already output in the pass is kept.
- In `@do`, `@continue` still checks the `@until` condition.
- To leave a loop from part of an expression, use the [break and continue actions](Loops.md#break-and-continue).
- Outside a loop, they throw. An [included template](Includes.md) can't leave a loop in the template that includes it.

## Void

`@void` runs an expression and ignores its result, whatever it is. Use it for expressions that are there for what they do, like setting a variable or checking one:

```powershell
$template = @'
{{ @void var:port | is:int | assert("port must be a whole number") }}
{{ @void var:users | array:length | var("total") }}
Total: {{ var:total }}
'@

$template | Invoke-Loom -Variables @{ port = 80; users = @('Ann', 'Bob') }
# Total: 2
```

An expression that outputs nothing still leaves its line break behind, but as a statement, `@void` removes [its whole line](#lines-and-whitespace).

## Lines and Whitespace

A block that holds only statements, alone on its line apart from spaces and tabs, removes that whole line, line break included. So the statements above leave no blank lines behind, even when indented.

When a statement shares its line with text, only the statement is removed:

```powershell
'Tags: {{ @foreach var:tags }}{{ each:value }}{{ @if each:index | lt(1) }}, {{ @end }}{{ @end }}' |
    Invoke-Loom -Variables @{ tags = @('web', 'api') }
# Tags: web, api
```

[Trim markers](Template-Syntax.md#whitespace-control) work on statements as well, for any other layout.

## One Block

A block can hold several statements, separated by `;`, like [multiple expressions](Template-Syntax.md#multiple-expressions):

```powershell
'Status: {{ @if var:ok; "up"; @else; "down"; @end }}' | Invoke-Loom -Variables @{ ok = $true }
# Status: up
```

In a [script](Scripts.md), every statement is separated by `;`:

```powershell
'@foreach var:items; each:value | string:upper; string:newline; @end' | Invoke-Loom -Variables @{ items = @('a', 'b') } -AsScript
# A
# B
```

## Loop Limit

Every loop pass in one call counts against a limit of 100,000, across all loops: `@for`, `@foreach`, `@while`, `@do`, and the `foreach`, `for` and `where` actions, including in included templates. This stops a loop that never ends, or nested loops, from hanging the caller:

```powershell
'{{ @while true }}x{{ @end }}' | Invoke-Loom -MaxIterations 1000
# The template ran more than 1000 loop iterations (MaxIterations).
```

Change it with `-MaxIterations` on [Invoke-Loom](../Functions/Invoke-Loom.md) or [New-LoomContext](../Functions/New-LoomContext.md). Templates can't change it.

## Errors

The whole template is checked before anything is output, so a mistake in a section that doesn't run is still found. Errors name the line of the statement:

```powershell
"Hi`n{{ @if true }}`nthere" | Invoke-Loom
# The '@if' block on line 2 has no '@end'.
```

- `{{ @break }}` outside a loop: `The '@break' statement on line 1 isn't inside a loop.`
- `{{ @end }}` with nothing open: `The '@end' statement on line 1 has no block to end.`
- `{{ @if "yes" }}`: `The '@if' argument on line 1 must be [bool], but got [string].`
- `{{ @foreach var:name }}` for a string: `The '@foreach' argument on line 1 must be [array], but got [string].`
- `{{ @do }}` closed by `@end`: `The '@do' block on line 1 must end with '@until', not '@end' (line 1).`
- `{{ @loop ... }}`: `Unknown statement '@loop' on line 1. Statements are @for, @foreach, @while, @do, @until, @break, @continue, @if, @elseif, @else, @void and @end.`
- Blocks nested deeper than [-Depth](Template-Syntax.md#nesting-depth) throw, and each block is one level.

## Tips

* 🧹 To set a variable without leaving an empty line, use [@void](#void).
* 🔁 To use an outer loop's item inside an inner loop, name it with `@for`.
* 🧩 Combine with [includes](Includes.md) to render a partial for each item.
