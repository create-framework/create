# Rectangle

```mojo
struct Rectangle
```

A rectangle, upright unless turned by `rotation`: `center`, `area`, `bounds`, `left`/`right`/`bottom`/`top`, `closest_point`, `contains`, `move_to`, `move_by`, `rotate`, `scale`, `with`.

Locations are `Point` and displacements `Vector`, throughout this
module; extents are plain scalars, like `Circle`'s radius. Width and
height are two independent lengths rather than a coordinate pair, so
they are not grouped: read them as `width`/`height` and pair them however
the caller needs.

`position` is the centre, not a corner: consistent with every shape in
this module and with `canvas.rectangle`. Give `anchor=` to place it by
another point, such as a corner or an edge's midpoint. `width`/`height`
are the full width and height, so `left()`/`right()`/`bottom()`/`top()` are
`+-width/2`/`+-height/2` from the centre. Coordinates follow world space: y
grows upward, so `top()` is `position.y + height/2` and `bottom()` is
`position.y - height/2`.

`contains` and `closest_point` treat the boundary as inside: a point
exactly on an edge is contained, and `closest_point` returns it
unchanged. A zero `width`/`height` collapses the rectangle to a segment or a
point; `contains`/`intersects` remain exact for it rather than reporting
a false containment or overlap. A `width` or `height` below 0
counts as 0.

`corner_radius` rounds all four corners, as `canvas.rectangle` draws
them, and every test here sees the rounded shape: a point in a sharp
corner's cut-away is outside. It is clamped to half the shorter side.
`left()`/`right()`/`bottom()`/`top()` stay the bounding box's.

`rotation` turns the rectangle about `position`, in radians
counter-clockwise (y is up), as `canvas.rotate(...)` turns
what it draws; `width` and `height` stay its own width and height. Every
test sees the turned shape, exactly, and `left()`/`right()`/`bottom()`/
`top()` and `bounds()` are its upright bounding box's. Drawn, it is the
upright rectangle turned, so a gradient fill, the rounding, and the
stroke turn with it, while a shadow's offset stays screen-fixed unless
`shadow_follows_transform` is set, as for any turned shape.

Implements `Copyable`, `Deinitable`, `Equatable`, `Geometry`, `ImplicitlyCopyable`, `Movable`, `Region`, `Writable`.

## Fields

