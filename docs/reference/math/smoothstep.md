# smoothstep

```mojo
def smoothstep(edge0: Number, edge1: Number, x: Number) -> Float64
```

Like `inverse_lerp`, but clamped to 0..1 and eased at both ends: the usual choice for a transition that should not start or stop abruptly. With both edges the same it steps from 0 to 1 there. NaN gives NaN.

```mojo
def smoothstep(edge0: Number32, edge1: Number32, x: Number32) -> Float32
```

`smoothstep`, calculated in `Float32`.
