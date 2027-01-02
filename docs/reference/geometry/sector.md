# Sector

```mojo
struct Sector
```

A sector, a slice of pie: the region between two radii of the circle around `position` with radius `radius`, from `start_angle` round by `sweep_angle`. `end_angle`, `center`, `area`, `arc`, `bounds`, `closest_point`, `contains`, `move_to`, `move_by`, `rotate`, `scale`, `with`.

The angles are an `Arc`'s: radians, counter-clockwise from the +x axis,
and a signed sweep, so a negative one runs clockwise and a full turn or
more is the whole circle. The fields keep what was given.

`center()` is `position`, the tip of the slice, as for `Circle`: not the
centroid. `contains` treats the boundary as inside, within the slack
`Arc.intersects` allows, so points found on the sector's own arc count;
`closest_point` returns the query point itself when it is inside. A sweep wider than a
half turn is not convex. A zero `radius` collapses the sector to its tip,
and a zero sweep to the one radius at `start_angle`. A `radius` below 0
counts as 0.

`corner_radius` rounds the tip and both ends of the arc, as
`canvas.sector` draws them, and every test here sees the rounded shape.
An end rounds against the arc, tangent to it from inside. Each corner is
clamped to half of what lies beside it, as a polygon's is; past a half
turn the tip is concave and its rounding fills the notch. A whole disc
has no corners. The tests use the rounded outline with each curve
flattened, so a point within about 0.1% of the radii of the boundary
may fall either way.

Implements `Copyable`, `Deinitable`, `Equatable`, `Geometry`, `ImplicitlyCopyable`, `Movable`, `Region`, `Writable`.

## Fields

