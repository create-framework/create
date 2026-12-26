# inverse_lerp

```mojo
def inverse_lerp(value: Number, low: Number, high: Number) -> Float64
```

Where `value` sits in `[low, high]` as a 0-to-1 fraction. The inverse of `lerp`, and `map` with a 0..1 output range.

```mojo
def inverse_lerp(value: Number32, low: Number32, high: Number32) -> Float32
```

`inverse_lerp`, calculated in `Float32`.
