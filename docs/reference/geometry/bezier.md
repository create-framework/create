# Bezier

```mojo
struct Bezier
```

A cubic Bézier curve from `start` to `end`, shaped by `control1` and `control2`: `at`, `tangent`, `split`, `bounds`, `to_points`, `to_beziers`, `closest_point`, `intersects`, `center`, `move_to`, `move_by`, `rotate`, `scale`.

The curve passes through `start` and `end` only; the controls pull it
towards themselves and set the direction it leaves `start`
(`control1 - start`) and arrives at `end` (`end - control2`). It is the
curve SVG paths, fonts, and vector editors use. For a smooth curve through
given points instead, see `Spline`.

Like `Line`, a curve has no interior and is not a `Region`: there is no
`area` or `contains` for it.

`t` runs from 0 at `start` to 1 at `end`, but it is not proportional to
distance along the curve: equal steps in `t` bunch up where the
controls do.

Implements `Copyable`, `Curve`, `Deinitable`, `Equatable`, `Geometry`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Fields

- `start: Point`
- `control1: Point`
- `control2: Point`
- `end: Point`

## Constructors

```mojo
@staticmethod
def __init__(out self, start: Point, control1: Point, control2: Point, end: Point)
```

## Methods

### `at`

```mojo
def at(self, t: Number) -> Point
```

The point at parameter `t`. Not clamped: outside 0..1 the cubic continues past its endpoints, as `lerp` extrapolates.

### `tangent`

```mojo
def tangent(self, t: Number) -> Vector
```

The derivative at `t`: the direction of travel, with a magnitude that is the curve's speed per unit of `t`. Not normalised: it is zero where the curve stops, such as at a cusp or where a control sits on its endpoint.

### `closest_point`

```mojo
def closest_point(self, p: Point) -> Point
```

The point on the curve nearest `p`.

Samples the curve at even steps in `t`, then refines every sample
nearer than its neighbours with Newton's method on the distance's
derivative, kept within the curve, and keeps the nearest result. Exact to
rounding for any curve that fits on a screen, though a search, not
a formula.

### `intersects`

```mojo
def intersects(self, p: Point) -> Bool
```

Whether `p` lies on it.

```mojo
def intersects(self, l: Line) -> Bool
def intersects(self, a: Arc) -> Bool
def intersects(self, other: Self) -> Bool
def intersects(self, p: Path) -> Bool
def intersects(self, s: Spline) -> Bool
def intersects(self, c: Circle) -> Bool
def intersects(self, c: Capsule) -> Bool
def intersects(self, e: Ellipse) -> Bool
def intersects(self, r: Rectangle) -> Bool
def intersects(self, t: Triangle) -> Bool
def intersects(self, s: Sector) -> Bool
def intersects(self, p: Polygon) -> Bool
def intersects(self, p: Shape) -> Bool
```

Whether it crosses or touches the other curve or shape: shares a point with it, a shape's inside included.

### `split`

```mojo
def split(self, t: Number) -> Tuple[Self, Self]
```

The curve cut at `t` into two, together tracing exactly the original: the first runs `start` to `at(t)`, the second `at(t)` to `end` (de Casteljau).

### `bounds`

```mojo
def bounds(self) -> Rectangle
```

The tightest axis-aligned rectangle around the curve: around the curve itself, not its control points, which usually reach further.

### `to_points`

```mojo
def to_points(self, *, tolerance: Number) -> List[Point]
```

Points along the curve, from `start` to `end` inclusive, such that the straight segments between them stray from the curve by at most `tolerance`.

The points are evenly spaced in `t`, with the count from Wang's
formula, and capped at 1024 segments. A curve collapsed to one point
still gives two points.

### `to_beziers`

```mojo
def to_beziers(self) -> List[Self]
```

Itself, alone: the form `Arc.to_beziers`, `Line.to_beziers`, and `Spline.to_beziers` share, so every curve converts the same way.

### `length`

```mojo
def length(self) -> Float64
```

The distance along the curve from `start` to `end`.

Gauss–Legendre quadrature (8 points on each of 16 equal steps in
`t`) of the curve's speed: accurate to far below a pixel for any
curve that fits on a screen, but an approximation, not exact.

### `at_distance`

```mojo
def at_distance(self, distance: Number) -> Point
```

The point `distance` along the curve from `start`, clamped to the curve's ends.

Unlike `at`, equal steps in `distance` are equal steps along the
curve, so this is what moves something along it at a steady speed.
Each call inverts `length` numerically; sample once per frame per
entity, not in a tight loop.

### `center`

```mojo
def center(self) -> Point
```

Its anchor, the point `move_to` places: the centroid of the curve as a thin wire, each stretch weighed by its length, so it lies within the curve's bend rather than out among its controls.

It is worked out with the same quadrature as `length`, at fixed
steps in `t`, so turning or scaling the curve turns or scales it
exactly, to rounding: the curve turns in place about it. A curve of
no length gives the mean of its four points.

### `move_by`

```mojo
def move_by(self, delta: Vector) -> Self
```

It moved by `delta`; this one is unchanged.

### `rotate`

```mojo
def rotate(self, angle: Number, *, about: Point) -> Self
```

It turned by `angle` radians, counter-clockwise, about `about`; this one is unchanged. All four points turn, so the curve turns with them.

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
