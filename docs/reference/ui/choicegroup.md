# ChoiceGroup

```mojo
struct ChoiceGroup
```

A few options, one under the other, of which one is chosen: each a circle with its text, the chosen one's circle with a dot in it. Other toolkits call these radio buttons.

```mojo
# In `__init__`, building the `difficulty` field:
var difficulty = ChoiceGroup(
    ["Easy", "Normal", "Hard"], Rectangle((0, 0), 200, 120), selected=1
)

# In `update`:
self.difficulty.update(app, canvas)
canvas.draw(self.difficulty)
if self.difficulty.just_changed():
    self.start_level(self.difficulty.selected)
```

A click on an option chooses it. In a `UI`, the up and down arrows, or
left and right on a gamepad, move the choice while it has focus. Each
option takes an equal share of its rectangle's height, the first at the
top. A `Dropdown` suits a longer list, and a column of `Checkbox`es
suits choosing several.

Each part is a shape drawn in a style of its own: `circle` is each
option's circle, an outline unless its style fills it;
`selected_circle` is the chosen option's, taking what it leaves unset
from `circle`; `dot` is a point in the chosen circle, so its stroke is
its colour and its `stroke_thickness` its diameter; and `text_style` is
the options' text. A `label` is drawn above the options, at the top of
`rect`, and a `UI` gives it the room that takes.

Implements `Clickable`, `Copyable`, `Deinitable`, `Drawable`, `Hoverable`, `Movable`, `Widget`.

## Fields

- `options: List[String]`: The options' text, the first at the top.
- `rect: Rectangle`: Where it is, its label included: the options share the height its label leaves, their circles against its left edge. A turned `rect` turns it, its text included.
- `selected: Int`: Which option is chosen, counted from 0 at the top. Set it to choose one from the program; outside the options, none is.
- `circle: Style`: Each option's circle: an outline unless its style fills it.
- `selected_circle: Style`: The chosen option's circle, taking what it leaves unset from `circle`.
- `dot: Style`: The dot in the chosen circle, a point: its stroke is its colour, and its `stroke_thickness` its diameter.
- `text_style: Style`: The options' text.
- `label: String`: Text drawn above it, at the top of `rect`: none when empty.
- `label_style: Style`: Its label's text, over what `ui.set_style(label=)` sets.
- `enabled: Bool`: Whether it reacts to the mouse. A disabled group is faded.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    var options: List[String],
    rect: Rectangle = Rectangle(Point(Number(0), Number(0)), Number(-1.0E-300), Number(-1.0E-300), anchor=Align.CENTER, corner_radius=OptionalNumber(0), rotation=OptionalNumber(0)),
    *,
    selected: Int = Int(0),
    circle: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    selected_circle: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    dot: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    text_style: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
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

Read what the mouse did to it this frame, choosing the option clicked, and work out its look: call it before drawing it.

It is drawn in the canvas's colours,
`canvas.color_scheme()`, its text in the canvas's font.

### `selected_text`

```mojo
def selected_text(self) -> String
```

The chosen option's text, or an empty string when none is.

### `just_changed`

```mojo
def just_changed(self) -> Bool
```

Whether its last `update` chose another option.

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
