# UI

```mojo
struct UI
```

Widgets kept together: added once, then updated and drawn each frame in one call each.

```mojo
# In `__init__`, building the `ui` field and keeping a handle:
var ui = UI()
var card = ui.add(Panel())  # fitted round what is in it
_ = ui.add(Label("Ready?"), card)
var play = ui.add(Button("Play"), card)

# In `update`:
self.ui.update(app, canvas)
with canvas.overlay():  # on the screen; leave it out to draw in the world
    canvas.draw(self.ui)
if self.ui[self.play].just_clicked():
    self.start()
```

A widget added inside another is drawn after it, so on top of it, and
takes the look of what it sits on: text on a panel takes the panel's
content colour.

A widget added with no `rect` of its own is sized by the tree every
frame, to the size it prefers, unless what it is in places it: a
`Column` stacks what is inside it, a `Row` sets it side by side, a
`Panel` stacks it down its inside as a column does, or sets it side by
side as a row does with `orientation=Orientation.HORIZONTAL`, and a
`ScrollArea` stacks it as a column does and shows the part that fits. A
panel with no size fits round what is inside it. Where widgets overlap, only the
topmost under the pointer reacts to it, and a `Panel` covers what is
beneath it.

`ui.hide(handle)` hides a widget and everything inside it until
it is shown again, and `ui.remove(handle)` takes them out of the tree for
good.

`update` hit-tests through `canvas.to_local`, so call it in the same
transform and camera the tree is drawn in.

Implements `Deinitable`, `Drawable`, `Movable`.

## Constructors

```mojo
@staticmethod
def __init__(out self, *, player: Optional[Int] = None)
```

A tree whose focus any gamepad moves, unless `player` names one, as each player's menu in a split-screen game would.

## Methods

### `add`

```mojo
def add[W: Copyable](mut self, var widget: W) -> WidgetHandle[W]
```

Add `widget` at the top level, drawn above everything added before it. It is a `Button`, `Checkbox`, `Switch`, `ChoiceGroup`, `Tabs`, `Label`, `Panel`, `Slider`, `NumberField`, `Dropdown`, `TextField`, `Picture`, `ProgressBar`, `Column`, `Row`, `Space`, or `ScrollArea`; anything else doesn't compile.

```mojo
def add[W: Copyable, P: Copyable](
    mut self,
    var widget: W,
    parent: WidgetHandle[P],
    *,
    grow: OptionalNumber = None,
    width: OptionalNumber = None,
    height: OptionalNumber = None,
    align: Optional[Align] = None,
    page: Optional[Int] = None,
) -> WidgetHandle[W]
```

Add `widget` inside `parent`: drawn after it and after what was added inside it before, and in the look of what it sits on. Only a `Panel`, `Column`, `Row`, `ScrollArea`, or `Tabs` can be a parent; anything else doesn't compile.

A widget added with a `rect` of its own is placed by hand, and its
`rect` is measured from `parent`: its position is how far it is from
`parent`'s centre, as if `parent` were upright, so it moves, turns,
and scrolls with `parent`. Each layout then sets the widget's `rect`
to where it is on the canvas, so `ui[handle].rect` reads where it
is. Move it with `place`, measured from `parent`, or by setting its
`rect`, on the canvas.

```mojo
# In `__init__`: a close button in the sign's top-right corner,
# wherever the sign is or turns.
var sign = ui.add(Panel(Rectangle((300, 120), 240, 140)))
var close = ui.add(Button("x", Rectangle((105, 55), 24, 24)), sign)
```

In a column or row, `width` and `height` set the size it starts
from, in place of the one it prefers, so two buttons given the same
`width` are as wide as each other:

```mojo
# In `__init__`: two buttons of one width, side by side.
var buttons = ui.add(Row(), column)
var ok = ui.add(Button("OK"), buttons, width=120)
var cancel = ui.add(Button("Cancel"), buttons, width=120)
```

The room a column or row has left over, once each widget has the
size it starts from, goes to the widgets added with a `grow`, in
proportion to it. A `width` of 0 with a `grow` gives exact shares:
`grow=1` and `grow=3` take a quarter and three quarters. `align`
sets where it sits across the column or row, in place of the
column's or row's own `align`, and a widget given a `width` in a
column, or a `height` in a row, is centred across it unless aligned.
A negative or NaN `grow`, `width`, or `height` stops the program,
and so does any of the four given with a widget that has a `rect` of
its own, which the column or row doesn't place.

