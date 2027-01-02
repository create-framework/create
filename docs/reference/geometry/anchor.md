# Anchor

```mojo
struct Anchor
```

Which point of a box goes at a position: one value for both axes.

`Rectangle(position, width, height, anchor=Anchor.BOTTOM)` stands on
`position` rather than being centred on it, as does
`canvas.image(image, position, anchor=Anchor.BOTTOM)`. In a user
interface it says which side of the room it is given a widget is set
against, such as `Column(align=Anchor.LEFT)`. Text is placed by a
`TextAlign`, which has its baseline too.

The nine constants are the nine points of the box:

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

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `TOP = Anchor(Int(0))`
- `CENTER = Anchor(Int(1))`
- `BOTTOM = Anchor(Int(2))`
- `LEFT = Anchor(Int(3))`
- `RIGHT = Anchor(Int(4))`
- `TOP_LEFT = Anchor(Int(5))`
- `BOTTOM_LEFT = Anchor(Int(6))`
- `TOP_RIGHT = Anchor(Int(7))`
- `BOTTOM_RIGHT = Anchor(Int(8))`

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
