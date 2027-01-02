# Slider

```mojo
struct Slider
```

A handle on a track, dragged to set `value` between `minimum` and `maximum`: 0 and 1 unless given.

```mojo
# In `__init__`, building the `volume` field:
var volume = Slider(0.8, rect=Rectangle((0, 0), 240, 32))

# In `update`:
self.volume.update(app, canvas)
canvas.draw(self.volume)
if self.volume.just_changed():
    self.audio.set_volume(self.volume.value)
```

Pressing anywhere in `rect` moves the handle there, and dragging moves
it on, even once the pointer leaves `rect`. `step` rounds the value to
multiples of it counted from `minimum`. Updating it stops the program
when `step` isn't finite and more than 0, or when `minimum` or `maximum`
isn't finite. A
`value` outside `minimum` to `maximum` is drawn at the nearer end, and
left as it is until dragged. `maximum` may be less than `minimum`, which
runs the slider the other way.

Each part is a shape drawn in a style of its own: `track` is a line
across `rect`, so its stroke is the track's colour and thickness;
`active_track` is the line from the start to the handle, over `track`,
taking what it leaves unset from it; and `handle` is a rectangle, so its
fill is its colour, its stroke its outline, and its `corner_radius` how
round it is: half its size makes it round, and 0 square.

The handle is `handle_size` wide and tall, or `handle_width` by
`handle_height` when given both, such as a thin upright handle; half
the `UI`'s `control_height` square unless given. Its centre runs from
half its width inside the left end of `rect` to as far inside the right
end, so the whole handle stays inside `rect`.

A `label` is drawn above the track, at the top of `rect`, which then has
to be taller by a line of text. A `UI` gives it that room.

Implements `Clickable`, `Copyable`, `Deinitable`, `Drawable`, `Hoverable`, `Movable`, `Widget`.

## Fields

- `value: Float64`: The value it sets. Set it to move the handle from the program.
- `minimum: Float64`: The value at the left end.
- `maximum: Float64`: The value at the right end.
- `rect: Rectangle`: Where it is, its label included: the track runs across the middle of what its label leaves, and a press anywhere there moves the handle. A turned `rect` turns the track, and the arrow nearest its turned direction steps it.
- `step: OptionalNumber`: What the value is rounded to a multiple of, from `minimum`; `None` for any value.
- `track: Style`: The line across `rect`: its stroke is the track's colour and thickness.
- `active_track: Style`: The line from the start to the handle, over `track`, taking what it leaves unset from it.
- `handle: Style`: The handle, a rectangle: its fill is its colour, its stroke its outline, and its `corner_radius` how round it is.
- `handle_width: OptionalNumber`: How wide the handle is; `None` for half the `control_height`.
- `handle_height: OptionalNumber`: How tall the handle is; `None` for half the `control_height`.
- `label: String`: Text drawn above it, at the top of `rect`: none when empty.
- `label_style: Style`: Its label's text, over what `ui.set_style(label=)` sets.
- `enabled: Bool`: Whether it reacts to the mouse. A disabled slider is faded.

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
    step: OptionalNumber = None,
    track: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    active_track: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    handle: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    handle_size: OptionalNumber = None,
    label: String = "",
    label_style: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    enabled: Bool = True,
)
```

A slider whose handle is `handle_size` square, or half the `control_height` when not given.

```mojo
@staticmethod
def __init__(
    out self,
    value: Number,
    minimum: Number = 0,
    maximum: Number = 1,
    rect: Rectangle = Rectangle(Point(Number(0), Number(0)), Number(-1.0E-300), Number(-1.0E-300), anchor=Align.CENTER, corner_radius=OptionalNumber(0), rotation=OptionalNumber(0)),
    *,
    handle_width: Number,
    handle_height: Number,
    step: OptionalNumber = None,
    track: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    active_track: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    handle: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    label: String = "",
    label_style: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    enabled: Bool = True,
)
```

A slider whose handle is `handle_width` wide and `handle_height` tall, such as a thin upright one.

## Methods

### `update`

```mojo
def update(mut self, mut app: App, mut canvas: Canvas) raises
```

Read what the mouse did to it this frame, moving the handle while it is dragged, and work out its look: call it before drawing it. A `step` or a range it can't use stops the program.

It is drawn in the canvas's colours,
`canvas.color_scheme()`, its label in the canvas's font.

### `just_changed`

```mojo
def just_changed(self) -> Bool
```

Whether its last `update` changed `value`.

### `is_hovered`

```mojo
def is_hovered(self) -> Bool
```

Whether the pointer is over it, as of its last `update`.

### `just_pressed`

```mojo
def just_pressed(self) -> Bool
```

Whether it was pressed this frame: the left button went down over it. In a `UI`, a widget that Enter, Space, or a gamepad's south button press as a click does (a button, checkbox, switch, or dropdown) reports that too, in the same frame as its click.

### `is_pressed`

```mojo
def is_pressed(self) -> Bool
```

Whether it is held: pressed on it, and the button not let go since, wherever the pointer has moved. It is not whether a checkbox is ticked or a switch is on: those are `checked` and `on`.

### `just_clicked`

```mojo
def just_clicked(self) -> Bool
```

Whether it was clicked this frame: let go over it, after being pressed on it. A press that starts elsewhere doesn't count. In a `UI`, a widget that Enter, Space, or a gamepad's south button press as a click does (a button, checkbox, switch, or dropdown) reports that too.

### `draw`

```mojo
def draw(self, mut canvas: Canvas)
```

Draw this onto `canvas`.
