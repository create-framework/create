# Tabs

```mojo
struct Tabs
```

A row of tabs, one of them selected, for switching between pages of a menu: the selected one's text in the accent colour, with a line beneath it.

In a `UI`, a widget added to the tabs with `page=` is the page of that
tab, shown beneath them while it is selected:

```mojo
# In `__init__`, building the `ui` field: a page for each tab.
var tabs = ui.add(Tabs(["General", "Audio"]), column)
var general = ui.add(Column(), tabs, page=0)
var audio = ui.add(Column(), tabs, page=1)
```

A click on a tab selects it. In a `UI`, the left and right arrows and
a gamepad's push move the selection while it has focus. The tabs share
its width equally, the first at the left.

Each part is a shape drawn in a style of its own: `tab` is each tab, a
rectangle with its text, with no fill or outline unless its style
gives one; `selected_tab` is the selected one, taking what it leaves
unset from `tab`; `indicator` is the line beneath the selected tab, so
its stroke is its colour and thickness; and `divider` is a faint line
beneath them all, which the indicator sits on.

Implements `Clickable`, `Container`, `Copyable`, `Deinitable`, `Drawable`, `Hoverable`, `Movable`, `Widget`.

## Constants

- `Align = ColumnAlign`: What the `align` of a page added to it is.

## Fields

- `options: List[String]`: The tabs' text, the first at the left.
- `rect: Rectangle`: Where it is: the tabs share its width. A turned `rect` turns it, its text included.
- `selected: Int`: Which tab is selected, counted from 0 at the left. Set it to select one from the program; outside the tabs, none is.
- `tab: Style`: Each tab, a rectangle with its text: no fill or outline unless given one.
- `selected_tab: Style`: The selected tab, taking what it leaves unset from `tab`.
- `indicator: Style`: The line beneath the selected tab: its stroke is its colour and thickness.
- `divider: Style`: The faint line beneath all the tabs, which the indicator sits on.
- `enabled: Bool`: Whether it reacts to the mouse. Disabled tabs are faded.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    var options: List[String],
    rect: Rectangle = Rectangle(Point(Number(0), Number(0)), Number(-1.0E-300), Number(-1.0E-300), anchor=Anchor.CENTER, corner_radius=OptionalNumber(0), rotation=OptionalNumber(0)),
    *,
    selected: Int = Int(0),
    tab: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), line_spacing=OptionalNumber(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    selected_tab: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), line_spacing=OptionalNumber(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    indicator: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), line_spacing=OptionalNumber(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    divider: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), line_spacing=OptionalNumber(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    enabled: Bool = True,
)
```

## Methods

### `update`

```mojo
def update(mut self, mut app: App, mut canvas: Canvas) raises
```

Read what the mouse did to it this frame, selecting the tab clicked, and work out its look: call it before drawing it.

It is drawn in the canvas's colours,
`canvas.color_scheme()`.

### `selected_text`

```mojo
def selected_text(self) -> String
```

The selected tab's text, or an empty string when none is.

### `just_changed`

```mojo
def just_changed(self) -> Bool
```

Whether its last `update` selected another tab.

### `is_hovered`

```mojo
def is_hovered(self) -> Bool
```

Whether the pointer is over it, as of its last `update`.

### `just_pressed`

```mojo
def just_pressed(self) -> Bool
```

Whether the left button went down over it this frame.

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
