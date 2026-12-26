# floor

```mojo
def floor(x: Number) -> Float64
```

`x` rounded down to a whole number: `floor(2.7)` is 2, and `floor(-0.5)` is -1. Gives a `Float64`, so `floor(x / size) * size` snaps to a grid; `Int(floor(x))` gives an index.

```mojo
def floor(x: Number32) -> Float32
```

`floor`, calculated in `Float32`.