Added to `Tabs`, `widget` is the page of the tab `page` counts from
0 at the left, shown beneath the tabs while that tab is selected and
hidden while another is, so the tabs switch their pages themselves.
Pages stack as in a column, and the tabs and their selected page
take room in what the tabs are in as one:

```mojo
# In `__init__`: two pages, one under each tab.
var tabs = ui.add(Tabs(["General", "Audio"]), panel)
var general = ui.add(Column(), tabs, page=0)
var audio = ui.add(Column(), tabs, page=1)
```

A widget added to `Tabs` without a `page`, a `page` given for any
other parent, or a negative `page` stops the program.

### `get`

```mojo
def get[W: Copyable](self, handle: WidgetHandle[W]) -> W
```

A copy of the widget `handle` names, to read: as many can be read in one expression as you like, as in `Vector(ui.get(x).value, ui.get(y).value)`. Changing the copy changes nothing in the `UI`; change a widget through `ui[handle]`.

### `remove`

```mojo
def remove[W: Copyable](mut self, handle: WidgetHandle[W])
```

Take the widget `handle` names out of the tree, and everything inside it, for good: they are no longer laid out, updated, or drawn, and the focus leaves them. Their handles name nothing afterwards, so drop them; to take a widget away for a while, hide it with `set_visible` instead.

```mojo
# In `update`, with `ui: UI` and `items: List[WidgetHandle[Button]]`
# fields: the item clicked is used up.
for i in range(len(self.items)):
    if self.ui[self.items[i]].just_clicked():
        self.ui.remove(self.items.pop(i))
        break
```

### `is_visible`

```mojo
def is_visible[W: Copyable](self, handle: WidgetHandle[W]) -> Bool
```

Whether the widget `handle` names is shown: neither it nor anything it is inside is hidden. A page of `Tabs`, with what is inside it, is shown while its tab is selected, as of the tree's last `update`.

### `set_visible`

```mojo
def set_visible[W: Copyable](mut self, handle: WidgetHandle[W], visible: Bool)
```

Show the widget `handle` names, and everything inside it, or hide them: a hidden part of the tree isn't drawn, takes no room in a column or row, reacts to nothing, takes no focus, and lets go of focus it has. Its widgets keep their fields, so showing it again brings it back as it was, from the tree's next `update`, which makes room for it.

`set_visible` takes a condition; for a fixed choice, `show` and
`hide` read better. A page of `Tabs` shows only while its tab is
selected as well.

```mojo
# In `update`: the advanced settings show while their box is ticked.
var ticked = self.ui[self.advanced].checked
self.ui.set_visible(self.advanced_settings, ticked)
```

### `show`

```mojo
def show[W: Copyable](mut self, handle: WidgetHandle[W])
```

Show the widget `handle` names, and everything inside it, again, as it was when it was hidden, from the tree's next `update`. Widgets are shown unless hidden; see `set_visible`.

### `hide`

```mojo
def hide[W: Copyable](mut self, handle: WidgetHandle[W])
```

Hide the widget `handle` names, and everything inside it: it isn't drawn, takes no room, reacts to nothing, and lets go of focus, but keeps its fields for `show` to bring back. See `set_visible`.

```mojo
# In `update`: the menu closes once a choice is made.
if self.ui[self.start].just_clicked():
    self.ui.hide(self.menu)
```

### `place`

```mojo
def place[W: Copyable](mut self, handle: WidgetHandle[W], rect: Rectangle)
```

Move the widget `handle` names to `rect`, at the tree's next `update`: placed by hand, as if it had been added with `rect`. Inside a column, row, panel, or scroll area, `rect` is measured from it, as `add`'s is, and the widget then takes no room there, so the widgets after it close up. A widget placed by hand stays so: it doesn't go back into the stack. A `rect` whose `width` or `height` isn't more than 0 stops the program, and so does placing a `Space`, which has no `rect`.

```mojo
# In `update`: the close button moves to the sign's top-left corner.
self.ui.place(self.close, Rectangle((-105, 55), 24, 24))
```

`rect` is measured from what the widget is in, while
`ui[handle].rect` reads where it is on the canvas, so the two differ
inside a container. To move a widget by where it is on the canvas,
set its `rect` instead: `ui[handle].rect.position = point`. A `place`
overrides a `rect` set in the same frame.

