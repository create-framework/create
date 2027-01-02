# Shapes

Create's shapes are plain values: a `Circle` is a position and a radius, which you can keep in a
field, move, draw with `canvas.draw` (see [The canvas](../drawing/canvas.md#shapes)) and test
against other shapes (see [Collisions](collisions.md)). This page describes the shapes, the geometry
with an inside: what each one is, how it is built, and what is particular about it. Lines and
curves, which have no inside, are described in [Curves](curves.md).

## The shapes

There are eight:

| Shape | What it is | Built from |
|---|---|---|
| `Rectangle` | A rectangle, which can be turned | `Rectangle(position, width, height, anchor=, corner_radius=, rotation=)`, `Rectangle.from_corners(a, b)` |
| `Circle` | A circle | `Circle(position, radius)` |
| `Ellipse` | A circle stretched to a width and height, which can be turned | `Ellipse(position, width, height, rotation=)` |
| `Capsule` | A pill: a bar with round ends | `Capsule(start, end, radius)` |
| `Triangle` | A triangle through three points | `Triangle(a, b, c, corner_radius=)` |
| `Sector` | A slice of a circle, like a slice of pie | `Sector(position, radius, start_angle, sweep_angle, corner_radius=)` |
| `Polygon` | Any outline of straight edges | `Polygon(vertex, vertex, …, corner_radius=)`, `Polygon.regular(…)`, `Polygon.star(…)` |
| `Shape` | Outlines of straight lines and curves, which can have holes | `Path(start).line_to(…).bezier_to(…).close()`, `Shape(shape)`, two shapes combined, `a.merge(b)`, `a.subtract(b)`, or `a.clip(b)`, or a shape cut in two along a curve, `a.cut(curve)` |

Every shape is positioned by its centre (see [Coordinates](../basics/coordinates.md)), and angles
are in radians, counter-clockwise from the positive x axis (see [Angles](../math/angles.md)). Like
every value in Create, a shape is never changed by its own methods: they return a new shape and
leave the one they were called on as it was. So to move a rectangle, write `rect =
rect.move_by(delta)`, and to turn or scale one, see [Moving, turning, and
scaling](#moving-turning-and-scaling).

A width, height, radius, or corner radius below 0 counts as 0, whether a shape is drawn, clipped to,
or tested against another. For example, a rectangle whose width drops below 0 has no area, and a
negative corner radius leaves its corners sharp. A circle whose radius drops below 0 is only the
point at its centre, so it still touches a shape that covers that point, but nothing beside it.

## Moving, turning, and scaling

Every shape can be moved, turned, and scaled as a value. Each of these methods returns a new shape
of the same kind, and leaves the one it was called on as it was:

- **`move_by(delta)`** moves it by a vector, and **`move_to(point)`** puts its centre on a point.
- **`rotate(angle)`** turns it counter-clockwise by `angle` radians about its centre, so it spins in
  place. A `Rectangle` or `Ellipse` adds the angle to its `rotation`, a `Sector` to its
  `start_angle`, and the other shapes turn their points.
- **`scale(factor)`** makes it bigger or smaller about its centre: 2 doubles every size, its corner
  radius included, and 0.5 halves them. A factor below 0 scales as 0, so a tween that overshoots
  below zero shrinks the shape to a point rather than turning it inside out.

**A shape turns and scales about its `center()`**: `position` for a rectangle, circle, or ellipse;
the tip of a sector; the point midway between a capsule's ends; and the balance point of a
triangle's or polygon's area. `about=` names another point to turn or scale about instead, such as a
planet for a moon to orbit:

```mojo
# In `update`, with `blade`, `moon` and `pickup` shapes and a `planet: Circle`:
self.blade = self.blade.rotate(3 * app.time.delta)  # spins in place
self.moon = self.moon.rotate(app.time.delta, about=self.planet.position)  # orbits
var pulse = self.pickup.scale(1 + 0.2 * sin(4 * app.time.elapsed))  # grows and shrinks
canvas.draw(self.blade)
canvas.draw(self.moon)
canvas.draw(pulse)
```

The turned or scaled shape is drawn, and tested for collisions, just as it is:
`self.blade.intersects(player)` sees the blade at its current angle, with no `canvas.transform`
needed.

**Turn a shape you keep, but scale a copy.** Turning a field a little every frame, as the blade
does, leaves it in place, since its centre turns with it. Scaling a field a little every frame would
make it grow or shrink for ever, so the pickup keeps its resting shape in its field and builds the
pulsing one from it each frame. You can turn a shape that way too, keeping an angle in a field and
drawing `self.blade.rotate(self.angle)`, when you also need the angle, such as to aim along.

**Scaling is always even**, the same in every direction. A circle stretched in one direction would
be an ellipse, and a turned rectangle stretched would be no rectangle at all, so to stretch a shape,
draw it inside a `canvas.transform` instead (see [Transforms](../math/transforms.md)).

**`Vector.rotate` turns about the origin.** A vector is a direction, with no place of its own, so
`v.rotate(angle)` turns it about `(0, 0)`. A shape's `rotate` turns it about its centre. Curves
move, turn, and scale in the same way (see [Curves](curves.md#moving-turning-and-scaling)).

## Changing part of a shape

**`shape.with(…)` is a copy with some of its parts changed.** It takes the same keywords as building
the shape does, and a part you leave out keeps its value:

```mojo
# In `update`, with a `card: Rectangle`, a `coin: Circle`, and a `slice: Sector` field,
# and a `progress` field from 0 to 1:
canvas.draw(self.card.with(corner_radius=16))  # the same card, rounded
canvas.draw(self.coin.with(radius=self.coin.radius + 4))
canvas.draw(self.slice.with(sweep_angle=PI * self.progress))
```

A point given to `with` is written out as a `Point`: `coin.with(position=Point(10, 20))`. The parts
of a `Shape` are its outlines, which you add to with `add`, so its `with` changes only its
`fill_rule`.

## Corner radius

A rectangle, triangle, polygon, or sector can have rounded corners. `corner_radius` is the radius of
the rounding: the corners become arcs of a circle that size. It is a keyword-only field of
`Rectangle`, `Triangle`, `Polygon`, and `Sector`, such as `Rectangle(position, width, height,
corner_radius=8)`. A shape value is always drawn and clipped with its own radius, whatever the style
says.

- **The canvas calls** that build a shape from numbers (`rectangle`, `triangle`, `polygon`, and
  `sector`) take a `corner_radius=` keyword too. Without one, they use the style's corner radius,
  set with `canvas.corner_radius(radius)`, `Style(corner_radius=)`, or
  `canvas.style(corner_radius=)`. A keyword given to the call wins over the style, even
  `corner_radius=0`.
- **A radius too large for the shape is reduced** to the largest that fits: for a rectangle, half
  its shorter side; for a triangle, the largest radius with which no corner's rounding runs past the
  middle of an edge. A polygon's and a sector's corners are each reduced on their own, and a corner
  that points inwards is rounded by filling in its notch.
- **The collision tests take the rounding into account**, as do `closest_point` and `area`: exactly
  for rectangles and triangles, and to within about 0.1% of the radius for polygons and sectors.
- A rounded polygon or sector is drawn as a polygon with many more corners, so its stroke costs more
  to draw (see [Polygon](#polygon)).

## `Rectangle`

A rectangle is positioned by its centre, and is `width` wide and `height` high. It is upright unless
turned by `rotation=`, a keyword-only argument of both `Rectangle` and `canvas.rectangle`: an angle
in radians, counter-clockwise round its centre, 0 by default.

Every test sees the turned rectangle exactly. `bounds()`, and `left()`, `right()`, `bottom()`, and
`top()`, describe its bounding box instead: the smallest upright rectangle round it. A turned
rectangle is drawn as an upright one turned by a transform. So its rounding, stroke, and gradient
turn with it, while its shadow's offset stays fixed to the screen, as it does under
`canvas.transform`.

**`anchor=` places a rectangle by another of its points.** It takes an `Align`, the same nine points
`canvas.text_alignment` takes (see [Alignment](../drawing/text.md#alignment)): a corner, the
midpoint of an edge, or the centre, the default. The rectangle is built with that point at
`position`, so you don't work out its centre yourself. `Rectangle((left, y), w, 14,
anchor=Align.LEFT)` grows to the right from `left`, like a bar filling up, and `Rectangle((x,
floor), w, h, anchor=Align.BOTTOM)` stands on `floor`. A turned rectangle turns about its anchor,
which stays at `position`. Either way the rectangle's own `position` is its centre once it is built.
`canvas.rectangle` takes `anchor=` too.

**`Rectangle.from_corners(a, b)` builds the upright rectangle between two points,** at opposite
corners in either order, such as where a drag started and where the mouse is now.

**`rect.anchor(align)` reads one of the same nine points,** and **`rect.corners()`** all four
corners as a list, counter-clockwise from the bottom left. So `rect.anchor(Align.TOP_RIGHT)` is
where to pin a badge to a card. Both follow a turned rectangle, whose corners turn with it, while
`left()` and the others describe its bounding box. They give the sharp corners even when the
rectangle is rounded.

**`rect.with(…)` can change a rectangle from any of its points.** Like every shape, it has a `with`
(see [Changing part of a shape](#changing-part-of-a-shape)), which takes an `anchor=` too: the point
that stays where it is while the rest changes. So a health bar that empties towards its left end is
`bar.with(width=bar.width * health, anchor=Align.LEFT)`.

**A rectangle can be cut into smaller ones,** to lay things out without working out each centre:

- `rect.inset(amount)` is the rectangle with each side moved in by `amount`, about the same centre,
  such as for a margin. A negative `amount` moves the sides out instead.
- `rect.rows(count, gap=…)` cuts it into `count` rows of equal height, the top one first, with `gap`
  between them. `rect.columns(count, gap=…)` cuts it into columns, the left one first.
- Given `weights=` instead of a count, the pieces share the space in proportion to the weights:
  `rect.columns(weights=[1, 3])` gives the left column a quarter of the width and the right one
  three quarters.

```mojo
# In `update`: a grid of three rows of four cells, 8 units apart, inside a
# 20-unit margin.
for row in canvas.bounds().inset(20).rows(3, gap=8):
    for cell in row.columns(4, gap=8):
        canvas.draw(cell)
```

The pieces of a turned rectangle are cut along its own sides, and turn with it.

## `Circle`

A circle is `radius` round its centre, `position`. `canvas.circle(position, radius)` draws one.
Every test against a circle is exact.

## `Ellipse`

An ellipse is a circle stretched to `width` by `height`. As with a `Rectangle`, `position` is its
centre and `width` and `height` are its full width and height, so upright it exactly fills the
rectangle `Rectangle(position, width, height)`. `canvas.ellipse(position, width, height)` draws one,
like Processing's `ellipse`. Like a rectangle, it is upright unless turned by `rotation=`, a
keyword-only argument of both `Ellipse` and `canvas.ellipse`: an angle in radians, counter-clockwise
round its centre. `bounds()` is the smallest upright rectangle round it, turned or not.

- Its tests against a point, a `Line`, a `Circle`, another `Ellipse`, and a `Rectangle`, `Triangle`,
  or `Polygon` without rounded corners are exact, turned or not. Against a `Sector` or an `Arc` they
  are accurate to within a ten-thousandth of the ellipse's size.
- An ellipse with a `width` or `height` of zero is flat: a line segment, turned with it, in every
  test and when drawn.
- A turned ellipse is drawn as an upright one turned by a transform, as a turned rectangle is, so
  its stroke and gradient turn with it.
- It is drawn as a polygon with enough corners to look perfectly smooth, as a circle is, so its
  stroke is equally thick all the way round and is placed by `stroke_alignment`. Filled, it costs
  about as much to draw as a circle; stroked, about three times as much.

## `Capsule`

A capsule is shaped like a pill, a bar with round ends: every point within `radius` of the line
segment from `start` to `end`. `canvas.capsule(start, end, radius)` draws one. As a collider, it
fits a long, rounded body, such as a standing character or a limb, more closely than a rectangle
does. A rectangle's corners would report hits where nothing is drawn. It can also cover a moving
circle's whole path. Take a capsule from where a ball was last frame to where it is now, with the
ball's radius: it overlaps a wall whenever the ball passed through the wall, so a fast ball can't
skip through a thin wall between two frames (see [Collisions](collisions.md#moving-shapes)).

- It is placed by its two ends, like a `Line`, so `center()` and `move_to` use the point midway
  between them. When `start` and `end` are the same point, the capsule is a circle. For a capsule
  shape with square-cut sides, a rectangle with fully rounded ends is `Rectangle(position, width,
  height, corner_radius=height / 2, rotation=angle)`.
- Every test against a capsule is exact, except whether it contains a `Sector`'s curved edge or an
  `Ellipse`, which is accurate to within a ten-thousandth of their size.
- A capsule with a `radius` of zero is a line segment, and draws nothing.
- It is drawn as a polygon, with its round ends as smooth as a circle of the same radius, and a
  gradient spans its bounding box. Filled, it costs about as much to draw as a circle; stroked,
  about 2.3 times as much.

## `Triangle`

A triangle is the shape with its corners at three points, `a`, `b`, and `c`, given in any order.
`canvas.triangle(a, b, c)` draws one, and `corner_radius=` rounds all three corners by the same
radius.

## `Polygon`

A polygon is any shape with straight edges. It is built from its corners, its **vertices**, in
order, and its outline runs from each vertex to the next and from the last back to the first. Its
edges may point inwards, as a star's do, and may even cross each other.

Write the vertices out, as in `Polygon((0, 0), (50, 0), (50, 80))`, or give a list of them, such as
one a program builds as it runs: `Polygon(points.copy())`.

Two constructors build the common shapes:

- `Polygon.regular(position, radius, sides)` is a regular polygon, with all its sides the same
  length, such as a hexagon with `sides=6`. Its vertices lie on a circle of `radius` round
  `position`.
- `Polygon.star(position, radius, inner_radius, tips)` is a star with `tips` points. Its tips lie
  `radius` from `position`, and the corners between them `inner_radius` from it.

Both put their first vertex at `start_angle`, which is straight up unless you give another.

- What is inside follows the **nonzero rule**: a point is inside when the outline goes round it more
  times in one direction than the other. So a pentagram drawn through five crossing vertices is
  solid through its middle rather than hollow. It doesn't matter whether the vertices run clockwise
  or counter-clockwise, and a point on the outline counts as inside.
- `center()` is the polygon's centroid, the balance point of its area, and `area()` its area. Both
  are meaningful only for a simple polygon, one whose edges don't cross.
- `canvas.polygon` places its stroke by `stroke_alignment` along the outline. On an edge that runs
  through the inside, such as an edge of a pentagram's inner pentagon, it centres the stroke
  instead, so that every edge is stroked equally thick.
- `corner_radius` rounds every vertex, but not the points where crossing edges meet.
- What is inside follows the nonzero rule only. To fill a polygon by the even-odd rule instead, make
  a `Shape` of it (see [Holes and the fill rule](#holes-and-the-fill-rule)).
- The stroke is the costly part to draw. It costs more the more corners a polygon has, and rounding
  the corners multiplies the cost again: on the CPU, a stroked 40-tip star takes about 1 ms a frame,
  and about 6 ms rounded. Filled only, a polygon costs a fraction of that.

## `Sector`

A sector is a slice of a circle, like a slice of pie: its tip is at the circle's centre, `position`,
and it fans out to the circle's edge, `radius` away. Which slice is set by two angles, in radians
(see [Angles](../math/angles.md)):

- `start_angle` is where the slice begins, measured counter-clockwise from the positive x axis.
- `sweep_angle` is how far round it reaches from there. It is **signed**: a positive sweep goes
  counter-clockwise, and a negative one clockwise. A sweep of `TAU` (a full turn) or more is the
  whole circle.

`end_angle()` is where the slice ends, `start_angle + sweep_angle`. An [`Arc`](curves.md#arc) is
described by the same angles: it is the curved edge of a sector, without the inside.

- A sector wider than a half turn looks like a pie with a slice missing, and the missing slice is
  outside it, for `contains` and `intersects` alike.
- `center()` is `position`, the circle's centre, as for a `Circle`, rather than the balance point of
  the slice.
- `canvas.sector` places its stroke by `stroke_alignment`, as for a circle.
- `corner_radius` rounds the tip and the two corners where the straight edges meet the curved one.
  Past a half turn, the tip points inwards, and its rounding fills in the notch. At exactly a half
  turn the tip is a straight line, so there is nothing there to round, and a whole circle has no
  corners at all.

## `Shape`

A `Shape` is the free-form shape: its outlines mix straight lines and curves, and it can have holes:
a letter, a keyhole, a cloud, a ring with a cut-out. It is drawn with `canvas.draw`, clipped to with
`canvas.clip`, and tested like any other shape.

### Building a shape

**An outline is built as a [`Path`](curves.md#path) and closed.** A path is an open line made a
piece at a time: `Path(start)` begins it at a point, and each call after it adds a piece running on
from where the last one ended. `close()` then gives the `Shape` the path outlines:

```mojo
# In `__init__`, building the `tab` field: a rectangle whose top bulges up into a curve.
var tab = (
    Path((-50, 0))
    .line_to((50, 0))
    .line_to((50, 40))
    .bezier_to((50, 90), (-50, 90), (-50, 40))
    .close()
)
```

**Every outline is closed.** A straight edge runs from its last point back to its first, as a
`Polygon`'s does, so the tab above has four edges, the last from `(-50, 40)` back down to `(-50,
0)`. A path that isn't closed stays a curve, which is stroked but never filled (see
[Path](curves.md#path)).

**`shape.add(...)`** adds another outline, such as a hole: a closed path, or any other shape or
curve. `Shape(path)` is the same as `path.close()`.

### Holes and the fill rule

Where a shape's outlines overlap or cross, its **fill rule**, `shape.fill_rule()`, decides what is
inside:

- **`FillRule.EVEN_ODD`**, the default, counts how many outlines a point is inside. An odd count is
  inside and an even one outside, so an outline inside another is a hole, whichever way round either
  runs.
- **`FillRule.NONZERO`** counts the outlines going round a point one way as +1 and the other way as
  -1, and a point is inside when they don't cancel out. An outline inside another is a hole only
  when it runs the other way round; running the same way, it is filled.

```mojo
# In `__init__`: a ring, a circle with a smaller one inside it.
var ring = Shape(Circle((0, 0), 80)).add(Circle((0, 0), 40))
var disc = ring.with(fill_rule=FillRule.NONZERO)  # both run the same way, so no hole
```

Pass `fill_rule=` when making a shape, as in `Shape(path, fill_rule=FillRule.NONZERO)`, or change it
with `with`. A `Polygon` is always filled by the nonzero rule, so a pentagram drawn as a polygon is
solid through its middle. As a shape, `Shape(pentagram)`, it is filled by the even-odd rule and has
a hollow pentagon in its middle.

### Any shape as a `Shape`

**`Shape(shape)` makes a shape of any shape**, its outline traced exactly: rounded corners as arcs
and an ellipse as four Bézier curves. A curve becomes one outline, closed back to its start by a
straight edge. **`shape.add(shape)`** adds a shape's outline to a shape, so shapes combine into one,
such as the ring above. Every shape, the `Polygon` included, can be made a shape this way.

### Reading a shape back

- **`shape.outlines()`** is a list of its outlines, each as the `Path` it was built as, without the
  straight edge that closes it. Draw one to stroke it alone, or follow it with `at_distance`.
- **`shape.pieces()`** is a list of its separate pieces, each a `Shape` with its own holes: the
  parts that can't be reached from each other without leaving the shape. Two rings side by side have
  four outlines, but two pieces.
- **`shape.is_empty()`** is whether it has no outlines at all, as a [`clip`](#combining-shapes) of
  two shapes that don't overlap has none.

### Drawing and testing a shape

- **Drawing.** Its stroke runs along every outline, a hole's included, and a dashed stroke starts
  its pattern afresh on each outline. Where two outlines share an edge and the shape lies on neither
  side of it, such as a notch cut in from a rectangle's edge, there is no stroke. A gradient spans
  the whole shape.
- **Testing.** A shape's tests, `contains`, `intersects`, `closest_point`, `area`, and `center`,
  follow each curve as many short straight lines, close to within a ten-thousandth of the curve's
  own size, so a point grazing a curved edge is decided only that closely (see
  [Collisions](collisions.md)). `bounds()` is exact.
- **Cost.** A shape is drawn as a polygon of many corners, its curves cut into short lines as finely
  as a circle is. So, as for a polygon, its stroke is the costly part: on the CPU, a stroked shape
  of 100 curves takes about 8 ms a frame, and filled only, under 1 ms.
- **Printing.** A shape prints as the calls that build it: `Shape(Path(...)...)` for its first
  outline and `.add(Path(...)...)` for each other one. A quadratic curve and an arc are kept as the
  cubic Bézier curves they make, so they print as `bezier_to`.

See [lib/examples/shapes](../../../lib/examples/shapes/main.mojo).

## Combining shapes

**Any two shapes combine into a new `Shape`.** A keyhole is a circle and a triangle merged into one
outline, and a crescent moon is a circle with another taken out of it. The result is a `Shape` like
any other, so you can draw it, test it with `contains` and `intersects`, measure it with `area`, and
combine it again. Neither of the shapes you start from changes.

| Call | Keeps |
|---|---|
| `a.merge(b)` | Everything in `a` or `b`: the two become one outline where they overlap |
| `a.xor(b)` | Everything in `a` or `b`, except where they overlap |
| `a.subtract(b)` | The part of `a` outside `b`: `b` cut out of `a` |
| `a.clip(b)` | The part of `a` inside `b`: what the two share |

```mojo
# In `__init__`, building the `keyhole` field:
var keyhole = Circle((0, 40), 40).merge(Triangle((0, 40), (-40, -60), (40, -60)))
```

Drawing two overlapping shapes one after the other looks like one shape only while both are filled
with one solid colour. With a stroke, the edge of the shape drawn second crosses the first, and with
a translucent fill, the overlap is darker. A merged shape has one outline round both, so its stroke
runs only round the outside, and its fill is even.

**`xor` keeps only what one shape covers and the other doesn't**, so a point is inside when it is
inside one of them but not both. The name is short for *exclusive or*: in `a` or in `b`, but not in
both. Two circles side by side, overlapping a little, become two crescents facing each other across
a hollow lens, and a shape with another inside it becomes a ring:

```mojo
# In `__init__`, building the `crescents` field:
var crescents = Circle((-30, 0), 60).xor(Circle((30, 0), 60))
```

**`subtract` cuts one shape out of another.** It is the only one of these whose order matters:
`a.subtract(b)` keeps what is left of `a`, and `b` itself is gone. A crescent moon is a circle with
a slightly smaller one cut out, a little off-centre:

```mojo
# In `__init__`, building the `moon` field:
var moon = Circle((0, 0), 100).subtract(Circle((40, 20), 90))
```

A shape cut out of the middle of another leaves a hole, and one that covers it leaves an empty
shape, with no outlines and an area of 0.

**`clip` keeps only what two shapes share**, such as the part of a level both of a character's eyes
can see. It keeps what `canvas.clip(b)` would let through of `a` when drawing it (see
[Clipping](../drawing/canvas.md#clipping)), but as a shape you can keep and test. To keep the part
outside `b` instead, as `canvas.clip` does with `invert=True`, use `subtract`:

```mojo
# In `update`, with `left_eye` and `right_eye` fields, each a `Sector`, and `player` and `alarm` fields:
var seen = self.left_eye.clip(self.right_eye)
if seen.contains(self.player.position):
    self.alarm = True
```

Shapes that don't overlap, or only touch, share nothing, so `clip` gives an empty shape.

**Every shape takes part, on either side**: a `Rectangle` merges with a `Circle`, a `Polygon` with a
`Shape`, and so on, since the operations belong to the `Region` trait (see
[below](#the-geometry-and-region-traits)). Shapes that don't touch stay apart, as separate outlines
of the one shape, and holes stay holes.

**The result keeps the curves.** Each curved edge of the result is the part of the curve it came
from, so two circles merged give an outline of arcs, which prints as `bezier_to` calls. Where two
edges cross, the corner is found on the curves cut into short straight lines, as a shape's tests
follow them (see [Drawing and testing a shape](#drawing-and-testing-a-shape)), so it lies within a
ten-thousandth of the curve's own size of where they really cross.

**Combining costs more than drawing.** Two circles take about half a millisecond to merge, and the
time grows with the number of corners, so combine shapes when they change, such as when a player
clicks, and keep the result in a field, rather than combining them again every frame.

See [lib/examples/combining](../../../lib/examples/combining/main.mojo), which builds a shape up
from circles at the mouse and cuts it down again.

## Cutting a shape along a curve

**`cut` cuts a shape in two along a curve**, such as a fruit where the player's swipe crossed it, a
rock along a crack, or a piece of land along a river. It takes any curve, a `Line`, `Arc`, `Bezier`,
`Spline`, or `Path`, and gives two new `Shape`s: the part on the curve's left, and the part on its
right, as you travel from the curve's start to its end. Each is a shape like any other, so you can
move, turn, draw, and test the pieces apart from each other:

```mojo
# In `update`, after the player swipes from `start` to `end` across the `fruit` field, with a
# `pieces` field, a `List[Shape]`:
var halves = self.fruit.cut(Line(start, end))
self.pieces.append(halves[0].move_by(Vector(-4, 0)))
self.pieces.append(halves[1].move_by(Vector(4, 0)))
```

The two shapes come back together, as a `Tuple`: `halves[0]` is the left and `halves[1]` the right.
Swap the curve's start and end, and the two swap.

**The cut follows the curve exactly**, so a cut along an arc leaves arcs rather than short straight
lines, and the shape keeps its own curves too, as when combining shapes.

**A curve that crosses the shape more than once** leaves more than two pieces, but still two shapes:
each piece goes to the side of the curve it is on, as one of the outlines of that side's shape. A
wave across a rectangle, in and out through the top, leaves two pieces above it, in the left shape,
and one below. To let each fall on its own, take them apart with `pieces()`:

```mojo
# In `update`, with a `plank` shape, a `saw: Path`, and a `falling: List[Shape]` field:
for piece in self.plank.cut(self.saw)[0].pieces():
    self.falling.append(piece)
```

**A curve cuts only as far as it reaches.** A swipe that stops inside the shape, or misses it, cuts
nothing off, so the shape goes whole to the side of the curve its centre is on, and the other shape
is empty: `is_empty()` is true of it, and its area is 0. The same goes for any piece a curve doesn't
cut off, such as a ring cut through one wall only, which opens but stays one piece.

**Holes stay where they are.** A line through the middle of a ring cuts it into two arches, and one
that misses the hole leaves it in the piece it is in.

**A closed curve cuts out what it goes round.** An `Arc` all the way round, inside a rectangle,
leaves the disc in one shape and the rectangle with a hole in it in the other: the disc on the left
when the arc runs counter-clockwise.

## The `Geometry` and `Region` traits

The shapes share traits, so every shape answers the same methods, and a function can take any of
them (`def f[R: Region](shape: R)`). A rectangle, a circle and the rest are each a shape in the
ordinary sense; `Region` is the trait they share, and `Shape` is the one free-form type among them,
which any of the others can become:

- **`Geometry`**, which every shape and curve conforms to: `bounds` (the smallest upright rectangle
  round it), `closest_point` (its point nearest a given point), `distance` (how far a given point is
  from it), `intersects` (whether it shares a point with any other shape or curve),
  `intersection_points` (where the two outlines meet), `separation` (the shortest move that takes it
  out of another), `center` (the point it turns and scales about), and `move_by`, `move_to`,
  `rotate`, and `scale` (see [Moving, turning, and scaling](#moving-turning-and-scaling)).
- **`Region`**, which the eight shapes conform to, and which `canvas.clip` takes: `area`, `contains`
  (whether a point, or the whole of another shape or curve, is inside), `merge`, `xor`, `subtract`,
  and `clip` (see [Combining shapes](#combining-shapes)), and `cut` (see [Cutting a shape along a
  curve](#cutting-a-shape-along-a-curve)).
