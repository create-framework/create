# Label

```mojo
struct Label
```

Text placed in a rectangle, by an alignment: against its left edge unless told otherwise, as text in a form reads, in its centre with `Align.CENTER`, and so on. It reacts to nothing.

```mojo
# In `__init__`, building the `title` field:
var title = Label("Settings", Rectangle((0, 200), 300, 40), Align.CENTER)

# In `update`:
self.title.update(app, canvas)
canvas.draw(self.title)
```

Its text is drawn in its colours' text colour, in its own `style`
over that; `Style(font_size=22)` makes a heading of it. A newline starts
a new line.

With `wrap=True`, its text wraps onto as many lines as keep each within
the rectangle's width. In a `UI`, it is then as tall as its lines at the
width it is given, so a paragraph pushes what is beneath it down:

```mojo
# In `__init__`, building the `ui` field: a paragraph on a card.
var card = ui.add(Panel())
_ = ui.add(Label(story, wrap=True), card, width=300)
```

It prefers to be as wide as its text on one line, so something has to
hold it narrower: a `width` as here, or a column or panel with a width of
its own. In a row, add it with `width=0, grow=1` for the room left over.
Without `wrap`, the text is not wrapped or cut to the rectangle: the
rectangle only places it.

Implements `Copyable`, `Deinitable`, `Drawable`, `Movable`, `Widget`.

## Fields

- `text: String`: The text drawn.
- `rect: Rectangle`: Where the text is placed. A turned `rect` turns the text with it.
- `alignment: Optional[Align]`: Which point of `rect` the text is anchored to: the style's `text_alignment` when `None`, and its left edge when that is unset too.
- `wrap: Bool`: Whether its text wraps to the width of `rect`.
- `style: Style`: Its own style, over the default text style.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    text: String,
    rect: Rectangle = Rectangle(Point(Number(0), Number(0)), Number(-1.0E-300), Number(-1.0E-300), anchor=Align.CENTER, corner_radius=OptionalNumber(0), rotation=OptionalNumber(0)),
    alignment: Optional[Align] = None,
    *,
    wrap: Bool = False,
    var style: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
)
```

## Methods

### `update`

```mojo
def update(mut self, mut app: App, mut canvas: Canvas) raises
```

Work out its look from its fields: call it before drawing it.

It is drawn in the canvas's colours,
`canvas.color_scheme()`, its text in the canvas's font.

### `draw`

```mojo
def draw(self, mut canvas: Canvas)
```

Draw this onto `canvas`.
