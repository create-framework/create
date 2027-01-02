# Row

```mojo
struct Row
```

Widgets side by side, from the left, each as tall as the row and as wide as it prefers, or as the `width` it was added with.

A `gap` is left between each widget and the next. The room left over
goes to the widgets added with a `grow`, shared in proportion to it:

```mojo
# In `__init__`: a label and a slider for it, on one line of a column.
var line = ui.add(Row(), list)
_ = ui.add(Label("Volume", alignment=TextAlign.LEFT), line)
var volume = ui.add(Slider(0.8, 0, 1), line, grow=1)  # the rest
```

`Row(align=RowAlign.CENTER)` sets each widget at the height it prefers
instead, centred; `RowAlign.TOP` and `RowAlign.BOTTOM` set them against
an edge. A widget added with an `align` of its own goes by that instead.

In a column, a panel, or a scroll area it is a strip as tall as its
tallest widget, or the `height` it was added with. Elsewhere, with no
`rect` of its own, it is as big as what is inside it.

Implements `Container`, `Copyable`, `Deinitable`, `Movable`.

## Constants

- `Align = RowAlign`: What its `align` is, and that of a widget added inside it.

## Fields

- `rect: Rectangle`: Where it is: given, or set by what it is in. A turned `rect` turns everything it places with it.
- `align: RowAlign`: Where its widgets sit across it: at the top, centre, or bottom, each as tall as it prefers, or stretched across it.
- `gap: OptionalNumber`: What is left between each widget and the next: the `UI`'s `spacing` when `None`.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    rect: Rectangle = Rectangle(Point(Number(0), Number(0)), Number(-1.0E-300), Number(-1.0E-300), anchor=Anchor.CENTER, corner_radius=OptionalNumber(0), rotation=OptionalNumber(0)),
    *,
    gap: OptionalNumber = None,
    align: RowAlign = RowAlign.STRETCH,
)
```
