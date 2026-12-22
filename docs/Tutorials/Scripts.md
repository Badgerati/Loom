# Scripts

A script is a template made only of expressions, with no `{{` and `}}` needed. Expressions are separated by `;`, and their results are joined with nothing between them, just like [several expressions in one block](Template-Syntax.md#multiple-expressions).

## Files

A file ending in `.loom` runs as a script with [Invoke-Loom](../Functions/Invoke-Loom.md):

```text
var:items | array:length | var("count");

"Items: ";
var:count;
string:newline;

"Names: ";
var:items | array:join(", ");
```

```powershell
Invoke-Loom -Path './summary.loom' -Variables @{ items = @('scarf', 'socks') }
# Items: 2
# Names: scarf, socks
```

To expand a `.loom` file as a normal template instead, use `-AsScript:$false`.

## Strings

Run any string, or any file, as a script with `-AsScript`:

```powershell
'"Hello, "; var:name | string:upper; "!"' | Invoke-Loom -Variables @{ name = 'John' } -AsScript
# Hello, JOHN!
```

## Statements

[Control statements](Statements.md) work in scripts too, separated by `;` like everything else:

```text
@foreach var:items;
    each:index | int:add(1);
    ". ";
    each:value;
    string:newline;
@end;
```

## Tips

* 🔢 Each result is converted to text when it's output, so numbers need no conversion. Use [as:string](Namespaces/As.md) only to pass one to a string action.
* ↩️ A script has no text between expressions, so add line breaks with [string:newline](Namespaces/String.md#newline).
* 🤫 Expressions that set a variable, like `var("count")`, output nothing, so use them to prepare values.
* 📐 Expressions can span several lines, and blank lines between them are ignored.

Everything else works as in a template: variables, contexts, [custom actions](Custom-Actions.md), and the [security](Security.md) limits and access rules.