- `position: Point`
- `width: Float64`
- `height: Float64`
- `corner_radius: Float64`: How far each corner is rounded, in the units of `width`/`height`; 0 is sharp.
- `rotation: Float64`: How far the rectangle is turned about `position`, in radians counter-clockwise; 0 is upright.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    position: Point,
    width: Number,
    height: Number,
    *,
    anchor: Align = Align.CENTER,
    corner_radius: OptionalNumber = 0,
    rotation: OptionalNumber = 0,
)
```

The `width` by `height` rectangle with its `anchor` point at `position`: its centre by default, so `Rectangle((0, 0), 80, 20, anchor=Align.LEFT)` has its left edge's midpoint at the origin and reaches to x = 80. A turned rectangle turns about that point, which stays at `position`. The rectangle keeps its centre as `position`, whichever point placed it.

### `from_corners`

```mojo
@staticmethod
def from_corners(a: Point, b: Point) -> Self
```

The upright rectangle with `a` and `b` at opposite corners, in either order: `Rectangle.from_corners((0, 0), (80, 20))` spans x from 0 to 80 and y from 0 to 20, as `from_corners((80, 20), (0, 0))` does.

## Methods

### `center`

```mojo
def center(self) -> Point
```

Its centre: `position`.

### `area`

```mojo
def area(self) -> Float64
```

How much room it covers: its width times its height, less what its rounded corners cut off.

### `bounds`

```mojo
def bounds(self) -> Self
```

The tightest axis-aligned rectangle around this one: upright, itself, sharp, since rounding never pulls in an edge's middle; turned, as far as its rounded corners reach along each axis.

### `closest_point`

```mojo
def closest_point(self, p: Point) -> Point
```

Its point nearest `p`: `p` itself when inside, otherwise the nearest point on its edge.

### `left`

```mojo
def left(self) -> Float64
```

The x of its left edge; for a rotated rectangle, of `bounds()`, the upright rectangle round it.

### `right`

```mojo
def right(self) -> Float64
```

The x of its right edge; for a rotated rectangle, of `bounds()`, the upright rectangle round it.

### `bottom`

```mojo
def bottom(self) -> Float64
```

The y of its bottom edge; for a rotated rectangle, of `bounds()`, the upright rectangle round it.

### `top`

```mojo
def top(self) -> Float64
```

The y of its top edge; for a rotated rectangle, of `bounds()`, the upright rectangle round it.

### `anchor`

```mojo
def anchor(self, align: Align) -> Point
```

One of its nine points, by the name `anchor=` takes when building it: a corner, the midpoint of an edge, or the centre. A turned rectangle's points turn with it, so `TOP_LEFT` is the corner that was top left before it turned. A rounded corner's is where the sharp corner would be.

```mojo
# In `update`, with a `card: Rectangle` field: a badge on its corner.
canvas.circle(self.card.anchor(Align.TOP_RIGHT), 8)
```

### `corners`

```mojo
def corners(self) -> List[Point]
```

Its four corners, counter-clockwise from the bottom left one, as it was before it turned: `Polygon(rect.corners())` is the same sharp rectangle. A rounded corner's is where the sharp corner would be.

### `contains`

```mojo
def contains(self, p: Point) -> Bool
```

Whether `p` is inside, its boundary included.

```mojo
def contains[G: Geometry](self, other: G) -> Bool
```

Whether the whole of `other`, any shape or curve, lies inside, its boundary included. Rounded corners count, on both. A curve (an `Arc`, `Bezier`, or `Spline`) is followed as `intersects` follows it, every segment of it flattened to within 1e-4 of its size, so a curve grazing the edge from inside is decided only that closely.

```mojo
def contains(self, s: Sector) -> Bool
def contains(self, p: Polygon) -> Bool
```

Whether the whole of the other shape, or the line, lies inside, its boundary included. Rounded corners count, on both.

```mojo
def contains(self, p: Shape) -> Bool
```

Whether the whole of the other shape, or the line, lies inside, its boundary included. Rounded corners count, on both. A `Shape` is decided within the flattening of its curves.

```mojo
def contains(self, e: Ellipse) -> Bool
```

Whether the whole of the other shape, or the line, lies inside, its boundary included. Rounded corners count, on both.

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

It turned by `angle` radians, counter-clockwise, about `about`; this one is unchanged. It keeps its kind, adding `angle` to its `rotation`.

### `scale`

```mojo
def scale(self, factor: Number, *, about: Point) -> Self
```

It scaled evenly by `factor` about `about`: its width, height, and corner radius, and its distance from `about`. A factor below 0 scales as 0, collapsing it onto `about`; this one is unchanged.

### `with`

```mojo
def with(
    self,
    *,
    position: Optional[Point] = None,
    width: OptionalNumber = None,
    height: OptionalNumber = None,
    anchor: Align = Align.CENTER,
    corner_radius: OptionalNumber = None,
    rotation: OptionalNumber = None,
) -> Self
```

A copy with the parts named changed. A part left out keeps its value.

`anchor` says which of its points stays in place as it changes size or
turns, its centre by default, and which one goes to `position` when
that is given, as in building a rectangle.

```mojo
# In `update`, with a `bar: Rectangle` and a `health` field, from 0 to 1:
# a health bar that shrinks towards its left end.
canvas.draw(
    self.bar.with(
        width=self.bar.width * self.health, anchor=Align.LEFT
    )
)
```

### `inset`

```mojo
def inset(self, amount: Number) -> Self
```

The rectangle with each side moved in by `amount`, about the same centre: 10 narrower and 10 lower for an `amount` of 5. A negative `amount` moves the sides out instead. The width and height stop at 0, and the corner radius and rotation are kept.

```mojo
# In `update`: a frame drawn 8 units inside the screen's edges.
canvas.draw(canvas.bounds().inset(8))
```

### `rows`

```mojo
def rows(self, count: Int, *, gap: Number = 0) -> List[Self]
```

The rectangle cut into `count` rows of equal height, the top one first, with `gap` between each row and the next.

```mojo
# In `update`: three bars stacked down the middle of the screen.
for bar in Rectangle((0, 0), 300, 200).rows(3, gap=10):
    canvas.draw(bar)
```

```mojo
def rows(self, *, weights: List[Float64], gap: Number = 0) -> List[Self]
```

The rectangle cut into one row for each weight, the top one first, with `gap` between each row and the next. The rows share the height left after the gaps in proportion to their weights, so `weights=[1, 3]` gives the top row a quarter of it and the bottom one three quarters.

### `columns`

```mojo
def columns(self, count: Int, *, gap: Number = 0) -> List[Self]
```

The rectangle cut into `count` columns of equal width, the left one first, with `gap` between each column and the next.

```mojo
# In `update`: four boxes side by side, 8 units apart.
for cell in Rectangle((0, 0), 400, 60).columns(4, gap=8):
    canvas.draw(cell)
```

```mojo
def columns(self, *, weights: List[Float64], gap: Number = 0) -> List[Self]
```

The rectangle cut into one column for each weight, the left one first, with `gap` between each column and the next. The columns share the width left after the gaps in proportion to their weights, so `weights=[1, 3]` gives the left column a quarter of it and the right one three quarters.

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
