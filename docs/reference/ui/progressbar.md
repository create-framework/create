# ProgressBar

```mojo
struct ProgressBar
```

A bar filled as far as `value` has got from `minimum` to `maximum`, such as a level loading, a health bar, or a cooldown. It reacts to nothing.

```mojo
# In `__init__`, building the `loading` field:
var loading = ProgressBar(0, rect=Rectangle((0, -100), 300, 20))

# In `update`: fill it as the level loads.
self.loading.value = self.loaded / self.total
self.loading.update(app, canvas)
canvas.draw(self.loading)
```

It runs from 0 to 1 unless given a `minimum` and `maximum`, in the order
a `Slider` takes them: `ProgressBar(30, 0, 100)`. A `value` outside them
it no further than its ends. `maximum` may be less than `minimum`, which
runs it the other way.

Each part is a line drawn in a style of its own, so its stroke is its
colour and thickness: `track` is the whole length, and `active_track`,
the line from the start to `value`, lies over it, taking what it leaves
unset from `track`. A `label` is drawn above the bar, at the top of
`rect`, and a `UI` gives it the room that takes.

Implements `Copyable`, `Deinitable`, `Drawable`, `Movable`, `Widget`.

## Fields

- `value: Float64`: How far it has got. Set it as what it shows moves on.
- `minimum: Float64`: The value at the left end: empty.
- `maximum: Float64`: The value at the right end: full.
- `rect: Rectangle`: Where it is, its label included: the bar runs across the middle of what its label leaves. A turned `rect` turns the bar.
- `track: Style`: The line along its whole length: its stroke is its colour and thickness.
- `active_track: Style`: The line from the start to `value`, over `track`, taking what it leaves unset from it.
- `label: String`: Text drawn above it, at the top of `rect`: none when empty.
- `label_style: Style`: Its label's text, over what `ui.set_style(label=)` sets.
- `enabled: Bool`: Whether it is shown as active. A disabled bar is faded.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    value: Number,
    minimum: Number = 0,
    maximum: Number = 1,
    rect: Rectangle = Rectangle(Point(Number(0), Number(0)), Number(-1.0E-300), Number(-1.0E-300), anchor=Align.CENTER, corner_radius=OptionalNumber(0), rotation=OptionalNumber(0)),
    *,
    track: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    active_track: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    label: String = "",
    label_style: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    enabled: Bool = True,
)
```

## Methods

### `update`

```mojo
def update(mut self, mut app: App, mut canvas: Canvas) raises
```

Work out its look from its fields: call it before drawing it.

It is drawn in the canvas's colours,
`canvas.color_scheme()`, its label in the canvas's font.

### `fraction`

```mojo
def fraction(self) -> Float64
```

How far along it is, from 0 when empty to 1 when full.

### `draw`

```mojo
def draw(self, mut canvas: Canvas)
```

Draw this onto `canvas`.
