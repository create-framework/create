# Line

```mojo
struct Line
```

A line segment from `start` to `end`: `length`, `at`, `tangent`, `at_distance`, `split`, `midpoint`, `bounds`, `to_points`, `to_beziers`, `closest_point`, `intersects`, `center`, `move_to`, `move_by`, `rotate`, `scale`.

A `Curve`, like `Arc`, `Bezier`, and `Spline`: a straight one, as in
mathematics, with `t` proportional to distance. It has no interior, so
unlike the `Region`s it has no `area()` or `contains`.

`intersects` counts the ends, and any touch. It is exact against a
shape or another line; a point counts as on the line within a billionth
of the line's size, as on every curve, since a point worked out along a
line, such as `at(0.3)`, rounds to just beside it. A zero-length line
(`start == end`) is the one point, and meets only what covers it.

Implements `Copyable`, `Curve`, `Deinitable`, `Equatable`, `Geometry`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Fields

- `start: Point`
- `end: Point`

## Constructors

```mojo
@staticmethod
def __init__(out self, start: Point, end: Point)
```

## Methods

### `length`

```mojo
def length(self) -> Float64
```

How long it is, from `start` to `end`.

### `at`

```mojo
def at(self, t: Number) -> Point
```

The point at parameter `t`: `start` at 0, `end` at 1, and proportional to distance in between. Not clamped: outside 0..1 it carries on along the line, as `lerp` extrapolates.

### `tangent`

```mojo
def tangent(self, t: Number) -> Vector
```

The derivative at `t`: `end - start`, the same everywhere: the direction of travel, with the line's length as its magnitude. Zero for a zero-length line.

### `at_distance`

```mojo
def at_distance(self, distance: Number) -> Point
```

The point `distance` along the line from `start`, clamped to the line's ends. Exact, and as cheap as `at`.

### `split`

```mojo
def split(self, t: Number) -> Tuple[Self, Self]
```

The line cut at `t` into two, together tracing exactly the original: the first runs `start` to `at(t)`, the second `at(t)` to `end`.

### `bounds`

```mojo
def bounds(self) -> Rectangle
```

The tightest axis-aligned rectangle around the line: the box its two ends span, zero-width or zero-height when it is axis-aligned.

### `to_points`

```mojo
def to_points(self, *, tolerance: Number) -> List[Point]
```

`start` and `end`: a line is already straight, whatever the tolerance.

### `to_beziers`

```mojo
def to_beziers(self) -> List[Bezier]
```

The line as one cubic Bézier, its controls at the thirds, so it traces the line exactly and at the same speed.

### `intersects`

```mojo
def intersects(self, other: Self) -> Bool
```

Whether it crosses or touches the other curve or shape: shares a point with it, a shape's inside included.

```mojo
def intersects(self, p: Point) -> Bool
```

Whether `p` lies on it, within a billionth of its size: a point worked out along a line, such as `at(0.3)`, rounds to just beside it.

```mojo
def intersects(self, a: Arc) -> Bool
def intersects(self, b: Bezier) -> Bool
def intersects(self, p: Path) -> Bool
def intersects(self, s: Spline) -> Bool
def intersects(self, s: Sector) -> Bool
def intersects(self, p: Polygon) -> Bool
def intersects(self, p: Shape) -> Bool
def intersects(self, c: Circle) -> Bool
def intersects(self, c: Capsule) -> Bool
def intersects(self, e: Ellipse) -> Bool
def intersects(self, r: Rectangle) -> Bool
def intersects(self, t: Triangle) -> Bool
```

Whether it crosses or touches the other curve or shape: shares a point with it, a shape's inside included.

### `closest_point`

```mojo
def closest_point(self, p: Point) -> Point
```

The point on the line nearest `p`.

### `midpoint`

```mojo
def midpoint(self) -> Point
```

The point halfway between `start` and `end`.

### `center`

```mojo
def center(self) -> Point
```

Its anchor, the point `move_to` places: its `midpoint()`.

### `move_by`

```mojo
def move_by(self, delta: Vector) -> Self
```

It moved by `delta`; this one is unchanged.

### `rotate`

```mojo
def rotate(self, angle: Number, *, about: Point) -> Self
```

It turned by `angle` radians, counter-clockwise, about `about`; this one is unchanged. Both ends turn.

### `scale`

```mojo
def scale(self, factor: Number, *, about: Point) -> Self
```

It scaled evenly by `factor` about `about`, and its distance from `about`. A factor below 0 scales as 0, collapsing it onto `about`; this one is unchanged.

### `distance`

```mojo
def distance(self, p: Point) -> Float64
```

How far `p` is from it: from its `closest_point`, so 0 inside a `Region`. Infinite from one with no points, such as an empty `Shape`.

```mojo
# In `update`, with a `door: Rectangle` and a `player: Point` field:
var is_near = self.door.distance(self.player) < 200
```

### `intersection_points`

```mojo
def intersection_points[G: Geometry](self, other: G) -> List[Point]
```

Where its outline meets the outline of `other`, any shape or curve: each point where the two cross or touch, in order along this one. A curve is its own outline, so on a `Line` the first point is the one nearest its `start`.

```mojo
# In `update`, with a `wall: Rectangle` field: a laser stopped by it.
var beam = Line((-400, 0), app.input.mouse_position)
var hits = beam.intersection_points(self.wall)
canvas.line(beam.start, hits[0] if hits else beam.end)
```

Empty where the outlines don't meet, even where one shape lies wholly
inside the other, which `intersects` counts. Where the two run along
each other, sharing part of an edge, the points are the two ends of what
they share.

The points are exact, to rounding, for lines, arcs, and the shapes made
of them. A `Bezier`, `Spline`, `Path`, `Ellipse`, or `Shape` is followed
as `intersects` follows it, so a point on one lies within a
ten-thousandth of its size of the crossing.

### `separation`

```mojo
def separation[G: Geometry](self, other: G) -> Vector
```

The shortest move that takes this out of `other`, any shape or curve: moved by it, the two no longer overlap, only touch. Zero where they don't overlap.

```mojo
# In `update`, with a `player: Circle` and a `wall: Rectangle` field: the
# wall pushes the player out, and the player slides along it.
self.player = self.player.move_by(self.player.separation(self.wall))
```

It points straight out of the surface it pushes against, so
`separation(...).normalize()` is the direction that surface faces. Where
two ways out are as short, it is one of them. `other.separation(self)`
is as long, and for one shortest way out, the opposite way. A hole counts
as outside, so a shape may be moved into one it fits in.

It is exact, to rounding, between any two of a `Circle`, `Capsule`,
`Rectangle`, `Triangle`, and `Line`. Every other shape is followed as
a `Shape`'s tests follow it, within a ten-thousandth of its size, so the
two may be left overlapping by that much, and costs more the more corners
it has.

### `move_to`

```mojo
def move_to(self, position: Point) -> Self
```

It moved so its `center()` is at `position`; this one is unchanged.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
