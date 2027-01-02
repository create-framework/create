# angle_difference

```mojo
def angle_difference(start: Number, end: Number) -> Float64
```

The turn from the angle `start` to the angle `end` the short way round, in radians, from `-PI` to `PI`: positive counter-clockwise. Whole turns in either angle make no difference, so from just below `PI` to just above `-PI` is a small turn, where subtracting gives nearly a whole one.

```mojo
def angle_difference(start: Number32, end: Number32) -> Float32
```

`angle_difference`, calculated in `Float32`.
