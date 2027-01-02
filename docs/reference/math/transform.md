# Transform

```mojo
struct Transform
```

A change of position applied to points: moving, turning, scaling, mirroring, and shearing, or any combination of them.

Build one from its parts, which apply in a fixed order: scaled first,
then turned, then moved.

```mojo
var placed = Transform(translation=Vector(100, 0), rotation=PI / 4, scale=2)
var stretched = Transform(scale_x=2, scale_y=0.5)
var mirrored = Transform(scale_x=-1)
var turned = Transform(rotation=PI / 4, about=(50, 50))
```

`Transform()` changes nothing. It turns and scales about the origin, or
about the point given as `about`. `translation` is how far it moves, and
`position`, in its place, the point it moves to. `a @ b` combines two transforms into one
that does both, and the one on the right happens first.
`t.apply(point)` moves a point, and `t.apply(vector)` turns and scales a
vector without moving it, since a vector is a movement rather than a
place. `t.inverse()` undoes `t`, when
`t.is_invertible()`. `t.translation()`, `t.rotation()`, `t.scale_x()`, and
`t.scale_y()` read its parts back.

A transform is the top two rows of a 3 by 3 matrix whose bottom row is
always `0 0 1`, which is what makes it affine: straight lines stay
straight, and parallel lines stay parallel. `Matrix[3, 3](t)` gives the
full matrix, and `Transform(matrix)` converts one back.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    *,
    translation: Vector = Vector.ZERO,
    rotation: Number = 0,
    scale: Number = 1,
    scale_x: Number = 1,
    scale_y: Number = 1,
    about: Point = Point(Tuple(Int(0), Int(0))),
)
```

Scaled by `scale`, then turned counter-clockwise by `rotation` radians, both about the point `about`, then moved by `translation`.

`scale_x` and `scale_y` stretch it further, across and up and down:
each multiplies `scale`. A negative one mirrors it, so `scale_x=-1`
swaps left and right.

```mojo
@staticmethod
def __init__(
    out self,
    *,
    position: Point,
    rotation: Number = 0,
    scale: Number = 1,
    scale_x: Number = 1,
    scale_y: Number = 1,
    about: Point = Point(Tuple(Int(0), Int(0))),
)
```

Scaled and turned about the point `about`, as by the other constructor, then moved so that `about` ends up at `position`. Leave `about` out to place what is drawn round the origin: `Transform(position=ship.position, rotation=ship.heading)`.

```mojo
@staticmethod
def __init__(out self, matrix: Matrix[Int(3), Int(3)])
```

The transform `matrix` describes. A `matrix` whose bottom row isn't `0 0 1` stops the program: such a matrix is a perspective transform, which a `Transform` can't hold.

## Methods

### `apply`

```mojo
def apply(self, point: Point) -> Point
```

Where `point` ends up: turned, scaled, and moved.

```mojo
def apply(self, vector: Vector) -> Vector
```

`vector` turned, scaled, and sheared, but not moved: a movement is the same wherever it starts, so the translation doesn't change it.

### `translation`

```mojo
def translation(self) -> Vector
```

How far it moves the origin. For a transform that turns or scales about another point, this includes the movement that causes.

### `rotation`

```mojo
def rotation(self) -> Float64
```

How far it turns, in radians counter-clockwise, from `-PI` to `PI`. One that mirrors is read as mirrored up and down, then turned, so `Transform(scale_x=-1)` has a rotation of `PI` and a `scale_y` of -1, which move every point to the same place.

### `scale_x`

```mojo
def scale_x(self) -> Float64
```

How many times as wide it makes what it is applied to, before turning it: 0 or more, since a transform that mirrors has a negative `scale_y`.

### `scale_y`

```mojo
def scale_y(self) -> Float64
```

How many times as tall it makes what it is applied to, before turning it: below 0 for a transform that mirrors.

### `is_invertible`

```mojo
def is_invertible(self) -> Bool
```

Whether `inverse` can undo this transform. `False` for one that squashes everything onto a line or a point, such as `scale=0`, and for one holding NaN.

### `inverse`

```mojo
def inverse(self) -> Self
```

The transform that undoes this one: it moves every point back to where it started.

A transform that squashes everything onto a line or a point, such as
`scale=0`, can't be undone, and its inverse holds meaningless numbers
rather than raising an error. `is_invertible` tells the two apart.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```

### `__matmul__`

```mojo
def __matmul__(self, rhs: Self) -> Self
```

The transform that does `rhs` first, then `self`.
