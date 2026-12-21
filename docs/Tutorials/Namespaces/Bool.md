# bool

Boolean actions. Alias: `bl`.

## Random

`bool:random` returns `true` or `false` at random:

```powershell
'{{ bool:random | ternary("heads", "tails") }}' | Invoke-Loom
# e.g. heads
```

For comparisons and `and`/`or`/`not`, see [Logic](../Logic.md). To convert a value to a boolean, see [as:bool](As.md).
