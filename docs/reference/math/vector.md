# Vector

```mojo
struct Vector
```

A 2D displacement or direction: arithmetic operators, `magnitude`, `normalize`, `dot`, `cross`, `reflect`, `distance`, `lerp`, `move_towards`, the angle helpers `from_angle`, `angle`, and `rotate`, the magnitude helpers `with_magnitude` and `limit`, and an explicit constructor from a `Point`.

Unlike `Point`, a bare tuple does not convert to one implicitly: a
displacement literal names its type, `rect.move_by(Vector(3, 4))`.
Only one type taking a bare tuple is what keeps `canvas.circle((0, 0), 20)`
unambiguous, and locations are the literals a program writes most;
displacements mostly arrive from arithmetic (`b - a`, `vel * dt`), which
already yields a `Vector`.

Crossing to another type is an explicit constructor: `Vector(p)` is
the displacement from the origin to the position `p`, and `Point(v)`
the reverse. Naming the target type is what
keeps the conversion visible. `xy` returns the components as a plain
tuple, to destructure: `var (x, y) = v.xy()`.

Angles are radians counter-clockwise from +x, as everywhere in the
library (y is up): `Vector.from_angle(a) * speed` aims, `v.angle()`
reads the heading back, `v.rotate(a)` turns. Like `normalize`, every
helper returns a new vector and leaves `self` alone.

The direction constants follow the screen's axes, y up: `UP` is
`Vector(0, 1)` and `DOWN` is `Vector(0, -1)`, so gravity is
`Vector.DOWN * 9.81`.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `ZERO = Vector(Number(0), Number(0))`
- `ONE = Vector(Number(1), Number(1))`
- `UP = Vector(Number(0), Number(1))`
- `DOWN = Vector(Number(0), Number(-1))`
- `LEFT = Vector(Number(-1), Number(0))`
- `RIGHT = Vector(Number(1), Number(0))`

## Fields

- `x: Float64`
- `y: Float64`

## Constructors

```mojo
@staticmethod
def __init__(out self, x: Number, y: Number)
@staticmethod
def __init__(out self, t: Tuple[Float64, Float64])
```

```mojo
@staticmethod
def __init__(out self, p: Point)
```

The displacement from the origin to `p`.

```mojo
@staticmethod
def __init__(out self, v: Vector32)
```

The same displacement in this type's precision: `Vector32(v)` rounds a `Vector` to `Float32`, and `Vector(v)` turns a `Vector32` back.

### `from_angle`

```mojo
@staticmethod
def from_angle(angle: Number, magnitude: Number = 1) -> Self
```

The vector of `magnitude` pointing at `angle` radians, counter-clockwise from +x: `from_angle(0)` is `RIGHT`. A `magnitude` below 0 points the opposite way, as a ship in reverse moves.

## Methods

### `magnitude`

```mojo
def magnitude(self) -> Float64
```

How big it is, its length as an arrow: `Vector(3, 4).magnitude()` is 5, by Pythagoras' theorem. A velocity's magnitude is its speed.

### `magnitude_squared`

```mojo
def magnitude_squared(self) -> Float64
```

The square of `magnitude`, without its square root: a little faster, and enough to compare magnitudes.

### `normalize`

```mojo
def normalize(self) -> Self
```

The vector pointing the same way, of magnitude 1: its direction alone. The zero vector has no direction, and gives the zero vector.

### `dot`

```mojo
def dot(self, other: Self) -> Float64
```

The dot product: how much the two point the same way. For two vectors of magnitude 1, 1 when they point the same way, 0 at right angles, and -1 when opposite.

### `cross`

```mojo
def cross(self, other: Self) -> Float64
```

The cross product: which way, and how far, `other` turns from this vector. Positive when `other` points counter-clockwise of it (to its left), negative when clockwise, and 0 when they are parallel. Its size is the area of the parallelogram the two span.

Exactly zero whenever its two products are equal. Written as one
subtraction, the compiler may fuse it into a multiply-add, which
leaves the rounding of the second product behind: parallel vectors,
a vector with itself even, would come out not quite parallel. The
sign is the subtraction's either way, as rounding keeps the order of
the two products.

### `distance`

```mojo
def distance(self, other: Self) -> Float64
```

The magnitude of the difference between the two vectors.

### `distance_squared`

```mojo
def distance_squared(self, other: Self) -> Float64
```

The square of `distance`, without its square root.

### `lerp`

```mojo
def lerp(self, other: Self, t: Number) -> Self
```

A new vector `t` of the way from this one to `other`; this one is unchanged. Not clamped: `t` outside 0..1 carries on past either end.

### `move_towards`

```mojo
def move_towards(self, target: Self, distance: Number) -> Self
```

A new vector up to `distance` closer to `target`, and `target` itself once that reaches it, so it never goes past: a velocity changing at a steady rate. A `distance` below 0 stops the program.

### `reflect`

```mojo
def reflect(self, normal: Self) -> Self
```

This vector bounced off a surface, as a ball off a wall: `normal` points straight out of the surface, and its magnitude doesn't matter. This vector's magnitude is unchanged. The zero vector as `normal` is no surface, and leaves the vector as it is.

### `angle`

```mojo
def angle(self) -> Float64
```

The heading in radians, counter-clockwise from +x, in `[-PI, PI]`. `0` for the zero vector.

### `rotate`

```mojo
def rotate(self, angle: Number) -> Self
```

This vector turned by `angle` radians, counter-clockwise; its magnitude is unchanged.

### `with_magnitude`

```mojo
def with_magnitude(self, magnitude: Number) -> Self
```

This direction at `magnitude`. The zero vector has no direction, and gives the zero vector, as with `normalize`. A `magnitude` below 0 stops the program.

### `limit`

```mojo
def limit(self, max_magnitude: Number) -> Self
```

This vector, shortened to `max_magnitude` if its magnitude is more: a speed cap. Smaller vectors, the zero vector among them, are unchanged. A `max_magnitude` below 0 stops the program.

### `xy`

```mojo
def xy(self) -> Tuple[Float64, Float64]
```

Its two numbers as a pair, to unpack: `var (x, y) = v.xy()`.

## Special methods

### `__neg__`

```mojo
def __neg__(self) -> Self
```

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```

### `__add__`

```mojo
def __add__(self, other: Self) -> Self
```

### `__sub__`

```mojo
def __sub__(self, other: Self) -> Self
```

### `__mul__`

```mojo
def __mul__(self, s: Number) -> Self
```

### `__truediv__`

```mojo
def __truediv__(self, s: Number) -> Self
```

### `__rmul__`

```mojo
def __rmul__(self, s: Number) -> Self
```

`s * v`, the same as `v * s`, so a formula reads as written.

### `__iadd__`

```mojo
def __iadd__(mut self, other: Self)
```

### `__isub__`

```mojo
def __isub__(mut self, other: Self)
```

### `__imul__`

```mojo
def __imul__(mut self, s: Number)
```

### `__itruediv__`

```mojo
def __itruediv__(mut self, s: Number)
```
