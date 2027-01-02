# Spline

```mojo
struct Spline
```

A smooth curve through every one of `points`, in order: `at`, `tangent`, `length`, `at_distance`, `bounds`, `to_points`, `to_beziers`, `closest_point`, `intersects`, `center`, `move_to`, `move_by`, `rotate`, `scale`.

It is a Catmull-Rom spline: each stretch between two neighbouring points
is a cubic whose direction at each point is set by that point's
neighbours, so the curve turns smoothly through every point without the
off-curve controls a `Bezier` needs. The first and last points have one
neighbour each; the curve leaves and arrives there heading along the
missing neighbour's mirror image. With `closed`, the curve runs on from
the last point back to the first and the ends have neighbours like any
other point.

`alpha` sets how the spacing of the points shapes the curve: 0 is
*uniform*, which can loop or cusp where points bunch up; 0.5,
*centripetal*, the default, never does within a stretch; 1 is *chordal*,
which hugs the points more loosely still. Between 0 and 1 is useful.

`t` runs from 0 at the first point to 1 at the last (back at the first
when closed), each stretch taking an equal share whatever its length, so
equal steps in `t` are not equal distances; `at_distance` is.

Fewer than two distinct points make no curve: then `at` and
`at_distance` give the one point (the origin if there is none), `length`
is 0 and `to_points` gives no points.

Like `Bezier`, a spline has no interior and is not a `Region`.

Implements `Copyable`, `Curve`, `Deinitable`, `Equatable`, `Geometry`, `Movable`, `Writable`.

## Fields

- `points: List[Point]`
- `alpha: Float64`
- `closed: Bool`

## Constructors

```mojo
@staticmethod
def __init__(out self, *points: Point, *, alpha: Number = 0.5, closed: Bool = False)
```

The curve through `points`, in order, such as `Spline((0, 0), (50, 80), (100, 0))`.

```mojo
@staticmethod
def __init__(
    out self,
    var points: List[Point],
    *,
    alpha: Number = 0.5,
    closed: Bool = False,
)
```

The curve through a list of `points`, in order, such as one built at run time.

## Methods

### `to_beziers`

```mojo
def to_beziers(self) -> List[Bezier]
```

The spline as cubic Béziers, one per stretch between neighbouring points, each ending where the next starts. Exact, not an approximation: every stretch is a cubic, and any cubic is a Bézier.

An open spline of n points gives n - 1 curves; a closed one gives n,
the last ending at the first point. A point repeating the one before
it is skipped, as is a closed spline's last point repeating its
first; fewer than two distinct points give no curves.

### `at`

```mojo
def at(self, t: Number) -> Point
```

The point at parameter `t`, clamped to 0..1: a spline has no natural continuation past its ends.

### `tangent`

```mojo
def tangent(self, t: Number) -> Vector
```

The derivative with respect to `t` at `t`, clamped to 0..1: the direction of travel, with a magnitude that is the speed `t` moves at. A joint belongs to the stretch that starts there. Zero when there is no curve.

### `center`

```mojo
def center(self) -> Point
```

Its anchor, the point `move_to` places: the centroid of the curve as a thin wire, each stretch weighed by its length, as `Bezier.center` describes, so turning or scaling the spline turns or scales it exactly, to rounding. A spline of no length gives the mean of its points, and one with no points the origin.

### `length`

```mojo
def length(self) -> Float64
```

The distance along the curve from the first point to the last, as each stretch's `Bezier.length` summed.

### `at_distance`

```mojo
def at_distance(self, distance: Number) -> Point
```

The point `distance` along the curve from the first point, clamped to the curve's ends. Equal steps in `distance` are equal steps along the curve. Measures every stretch per call; sample once per frame per entity, not in a tight loop.

### `bounds`

```mojo
def bounds(self) -> Rectangle
```

The tightest axis-aligned rectangle around the curve. A spline with no curve gives a rectangle of no size at its one point.

### `to_points`

```mojo
def to_points(self, *, tolerance: Number) -> List[Point]
```

Points along the curve, from the first point to the last inclusive, straying from it by at most `tolerance` between them: each stretch's `Bezier.to_points`, joined without repeating the point where one stretch meets the next.

### `closest_point`

```mojo
def closest_point(self, p: Point) -> Point
```

The point on the curve nearest `p`: the nearest of each stretch's `Bezier.closest_point`. A spline with no curve gives its one point.

### `intersects`

```mojo
def intersects(self, p: Point) -> Bool
```

Whether `p` lies on it.

```mojo
def intersects(self, l: Line) -> Bool
def intersects(self, a: Arc) -> Bool
def intersects(self, b: Bezier) -> Bool
def intersects(self, c: Circle) -> Bool
def intersects(self, c: Capsule) -> Bool
def intersects(self, e: Ellipse) -> Bool
def intersects(self, r: Rectangle) -> Bool
def intersects(self, t: Triangle) -> Bool
def intersects(self, s: Sector) -> Bool
def intersects(self, p: Polygon) -> Bool
def intersects(self, p: Shape) -> Bool
def intersects(self, p: Path) -> Bool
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

It turned by `angle` radians, counter-clockwise, about `about`; this one is unchanged. Every point turns, and the curve through them turns with them exactly: its shape depends only on the distances between them.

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