### `color_scheme`

```mojo
def color_scheme(self) -> ColorScheme
```

The colour scheme its widgets are drawn in: the one set with `set_color_scheme(scheme)`, or else the canvas's, `canvas.color_scheme()`, as of its last `update`.

### `set_color_scheme`

```mojo
def set_color_scheme(mut self, scheme: Optional[ColorScheme])
```

Draw its widgets in `scheme`, whatever the canvas's is, such as one dark panel on a light screen; `None` follows the canvas's again.

### `font`

```mojo
def font(self) -> Optional[Font]
```

The font its widgets' text is drawn in: the one set with `set_font(font)`, or else the canvas's as of its last `update`; `None` for the packaged Noto Sans.

### `set_font`

```mojo
def set_font(mut self, font: Optional[Font])
```

Draw its widgets' text in `font`, whatever the canvas's is; `None` follows the canvas's again. A widget's own style, or one set with `set_style`, can still name another.

```mojo
# In `__init__`, building the `ui` field:
ui.set_font(Font.load("fonts/Title.ttf"))
```

### `corner_radius`

```mojo
def corner_radius(self) -> Float64
```

How round its controls' corners are: 4 unless set. A panel and a popup are rounded twice as much, and a checkbox's box at most 4.5, so `set_corner_radius(0)` squares everything.

### `set_corner_radius`

```mojo
def set_corner_radius(mut self, radius: Number)
```

Round its controls' corners by `radius`. A negative or NaN radius stops the program.

### `spacing`

```mojo
def spacing(self) -> Float64
```

The gap a `Column` or `Row` leaves between its widgets unless given one, and half the inset of a panel's inside: 8 unless set.

### `set_spacing`

```mojo
def set_spacing(mut self, spacing: Number)
```

Leave `spacing` between widgets unless a column or row is given its own gap. A negative or NaN spacing stops the program.

### `control_height`

```mojo
def control_height(self) -> Float64
```

How tall a button, checkbox, slider, or text field is when the `UI` sizes it: 40 unless set.

### `set_control_height`

```mojo
def set_control_height(mut self, height: Number)
```

Size its controls `height` tall. A height that isn't more than 0 stops the program.

### `focus_ring`

```mojo
def focus_ring(self) -> FocusRing
```

How the ring round a widget focused from the keyboard, a gamepad, or code is drawn.

### `set_focus_ring`

```mojo
def set_focus_ring(mut self, ring: FocusRing)
```

Draw the focus ring as `ring` says. A negative or NaN thickness or gap stops the program.

### `is_cursors_enabled`

```mojo
def is_cursors_enabled(self) -> Bool
```

Whether the cursor changes over its widgets: the hand over one that can be clicked or dragged, and the I-beam over a text field, while it is hovered or held. Starts on. The cursor from `app.window.cursor()` shows everywhere else and takes precedence while it is `Cursor.HIDDEN` or the mouse is locked.

### `set_cursors_enabled`

```mojo
def set_cursors_enabled(mut self, enabled: Bool)
```

Switch the cursor changes over widgets on or off. Switch them off for a game that draws its own cursor. For a fixed choice, `enable_cursors()` and `disable_cursors()` read better.

### `enable_cursors`

```mojo
def enable_cursors(mut self)
```

Change the cursor over widgets again, as by default: the hand over one that can be clicked or dragged, the I-beam over a text field.

### `disable_cursors`

```mojo
def disable_cursors(mut self)
```

Leave the cursor alone over widgets, for a game that draws its own cursor. `app.window.cursor()` then shows everywhere.

### `is_tooltips_enabled`

```mojo
def is_tooltips_enabled(self) -> Bool
```

Whether its widgets' tooltips show. Starts on.

### `set_tooltips_enabled`

```mojo
def set_tooltips_enabled(mut self, enabled: Bool)
```

Show every widget's tooltip, or none, keeping each widget's text for when they are switched on again, such as for a setting that turns tooltips off. For a fixed choice, `enable_tooltips()` and `disable_tooltips()` read better.

```mojo
# In `update`: tooltips show while their box is ticked.
self.ui.set_tooltips_enabled(self.ui[self.show_tooltips].checked)
```

### `enable_tooltips`

```mojo
def enable_tooltips(mut self)
```

Show its widgets' tooltips again, as by default.

### `disable_tooltips`

