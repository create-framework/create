# Button

```mojo
struct Button
```

A button with a line of text on it, which the mouse clicks.

Keep it in a field, so it remembers being pressed from one frame to the
next. Each frame, `update` it and then draw it, and ask it what
happened:

```mojo
# In `__init__`, building the `play` field:
var play = Button("Play", Rectangle((0, 0), 160, 48))

# In `update`:
self.play.update(app, canvas)
canvas.draw(self.play)
if self.play.just_clicked():
    self.start()
```

`just_clicked()` is the click: the button let go over it, after being
pressed on it. `just_pressed()` is the press, `is_pressed()` whether it is held,
and `is_hovered()` whether the pointer is over it.

It is filled in the colours' `primary` unless its `style` says
otherwise, and its style changes only what it sets:
`Style(corner_radius=0)` squares its corners. Four ready-made styles
give it a weight, from the main action to the quietest: `Button.FILLED`
(the look it has unless styled), `Button.TONAL`, `Button.OUTLINED`, and
`Button.TEXT`. Each names its colours by `ColorRole`, so it follows the
colours it is drawn in, and `with` changes one:
`Button.OUTLINED.with(corner_radius=0)`. It
steps lighter or darker while hovered and pressed, and fades while not
`enabled`, when it reacts to nothing.

Implements `Clickable`, `Copyable`, `Deinitable`, `Drawable`, `Hoverable`, `Movable`, `Widget`.

## Constants

- `FILLED = Style(fill=ColorRole.PRIMARY, stroke=ColorRole.OUTLINE, stroke_enabled=False, text_color=ColorRole.ON_PRIMARY)`: Filled in `primary`, with its text in `on_primary`: for the main action. A button looks like this unless styled.
- `TONAL = Style(fill=ColorRole.PRIMARY_CONTAINER, stroke=ColorRole.OUTLINE, stroke_enabled=False, text_color=ColorRole.ON_PRIMARY_CONTAINER)`: Filled in `primary_container`, a paler tint of `primary`: for a secondary action.
- `OUTLINED = Style(fill_enabled=False, stroke=ColorRole.OUTLINE, stroke_thickness=1, text_color=ColorRole.PRIMARY)`: Outlined, unfilled, with its text in `primary`: for a less important action.
- `TEXT = Style(fill_enabled=False, stroke=ColorRole.OUTLINE, stroke_enabled=False, text_color=ColorRole.PRIMARY)`: Only its text, in `primary`: for the quietest actions, such as a list of choices.

## Fields

- `text: String`: The text on it.
- `rect: Rectangle`: Where it is, and how big. A turned `rect` turns the button, its text included.
- `style: Style`: Its own style, over its default look.
- `enabled: Bool`: Whether it reacts to the mouse. A disabled button is faded.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    text: String,
    rect: Rectangle = Rectangle(Point(Number(0), Number(0)), Number(-1.0E-300), Number(-1.0E-300), anchor=Align.CENTER, corner_radius=OptionalNumber(0), rotation=OptionalNumber(0)),
    *,
    style: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    enabled: Bool = True,
)
```

## Methods

### `update`

```mojo
def update(mut self, mut app: App, mut canvas: Canvas) raises
```

Read what the mouse did to it this frame, and work out its look: call it before drawing it.

It is drawn in the canvas's colours,
`canvas.color_scheme()`, its text in the canvas's font.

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
