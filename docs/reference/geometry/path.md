# Path

```mojo
struct Path
```

An open line of straight lines and curves, one after another: a wave, a signature, a road on a map. `line_to`, `quadratic_to`, `bezier_to`, `arc_to`, `lines_to`, `beziers_to`, `close`, `at`, `tangent`, `length`, `at_distance`, `bounds`, `to_points`, `to_beziers`, `closest_point`, `intersects`, `center`, `move_to`, `move_by`, `rotate`, `scale`.

A path is built a piece at a time from its start, each call returning a
new path with the piece added, so the calls chain:

```mojo
var hook = (
    Path((-50, 0))  # begun at a point
    .line_to((50, 0))
    .bezier_to((80, 0), (80, 60), (50, 60))
)
```

It is a `Curve`, traced from its start to its end, so it is stroked and
never filled: the stroke's join where one piece meets the next, and its
cap at both ends. `close()` gives the `Shape` it outlines, closed by a
straight edge from its end back to its start, to fill.

`t` runs from 0 at the start to 1 at the end, each piece taking an equal
share whatever its length, as a `Spline`'s stretches do, so equal steps
in `t` are not equal distances; `at_distance` is. A path with no pieces
is its one point: `at` and `at_distance` give it, and `length` is 0.

Each call copies the path, so building one of many pieces a piece at a
time costs more the longer it gets: add a list of them at once with
`lines_to` or `beziers_to` instead.

Implements `Copyable`, `Curve`, `Deinitable`, `Equatable`, `Geometry`, `Movable`, `Writable`.

## Constructors

```mojo
@staticmethod
def __init__(out self, start: Point, *points: Point)
```

A path begun at `start`, with a straight line to each of `points` in turn, such as `Path((0, 0), (50, 0), (50, 80))`. Given `start` alone, it has no pieces yet, for the calls after it to add to.

```mojo
@staticmethod
def __init__(out self, points: List[Point])
```

A path of straight lines through a list of `points`, in order, such as one built at run time. One of no points is a path of one point, the origin, as a `Spline` of none is.

```mojo
@staticmethod
def __init__[C: Curve](out self, curve: C)
```

`curve`, any curve, as a path: a `Line` as one straight piece, and an `Arc`, `Bezier`, or `Spline` as the Béziers its `to_beziers` gives. A curve with none, such as an empty `Spline`, is a path of its one point, and an `Arc` with a negative radius, which draws nothing, the path of its centre.

## Methods

### `line_to`

```mojo
def line_to(self, end: Point) -> Self
```

It with a straight line from its end to `end`; this one is unchanged.

### `quadratic_to`

```mojo
def quadratic_to(self, control: Point, end: Point) -> Self
```

It with a quadratic Bézier from its end to `end`, pulled towards `control`; this one is unchanged. Kept as the cubic Bézier that traces the same curve.

### `bezier_to`

```mojo
def bezier_to(self, control1: Point, control2: Point, end: Point) -> Self
```

It with a cubic Bézier from its end to `end`, shaped by `control1` and `control2` as a `Bezier` is; this one is unchanged.

### `arc_to`

```mojo
def arc_to(self, center: Point, sweep_angle: Number) -> Self
```

It with an arc from its end round the circle about `center` through it, by `sweep_angle` radians: counter-clockwise if positive, clockwise if negative. A sweep of more than a whole turn either way is a whole turn, as for an `Arc`. This one is unchanged. Kept as the Béziers `Arc.to_beziers` makes; an end at `center`, or a sweep of 0, adds nothing.

### `lines_to`

```mojo
def lines_to(self, points: List[Point]) -> Self
```

It with a straight line to each of `points` in turn, from its end; this one is unchanged. One call for many lines, so a long path isn't copied once for each.

### `beziers_to`

```mojo
def beziers_to(self, beziers: List[Bezier]) -> Self
```

It with each of `beziers` in turn, from its end; this one is unchanged. Where one doesn't start where the path ends, a straight line joins them. One call for many curves, such as `spline.to_beziers()`, so a long path isn't copied once for each.

### `close`

```mojo
def close(self) -> Shape
```

The `Shape` it outlines: the path closed by a straight edge from its end back to its start, filled by `FillRule.EVEN_ODD`. The same as `Shape(path)`.

### `to_beziers`

```mojo
def to_beziers(self) -> List[Bezier]
```

Its pieces as cubic Béziers, each ending where the next starts: a straight one with its controls at its thirds, so it traces the line at an even speed, as `Line.to_beziers` does.

### `at`

```mojo
def at(self, t: Number) -> Point
```

The point at parameter `t`, clamped to 0..1: a path has no natural continuation past its ends.

### `tangent`

```mojo
def tangent(self, t: Number) -> Vector
```

The derivative with respect to `t` at `t`, clamped to 0..1: the direction of travel, with a magnitude that is the speed `t` moves at. A joint belongs to the piece that starts there. Zero for a path with no pieces.

### `length`

```mojo
def length(self) -> Float64
```

The distance along it from its start to its end, as each piece's `Bezier.length` summed.

### `at_distance`

```mojo
def at_distance(self, distance: Number) -> Point
```

The point `distance` along it from its start, clamped to its ends. Equal steps in `distance` are equal steps along it. Measures every piece per call; sample once per frame per entity, not in a tight loop.

### `bounds`

```mojo
def bounds(self) -> Rectangle
```

The tightest axis-aligned rectangle around it, exactly: around its curves, not their control points. A rectangle of no size at its one point for a path with no pieces.

### `to_points`

```mojo
def to_points(self, *, tolerance: Number) -> List[Point]
```

Points along it, from its start to its end inclusive, straying from it by at most `tolerance` between them: a straight piece adds its end alone. A path with no pieces gives its one point.

### `closest_point`

```mojo
def closest_point(self, p: Point) -> Point
```

The point on it nearest `p`: the nearest of each piece's. A path with no pieces gives its one point.

### `center`

```mojo
def center(self) -> Point
```

Its anchor, the point `move_to` places: the centroid of the path as a thin wire, each piece weighed by its length, as `Bezier.center` describes, so turning or scaling it turns or scales it exactly, to rounding. A path of no length gives its start.

### `intersects`

```mojo
def intersects(self, p: Point) -> Bool
```

Whether `p` lies on it.

```mojo
def intersects(self, l: Line) -> Bool
def intersects(self, a: Arc) -> Bool
def intersects(self, b: Bezier) -> Bool
def intersects(self, s: Spline) -> Bool
def intersects(self, c: Circle) -> Bool
def intersects(self, c: Capsule) -> Bool
def intersects(self, e: Ellipse) -> Bool
def intersects(self, r: Rectangle) -> Bool
def intersects(self, t: Triangle) -> Bool
def intersects(self, s: Sector) -> Bool
def intersects(self, p: Polygon) -> Bool
def intersects(self, s: Shape) -> Bool
def intersects(self, other: Self) -> Bool
```

Whether it crosses or touches the other curve or shape: shares a point with it, a shape's inside included.

### `move_by`

```mojo
def move_by(self, delta: Vector) -> Self
```

It moved by `delta`; this one is unchanged.

### `rotate`

```mojo
def rotate(self, angle: Number, *, about: Point) -> Self
```

It turned by `angle` radians, counter-clockwise, about `about`; this one is unchanged.

### `scale`

```mojo
def scale(self, factor: Number, *, about: Point) -> Self
```

It scaled evenly by `factor` about `about`: its pieces, and their distance from `about`. A factor below 0 scales as 0, collapsing it onto `about`; this one is unchanged.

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