```mojo
def disable_tooltips(mut self)
```

Show no tooltips, keeping each widget's text for `enable_tooltips()` to bring back.

### `state_layers`

```mojo
def state_layers(self) -> StateLayers
```

How far a hovered, pressed, or dragged widget's colour steps.

### `set_state_layers`

```mojo
def set_state_layers(mut self, layers: StateLayers)
```

Show widgets' states as `layers` says. A NaN step or fade stops the program; one past 0 or 1 is held there, and reads back so.

### `set_style`

```mojo
def set_style(
    mut self,
    *,
    button: Optional[Style] = None,
    label: Optional[Style] = None,
    panel: Optional[Style] = None,
    slider_track: Optional[Style] = None,
    slider_active_track: Optional[Style] = None,
    slider_handle: Optional[Style] = None,
    checkbox_box: Optional[Style] = None,
    checkbox_checked_box: Optional[Style] = None,
    checkbox_tick: Optional[Style] = None,
    checkbox_text_style: Optional[Style] = None,
    text_field_container: Optional[Style] = None,
    text_field_focused_container: Optional[Style] = None,
    text_field_text_style: Optional[Style] = None,
    text_field_placeholder_style: Optional[Style] = None,
    text_field_caret: Optional[Style] = None,
    text_field_selection: Optional[Style] = None,
    scroll_area_track: Optional[Style] = None,
    scroll_area_thumb: Optional[Style] = None,
    progress_bar_track: Optional[Style] = None,
    progress_bar_active_track: Optional[Style] = None,
    switch_track: Optional[Style] = None,
    switch_on_track: Optional[Style] = None,
    switch_handle: Optional[Style] = None,
    switch_text_style: Optional[Style] = None,
    choice_group_circle: Optional[Style] = None,
    choice_group_selected_circle: Optional[Style] = None,
    choice_group_dot: Optional[Style] = None,
    choice_group_text_style: Optional[Style] = None,
    tabs_tab: Optional[Style] = None,
    tabs_selected_tab: Optional[Style] = None,
    tabs_indicator: Optional[Style] = None,
    tabs_divider: Optional[Style] = None,
    number_field_container: Optional[Style] = None,
    number_field_text_style: Optional[Style] = None,
    number_field_buttons: Optional[Style] = None,
    dropdown_container: Optional[Style] = None,
    dropdown_text_style: Optional[Style] = None,
    dropdown_list: Optional[Style] = None,
    dropdown_item_style: Optional[Style] = None,
    tooltip: Optional[Style] = None,
    picture: Optional[Style] = None,
)
```

Style every widget of a kind in it: each widget's own style sits over these, and these over the widget's defaults, field by field.

Each keyword given replaces what an earlier call set for that kind,
and a kind left out keeps it, so the styles can be set a few at a
time. `Style()` clears a kind's style:

```mojo
# In `__init__`, building the `ui` field:
ui.set_style(button=Style(corner_radius=0))  # square buttons
ui.set_style(slider_handle=Style(stroke=Color.ORANGE))  # buttons kept
ui.set_style(button=Style())  # the buttons' defaults again
```

### `update`

```mojo
def update(mut self, mut app: App, mut canvas: Canvas) raises
```

Update every widget, a parent before what is inside it, in the shared look: only the topmost widget under the pointer reacts to it. Call it before drawing the tree, in the same transform: it also finds each widget its place, and one it hasn't placed yet isn't drawn.

### `wants_mouse`

```mojo
def wants_mouse(self, app: App) -> Bool
```

Whether the mouse is the tree's this frame: the pointer is over one of its widgets, or one is held. A game checks it before using the mouse itself, so a click on a button doesn't also fire a weapon. It reads the tree's last `update`, and a tree not updated this frame or last, such as a menu that has closed, never wants it.

```mojo
# In `update`, after the tree's `update`:
if app.input.just_pressed(Mouse.LEFT) and not self.ui.wants_mouse(app):
    self.fire()
```

### `wants_keyboard`

```mojo
def wants_keyboard(self, app: App) -> Bool
```

Whether the keyboard is the tree's this frame: a text field has focus, or a widget has focus from the keyboard or code, so keys act on it; and in the frame a key moved focus, or took away focus that took keys, such as Escape leaving a text field. Escape clearing the focus a click gave a button is left to the game. A game checks it before reading keys itself, so typing a name with W in it doesn't move the player. A tree not updated this frame or last never wants it.

