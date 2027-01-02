# smoothstep

```mojo
def smoothstep(value: Number, low: Number, high: Number) -> Float64
```

Like `inverse_lerp`, but clamped to 0..1 and eased at both ends: the usual choice for a transition that should not start or stop abruptly. With `low` and `high` the same it steps from 0 to 1 there. NaN gives NaN.

```mojo
def smoothstep(value: Number32, low: Number32, high: Number32) -> Float32
```

`smoothstep`, calculated in `Float32`.
