# Picture

```mojo
struct Picture
```

An image in a user interface, fitted into its rectangle, such as a logo above a menu or a portrait beside a form. It reacts to nothing.

```mojo
# In `__init__`, building the `ui` field, with a `logo: Image`:
var ui = UI()
var menu = ui.add(Column(Rectangle((0, 0), 300, 400)))
_ = ui.add(Picture(logo), menu)  # at the logo's own size
_ = ui.add(Picture(logo, Rectangle((0, 250), 120, 40)))  # placed by hand
```

The image is scaled evenly to fit `rect` and centred in it, so a rect
of another shape than the image's leaves room on one side. `scaling`
chooses another way to size it, such as `Scaling.COVER` to fill the
rect and cut off the rest, and `anchor` places it in the room left,
such as `Anchor.LEFT` against the rect's left edge. A turned `rect` turns
the image with it. Added to a `UI` with no rect, it takes its image's
own size. Its `style`'s `tint` and `opacity` tint and fade it, and a
disabled picture is faded.

A picture is a widget, for a `UI`. To draw an image in a game's world,
such as a sprite, keep the `Image` and a position of your own and draw
it with `canvas.image`.

Implements `Copyable`, `Deinitable`, `Drawable`, `Movable`, `Widget`.

## Fields

- `image: Image`: The image drawn.
- `rect: Rectangle`: Where the image is drawn: it is sized by `scaling` and placed by `anchor` in it, cut off at its edges, and turned with it.
- `scaling: Scaling`: How the image is sized in `rect`: fitted, covering it, stretched to fill it, or at its own size.
- `anchor: Anchor`: Which point of the image goes on the same point of `rect`, when it doesn't fill `rect` exactly: the centre unless told otherwise, or the middle of the edge or the corner `anchor` names.
- `style: Style`: Its own style, over what `ui.set_style(picture=)` sets; its `tint` and `opacity` are what change how it is drawn.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    image: Image,
    rect: Rectangle = Rectangle(Point(Number(0), Number(0)), Number(-1.0E-300), Number(-1.0E-300), anchor=Anchor.CENTER, corner_radius=OptionalNumber(0), rotation=OptionalNumber(0)),
    *,
    scaling: Scaling = Scaling.FIT,
    anchor: Anchor = Anchor.CENTER,
    var style: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), line_spacing=OptionalNumber(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
)
```

## Methods

### `update`

```mojo
def update(mut self, mut app: App, mut canvas: Canvas) raises
```

Work out its look from its fields: call it before drawing it.

### `draw`

```mojo
def draw(self, mut canvas: Canvas)
```

Draw this onto `canvas`.
