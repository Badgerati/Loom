# decimal

Decimal number actions. Alias: `dec`. They accept any decimal, `[int]` or `[long]`, and return a `[decimal]`; convert other values with [as:decimal](As.md).

A `[double]`, which is what PowerShell uses for `9.99`, counts as a decimal and is converted for you.

The examples use:

```powershell
$variables = @{ price = 9.99; ratio = 2.5 }
```

## Arithmetic

| Action | Description | Example | Result |
|---|---|---|---|
| `add(n)` | Adds | `var:price | decimal:add(0.5)` | `10.49` |
| `subtract(n)` | Subtracts | `var:price | decimal:subtract(1)` | `8.99` |
| `multiply(n)` | Multiplies | `var:price | dec:multiply(3)` | `29.97` |
| `divide(n)` | Divides | `10.0 | decimal:divide(4)` | `2.5` |
| `negate` | Flips the sign | `var:ratio | decimal:negate` | `-2.5` |
| `round` | Rounds to a whole number | `var:price | decimal:round` | `10` |
| `round(digits)` | Rounds to decimal places | `10.0 | decimal:divide(3) | decimal:round(2)` | `3.33` |

Dividing by zero throws an error, and so does a result that doesn't fit in a `[decimal]` (about 79 octillion, or 29 digits).

Decimals are exact to 28 digits, so sums come out as you'd expect:

```powershell
'{{ 0.1 | decimal:add(0.2) | eq(0.3) }}' | Invoke-Loom
# true
```

They're output with a `.`, whatever the computer's language, and without trailing zeros:

```powershell
'{{ 2.50 | decimal:multiply(2) }}' | Invoke-Loom
# 5
```

## Range

Like [int:range](Int.md#range), including its size limit, but the start, end and step can be decimals:

```powershell
'{{ decimal:range(1.5, 3.5) | array:join(", ") }}' | Invoke-Loom
# 1.5, 2.5, 3.5

'{{ decimal:range(1.5, 3.5, 0.6) | array:join(", ") }}' | Invoke-Loom
# 1.5, 2.1, 2.7, 3.3
```

## Random

| Action | Returns |
|---|---|
| `decimal:random` | 0 up to 100 |
| `decimal:random(max)` | 0 up to `max` |
| `decimal:random(min, max)` | `min` up to `max` |

The result is always less than `max`.
