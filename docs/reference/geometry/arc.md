# Arc

```mojo
struct Arc
```

A circular arc: part of the circle around `position` with `radius`, from `start_angle` round by `sweep_angle`. `end_angle`, `at`, `tangent`, `length`, `at_distance`, `split`, `bounds`, `to_points`, `to_beziers`, `closest_point`, `intersects`, `center`, `move_to`, `move_by`, `rotate`, `scale`.

Angles are radians, counted counter-clockwise from the +x axis: y is up,
so this is the direction `rotate` turns. The sweep is signed (positive
runs counter-clockwise, negative clockwise), so every arc has one
spelling and reversing one is negating its sweep. A sweep of a full turn
(`TAU`) or more is the whole circle. The fields keep what was given; the
methods read the sweep clamped to a turn.

Like `Line` and `Bezier`, an arc is a curve with no interior: there is
no `area` or `contains` for it. `position` is the circle's
centre, which the arc passes through only when `radius` is zero, and
`move_to` moves that centre. A zero `radius` or sweep collapses the arc to a
point, and a `radius` below 0 counts as 0.

Implements `Copyable`, `Curve`, `Deinitable`, `Equatable`, `Geometry`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Fields

- `position: Point`
- `radius: Float64`
- `start_angle: Float64`
- `sweep_angle: Float64`

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    position: Point,
    radius: Number,
    start_angle: Number,
    sweep_angle: Number,
)
```

## Methods

### `end_angle`

```mojo
def end_angle(self) -> Float64
```

`start_angle + sweep_angle`: where the arc ends, as an angle.

### `at`

```mojo
def at(self, t: Number) -> Point
```

The point at parameter `t`: 0 at the start, 1 at the end, and proportional to distance along the arc in between. Not clamped: outside 0..1 it carries on round the circle.

### `tangent`

```mojo
def tangent(self, t: Number) -> Vector
```

The derivative at `t`: the direction of travel, with a magnitude that is the arc's length (the speed per unit of `t`, the same everywhere). Zero for a collapsed arc.

### `length`

```mojo
def length(self) -> Float64
```

The distance along the arc from start to end. Exact.

### `at_distance`

```mojo
def at_distance(self, distance: Number) -> Point
```

The point `distance` along the arc from its start, clamped to the arc's ends. An arc has constant speed, so this is `at` with `t` scaled: exact, and as cheap as `at`.

### `split`

```mojo
def split(self, t: Number) -> Tuple[Self, Self]
```

The arc cut at `t` into two on the same circle, together tracing exactly the original: the first runs from the start to `at(t)`, the second from `at(t)` to the end. A sweep past a full turn is clamped to one first, as everywhere else.

### `bounds`

```mojo
def bounds(self) -> Rectangle
```

The tightest axis-aligned rectangle around the arc: its two ends, widened to each of the circle's four extremes the arc passes.

### `to_points`

```mojo
def to_points(self, *, tolerance: Number) -> List[Point]
```

Points along the arc, from start to end inclusive, such that the straight segments between them stray from the arc by at most `tolerance`.

The points are evenly spaced, as few as the tolerance allows, and
capped at 1024 segments. A collapsed arc still gives two points.

### `to_beziers`

```mojo
def to_beziers(self) -> List[Bezier]
```

The arc as cubic Béziers, each ending where the next starts, in pieces of at most 45°. An approximation (no cubic is exactly a circle), but within about 4e-6 of the radius. A full circle ends exactly where it starts. A collapsed arc gives no curves.

### `closest_point`

```mojo
def closest_point(self, p: Point) -> Point
```

The point on the arc nearest `p`: straight out from the centre when `p` lies within the sweep, otherwise the nearer end. From the centre itself every point is as near, and the start is returned.

### `intersects`

```mojo
def intersects(self, p: Point) -> Bool
```

Whether `p` lies on it.

```mojo
def intersects(self, l: Line) -> Bool
def intersects(self, other: Self) -> Bool
def intersects(self, c: Circle) -> Bool
def intersects(self, c: Capsule) -> Bool
def intersects(self, e: Ellipse) -> Bool
def intersects(self, r: Rectangle) -> Bool
def intersects(self, t: Triangle) -> Bool
def intersects(self, s: Sector) -> Bool
def intersects(self, p: Polygon) -> Bool
def intersects(self, p: Shape) -> Bool
def intersects(self, b: Bezier) -> Bool
def intersects(self, p: Path) -> Bool
def intersects(self, s: Spline) -> Bool
```

Whether it crosses or touches the other curve or shape: shares a point with it, a shape's inside included.

### `center`

```mojo
def center(self) -> Point
```

Its anchor, the point `move_to` places: `position`, the centre of its circle, as a `Sector`'s is.

### `move_to`

```mojo
def move_to(self, position: Point) -> Self
```

It moved so its `position` is at `position`; this one is unchanged.

### `move_by`

```mojo
def move_by(self, delta: Vector) -> Self
```

It moved by `delta`; this one is unchanged.

### `rotate`

```mojo
def rotate(self, angle: Number, *, about: Point) -> Self
```

It turned by `angle` radians, counter-clockwise, about `about`; this one is unchanged. It keeps its kind, the centre of its circle turning about `about` and `angle` added to its `start_angle`.

### `scale`

```mojo
def scale(self, factor: Number, *, about: Point) -> Self
```

It scaled evenly by `factor` about `about`: its radius, and its distance from `about`. A factor below 0 scales as 0, collapsing it onto `about`; this one is unchanged.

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

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
