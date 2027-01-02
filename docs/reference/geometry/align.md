# Align

```mojo
struct Align
```

Which point of a box a position names: one value for both axes.

The nine constants are the nine points of the box, so a single argument
says everything `canvas.text_alignment` or a `Rectangle`'s `anchor`
needs:

```
# # # # # # # # # # # # # # # # # # # # # #
# TOP_LEFT ———————— TOP ——————— TOP_RIGHT #
# |                  |                  | #
# |                  |                  | #
# LEFT —————————— CENTER —————————— RIGHT #
# |                  |                  | #
# |                  |                  | #
# BOTTOM_LEFT ——— BOTTOM ——— BOTTOM_RIGHT #
# # # # # # # # # # # # # # # # # # # # # #
```

The one-word constants name an edge's midpoint: `TOP` is top-centre,
`LEFT` is middle-left, `CENTER` is the middle of the box.

Text has one more line to anchor by, its baseline: the line its letters
stand on, which the tail of a "g" hangs below. `BASELINE` is the middle
of it, and `BASELINE_LEFT` and `BASELINE_RIGHT` its ends. Of text over
several lines it is the first line's. A box that isn't text has no
baseline, so for a `Rectangle` or an image these are its bottom edge.

`TOP` and `BOTTOM` mean the visual top and bottom even
though y grows upward, because glyphs are not flipped by the coordinate
system; only their anchor point is mapped.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `TOP = Align(Int(0))`
- `CENTER = Align(Int(1))`
- `BOTTOM = Align(Int(2))`
- `LEFT = Align(Int(3))`
- `RIGHT = Align(Int(4))`
- `TOP_LEFT = Align(Int(5))`
- `BOTTOM_LEFT = Align(Int(6))`
- `TOP_RIGHT = Align(Int(7))`
- `BOTTOM_RIGHT = Align(Int(8))`
- `BASELINE = Align(Int(9))`
- `BASELINE_LEFT = Align(Int(10))`
- `BASELINE_RIGHT = Align(Int(11))`

## Fields

- `value: Int`

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
