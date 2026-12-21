# int

Whole number actions. They only accept an `[int]`, or a [`[long]`](Long.md) that fits in one; convert other values with [as:int](As.md).

The examples use:

```powershell
$variables = @{ count = 7 }
```

## Arithmetic

| Action | Description | Example | Result |
|---|---|---|---|
| `add(n)` | Adds | `var:count | int:add(3)` | `10` |
| `subtract(n)` | Subtracts | `var:count | int:subtract(10)` | `-3` |
| `multiply(n)` | Multiplies | `var:count | int:multiply(6)` | `42` |
| `divide(n)` | Divides, dropping the remainder | `var:count | int:divide(2)` | `3` |
| `mod(n)` | Remainder | `var:count | int:mod(4)` | `3` |
| `negate` | Flips the sign | `var:count | int:negate` | `-7` |

Dividing by zero throws an error, and so does a result that doesn't fit in an `[int]` (from -2,147,483,648 to 2,147,483,647). Use [long](Long.md) for bigger numbers, and [decimal](Decimal.md) to keep the decimals when dividing:

```powershell
'{{ 5 | int:divide(2) }} or {{ 5.0 | decimal:divide(2) }}' | Invoke-Loom
# 2 or 2.5

'{{ 2147483647 | int:add(1) }}' | Invoke-Loom
# The 'int:add' action result is too big for an [int]: 2147483648. Use 'long:add' for bigger numbers.
```

## Range

A function returning an array of numbers:

| Action | Returns |
|---|---|
| `int:range(end)` | 1 to `end` |
| `int:range(start, end)` | `start` to `end` |
| `int:range(start, end, step)` | `start` to `end`, going up by `step`, or down if it's negative |

```powershell
'{{ int:range(5) | array:join(",") }}' | Invoke-Loom
# 1,2,3,4,5

'{{ int:range(3, 6) | array:join(",") }}' | Invoke-Loom
# 3,4,5,6

'{{ int:range(1, 10, 3) | array:join(",") }} and {{ int:range(3, 1, -1) | array:join(",") }}' | Invoke-Loom
# 1,4,7,10 and 3,2,1
```

A range can have up to 5,000 items; a bigger one throws an error. Change the limit with `-MaxRangeSize` on [Invoke-Loom](../../Functions/Invoke-Loom.md) or [New-LoomContext](../../Functions/New-LoomContext.md):

```powershell
'{{ int:range(10) }}' | Invoke-Loom -MaxRangeSize 5
# The 'int:range' action result would be 10 items, over the limit of 5.
```

## Random

| Action | Returns |
|---|---|
| `int:random` | 0 to 100 |
| `int:random(max)` | 0 to `max` |
| `int:random(min, max)` | `min` to `max` |

```powershell
'You rolled a {{ int:random(1, 6) }}' | Invoke-Loom
# e.g. You rolled a 4
```
