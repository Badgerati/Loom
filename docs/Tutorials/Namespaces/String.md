# string

Text actions. Alias: `str`. Filters only accept a `[string]`; convert other values with [as:string](As.md).

The examples use:

```powershell
$variables = @{ name = 'John Smith'; first = 'john'; padded = '  hello  '; csv = 'red,green,blue' }
```

## Case and Whitespace

| Action | Description | Example | Result |
|---|---|---|---|
| `upper` | Upper case | `var:first | string:upper` | `JOHN` |
| `lower` | Lower case | `var:name | string:lower` | `john smith` |
| `trim` | Removes surrounding whitespace | `var:padded | string:trim` | `hello` |

## Adding Text

| Action | Description | Example | Result |
|---|---|---|---|
| `append(text)` | Adds to the end | `var:first | string:append("!")` | `john!` |
| `prepend(text)` | Adds to the start | `var:first | string:prepend("Mr ")` | `Mr john` |
| `wrap(text)` | Adds to both ends | `var:first | string:wrap("*")` | `*john*` |
| `wrap(left, right)` | Adds different text to each end | `var:first | string:wrap("<", ">")` | `<john>` |
| `repeat(count)` | Repeats the string | `"-" | string:repeat(10)` | `----------` |
| `indent(spaces)` | Indents every line | `var:lines | string:indent(4)` | each line indented by 4 |

Counts can be any number; a remainder is dropped, so `repeat(2.9)` repeats twice.

`repeat`, `indent` and [random](#random) can build strings of up to 500,000 characters; anything longer throws an error. Change the limit with `-MaxStringLength` on [Invoke-Loom](../../Functions/Invoke-Loom.md) or [New-LoomContext](../../Functions/New-LoomContext.md):

```powershell
'{{ "-" | string:repeat(100) }}' | Invoke-Loom -MaxStringLength 50
# The 'string:repeat' action result would be 100 characters, over the limit of 50.
```

## Inspecting

| Action | Description | Example | Result |
|---|---|---|---|
| `length` | Number of characters | `var:name | string:length` | `10` |
| `isempty` | Whether it's empty, or `null` | `var:name | string:isempty` | `false` |
| `contains(text)` | Contains the text, ignoring case | `var:name | string:contains("Smith")` | `true` |
| `ccontains(text)` | Contains the text, and case must match | `var:name | string:ccontains("smith")` | `false` |
| `matches(pattern)` | Matches a regex (case-sensitive; start it with `(?i)` to ignore case) | `var:name | string:matches("^J\w+")` | `true` |
| `get(index)` | The character at an index, as a string; negative counts from the end | `var:name | string:get(-1)` | `h` |

`get` returns `$null` for an index out of range, or a default: `string:get(20, "-")`.

`matches` throws an error if matching takes longer than 1 second, so a slow pattern can't hang the template. Change the limit with `-RegexTimeout` (in milliseconds) on [Invoke-Loom](../../Functions/Invoke-Loom.md) or [New-LoomContext](../../Functions/New-LoomContext.md):

```powershell
'{{ var:x | string:matches("^(a+)+$") }}' | Invoke-Loom -Variables @{ x = ('a' * 30) + '!' } -RegexTimeout 200
# The 'string:matches' action timed out after 200ms.
```

## Split

Splits into an array, on a space by default, or on any text:

```powershell
'{{ var:csv | string:split(",") | array:join(" / ") }}' | Invoke-Loom -Variables $variables
# red / green / blue

'{{ var:name | string:split | array:get(1) }}' | Invoke-Loom -Variables $variables
# Smith
```

## Random

A function returning random lower-case letters: 8 by default, an exact number, or a min and max:

```powershell
'{{ string:random }}' | Invoke-Loom        # e.g. qhzmwtke
'{{ string:random(4) }}' | Invoke-Loom     # e.g. rkav
'{{ string:random(4, 12) }}' | Invoke-Loom # 4 to 12 letters
```

The length counts towards the [string limit](#adding-text).

## Newline

A function returning a line break, or a number of them. It's most useful in [scripts](../Scripts.md), which have no text of their own between expressions:

```powershell
'"a"; string:newline; "b"; string:newline(2); "c"' | Invoke-Loom -AsScript
# a
# b
#
# c
```

The line break is the platform's own, the same as an array uses when it's output.
