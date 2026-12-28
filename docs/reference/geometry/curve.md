# Curve

```mojo
trait Curve
```

Geometry with no inside, traced from one end to the other: `Line`, `Arc`, `Bezier`, and `Spline`. A straight line is a curve too, as in mathematics.

`t` runs from 0 at the start to 1 at the end; only on a `Line` and an
`Arc` is it proportional to distance, which `at_distance` always is.

Implements `Copyable`, `Deinitable`, `Geometry`, `Movable`.

## Methods

### `at`

```mojo
def at(self, t: Number) -> Point
```

The point at parameter `t`.

### `tangent`

```mojo
def tangent(self, t: Number) -> Vector
```

The derivative at `t`: the direction of travel, with the speed per unit of `t` as its magnitude.

### `length`

```mojo
def length(self) -> Float64
```

The distance along the curve from start to end.

### `at_distance`

```mojo
def at_distance(self, distance: Number) -> Point
```

The point `distance` along the curve from its start, clamped to its ends.

### `to_points`

```mojo
def to_points(self, *, tolerance: Number) -> List[Point]
```

Points along the curve, start to end, whose straight segments stray from it by at most `tolerance`: the curve flattened, in the usual graphics term.

### `to_beziers`

```mojo
def to_beziers(self) -> List[Bezier]
```

The curve as cubic Béziers, each ending where the next starts.
