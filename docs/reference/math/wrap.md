# wrap

```mojo
def wrap(value: Number, period: Number) -> Float64
```

`value` wrapped into `[0, period)`. Floored, so a negative `value` wraps forward instead of staying negative: what an angle or a scrolling offset wants. A `period` of 0 or less is no range, and gives NaN.

```mojo
def wrap(value: Number32, period: Number32) -> Float32
```

`wrap`, calculated in `Float32`.
