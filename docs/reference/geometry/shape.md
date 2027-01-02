# Shape

```mojo
struct Shape
```

The free-form shape, whose outlines mix straight lines and curves, and may have holes: a letter, a keyhole, a ring with a cut-out. `add`, `with`, `outlines`, `pieces`, `is_empty`, `merge`, `xor`, `subtract`, `clip`, `cut`, `area`, `bounds`, `center`, `closest_point`, `contains`, `intersects`, `move_to`, `move_by`, `rotate`, `scale`.

An outline is built as a `Path` and closed into a shape, and more
outlines are added to it, so the calls chain:

```mojo
var tab = (
    Path((-50, 0))  # an outline begun at a point
    .line_to((50, 0))
    .line_to((50, 40))
    .bezier_to((50, 90), (-50, 90), (-50, 40))
    .close()
)
var ring = Shape(Circle((0, 0), 80)).add(Circle((0, 0), 40))
```

It holds any number of outlines. **Every outline is closed**: a
straight edge runs from its last point back to its first, as a
`Polygon`'s does. Where outlines overlap or cross, its `fill_rule()`
decides what is inside: under `FillRule.EVEN_ODD`, the default, an
outline inside another is a hole.

`Shape(geometry)` makes one of any shape or curve, a `Path` included,
and `add` adds one to it, so shapes combine into one: a circle with a
square added inside it is a ring with a square hole.

It is a `Region`. Its tests (`contains`, `closest_point`, `area`,
`center`, `intersects`) follow each curve flattened to within 1e-4 of its
own size, as `Polygon.contains` follows a curve, so a point grazing a
curved edge is decided only that closely. `bounds` is exact.

Implements `Copyable`, `Deinitable`, `Equatable`, `Geometry`, `Movable`, `Region`, `Writable`.

## Constructors

```mojo
@staticmethod
def __init__(out self, *, fill_rule: FillRule = FillRule.EVEN_ODD)
```

An empty shape, with no outlines: it holds no points.

```mojo
@staticmethod
def __init__[G: Geometry](
    out self,
    shape: G,
    *,
    fill_rule: FillRule = FillRule.EVEN_ODD,
)
```

`shape`, any shape or curve, as a shape: a shape's outline exactly, rounded corners as arcs and an ellipse as four Béziers, and a curve, a `Path` included, as one outline closed back to its start by a straight edge. Another `Shape` keeps its outlines, but takes `fill_rule`.

`fill_rule` is `FillRule.EVEN_ODD` by default, as for every shape, so
a shape added to it later makes a hole. A `Polygon` that crosses
itself, such as a five-pointed star drawn as one outline, then has a
hole where it crosses: pass `fill_rule=FillRule.NONZERO` to keep it
solid, as the polygon is.

## Methods

### `add`

```mojo
def add[G: Geometry](self, other: G) -> Self
```

It with `other`, any shape or curve, a `Path` included, added after its own outlines, converted as `Shape(other)` converts it, under this shape's own fill rule; this one is unchanged. An outline added inside one of this shape's is a hole under `FillRule.EVEN_ODD`.

### `with`

```mojo
def with(self, *, fill_rule: Optional[FillRule] = None) -> Self
```

A copy with `fill_rule` changed; left out, it keeps its own.

### `fill_rule`

```mojo
def fill_rule(self) -> FillRule
```

What the outlines enclose where they overlap: `FillRule.EVEN_ODD` or `FillRule.NONZERO`. Change it with `with(fill_rule=)`.

### `is_empty`

```mojo
def is_empty(self) -> Bool
```

Whether it has no outlines, as the part of a `cut` with nothing in it, or a `clip` of two shapes that don't overlap, has none.

### `outlines`

```mojo
def outlines(self) -> List[Path]
```

Its outlines, in the order they were added, each as the `Path` it was built as. The straight edge closing each one from its end back to its start is left out. `Path.to_beziers` gives the lines and curves an outline is made of, and adding every outline to an empty shape with the same `fill_rule` builds this shape again.

### `pieces`

```mojo
def pieces(self) -> List[Self]
```

Its separate pieces, each a shape of its own with the holes in it: the parts that can't be reached from each other without leaving the shape. Pieces that only touch at a corner are separate. What covers no room, such as an outline that runs along a line and back, is left out.

```mojo
# In `update`, with a `plank: Shape` and a `saw: Path` field: the parts
# above the cut, each able to fall on its own.
for part in self.plank.cut(self.saw)[0].pieces():
    canvas.draw(part)
```

Together they cover what this shape does, by its fill rule, so where
its outlines cross or overlap, the pieces' run round the whole. A corner
where two edges cross is found as `merge` finds it.

### `area`

```mojo
def area(self) -> Float64
```

How much room it encloses, holes taken out, by its fill rule; within the flattening of its curves.

### `bounds`

```mojo
def bounds(self) -> Rectangle
```

The tightest axis-aligned rectangle around its outlines, exactly: around the curves, not their control points. A zero-size one at the origin for no outlines.

### `center`

```mojo
def center(self) -> Point
```

The centroid of the area it encloses, holes taken out; with no area, the mean of its flattened points (the origin for none).

### `closest_point`

```mojo
def closest_point(self, p: Point) -> Point
```

`p` itself when inside, else the nearest point on an outline. A shape with no outlines has no points, and returns `p`.

### `distance`

```mojo
def distance(self, p: Point) -> Float64
```

How far `p` is from it: 0 inside. Infinite from a shape with no outlines, which has no points.

### `contains`

```mojo
def contains(self, p: Point) -> Bool
```

Whether `p` is inside, by the shape's fill rule, its outlines included.

```mojo
def contains(self, l: Line) -> Bool
def contains(self, r: Rectangle) -> Bool
def contains(self, t: Triangle) -> Bool
def contains(self, c: Circle) -> Bool
def contains(self, s: Sector) -> Bool
def contains(self, other: Polygon) -> Bool
def contains(self, e: Ellipse) -> Bool
def contains(self, c: Capsule) -> Bool
def contains(self, other: Self) -> Bool
```

Whether the whole of the other shape, or the line, lies inside, its boundary included, within the flattening of the shape's curves. Rounded corners count.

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

It scaled evenly by `factor` about `about`: its outlines, and their distance from `about`. A factor below 0 scales as 0, collapsing it onto `about`; this one is unchanged.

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

### `move_to`

```mojo
def move_to(self, position: Point) -> Self
```

It moved so its `center()` is at `position`; this one is unchanged.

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
