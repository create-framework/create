# StrokeJoin

```mojo
struct StrokeJoin
```

How a stroke turns a corner.

| Join | Corner |
|---|---|
| `MITER` | The two edges carried on until they meet, in a point (the default) |
| `ROUND` | A circular arc round the corner, its radius half the thickness |
| `BEVEL` | The two edges joined by a straight cut across the corner |

A mitre grows longer the sharper the corner is, so a corner whose
point would reach more than twice the stroke's thickness past it is
bevelled instead: one sharper than about 29°. The limit is SVG's
default; HTML canvas and Processing allow a longer point, so they
bevel only corners sharper than about 11.5°.

The join shapes the edge on the outside of each turn; the inside of a
turn is always sharp. It applies to every corner a stroke turns: the
corners of a `Rectangle`, `Triangle`, `Sector`, or `Polygon`, a curve's
cusps, and the dashes running round them. A curve's smooth bends turn
too little for the join to show, and a rounded corner
(`corner_radius`) has no sharp turn for it to change. A region's stroke sits inside its
edge by default (`StrokeAlign.INSIDE`), so at a convex corner its outer
edge is the shape's own, which stays sharp: there the join shows only
at the shape's concave corners, such as a star's inner points, or once
the stroke is moved out with `StrokeAlign.CENTER` or `OUTSIDE`. A
shadow's spread grows the shape's corners the same way, so a mitred
shape's shadow keeps its points.

Set with `canvas.stroke_join(join)`, `Style(stroke_join=)`, or
`canvas.style(stroke_join=)`; like all style, it lasts for every frame when
set in `__init__`, and until the end of the frame when set in `update`. A
type of its own, so a bare number never passes for one.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `MITER = StrokeJoin(Int(0))`
- `ROUND = StrokeJoin(Int(1))`
- `BEVEL = StrokeJoin(Int(2))`

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

The join numbered `value`, from 0 to 2 in the order of the constants, such as to step through them all. Any other number stops the program.

## Methods

### `value`

```mojo
def value(self) -> Int
```

The join's number, which `StrokeJoin(value)` turns back into it.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
