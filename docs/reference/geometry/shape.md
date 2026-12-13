# Shape

```mojo
struct Shape
```

The free-form shape, whose outlines mix straight lines and curves, and may have holes: a letter, a keyhole, a ring with a cut-out. `begin_at`, `line_to`, `quadratic_to`, `bezier_to`, `arc_to`, `lines_to`, `beziers_to`, `add`, `with`, `area`, `bounds`, `center`, `closest_point`, `contains`, `overlaps`, `move_to`, `move_by`, `rotate`, `scale`.

A shape is built a piece at a time, each call returning a new shape with
the piece added, so the calls chain:

```mojo
var tab = (
    Shape((-50, 0))  # an outline begun at a point
    .line_to((50, 0))
    .line_to((50, 40))
    .bezier_to((50, 90), (-50, 90), (-50, 40))
)
```

It holds any number of outlines, each begun with `Shape(start)` or
`begin_at`. **Every outline is closed**: a straight edge runs from its
last point back to its first, as a `Polygon`'s does, so there is no
open outline. Where outlines overlap or cross, its `fill_rule` decides
what is inside: under `FillRule.EVEN_ODD`, the default, an outline
inside another is a hole.

`Shape(geometry)` makes one of any shape or curve, and `add` adds one
to it, so shapes combine into one: a circle with a square added inside
it is a ring with a square hole.

It is a `Region`. Its tests (`contains`, `closest_point`, `area`,
`center`, `overlaps`) follow each curve flattened to within 1e-4 of its
own size, as `Polygon.contains` follows a curve, so a point grazing a
curved edge is decided only that closely. `bounds` is exact.

Each call copies the shape, so building one of many pieces a piece at a
time costs more the longer it gets: add a list of them at once with
`lines_to` or `beziers_to` instead.

Implements `Copyable`, `Deinitable`, `Equatable`, `Geometry`, `Movable`, `Region`, `Writable`.

## Fields

- `fill_rule: FillRule`: What the outlines enclose where they overlap: `FillRule.EVEN_ODD` or `FillRule.NONZERO`.

## Constructors

```mojo
@staticmethod
def __init__(out self, *, fill_rule: FillRule = FillRule.EVEN_ODD)
```

An empty shape, with no outlines: it holds no points.

```mojo
@staticmethod
def __init__(out self, start: Point, *, fill_rule: FillRule = FillRule.EVEN_ODD)
```

A shape with one outline begun at `start`, for the calls after it to add to.

```mojo
@staticmethod
def __init__[G: Geometry](
    out self,
    shape: G,
    *,
    fill_rule: FillRule = FillRule.EVEN_ODD,
)
```

`shape`, any shape or curve, as a shape: a shape's outline exactly, rounded corners as arcs and an ellipse as four Béziers, and a curve as one outline closed back to its start by a straight edge. Another `Shape` keeps its outlines, but takes `fill_rule`.

`fill_rule` is `FillRule.EVEN_ODD` by default, as for every shape, so
a shape added to it later makes a hole. A `Polygon` that crosses
itself, such as a five-pointed star drawn as one outline, then has a
hole where it crosses: pass `fill_rule=FillRule.NONZERO` to keep it
solid, as the polygon is.

## Methods

### `begin_at`

```mojo
def begin_at(self, start: Point) -> Self
```

It with a new outline begun at `start`, for the calls after it to add to; this one is unchanged.

### `line_to`

```mojo
def line_to(self, end: Point) -> Self
```

It with a straight line from the current point to `end`; this one is unchanged. Stops the program on a shape with no outline.

### `quadratic_to`

```mojo
def quadratic_to(self, control: Point, end: Point) -> Self
```

It with a quadratic Bézier from the current point to `end`, pulled towards `control`; this one is unchanged. Kept as the cubic Bézier that traces the same curve. Stops the program on a shape with no outline.

### `bezier_to`

```mojo
def bezier_to(self, control1: Point, control2: Point, end: Point) -> Self
```

It with a cubic Bézier from the current point to `end`, shaped by `control1` and `control2` as a `Bezier` is; this one is unchanged. Stops the program on a shape with no outline.

### `arc_to`

```mojo
def arc_to(self, center: Point, sweep_angle: Number) -> Self
```

It with an arc from the current point round the circle about `center` through it, by `sweep_angle` radians: counter-clockwise if positive, clockwise if negative. A sweep of more than a whole turn either way is a whole turn, as for an `Arc`. This one is unchanged. Kept as the Béziers `Arc.beziers` makes; a current point at `center`, or a sweep of 0, adds nothing. Stops the program on a shape with no outline.

### `lines_to`

```mojo
def lines_to(self, points: List[Point]) -> Self
```

It with a straight line to each of `points` in turn, from the current point; this one is unchanged. One call for many lines, so a long outline isn't copied once for each. Stops the program on a shape with no outline.

### `beziers_to`

```mojo
def beziers_to(self, beziers: List[Bezier]) -> Self
```

It with each of `beziers` in turn, from the current point; this one is unchanged. Where one doesn't start at the current point, a straight line joins them, as one closes an outline. One call for many curves, such as `spline.beziers()`, so a long outline isn't copied once for each. Stops the program on a shape with no outline.

### `add`

```mojo
def add[G: Geometry](self, other: G) -> Self
```

It with `other`, any shape or curve, a `Path` included, added after its own outlines, converted as `Shape(other)` converts it, under this shape's own `fill_rule`; this one is unchanged. An outline added inside one of this shape's is a hole under `FillRule.EVEN_ODD`.

### `with`

```mojo
def with(self, *, fill_rule: Optional[FillRule] = None) -> Self
```

A copy with `fill_rule` changed; left out, it keeps its own.

### `area`

```mojo
def area(self) -> Float64
```

How much room it encloses, holes taken out, by its `fill_rule`; within the flattening of its curves.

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

### `contains`

```mojo
def contains(self, p: Point) -> Bool
```

Whether `p` is inside, by the shape's `fill_rule`, its outlines included.

```mojo
def contains(self, l: Line) -> Bool
```

Whether the whole of the other shape, or the line, lies inside, its boundary included, within the flattening of the shape's curves. Rounded corners count.

```mojo
def contains[C: Curve](self, curve: C) -> Bool
```

Whether the whole of `curve` (an `Arc`, `Bezier` or `Spline`) is inside: every segment of it flattened to within 1e-4 of its size, as `intersects` follows it, so a curve grazing the edge from inside is decided only that closely.

```mojo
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

### `overlaps`

```mojo
def overlaps[S: Region](self, other: S) -> Bool
```

Whether this and `other` share any point, their boundaries included: shapes that only touch overlap, and a shape wholly inside a hole doesn't. Symmetric: `other.overlaps(self)` gives the same answer.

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
