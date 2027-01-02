# Style

```mojo
struct Style
```

A set of style changes: how something is painted, independent of where it goes. Each part is optional, and a part left unset changes nothing.

The canvas holds a whole style, set piece by piece through `canvas.fill`,
`canvas.stroke`, and the other style calls, read by every render call
until changed. Every frame starts from the style `__init__` left. A `Style` is a reusable set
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

Each part is read with the method of the same name, such as
`card.corner_radius()`, which is `None` when the style leaves the part
unset. A style never changes once built, so copies share its parts; to
change a part, build a new style with `with`.

`corner_radius` rounds the shapes the canvas builds from numbers
(`canvas.rectangle(p, w, h)`, `triangle`, `polygon`, and `sector`) unless
the call names its own `corner_radius`. A shape value carries its own
radius, so `canvas.draw(shape)` and `canvas.clip(shape)` ignore the
style's: what is drawn from a shape is what its `contains` tests.

Each keyword is named after the canvas's style call that sets the same
part, such as `canvas.fill(...)` or `canvas.fill_enabled(...)`, and acts
like it when the style is applied: naming any part of the fill, stroke, or shadow
switches it on (a part, not a modifier such as `stroke_alignment`,
`stroke_cap`, `stroke_join`, `stroke_dash`, or `corner_radius`), unless `fill_enabled`,
`stroke_enabled`, or `shadow_enabled` says otherwise, so
`Style(shadow=Color.RED, shadow_enabled=False)` keeps a shadow ready but
off. `fill` takes a colour, a role, a `Gradient`, a `Pattern`, an
`Image`, or a `Shader`, as `canvas.fill` does.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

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
    line_spacing: OptionalNumber = None,
    text_alignment: Optional[TextAlign] = None,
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

### `fill`

```mojo
def fill(self) -> OptionalFill
```

The fill: a colour, a role, a `Gradient`, a `Pattern` (an image given as the fill is a covering one), or a shader, if set.

### `fill_enabled`

```mojo
def fill_enabled(self) -> Optional[Bool]
```

Whether the fill is switched on or off, if set.

### `stroke`

```mojo
def stroke(self) -> OptionalColor
```

The stroke's colour or role, if set.

### `stroke_thickness`

```mojo
def stroke_thickness(self) -> Optional[Float64]
```

The stroke's thickness, if set.

### `stroke_enabled`

```mojo
def stroke_enabled(self) -> Optional[Bool]
```

Whether the stroke is switched on or off, if set.

### `stroke_alignment`

```mojo
def stroke_alignment(self) -> Optional[StrokeAlign]
```

Where a region's stroke sits against its edge, if set.

### `stroke_cap`

```mojo
def stroke_cap(self) -> Optional[StrokeCap]
```

How the open ends of lines and curves are finished, if set.

### `stroke_join`

```mojo
def stroke_join(self) -> Optional[StrokeJoin]
```

How a stroke turns a corner, if set.

### `stroke_dash`

```mojo
def stroke_dash(self) -> Optional[StrokeDash]
```

How the stroke is broken into dashes, if set.

### `corner_radius`

```mojo
def corner_radius(self) -> Optional[Float64]
```

How far the shapes the canvas builds from numbers are rounded, if set.

### `text_color`

```mojo
def text_color(self) -> OptionalColor
```

The colour or role text is drawn in, if set.

### `font`

```mojo
def font(self) -> Optional[Font]
```

The face text is drawn in, if set.

### `font_size`

```mojo
def font_size(self) -> Optional[Float64]
```

The size text is drawn at, if set.

### `font_weight`

```mojo
def font_weight(self) -> Optional[FontWeight]
```

The weight text is drawn in, if set.

### `italic`

```mojo
def italic(self) -> Optional[Bool]
```

Whether text is drawn italic, if set.

### `line_spacing`

```mojo
def line_spacing(self) -> Optional[Float64]
```

How far apart lines of text are, as a multiple of the font's own line height, if set.

### `text_alignment`

```mojo
def text_alignment(self) -> Optional[TextAlign]
```

Which point of the text its position anchors, if set.

### `tint`

```mojo
def tint(self) -> OptionalColor
```

The colour everything drawn is multiplied by, if set.

### `opacity`

```mojo
def opacity(self) -> Optional[Float64]
```

How opaque what is drawn is, from 0 to 1, if set.

### `blend_mode`

```mojo
def blend_mode(self) -> Optional[BlendMode]
```

How what is drawn combines with what is under it, if set.

### `shadow`

```mojo
def shadow(self) -> OptionalColor
```

The shadow's colour or role, if set.

### `shadow_offset`

```mojo
def shadow_offset(self) -> Optional[Vector]
```

How far the shadow is moved from the shape, if set.

### `shadow_blur`

```mojo
def shadow_blur(self) -> Optional[Float64]
```

How far the shadow's edge is blurred, if set.

### `shadow_spread`

```mojo
def shadow_spread(self) -> Optional[Float64]
```

How far the shadow grows past the shape, if set.

### `shadow_inset`

```mojo
def shadow_inset(self) -> Optional[Bool]
```

Whether the shadow falls inside the shape, if set.

### `shadow_follows_transform`

```mojo
def shadow_follows_transform(self) -> Optional[Bool]
```

Whether the shadow's offset turns and scales with the transform, if set.

### `shadow_enabled`

```mojo
def shadow_enabled(self) -> Optional[Bool]
```

Whether the shadow is switched on or off, if set.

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
    line_spacing: OptionalNumber = None,
    text_alignment: Optional[TextAlign] = None,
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
the stroke's colour or thickness, or any of the shadow's parts
switches that part back on if this style switched it off. A part
left out keeps its value; to switch a part off, name its switch,
such as `stroke_enabled=False`.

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

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

Whether the two set the same parts to the same values. A part one of them leaves unset is not the same as that part set to its default. Fonts and images are the same when one is a copy of the other, rather than loaded twice.

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
