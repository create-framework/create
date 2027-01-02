# NumberField

```mojo
struct NumberField
```

A number between `minimum` and `maximum`, typed into a field or stepped with the − and + buttons beside it, such as a count of players or a volume in whole percent.

```mojo
# In `__init__`, building the `players` field:
var players = NumberField(2, 1, 8, Rectangle((0, 0), 220, 40))

# In `update`:
self.players.update(app, canvas)
canvas.draw(self.players)
if self.players.just_changed():
    self.seats = Int(self.players.value)
```

Typing works as in a `TextField`. What was typed becomes the value on
Enter, or when the field loses focus: kept within the range and rounded
to its decimal places. Text that isn't a number puts the value back as
it was, and a field nothing was typed into keeps the value, one the
program set meanwhile included. The − and + buttons step the value by
`step`, from the number typed so far, and so do the up and down arrows
while the field has focus, and a gamepad's push left or right in a `UI`.
`is_hovered()`, `just_pressed()`, `is_pressed()`, and `just_clicked()`
answer for the field and both buttons together.

It is rounded to as many decimal places as `step` has, so a `step` of
0.25 shows `0.50`, unless `decimals` says otherwise. `minimum` and
`maximum` may be given either way round, and either may be infinite, for
a number with no limit on that side. Updating it stops the program when
`step` isn't finite and more than 0, when it is too small to change the
last of the places `decimals` gives, or when an end of the range is NaN.

`focus()`, `clear_focus()`, and `is_focused()` work as a `TextField`'s
do, and `placeholder` shows while the field is empty, once its number has
been deleted: what to type, such as `1 to 8`.

Its parts: `container` and `text_style` are the field's, as a text
field's are, and `buttons` is the style of both buttons, as a button's
`style` is. A `label` is drawn above the field, at the top of `rect`, and
a `UI` gives it the room that takes.

Implements `Clickable`, `Copyable`, `Deinitable`, `Drawable`, `Hoverable`, `Movable`, `Widget`.

## Fields

- `value: Float64`: The number. Set it to change it from the program; the field shows it while it doesn't have focus.
- `minimum: Float64`: The smallest value it takes.
- `maximum: Float64`: The largest value it takes.
- `rect: Rectangle`: Where it is: the field, then the − and + buttons at its right end, all beneath its label if it has one. A turned `rect` turns all three, their text included.
- `step: Float64`: How far the buttons, the arrows, and a gamepad step the value.
- `decimals: Optional[Int]`: How many places after the point the value is rounded to and shown with: whole numbers at 0, and as many places as `step` has when `None`.
- `placeholder: String`: Shown in a fainter colour while the field is empty: once its number has been deleted, before another is typed.
- `container: Style`: Its field, as a text field's `container` is.
- `text_style: Style`: Its field's text, as a text field's `text_style` is.
- `buttons: Style`: The style of both its buttons, as a button's `style` is.
- `label: String`: Text drawn above it, at the top of `rect`: none when empty.
- `label_style: Style`: Its label's text, over what `ui.set_style(label=)` sets.
- `enabled: Bool`: Whether it reacts to the mouse and keyboard. A disabled field is faded.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    value: Number,
    minimum: Number,
    maximum: Number,
    rect: Rectangle = Rectangle(Point(Number(0), Number(0)), Number(-1.0E-300), Number(-1.0E-300), anchor=Align.CENTER, corner_radius=OptionalNumber(0), rotation=OptionalNumber(0)),
    *,
    step: OptionalNumber = None,
    decimals: Optional[Int] = None,
    placeholder: String = "",
    container: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    text_style: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    buttons: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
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

Read what the mouse and keyboard did to it this frame, and work out its look: call it before drawing it. A `step` or a range it can't use stops the program.

It is drawn in the canvas's colours,
`canvas.color_scheme()`, its text in the canvas's font.

### `is_focused`

```mojo
def is_focused(self) -> Bool
```

Whether it has focus, so typing goes into it.

### `focus`

```mojo
def focus(mut self)
```

Give it focus, as a click on its field would, from its next `update`. A disabled field takes none.

In a `UI`, `ui[number].focus()` does what `ui.focus(number)` does, at
the `UI`'s next `update`.

### `clear_focus`

```mojo
def clear_focus(mut self)
```

Take focus away from it, as a click elsewhere would: what was typed becomes the value at its next `update`.

In a `UI`, `ui[number].clear_focus()` takes focus away from it at the
`UI`'s next `update`.

### `set_focused`

```mojo
def set_focused(mut self, focused: Bool)
```

Give it focus, or take it away, as `focused` says: for a condition. For a fixed choice, `focus()` and `clear_focus()` read better.

### `just_changed`

```mojo
def just_changed(self) -> Bool
```

Whether its last `update` changed `value`, by typing, a button, an arrow, or a gamepad.

### `draw`

```mojo
def draw(self, mut canvas: Canvas)
```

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
