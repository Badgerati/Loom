# double

Decimal number actions. Alias: `dbl`. They accept any `[double]`, `[int]` or `[long]`, and return a `[double]`. A `[long]` with more digits than a double can hold throws. Convert other values with [as:double](As.md).

The examples use:

```powershell
$variables = @{ price = 9.99; ratio = 2.5 }
```

## Arithmetic

| Action | Description | Example | Result |
|---|---|---|---|
| `add(n)` | Adds | `var:price | double:add(0.5)` | `10.49` |
| `subtract(n)` | Subtracts | `var:price | double:subtract(1)` | `8.99` |
| `multiply(n)` | Multiplies | `var:price | dbl:multiply(3)` | `29.97` |
| `divide(n)` | Divides | `10.0 | double:divide(4)` | `2.5` |
| `negate` | Flips the sign | `var:ratio | double:negate` | `-2.5` |
| `round` | Rounds to a whole number | `var:price | double:round` | `10` |
| `round(digits)` | Rounds to decimal places | `10.0 | double:divide(3) | double:round(2)` | `3.33` |

Dividing by zero throws an error.

## Range

Like [int:range](Int.md#range), including its size limit, but the start, end and step can be decimals:

```powershell
'{{ double:range(1.5, 3.5) | array:join(", ") }}' | Invoke-Loom
# 1.5, 2.5, 3.5

'{{ double:range(1.5, 3.5, 0.6) | array:join(", ") }}' | Invoke-Loom
# 1.5, 2.1, 2.7, 3.3
```

## Random

| Action | Returns |
|---|---|
| `double:random` | 0 up to 100 |
| `double:random(max)` | 0 up to `max` |
| `double:random(min, max)` | `min` up to `max` |

The result is always less than `max`.
