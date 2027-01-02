# TextField

```mojo
struct TextField
```

A field to type a line of text into.

A click gives it focus and places the caret under the pointer; while it
has focus, typing and the editing keys change its text, Enter submits
it, and a click elsewhere or Escape (`Action.UI_BACK`) takes its focus
away. While it has focus it takes typed text, whatever
`app.input.set_text_input_enabled` last set; when it loses focus, text
input goes back to that setting.

```mojo
# In `__init__`, building the `name` field:
var name = TextField(
    rect=Rectangle((0, 0), 320, 40), placeholder="Your name"
)

# In `update`:
self.name.update(app, canvas)
canvas.draw(self.name)
if self.name.just_submitted():
    self.start_game(self.name.text())
```

`text()` is what has been typed, and `set_text` replaces it. The editing
methods (`insert`, `delete_backward`, `select_all`, `copy_selection`,
`paste`, and the rest) edit it as the keys do, so a program can drive it from
buttons of its own; `just_changed()` reports their edits at the next
`update`, as it does typing.

Each part is drawn in a style of its own: `container` is the field, a
rectangle, and `focused_container` is layered over it while it has
focus (by default its outline turns `primary` and twice as thick);
`text_style` is the typed text and `placeholder_style` the placeholder,
which takes what it leaves unset from `text_style`; `caret` is a line,
so its stroke is the caret's colour and width; and `selection` is the
rectangle behind selected text.

A `label` is drawn above the field, at the top of `rect`, and a `UI` gives
it the room that takes: `TextField(label="Name")`.

Implements `Clickable`, `Copyable`, `Deinitable`, `Drawable`, `Hoverable`, `Movable`, `Widget`.

## Fields

- `rect: Rectangle`: Where it is, and how big. A turned `rect` turns it, its text and caret included; the arrows still move the caret along the text.
- `placeholder: String`: Shown in a fainter colour while the field is empty.
- `padding: Float64`: The gap between the field's sides and its text.
- `container: Style`: The field, a rectangle.
- `focused_container: Style`: Layered over `container` while it has focus: by default its outline turns `primary` and twice as thick.
- `text_style: Style`: The typed text.
- `placeholder_style: Style`: The placeholder, taking what it leaves unset from `text_style`.
- `caret: Style`: The caret, a line: its stroke is its colour and width.
- `selection: Style`: The rectangle behind selected text.
- `label: String`: Text drawn above it, at the top of `rect`: none when empty.
- `label_style: Style`: Its label's text, over what `ui.set_style(label=)` sets.
- `enabled: Bool`: Whether it reacts to the mouse and keyboard. A disabled field is faded, and loses focus.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    text: String = "",
    rect: Rectangle = Rectangle(Point(Number(0), Number(0)), Number(-1.0E-300), Number(-1.0E-300), anchor=Align.CENTER, corner_radius=OptionalNumber(0), rotation=OptionalNumber(0)),
    *,
    placeholder: String = "",
    max_length: Optional[Int] = None,
    padding: OptionalNumber = None,
    container: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    focused_container: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    text_style: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    placeholder_style: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    caret: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    selection: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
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

Read what the mouse and keyboard did to it this frame, taking focus on a click and typing while it has it, and work out its look: call it before drawing it.

It is drawn in the canvas's colours,
`canvas.color_scheme()`, its text in the canvas's font.

### `text`

```mojo
def text(self) -> String
```

What has been typed.

### `set_text`

```mojo
def set_text(mut self, text: String)
```

Replace what has been typed with `text`. A caret at the end of the old text, or in an empty field, goes to the end of `text`, so typing carries on after it; one further in stays where it was, kept inside `text`. Not reported by `just_changed()`: the program made the change. It is kept whole, even past `max_length`, which limits only typing and pasting.

### `max_length`

```mojo
def max_length(self) -> Optional[Int]
```

The most characters typing and pasting can bring it to; `None` for no limit.

### `set_max_length`

```mojo
def set_max_length(mut self, length: Optional[Int])
```

