# long

Actions for whole numbers too big for an [int](Int.md). They accept a `[long]` or an `[int]`, and return a `[long]`; convert other values with [as:long](As.md).

A whole number written in a template is an `[int]` if it fits, and a `[long]` if it doesn't.

The examples use:

```powershell
$variables = @{ bytes = 5000000000 }
```

## Arithmetic

| Action | Description | Example | Result |
|---|---|---|---|
| `add(n)` | Adds | `var:bytes | long:add(1)` | `5000000001` |
| `subtract(n)` | Subtracts | `var:bytes | long:subtract(1)` | `4999999999` |
| `multiply(n)` | Multiplies | `var:bytes | long:multiply(2)` | `10000000000` |
| `divide(n)` | Divides, dropping the remainder | `var:bytes | long:divide(1024)` | `4882812` |
| `mod(n)` | Remainder | `var:bytes | long:mod(1024)` | `512` |
| `negate` | Flips the sign | `var:bytes | long:negate` | `-5000000000` |

Dividing by zero throws an error, and so does a result that doesn't fit in a `[long]` (about 9.2 quintillion either side of zero).

## Range

The same as [int:range](Int.md#range), including the step and the size limit:

```powershell
'{{ long:range(5000000000, 5000000004, 2) | array:join(", ") }}' | Invoke-Loom
# 5000000000, 5000000002, 5000000004
```

## Random

| Action | Returns |
|---|---|
| `long:random` | 0 to 100 |
| `long:random(max)` | 0 to `max` |
| `long:random(min, max)` | `min` to `max` |
