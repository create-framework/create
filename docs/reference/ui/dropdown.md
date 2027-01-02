# Dropdown

```mojo
struct Dropdown
```

A field showing the chosen one of its options, which opens a list of them all when clicked, drawn over everything else. Use it to choose one of many options, such as a screen resolution, where a `ChoiceGroup` would take too much room.

```mojo
# In `__init__`, building the `resolution` field:
var resolution = Dropdown(
    ["1280 × 720", "1920 × 1080", "2560 × 1440"],
    Rectangle((0, 0), 220, 40),
)

# In `update`: drawn last, so its list is drawn over the rest.
self.resolution.update(app, canvas)
canvas.draw(self.resolution)
if self.resolution.just_changed():
    self.apply(self.resolution.selected)
```

A click on the field opens the list; a click on an item chooses it and
closes the list, and a click anywhere else closes it without choosing.
The list opens below the field, or above it where that leaves more
room, and shows at most `max_items` at once: the mouse wheel scrolls
the rest into view. While the list is open, it counts as part of the
dropdown: `is_hovered()`, `just_pressed()`, `is_pressed()`, and `just_clicked()` answer
for the field and the list together.

In a `UI`, it works without a mouse too. While it has focus, Enter,
Space, or a gamepad's south button opens its list; then the up and down
arrows or the gamepad's push move the mark, Enter, Space, or the south
button choose the marked item, and Escape or the east button close the
list without choosing, keeping focus on it. Tab closes it and moves
on.

In a `UI`, its list is drawn after every other widget and outside any
scroll area's window, and while it is open, a click anywhere reaches
only the dropdown. On its own, draw it after everything else, and keep
a click that closes it from reaching what is beneath.

Each part is a shape drawn in a style of its own: `container`
is the field, a rectangle, and `text_style` the chosen option's text in
it; `list` is the open list, a rectangle, and `item_style` each item's
text, the chosen one in the accent colour. A `label` is drawn above the
field, at the top of `rect`, and a `UI` gives it the room that takes.

Implements `Clickable`, `Copyable`, `Deinitable`, `Drawable`, `Hoverable`, `Movable`, `Widget`.

## Fields

- `options: List[String]`: The options' text, in the order they are listed.
- `rect: Rectangle`: Where its field is, beneath its label if it has one. A turned `rect` turns the field, and the list opens below it in its own frame, turned with it.
- `selected: Int`: Which option is chosen, counted from 0. Set it to choose one from the program; outside the options, the field is empty.
- `max_items: Int`: The most items the open list shows at once.
- `container: Style`: The field, a rectangle.
- `text_style: Style`: The chosen option's text, in the field.
- `list: Style`: The open list, a rectangle.
- `item_style: Style`: Each item's text, the chosen one in the accent colour.
- `label: String`: Text drawn above it, at the top of `rect`: none when empty.
- `label_style: Style`: Its label's text, over what `ui.set_style(label=)` sets.
- `enabled: Bool`: Whether it reacts to the mouse. A disabled dropdown is faded and closed.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    var options: List[String],
    rect: Rectangle = Rectangle(Point(Number(0), Number(0)), Number(-1.0E-300), Number(-1.0E-300), anchor=Align.CENTER, corner_radius=OptionalNumber(0), rotation=OptionalNumber(0)),
    *,
    selected: Int = Int(0),
    max_items: Int = Int(6),
    container: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    text_style: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    list: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    item_style: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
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

Read what the mouse did to it this frame, opening, choosing, and closing, and work out its look: call it before drawing it.

It is drawn in the canvas's colours,
`canvas.color_scheme()`, its text in the canvas's font.

### `is_open`

```mojo
def is_open(self) -> Bool
```

Whether its list is open.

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