Limit what typing and pasting can add. `None` removes the limit. The field keeps the text it already holds.

### `is_focused`

```mojo
def is_focused(self) -> Bool
```

Whether it has focus, so typing reaches it.

### `focus`

```mojo
def focus(mut self)
```

Give it focus, as a click on it would. It switches text input on at its next `update`. A disabled field takes none.

In a `UI`, `ui[field].focus()` does what `ui.focus(field)` does, at
the `UI`'s next `update`.

### `clear_focus`

```mojo
def clear_focus(mut self)
```

Take focus away from it, as a click elsewhere would. It switches text input back as the program set it at its next `update`.

In a `UI`, `ui[field].clear_focus()` takes focus away from it at the
`UI`'s next `update`.

### `set_focused`

```mojo
def set_focused(mut self, focused: Bool)
```

Give it focus, or take it away, as `focused` says: for a condition, such as keeping focus on a field while a round lasts. For a fixed choice, `focus()` and `clear_focus()` read better.

### `just_changed`

```mojo
def just_changed(self) -> Bool
```

Whether its text changed between its last two `update`s, by typing or through the editing methods.

### `just_submitted`

```mojo
def just_submitted(self) -> Bool
```

Whether Enter, the main one or the keypad's, was pressed in it at its last `update`.

### `before_caret`

```mojo
def before_caret(self) -> String
```

The text left of the caret: what to measure to place it.

### `after_caret`

```mojo
def after_caret(self) -> String
```

The text right of the caret.

### `selected_text`

```mojo
def selected_text(self) -> String
```

The selected text, empty when nothing is.

### `before_selection`

```mojo
def before_selection(self) -> String
```

The text left of the selection: what to measure to place its highlight, and where typing lands. The same as `before_caret` when nothing is selected.

### `insert`

```mojo
def insert(mut self, typed: String)
```

Put `typed` in place of the selection, or at the caret.

### `delete_backward`

```mojo
def delete_backward(mut self)
```

Delete the selection, or the character left of the caret.

### `delete_forward`

```mojo
def delete_forward(mut self)
```

Delete the selection, or the character right of the caret.

### `move_left`

```mojo
def move_left(mut self, *, select: Bool = False)
```

Move the caret one character left, as Left does: to the start of the selection, with one and not `select`. With `select`, stretch the selection instead.

### `move_right`

```mojo
def move_right(mut self, *, select: Bool = False)
```

Move the caret one character right, as Right does: to the end of the selection, with one and not `select`. With `select`, stretch the selection instead.

### `move_word_left`

```mojo
def move_word_left(mut self, *, select: Bool = False)
```

Move the caret to the start of the word on its left, as Ctrl+Left does (Option+Left on macOS), stretching the selection with `select`.

### `move_word_right`

```mojo
def move_word_right(mut self, *, select: Bool = False)
```

Move the caret to the end of the word on its right, as Ctrl+Right does (Option+Right on macOS), stretching the selection with `select`.

### `move_to_start`

```mojo
def move_to_start(mut self, *, select: Bool = False)
```

Move the caret to the start of the text, as Home does, stretching the selection with `select`.

### `move_to_end`

```mojo
def move_to_end(mut self, *, select: Bool = False)
```

Move the caret to the end of the text, as End does, stretching the selection with `select`.

### `select_all`

```mojo
def select_all(mut self)
```

Select the whole text, as Ctrl+A does (Cmd+A on macOS).

### `copy_selection`

```mojo
def copy_selection(self, mut app: App)
```

Put the selection on the clipboard, if there is one, as Ctrl+C does (Cmd+C on macOS). `copy()`, without `app`, copies the field itself, as it does any value.

### `cut_selection`

```mojo
def cut_selection(mut self, mut app: App)
```

Put the selection on the clipboard and delete it, as Ctrl+X does (Cmd+X on macOS).

### `paste`

```mojo
def paste(mut self, app: App)
```

Insert the clipboard's text, as if typed.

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
