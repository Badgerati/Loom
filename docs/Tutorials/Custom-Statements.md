# Custom Statements

Add your own [control statements](Statements.md), to choose, repeat or change whole sections of a template. They live in a [collection](Custom-Actions.md#collections-and-namespaces), and templates write its name, such as `@acme.box`.

## Register a Statement

Use [Register-LoomStatement](../Functions/Register-LoomStatement.md). Its script block calls [Invoke-LoomBody](../Functions/Invoke-LoomBody.md) to get the section under the statement as text, and everything it returns is output:

```powershell
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
$acme = $context | Get-LoomCollection -Name 'acme'

$acme | Register-LoomStatement -Name 'shout' -ScriptBlock {
    (Invoke-LoomBody -Loom $Loom).ToUpperInvariant()
}

'{{ @acme.shout }}Hello, {{ var:name }}!{{ @end }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }
# HELLO, JOHN!
```

- Names start with a letter, and can only have letters, digits and `_`.
- Remove one with [Unregister-LoomStatement](../Functions/Unregister-LoomStatement.md). Built-in statements can't be changed.
- [-Extends and -DefaultCollection](Custom-Actions.md#extending) work for statements too, so a collection can have its own `@if`.

## Type

`-Type` sets what kind of statement it is:

| Type | For |
|---|---|
| `Block` | The default: a section closed by `@end`, such as `@if` |
| `Loop` | A section that `@break` and `@continue` apply to, such as `@foreach`; see [Loops](#loops) |
| `Inline` | A statement with no section, branches or end, such as `@break` |

```powershell
$acme | Register-LoomStatement -Name 'rule' -Type Inline -ScriptBlock { '-' * 10 }

'{{ @acme.rule }}' | Invoke-Loom -Context $context
# ----------
```

`-AllowIn` limits where a statement can be used: `Any` (the default), `Block` for inside any block, or `Loop` for inside a loop, at any level. It's checked before the template outputs anything.

## Argument

A statement takes no argument unless you give it an `-ArgumentType`, from [New-LoomArgumentType](../Functions/New-LoomArgumentType.md). It's checked before the script block runs, and is then `$Loom.Arguments[0]`:

```powershell
$acme | Register-LoomStatement -Name 'repeat' -Type Loop -ArgumentType (New-LoomArgumentType -Type ([int])) -ScriptBlock {
    for ($i = 0; $i -lt $Loom.Arguments[0]; $i++) {
        Invoke-LoomBody -Loom $Loom -Index $i -NewScope
        if ($Loom.Break) { break }
    }
}

'{{ @acme.repeat 3 }}[{{ each:index }}]{{ @end }}' | Invoke-Loom -Context $context
# [0][1][2]

'{{ @acme.repeat "3" }}x{{ @end }}' | Invoke-Loom -Context $context
# The '@acme.repeat' argument on line 1 must be [int], but got [string].
```

- With a `-Default`, the argument is optional.
- With `-Lazy`, it isn't evaluated until you call [Invoke-LoomArgument](../Functions/Invoke-LoomArgument.md) with `-Index 0`, which you can do for each pass, like `@while` does.

### Named Argument

With `-NamedArgument`, the argument is written as `name in value`, like `@for`. The name is in `$Loom.ArgumentName`, and `-Variables` on [Invoke-LoomBody](../Functions/Invoke-LoomBody.md) sets it for each pass:

```powershell
$acme | Register-LoomStatement -Name 'backwards' -Type Loop -ArgumentType (New-LoomArgumentType -Type ([array])) -NamedArgument -ScriptBlock {
    $items = $Loom.Arguments[0]
    for ($i = $items.Count - 1; $i -ge 0; $i--) {
        Invoke-LoomBody -Loom $Loom -Variables @{ $Loom.ArgumentName = $items[$i] }
        if ($Loom.Break) { break }
    }
}

'{{ @acme.backwards n in int:range(5) }}{{ var:n }} {{ @end }}' | Invoke-Loom -Context $context
# 5 4 3 2 1
```

## Rendering the Section

[Invoke-LoomBody](../Functions/Invoke-LoomBody.md) can be called any number of times:

| Option | Effect |
|---|---|
| `-Value`, `-Index` | Sets `each:value` and `each:index`. With neither, they're those of the loop around the statement |
| `-NewScope` | Renders in a new [variable scope](Variables.md#scopes), as each pass of a loop should |
| `-Variables` | Sets variables for this section only, always in a new scope |
| `-Branch` | Renders a [branch](#branches) instead |

Calls count towards the [loop limit](Statements.md#loop-limit), apart from a statement's first one when it uses neither `-NewScope` nor any of the options that set values.

## Loops

A statement that repeats its section should be a `Loop`, so `@break` and `@continue` work inside it. Check `$Loom.Break` after each pass, as `repeat` does above, to stop when the template leaves the loop:

```powershell
'{{ @acme.repeat 5 }}{{ @break each:index | eq(2) }}[{{ each:index }}]{{ @end }}' | Invoke-Loom -Context $context
# [0][1]
```

In a `Block`, they apply to the loop around it instead.

Your own statements can do the same as `@break` and `@continue`, with [Exit-LoomLoop](../Functions/Exit-LoomLoop.md) and [Step-LoomLoop](../Functions/Step-LoomLoop.md):

```powershell
$acme | Register-LoomStatement -Name 'limit' -Type Inline -AllowIn Loop -ArgumentType (New-LoomArgumentType -Type ([int])) -ScriptBlock {
    if ($Loom.Metadata.Index -ge $Loom.Arguments[0]) {
        Exit-LoomLoop -Loom $Loom
    }
}

'{{ @foreach int:range(10) }}{{ @acme.limit 3 }}{{ each:value }} {{ @end }}' | Invoke-Loom -Context $context
# 1 2 3
```

If a lazy argument, or the argument of a branch or end, uses the [break or continue action](Loops.md#break-and-continue), it applies to the loop around the statement. [Invoke-LoomArgument](../Functions/Invoke-LoomArgument.md) then returns `$null`, `$Loom.Break` is `$true`, and nothing more is rendered.

## Branches

Branches split the block into more sections, as `@else` does for `@if`. Define them with [New-LoomStatementBranch](../Functions/New-LoomStatementBranch.md), then render the ones you want:

```powershell
$acme | Register-LoomStatement -Name 'try' -Branch (New-LoomStatementBranch -Name 'failed') -ScriptBlock {
    try {
        Invoke-LoomBody -Loom $Loom
    }
    catch {
        Invoke-LoomBody -Loom $Loom -Branch 'failed'
    }
}

$template = @'
{{ @acme.try }}
Port: {{ var:port }}
{{ @failed }}
Port: unknown
{{ @end }}
'@

# a missing variable throws an error
$template | Invoke-Loom -Context $context
# Port: unknown

$template | Invoke-Loom -Context $context -Variables @{ port = 8080 }
# Port: 8080
```

A branch can take an argument too. `$Loom.Branches` has each branch in the template, in order, and an argument is only evaluated when you call [Invoke-LoomArgument](../Functions/Invoke-LoomArgument.md) with `-Branch`:

```powershell
$acme | Register-LoomStatement -Name 'match' -ArgumentType (New-LoomArgumentType) -Branch @(
    New-LoomStatementBranch -Name 'case' -ArgumentType (New-LoomArgumentType)
    New-LoomStatementBranch -Name 'other'
) -ScriptBlock {
    foreach ($branch in $Loom.Branches) {
        if (($branch.Name -eq 'other') -or ((Invoke-LoomArgument -Loom $Loom -Branch $branch) -eq $Loom.Arguments[0])) {
            return Invoke-LoomBody -Loom $Loom -Branch $branch
        }
    }
}

$template = @'
{{ @acme.match var:env }}
{{ @case "prod" }}
level: warning
{{ @case "test" }}
level: info
{{ @other }}
level: debug
{{ @end }}
'@

$template | Invoke-Loom -Context $context -Variables @{ env = 'test' }
# level: info
```

- Templates write branches without the collection, and can leave any of them out. Leaving one out renders nothing.
- They must be in the order you registered them, and can't have the same name as the end.
- A branch with an argument can be repeated, and one without can only be used once.

## End

A block ends with `@end`, unless you give it another with [New-LoomStatementEnd](../Functions/New-LoomStatementEnd.md). It can have an argument as well, evaluated with `-End`. It can read the variables of the last section rendered, like `@until` does for `@do`:

```powershell
$acme | Register-LoomStatement -Name 'loop' -Type Loop -End (
    New-LoomStatementEnd -Name 'stopwhen' -ArgumentType (New-LoomArgumentType -Type ([bool]))
) -ScriptBlock {
    $i = 0
    do {
        Invoke-LoomBody -Loom $Loom -Index $i -NewScope
        if ($Loom.Break) { break }
        $i++
    } until (Invoke-LoomArgument -Loom $Loom -End)
}

'{{ @acme.loop }}{{ each:index | int:multiply(5) | var("n") }}{{ var:n }} {{ @stopwhen var:n | ge(10) }}' | Invoke-Loom -Context $context
# 0 5 10
```

## $Loom

| Key | Description |
|---|---|
| `Arguments` | The statement's argument, as `$Loom.Arguments[0]` |
| `ArgumentName` | The name before `in`, with `-NamedArgument` |
| `Branches` | The branches in the template, in order, each with a `Name` |
| `Break` | Whether the template has left the loop, or the one around the statement |
| `Metadata` | `Value` and `Index` of the loop around the statement |
| `Context` | The context (use [Get-LoomVariable](../Functions/Get-LoomVariable.md) and [Set-LoomVariable](../Functions/Set-LoomVariable.md) for variables) |
| `Statement` | The statement's full name, such as `@acme.repeat`, for error messages |

## Tips

- 💬 Throw errors that name your statement; Loom passes them on as they are.
- 🧹 Standalone lines work as they do for [built-in statements](Statements.md#lines-and-whitespace), for branches and ends too.
- 🔒 [Access rules](Security.md#collections) apply to a statement's collection.
