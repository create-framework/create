# Curves

A curve is a path with no inside: a straight line, part of a circle's edge, or a smooth bend through
several points. Curves are drawn with the stroke, so they show only while the stroke is on, and they
are useful well beyond drawing: a curve can be a path for something to follow, a laser to test for
hits, or the outline of a road. This page explains what the five curves are and how to find points
along one.

## The curves

| Curve | What it is | Built from |
|---|---|---|
| `Line` | A straight line between two points | `Line(start, end)` |
| `Arc` | Part of a circle's edge | `Arc(position, radius, start_angle, sweep_angle)` |
| `Bezier` | A smooth bend shaped by two control points | `Bezier(start, control1, control2, end)` |
| `Spline` | A smooth curve through any number of points | `Spline(point, point, …, alpha=, closed=)` |
| `Path` | Straight lines, arcs, and Bézier curves, one after another | `Path(start).line_to(…).bezier_to(…)`, `Path(point, point, …)`, `Path(curve)` |

A straight line counts as a curve, as in mathematics: it is a path with no inside, like the others.
Like the shapes, a curve is a plain value, never changed by its own methods.

**A `Spline`, a `Path`, and a [`Polygon`](shapes.md#polygon) are built from points in the same
way.** Write the points out one after another, or give a list of them, such as one a program builds
as it runs:

```mojo
# In `update`, with a `points: List[Point]` field:
canvas.draw(Spline((-200, 0), (0, 120), (200, 0)))  # points written out
canvas.draw(Spline(self.points.copy(), closed=True))  # a list of points
canvas.draw(Path(self.points))  # straight lines through the same points
canvas.draw(Polygon(self.points.copy()))  # the same, closed and filled
```

## Points along a curve

Every curve can be followed from its start to its end. There are two ways to say how far along:

- **`at(t)`** is the point a fraction `t` of the way along, with `t` from 0 (the start) to 1 (the
  end). For a `Line` and an `Arc`, `t = 0.5` is exactly halfway. For a `Bezier` or a `Spline` it
  isn't: `t` moves faster along some stretches than others, so equal steps of `t` give unevenly
  spaced points.
- **`at_distance(d)`** is the point `d` units along the curve, measured along its path. Equal steps
  of `d` always give evenly spaced points, which is what something moving along the curve at a
  steady speed needs. `length()` is the curve's whole length.

```mojo
# In `update`, with a `path: Spline` field: a marker travelling along the path
# at 100 units a second, starting over each time it reaches the end.
var travelled = wrap(app.time.elapsed * 100, self.path.length())
canvas.circle(self.path.at_distance(travelled), 8)
```

`tangent(t)` is the direction the curve is heading at `t`, as a `Vector`, so something moving along
a curve can be turned to face the way it is going, with `tangent(t).angle()`. Its length is the
curve's speed at that point rather than 1; use `.normalize()` for a direction of length 1.

Curves also convert to simpler forms:

- **`to_points(tolerance=0.5)`** turns the curve into a list of points, close enough together that
  the straight lines between them never stray more than half a unit from the curve.
- **`to_beziers()`** turns it into a list of `Bezier`s that trace it exactly, or for an `Arc`, very
  closely.
- **`split(t)`** cuts a `Line`, `Arc`, or `Bezier` in two at `t`, returning the two pieces as a
  tuple. A `Spline` can't be split this way, since a piece of a spline isn't itself a spline.

## Moving, turning, and scaling

Curves move, turn, and scale as shapes do (see [Shapes](shapes.md#moving-turning-and-scaling)):
`move_by(delta)`, `move_to(point)`, `rotate(angle)`, and `scale(factor)` each return a new curve of
the same kind, and `about=` turns or scales it about another point. An `Arc` adds the angle to its
`start_angle`, and the other curves turn their points. A `Spline`'s shape depends only on the
distances between its points, so turning them turns the whole curve exactly.

A curve turns and scales about its `center()`, the point `move_to` places:

- **A `Line`'s** is its midpoint.
- **An `Arc`'s** is the centre of its circle, `position`, as a `Sector`'s is.
- **A `Bezier`'s or a `Spline`'s** is its balance point as a bent wire: the average of all its
  points, each stretch counted by its length. It lies within the curve's bend, not out among a
  Bézier curve's control points, so the curve spins in place about it. It is worked out so that it
  turns exactly with the curve, so turning a curve a little every frame never makes it wander.

```mojo
# In `update`, with a `path: Spline` field: the path turns slowly in place.
self.path = self.path.rotate(0.5 * app.time.delta)
canvas.draw(self.path)
```

## `Line`

A line is the straight path from `start` to `end`. `canvas.line(start, end)` draws one. Every test
against a line is exact. `move_to` moves a line so that its midpoint lands on a given point.

## `Arc`

An arc is part of the edge of a circle, whose centre is `position` and whose radius is `radius`.
Which part is set by two angles, in radians (see [Angles](../math/angles.md)):

- `start_angle` is where the arc begins, measured counter-clockwise from the positive x axis.
- `sweep_angle` is how far round it reaches from there. It is **signed**: a positive sweep goes
  counter-clockwise, and a negative one clockwise. A sweep of `TAU` (a full turn) or more is the
  whole circle.

`end_angle()` is where the arc ends, `start_angle + sweep_angle`. `canvas.arc` draws one.

An arc is a curve, like `Line`: it has no inside, so it has no `contains`. A pie-slice shape with an
inside is a [`Sector`](shapes.md#sector) instead. Equal steps of `t` move equal distances along an
arc, so `at(t)` and `at_distance(d)` are both exact. `to_beziers()` approximates it with Bézier
curves, each covering at most an eighth of a turn, and `canvas.arc` draws those as one unbroken
stroke.

## `Bezier`

A Bézier curve is the smooth curve that drawing programs use for their pen tool. It runs from
`start` to `end`, and two **control points**, `control1` and `control2`, bend it: the curve leaves
`start` heading towards `control1`, and arrives at `end` coming from the direction of `control2`.
The further away a control point is, the more strongly it pulls the curve. The curve passes through
`start` and `end`, but not through the control points.

- `canvas.bezier(start, control1, control2, end)` draws one with the stroke, and draws nothing while
  the stroke is off.
- Equal steps of `t` give unevenly spaced points along a Bézier curve (see [Points along a
  curve](#points-along-a-curve)), so use `at_distance(d)` to move along it at a steady speed.
- `closest_point` is exact, apart from the tiny rounding errors of any calculation.

## `Spline`

A spline is a smooth curve through every one of a list of `points`, in order, such as a path for an
enemy to patrol or a road through a landscape. Unlike a Bézier curve, it passes through every point
you give it, so it is the easier one to shape by hand. (Mathematicians call this kind a Catmull-Rom
spline.) `closed=True` carries it on from the last point back to the first, for a loop.

- `alpha` sets how the curve bends between its points: 0 (uniform) can overshoot into small loops
  where points bunch together, 0.5 (centripetal, the default) never loops, and 1 (chordal) swings
  wider round the points.
- It has the same methods for points along it as `Bezier`. `t` is shared out evenly between the
  stretches from one point to the next, so with five stretches, `t = 0.2` is at the second point,
  however long the stretches are.
- `to_beziers()` converts it exactly into Bézier curves, one per stretch, and `canvas.spline` draws
  those as one unbroken stroke.

## `Path`

A path is an open line made of pieces, one after another: straight lines, arcs, and Bézier curves.
It can draw what no single curve can, such as a wave, a signature, or a road with straight stretches
and bends.

A path is built a piece at a time. `Path(start)` begins it at a point, and each call after it adds a
piece running on from where the last one ended. Each call returns a new path with the piece added,
so the calls chain:

```mojo
# In `__init__`, building the `road` field: a straight, a bend and a curve.
var road = (
    Path((-300, 0))
    .line_to((0, 0))
    .arc_to((0, 100), PI)  # half a turn round (0, 100)
    .bezier_to((-100, 200), (-200, 100), (-300, 200))
)
```

- **`line_to(end)`** adds a straight line to `end`.
- **`bezier_to(control1, control2, end)`** adds a curve to `end`, pulled towards the two control
  points as a [`Bezier`](#bezier) is, and **`quadratic_to(control, end)`** a curve with one control
  point.
- **`arc_to(center, sweep_angle)`** adds an arc round `center`, from where the path is, by
  `sweep_angle` radians: counter-clockwise if positive, clockwise if negative.
- **`lines_to(points)`** and **`beziers_to(beziers)`** add a whole list at once. Each call copies
  the path, so a path of many pieces built one call at a time costs more the longer it gets; add a
  long list, such as the points of a generated line, in one call instead.
- **`Path(point, point, …)`** and **`Path(points)`** make a path of straight lines through points,
  to draw as it is or to add pieces after.
- **`Path(curve)`** makes a path of any other curve, to add pieces after it: `Path(spline)` or
  `Path(Line(a, b))`.

**A path is drawn with the stroke and never filled.** `canvas.draw(path)` strokes it as one line:
the stroke's [join](../drawing/strokes.md#how-the-corners-look) where one piece meets the next, and
its [cap](../drawing/strokes.md#how-the-ends-look) at both ends. A dashed stroke runs its pattern on
round the corners.

**`close()` gives the `Shape` a path outlines**, closed by a straight edge from its end back to its
start, which is filled and has an inside (see [Shapes](shapes.md#shape)). So the same pieces can be
an open line or a filled shape.

- `t` is shared out evenly between the pieces, as a spline's is between its stretches, so with four
  pieces, `t = 0.25` is where the second begins. `at_distance(d)` moves along it at a steady speed.
- A path with no pieces yet is its one point: `at` and `at_distance` give it, and `length()` is 0.
- `intersects` takes any shape, curve, or point, as every curve's does.
- A path prints as the calls that build it. A quadratic curve and an arc are kept as the cubic
  Bézier curves they make, so they print as `bezier_to`.

See [lib/examples/paths](../../../lib/examples/paths/main.mojo), which shows its caps, joins, and
dashes, a dot travelling along it, and the closest point to the mouse.

## The `Curve` trait

The five curves conform to **`Curve`**, as well as to `Geometry` (see
[Shapes](shapes.md#the-geometry-and-region-traits)), so a function can take any of them (`def f[C:
Curve](curve: C)`). `Curve` gives `at`, `tangent`, `length`, `at_distance`, `to_points`, and
`to_beziers`. `split` exists only on `Line`, `Arc`, and `Bezier`.