- `position: Point`
- `radius: Float64`
- `start_angle: Float64`
- `sweep_angle: Float64`
- `corner_radius: Float64`: How far each corner is rounded; 0 is sharp.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    position: Point,
    radius: Number,
    start_angle: Number,
    sweep_angle: Number,
    *,
    corner_radius: OptionalNumber = 0,
)
```

## Methods

### `end_angle`

```mojo
def end_angle(self) -> Float64
```

`start_angle + sweep_angle`: where the sector ends, as an angle.

### `center`

```mojo
def center(self) -> Point
```

Its circle's centre, the tip it sweeps round: `position`.

### `area`

```mojo
def area(self) -> Float64
```

How much room it covers, its rounded corners taken into account.

### `arc`

```mojo
def arc(self) -> Arc
```

The curved edge of the sector, running the same way round.

### `bounds`

```mojo
def bounds(self) -> Rectangle
```

The tightest axis-aligned rectangle around the sector: its arc's, widened to take in the tip.

### `closest_point`

```mojo
def closest_point(self, p: Point) -> Point
```

Its point nearest `p`: `p` itself when inside, otherwise the nearest point on its edge.

### `contains`

```mojo
def contains(self, p: Point) -> Bool
```

Whether `p` is inside, its boundary included.

```mojo
def contains(self, r: Rectangle) -> Bool
def contains(self, t: Triangle) -> Bool
def contains(self, c: Circle) -> Bool
def contains(self, other: Self) -> Bool
def contains(self, l: Line) -> Bool
def contains(self, p: Polygon) -> Bool
```

Whether the whole of the other shape, or the line, lies inside, its boundary included. Rounded corners count, on both.

```mojo
def contains(self, p: Shape) -> Bool
```

Whether the whole of the other shape, or the line, lies inside, its boundary included. Rounded corners count, on both. A `Shape` is decided within the flattening of its curves.

```mojo
def contains(self, e: Ellipse) -> Bool
def contains(self, c: Capsule) -> Bool
```

Whether the whole of the other shape, or the line, lies inside, its boundary included. Rounded corners count, on both.

### `with`

```mojo
def with(
    self,
    *,
    position: Optional[Point] = None,
    radius: OptionalNumber = None,
    start_angle: OptionalNumber = None,
    sweep_angle: OptionalNumber = None,
    corner_radius: OptionalNumber = None,
) -> Self
```

A copy with the parts named changed. A part left out keeps its value: `slice.with(sweep_angle=PI)`.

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

It turned by `angle` radians, counter-clockwise, about `about`; this one is unchanged. It keeps its kind, its tip turning about `about` and `angle` added to its `start_angle`.

### `scale`

```mojo
def scale(self, factor: Number, *, about: Point) -> Self
```

It scaled evenly by `factor` about `about`: its radius and corner radius, and its distance from `about`. A factor below 0 scales as 0, collapsing it onto `about`; this one is unchanged.

### `distance`

```mojo
def distance(self, p: Point) -> Float64
```

How far `p` is from it: from its `closest_point`, so 0 inside a `Region`. Infinite from one with no points, such as an empty `Shape`.

```mojo
# In `update`, with a `door: Rectangle` and a `player: Point` field:
var is_near = self.door.distance(self.player) < 200
```

### `intersects`

```mojo
def intersects[G: Geometry](self, other: G) -> Bool
```

Whether this and `other`, any shape or curve, share any point: a shape's inside and its boundary both count, so touching is enough, but a `Shape`'s hole is outside it. Symmetric: `other.intersects(self)` gives the same answer.

```mojo
def intersects(self, p: Point) -> Bool
```

Whether `p` is one of its points: on a curve, or inside a `Region`, its boundary included.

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

### `merge`

```mojo
def merge[S: Region](self, other: S) -> Shape
```

A new shape covering both this and `other`, any shape: every point inside either is inside it, and where they overlap they become one, with no seam between them. Shapes that don't touch stay apart, as separate outlines of the one shape. Neither shape is changed.

```mojo
var keyhole = Circle((0, 40), 40).merge(
    Triangle((0, 40), (-40, -60), (40, -60))
)
```

The result keeps the curves: each curved edge is the part of the
curve it came from. A corner where two edges cross is found on the
curves flattened, as a `Shape`'s tests follow them, so it lies
within a ten-thousandth of the curve's own size of the crossing.

### `xor`

```mojo
def xor[S: Region](self, other: S) -> Shape
```

A new shape of the parts that only one of this and `other`, any shape, covers: a point is inside when it is inside one of them but not both. The name is short for "exclusive or". Two overlapping circles become two crescents, and where one shape lies inside the other, the result is a ring with a hole the shape of the inner one. Neither shape is changed.

```mojo
var crescents = Circle((-30, 0), 60).xor(Circle((30, 0), 60))
```

The result keeps the curves: each curved edge is the part of the
curve it came from. A corner where two edges cross is found on the
curves flattened, as a `Shape`'s tests follow them, so it lies
within a ten-thousandth of the curve's own size of the crossing.

### `subtract`

```mojo
def subtract[S: Region](self, other: S) -> Shape
```

A new shape of the part of this one outside `other`, any shape: `other` cut out of it. Where `other` lies wholly inside, it leaves a hole; where it covers this one, nothing is left. Neither shape is changed.

```mojo
var moon = Circle((0, 0), 100).subtract(Circle((40, 20), 90))
```

The result keeps the curves: each curved edge is the part of the
curve it came from. A corner where two edges cross is found on the
curves flattened, as a `Shape`'s tests follow them, so it lies
within a ten-thousandth of the curve's own size of the crossing.

### `clip`

```mojo
def clip[S: Region](self, other: S) -> Shape
```

A new shape of the part of this one inside `other`, any shape: what they share, which is what `canvas.clip(other)` would let through of this one when drawn. Shapes that don't overlap leave nothing. Neither shape is changed.

```mojo
var seen = Circle((-60, 0), 100).clip(Circle((60, 0), 100))
```

To keep the part outside `other` instead, as `canvas.clip` does
with `invert`, use `subtract`.

The result keeps the curves: each curved edge is the part of the
curve it came from. A corner where two edges cross is found on the
curves flattened, as a `Shape`'s tests follow them, so it lies
within a ten-thousandth of the curve's own size of the crossing.

### `cut`

```mojo
def cut[C: Curve](self, curve: C) -> Tuple[Shape, Shape]
```

Two new shapes, this one cut in two along `curve`, any curve, a `Path` included: the part on the curve's left and the part on its right, as you travel from its start to its end. The cut edges follow the curve, so a cut along an arc leaves arcs. Neither the shape nor the curve is changed.

```mojo
var halves = Circle((0, 0), 50).cut(Line((-80, -20), (80, 20)))
var top = halves[0].move_by(Vector(0, 4))
var bottom = halves[1].move_by(Vector(0, -4))
```

Where the curve crosses the shape more than once, each side may
come apart into several pieces, which stay outlines of the one
shape: a wave across a rectangle leaves pieces on both sides. The
curve cuts only as far as it reaches: a piece it doesn't cut off,
because the curve misses it or ends inside it, goes whole to the
side of the curve its centre is on, leaving the other shape empty
if nothing else is cut. A hole the curve misses stays in its piece.

The result keeps the curves: each curved edge is the part of the
curve it came from. A corner where the curve crosses an edge is
found on both flattened, as a `Shape`'s tests follow them, so it
lies within a ten-thousandth of the curve's own size of the
crossing.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
