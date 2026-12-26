# lerp

```mojo
def lerp(a: Number, b: Number, t: Number) -> Float64
```

Blend from `a` to `b`, `t` running 0 to 1. Not clamped: `t` outside that range extrapolates past either end.

```mojo
def lerp(a: Number32, b: Number32, t: Number32) -> Float32
```

`lerp`, calculated in `Float32`.
