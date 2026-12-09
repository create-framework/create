# Style

```mojo
struct Style
```

A set of style changes: how something is painted, independent of where it goes. Each part is optional, and a part left unset changes nothing.

The canvas holds a whole style, set piece by piece through `canvas.fill`,
`canvas.stroke` and the other style calls, read by every render call
until changed and rebuilt fresh each frame. A `Style` is a reusable set
of changes to it: `with canvas.style(s):` applies the parts `s` sets,
keeps the rest, and restores the whole style when the block ends.

```mojo
var label = Style(stroke_enabled=False, text_color=Color.WHITE, font_size=24)
with canvas.style(label):
    canvas.text("Score", (0, canvas.top() - 20))
```

A shadow is part of the style too, so a card's look can carry its own:

```mojo
var card = Style(
    fill=Color.WHITE,
    stroke_enabled=False,
    shadow=Color(0, 0, 0, 80),
    shadow_blur=16,
)
```

`with` changes some of a style's parts and keeps the rest:
`card.with(corner_radius=12)` is the card with rounded corners. `over`
layers one style over another, part by part, for two styles a program
already has: `own.over(card)`.

`corner_radius` rounds the shapes the canvas builds from numbers
(`canvas.rectangle(p, w, h)`, `triangle`, `polygon` and `sector`) unless
the call names its own `corner_radius`. A shape value carries its own
radius, so `canvas.draw(shape)` and `canvas.clip(shape)` ignore the
style's: what is drawn from a shape is what its `contains` tests.

Each keyword is named after the canvas's style call that sets the same
part, such as `canvas.fill(...)` or `canvas.fill_enabled(...)`, and acts
like it when the style is applied: naming any part of the fill, stroke or shadow
switches it on (a part, not a modifier such as `stroke_alignment`,
`stroke_cap`, `stroke_join`, `stroke_dash` or `corner_radius`), unless `fill_enabled`,
`stroke_enabled` or `shadow_enabled` says otherwise, so
`Style(shadow=Color.RED, shadow_enabled=False)` keeps a shadow ready but
off. `fill` takes a colour, a role or a `Gradient`, as `canvas.fill`
does.

Implements `Copyable`, `Deinitable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Fields

- `fill: OptionalFill`
- `fill_enabled: Optional[Bool]`
- `stroke: OptionalColor`
- `stroke_thickness: OptionalNumber`
- `stroke_enabled: Optional[Bool]`
- `stroke_alignment: Optional[StrokeAlign]`
- `stroke_cap: Optional[StrokeCap]`
- `stroke_join: Optional[StrokeJoin]`
- `stroke_dash: Optional[StrokeDash]`
- `corner_radius: OptionalNumber`
- `text_color: OptionalColor`
- `font: Optional[Font]`
- `font_size: OptionalNumber`
- `font_weight: Optional[FontWeight]`
- `italic: Optional[Bool]`
- `text_alignment: Optional[Align]`
- `tint: OptionalColor`
- `opacity: OptionalNumber`
- `blend_mode: Optional[BlendMode]`
- `shadow: OptionalColor`
- `shadow_offset: Optional[Vector]`
- `shadow_blur: OptionalNumber`
- `shadow_spread: OptionalNumber`
- `shadow_inset: Optional[Bool]`
- `shadow_follows_transform: Optional[Bool]`
- `shadow_enabled: Optional[Bool]`

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    *,
    fill: OptionalFill = None,
    fill_enabled: Optional[Bool] = None,
    stroke: OptionalColor = None,
    stroke_thickness: OptionalNumber = None,
    stroke_enabled: Optional[Bool] = None,
    stroke_alignment: Optional[StrokeAlign] = None,
    stroke_cap: Optional[StrokeCap] = None,
    stroke_join: Optional[StrokeJoin] = None,
    stroke_dash: Optional[StrokeDash] = None,
    corner_radius: OptionalNumber = None,
    text_color: OptionalColor = None,
    font: Optional[Font] = None,
    font_size: OptionalNumber = None,
    font_weight: Optional[FontWeight] = None,
    italic: Optional[Bool] = None,
    text_alignment: Optional[Align] = None,
    tint: OptionalColor = None,
    opacity: OptionalNumber = None,
    blend_mode: Optional[BlendMode] = None,
    shadow: OptionalColor = None,
    shadow_offset: Optional[Vector] = None,
    shadow_blur: OptionalNumber = None,
    shadow_spread: OptionalNumber = None,
    shadow_inset: Optional[Bool] = None,
    shadow_follows_transform: Optional[Bool] = None,
    shadow_enabled: Optional[Bool] = None,
)
```

## Methods

### `with`

```mojo
def with(
    self,
    *,
    fill: OptionalFill = None,
    fill_enabled: Optional[Bool] = None,
    stroke: OptionalColor = None,
    stroke_thickness: OptionalNumber = None,
    stroke_enabled: Optional[Bool] = None,
    stroke_alignment: Optional[StrokeAlign] = None,
    stroke_cap: Optional[StrokeCap] = None,
    stroke_join: Optional[StrokeJoin] = None,
    stroke_dash: Optional[StrokeDash] = None,
    corner_radius: OptionalNumber = None,
    text_color: OptionalColor = None,
    font: Optional[Font] = None,
    font_size: OptionalNumber = None,
    font_weight: Optional[FontWeight] = None,
    italic: Optional[Bool] = None,
    text_alignment: Optional[Align] = None,
    tint: OptionalColor = None,
    opacity: OptionalNumber = None,
    blend_mode: Optional[BlendMode] = None,
    shadow: OptionalColor = None,
    shadow_offset: Optional[Vector] = None,
    shadow_blur: OptionalNumber = None,
    shadow_spread: OptionalNumber = None,
    shadow_inset: Optional[Bool] = None,
    shadow_follows_transform: Optional[Bool] = None,
    shadow_enabled: Optional[Bool] = None,
) -> Self
```

This style with the parts named changed, and the rest kept: `Button.OUTLINED.with(corner_radius=0)` is the outlined button's style with square corners.

It is `Style(...).over(self)`, so, as with `over`, naming the fill,
the stroke's colour or thickness, or a shadow's colour, offset,
blur, spread or inset switches that part back on if this style
switched it off. A part left out keeps its value; to switch a part
off, name its switch, such as `stroke_enabled=False`.

### `over`

```mojo
def over(self, base: Self) -> Self
```

This style layered over `base`: each part this style sets, and `base`'s for the rest. Applying the result is applying `base` and then this style, so a part named here switches on what `base` switched off: `Style(stroke=Color.RED).over(Style(stroke_enabled=False))` is stroked.

```mojo
var card = Style(fill=Color.WHITE, corner_radius=12)
var selected = Style(stroke=Color.BLUE, stroke_thickness=3)
var selected_card = selected.over(card)  # white, rounded, outlined
```