```mojo
# In `update`, after the tree's `update`:
if (
    app.input.just_pressed(Key.ESCAPE)
    and not self.ui.wants_keyboard(app)
):
    app.window.close()
```

### `is_enabled`

```mojo
def is_enabled[W: Copyable](self, handle: WidgetHandle[W]) -> Bool
```

Whether the tree lets the widget `handle` names react: neither it nor anything it is inside is disabled. The widget's own `enabled`, which it has beside this, isn't counted.

### `set_enabled`

```mojo
def set_enabled[W: Copyable](mut self, handle: WidgetHandle[W], enabled: Bool)
```

Let the widget `handle` names, and everything inside it, react, or not: the widgets, labels, and pictures in a disabled part of the tree are drawn faded, take no focus, and let go of focus they have; a panel keeps its colour. Each widget's own `enabled` is kept, so enabling the part again restores it. `set_enabled` takes a condition; for a fixed choice, `enable` and `disable` read better.

### `enable`

```mojo
def enable[W: Copyable](mut self, handle: WidgetHandle[W])
```

Let the widget `handle` names, and everything inside it, react again, as it does unless disabled. Each widget's own `enabled` still applies. See `set_enabled`.

### `disable`

```mojo
def disable[W: Copyable](mut self, handle: WidgetHandle[W])
```

Stop the widget `handle` names, and everything inside it, from reacting: drawn faded, taking no focus, and letting go of focus it has, its widgets' own `enabled` kept for `enable`. See `set_enabled`.

### `draw`

```mojo
def draw(self, mut canvas: Canvas)
```

### `set_tooltip`

```mojo
def set_tooltip[W: Copyable](mut self, handle: WidgetHandle[W], text: Optional[String])
```

Show `text` near the widget `handle` names while the pointer rests on it for half a second, or at once while it has focus from the keyboard or a gamepad; `None` takes its tooltip away. Any widget can have one, a label or a progress bar included.

```mojo
# In `__init__`, after adding the `difficulty` choice group:
ui.set_tooltip(difficulty, "How hard the enemies hit")
```

A tooltip is drawn over everything, below the widget or above it
where that leaves more room, and a press of the mouse hides it
until the pointer leaves the widget. It never takes the pointer.

### `tooltip`

```mojo
def tooltip[W: Copyable](self, handle: WidgetHandle[W]) -> Optional[String]
```

The text of the widget's tooltip, if it has one.

### `scroll_to`

```mojo
def scroll_to[W: Copyable](mut self, handle: WidgetHandle[W])
```

Scroll each scroll area the widget `handle` names is in by the least that shows all of it, as moving focus onto it with Tab would. It takes effect at the tree's next `update`.

```mojo
# In `update`: show the level just unlocked.
if self.unlocked:
    self.ui.scroll_to(self.levels[self.next_level])
```

### `focus`

```mojo
def focus[W: Copyable](mut self, handle: WidgetHandle[W])
```

Give the widget `handle` names focus, with its ring showing, as Tab would: a dialog gives its first field focus as it opens. A widget that can't take focus, such as a label, takes nothing.

### `clear_focus`

```mojo
def clear_focus(mut self)
```

Take focus away from whatever has it, as Escape does.

### `is_focused`

```mojo
def is_focused[W: Copyable](self, handle: WidgetHandle[W]) -> Bool
```

Whether the widget `handle` names has focus.

## Special methods

### `__getitem__`

```mojo
def __getitem__[W: Copyable](ref self, handle: WidgetHandle[W]) -> ref[self] W
```

The widget `handle` names, to read or change: `ui[play].text = "Go"`, or `if ui[play].just_clicked():`.

It is the widget itself, inside the `UI`, so while one is in use no
other can be: `Vector(ui[x].value, ui[y].value)` doesn't compile in a
method that changes the `UI`. Read each into a variable first, or
read with `get`, which hands back a copy.

Its `rect` is where it is on the canvas, as the last layout left it,
or, before the tree's first `update`, the one it was added with.
Setting it moves the widget there at the next `update`. A widget
inside a column, row, panel, or scroll area is then placed by hand,
as `place` would place it: it moves, turns, and scrolls with what it
is in from there, and takes no room in it.

```mojo
# In `update`: the badge follows the mouse, wherever its panel is.
self.ui[self.badge].rect.position = app.input.mouse_position
```
