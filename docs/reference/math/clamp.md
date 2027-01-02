# clamp

```mojo
def clamp(value: Number, low: Number, high: Number) -> Float64
```

`value` kept within `low` to `high`: `low` when it is below, `high` when it is above, and `value` itself in between. Gives a `Float64`, even for `Int`s, so `Int(clamp(index, 0, len(items) - 1))` gives an index. A `value` of NaN gives NaN, which is no index. With `low` above `high`, there is nothing between them, and it gives `low`.

```mojo
def clamp(value: Number32, low: Number32, high: Number32) -> Float32
```

`clamp`, calculated in `Float32`.
