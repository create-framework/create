# Panel

```mojo
struct Panel
```

A surface filling a rectangle, for widgets to sit on: a rounded card in its colours' `surface_container`, unless its `style` says otherwise. It reacts to nothing.

```mojo
# In `__init__`, building the `card` field:
var card = Panel(Rectangle((0, 0), 320, 200))

# In `update`: the card, then what sits on it.
self.card.update(app, canvas)
canvas.draw(self.card)
```

`content_color()` is the colour for text on it: its style's
`text_color`, or the partner of its fill, so text on a dark panel can be
drawn light.

In a `UI`, it lays out what is added inside it as a `Column` does: one
under the other from the top of its inside, `padding` short of each
edge, `gap` apart, and across by `align`. With
`orientation=Orientation.HORIZONTAL` it lays them out as a `Row` does
instead, side by side from the left of its inside. A column or row added
inside it is one of those widgets; give it `grow=1` to fill the panel's
height, or its width when it is horizontal. With no `rect` of its own,
it fits round them.

Implements `Copyable`, `Deinitable`, `Drawable`, `Movable`, `Widget`.

## Fields

- `rect: Rectangle`: Where it is, and how big. A turned `rect` turns it, and in a `UI` the widgets it places turn with it.
- `style: Style`: Its own style, over the default card.
- `orientation: Orientation`: Which way a `UI` lays out the widgets in it: one under the other, or side by side.
- `padding: OptionalNumber`: How far inside its edges a `UI` places the widgets in it: twice the `UI`'s `spacing` when `None`.
- `gap: OptionalNumber`: What a `UI` leaves between each widget in it and the next: the `UI`'s `spacing` when `None`.
- `align: Optional[Anchor]`: Where a `UI` sets the widgets in it across it: at the left, centre, or right, each as wide as it prefers, or, when it is horizontal, at the top, centre, or bottom, each as tall as it prefers. Each stretches across it when `None`.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    rect: Rectangle = Rectangle(Point(Number(0), Number(0)), Number(-1.0E-300), Number(-1.0E-300), anchor=Anchor.CENTER, corner_radius=OptionalNumber(0), rotation=OptionalNumber(0)),
    *,
    style: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), line_spacing=OptionalNumber(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    orientation: Orientation = Orientation.VERTICAL,
    padding: OptionalNumber = None,
    gap: OptionalNumber = None,
    align: Optional[Anchor] = None,
)
```

## Methods

### `update`

```mojo
def update(mut self, mut app: App, mut canvas: Canvas) raises
```

Work out its look from its fields: call it before drawing it.

It is drawn in the canvas's colours,
`canvas.color_scheme()`.

### `surface_color`

```mojo
def surface_color(self) -> Color
```

The colour the widgets on it sit on: its fill, or, with its fill switched off, what is beneath it.

### `content_color`

```mojo
def content_color(self) -> Color
```

The colour for text on it.

### `draw`

```mojo
def draw(self, mut canvas: Canvas)
```

Draw this onto `canvas`.
