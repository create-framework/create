# Label

```mojo
struct Label
```

Text placed in a rectangle, by an alignment: against its left edge unless told otherwise, as text in a form reads, in its centre with `TextAlign.CENTER`, and so on. It reacts to nothing.

```mojo
# In `__init__`, building the `title` field:
var title = Label("Settings", Rectangle((0, 200), 300, 40), TextAlign.CENTER)

# In `update`:
self.title.update(app, canvas)
canvas.draw(self.title)
```

Its text is drawn in its colours' text colour, in its own `style`
over that; `Style(font_size=22)` makes a heading of it. The text is not
wrapped or cut to the rectangle: the rectangle only places it.

Implements `Copyable`, `Deinitable`, `Drawable`, `Movable`, `Widget`.

## Fields

- `text: String`: The text drawn.
- `rect: Rectangle`: Where the text is placed. A turned `rect` turns the text with it.
- `alignment: Optional[TextAlign]`: Which point of `rect` the text is anchored to: the style's `text_alignment` when `None`, and its left edge when that is unset too.
- `style: Style`: Its own style, over the default text style.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    text: String,
    rect: Rectangle = Rectangle(Point(Number(0), Number(0)), Number(-1.0E-300), Number(-1.0E-300), anchor=Anchor.CENTER, corner_radius=OptionalNumber(0), rotation=OptionalNumber(0)),
    alignment: Optional[TextAlign] = None,
    *,
    var style: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), line_spacing=OptionalNumber(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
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

### `draw`

```mojo
def draw(self, mut canvas: Canvas)
```

Draw this onto `canvas`.
