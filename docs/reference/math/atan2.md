# atan2

```mojo
def atan2(y: Number, x: Number) -> Float64
```

The angle, in radians, of the direction `x` across and `y` up, from `-PI` to `PI`, counter-clockwise from +x, and 0 when both are 0. `y` comes first. For a direction you have as a `Vector`, `vector.angle()` gives the same; from one `Point` to another, `point.angle_to(other)`.

```mojo
def atan2(y: Number32, x: Number32) -> Float32
```

`atan2`, calculated in `Float32`.
