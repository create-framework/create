# map

```mojo
def map(
    value: Number,
    in_low: Number,
    in_high: Number,
    out_low: Number,
    out_high: Number,
) -> Float64
```

Re-scale `value` from one range onto another: a slider position to a world coordinate, say. Linear and unclamped.

```mojo
def map(
    value: Number32,
    in_low: Number32,
    in_high: Number32,
    out_low: Number32,
    out_high: Number32,
) -> Float32
```

`map`, calculated in `Float32`.
