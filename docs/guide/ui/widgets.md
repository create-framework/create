# Widgets

A widget is a button, a slider, a checkbox, a switch, a choice group, tabs, a dropdown, a text or
number field, a progress bar, a label, or a panel: something drawn on the screen that the player can
point at, click, drag, or type into, or that shows them something. This page explains what a widget
is, how a program updates and draws one, how a `UI` keeps many together, lays them out, turns them,
gives them tooltips, and changes the cursor over them, how to draw things of your own among them,
and how widgets work in a program that runs frames only when something happens.

## A widget is a value

**A widget is a value the program keeps, in a field, like a `Rectangle` or a `Tween`.** It holds
what it shows and what happened to it: a button its text, and whether it was just clicked; a slider
its value. Each frame, the program does three things with it:

1. **`widget.update(app, canvas)`** reads what the mouse did to it and works out its look.
2. **`canvas.draw(widget)`** draws it, as a shape is drawn.
3. **The program asks it what happened**, such as `button.just_clicked()`, the click.

```mojo
from create import *


struct Counter(Program):
    var button: Button
    var clicks: Int

    def __init__(out self, mut app: App, mut canvas: Canvas):
        self.button = Button("Click me", Rectangle((0, 0), 160, 48))
        self.clicks = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        self.button.update(app, canvas)
        canvas.draw(self.button)
        if self.button.just_clicked():
            self.clicks += 1
        canvas.text(String(self.clicks) + " clicks", (0, -60))


def main() raises:
    run[Counter]("Counter")
```

A widget's `rect` is a `Rectangle`, positioned by its centre like every shape in Create (see
[Coordinates](../basics/coordinates.md)). Its fields are its own to change at any time:
`self.button.text = "Again"` changes the text from the next draw.

**Update a widget before drawing it, in the same transform.** `update` finds the pointer with
`canvas.to_local`, so a widget under a camera, or inside a `canvas.transform` block, is hit where it
is drawn. And since it works out the widget's look as well, a button shows that it is hovered from
the very frame the pointer reaches it.

**A `UI` draws only the widgets its `update` has placed.** One that was never updated draws nothing,
even when its widgets have a `rect` of their own, so call `ui.update` before the first
`canvas.draw(ui)`, in `__init__` as well.

**Asking a widget what happened** uses the words the mouse and keyboard use (see
[Input](../interaction/input.md)). The answers come from the widget's most recent `update`.
`is_pressed()` asks whether it is held, and `is_hovered()` whether the pointer is over it.
`just_pressed()` reports a press over the widget. `just_clicked()` reports a click, when the button
was pressed on the widget and let go over it. A player can change their mind by letting go away from
the widget.

**A widget on its own needs a `rect`.** Every widget's `rect` can be left out, but only a `UI` then
works out a size and a place for it (see [Laying out widgets](#laying-out-widgets)). Updating one on
its own without a `rect` stops the program, with a message naming the widget.

## The widgets

| Widget | What it is | What it reports |
|---|---|---|
| `Button(text, rect)` | A button showing `text` | `just_clicked()`, the click, and `just_pressed()`, `is_pressed()`, and `is_hovered()` |
| `Checkbox(text, rect, checked=)` | A box, ticked or not, with `text` beside it | `checked`, and `just_changed()` in the frame a click ticks or unticks it |
| `Switch(text, rect, on=)` | A track with a handle, on or off, with `text` beside it | `on`, and `just_changed()` in the frame a click turns it over |
| `ChoiceGroup(options, rect, selected=)` | A few `options` one under the other, one of them chosen | `selected`, `selected_text()`, and `just_changed()` in the frame another is chosen |
| `Tabs(options, rect, selected=)` | A row of tabs, one of them selected | `selected`, `selected_text()`, and `just_changed()` in the frame another is selected |
| `Dropdown(options, rect, selected=)` | A field showing the chosen of its `options`, which opens a list of them all | `selected`, `selected_text()`, `is_open()`, and `just_changed()` in the frame another is chosen |
| `Slider(value, minimum, maximum, rect)` | A track with a handle setting `value`, from 0 to 1 unless given | `value`, and `just_changed()` in the frame it moves |
| `TextField(text, rect)` | A field to type a line of text into, holding `text` to start with | `text()`, `just_changed()`, and `just_submitted()` |
| `NumberField(value, minimum, maximum, rect)` | A number to type, with − and + buttons beside it | `value`, and `just_changed()` in the frame typing, a button, an arrow, or a gamepad changes it |
| `ProgressBar(value, minimum, maximum, rect)` | A bar filled as far as `value` has got, from 0 to 1 unless given | Nothing |
| `Label(text, rect, alignment)` | Text placed in `rect`, against its left edge unless `alignment` says otherwise | Nothing |
| `Picture(image, rect, scaling=, alignment=)` | `image` fitted into `rect`, unless `scaling` says otherwise | Nothing |
| `Panel(rect)` | A surface for other widgets to sit on | Nothing |

- **A button** is filled in the colours' `primary` unless its `style` says otherwise. Four
  ready-made styles say how prominent it is: `Button.FILLED` (the look it has unless styled) for the
  main action, `Button.TONAL` for a secondary one, `Button.OUTLINED`, and `Button.TEXT` for quieter
  ones, such as `Button("Quit", style=Button.TEXT)`. They are plain `Style`s, so a style of your own
  can build on one (see [Styling one widget](themes.md#styling-one-widget)).
- **A checkbox** ticks or unticks when clicked anywhere in its rectangle, its text included. Its
  `checked` field is the program's to set too.
- **A switch** turns over when clicked anywhere in its rectangle, as a checkbox does, and its `on`
  field is the program's to set too. Use a switch for a setting that applies the moment it is
  turned, such as music or full screen, and a checkbox for a choice made before something else
  happens, such as the options of a new game.
- **A choice group** shows a few options, each a circle with its text, and one of them is chosen:
  its circle has a dot in it. Other toolkits call these radio buttons. A click on an option chooses
  it, and in a `UI` the up and down arrows, or left and right on a gamepad, move the choice while it
  has focus. `selected` is the chosen option's index, from 0 at the top, and the program's to set
  too. Choose a dropdown for a longer list, and a column of checkboxes to choose several.
- **Tabs** switch between pages of a menu. The tabs share the width equally, and the selected one's
  text is in the accent colour, with a line beneath it. A click selects a tab, and in a `UI` the
  left and right arrows and a gamepad's push move the selection while it has focus. In a `UI`, each
  tab can have a page that shows while it is selected, as [Switching
  pages](#switching-pages-with-tabs) shows.
- **A dropdown** chooses one of many options, such as a screen resolution, where a choice group
  would take too much room. A click on its field opens a list of the options; a click on one chooses
  it and closes the list, and a click anywhere else closes it without choosing. The list opens below
  the field, or above it where that leaves more room, and shows at most `max_items=` at once, 6
  unless given: the mouse wheel scrolls the rest into view. In a `UI`, the open list is drawn over
  every other widget and outside any scroll area's window, and a click anywhere while it is open
  only closes it. It works from the keys and a gamepad too, as [The keys and
  buttons](focus.md#the-keys-and-buttons) lists. On its own, draw it after everything else, so its
  list is on top.
- **A slider** jumps to where it is pressed and follows the pointer while held, even off its track,
  stopping at its ends. `step=` rounds the value to multiples of the step, counted from `minimum`,
  and must be more than 0. A step or a range it can't use, such as a step of 0 or an end that isn't
  finite, stops the program when the slider is updated. `maximum` may be less than `minimum`, which
  runs the slider the other way. A value outside `minimum` to `maximum` is drawn at the nearer end
  and left as it is until dragged.
- **A number field** holds a number between `minimum` and `maximum`. Type into it as into a text
  field: what was typed becomes the `value` on Enter, or when the field loses focus, kept within the
  range and rounded. Text that isn't a number puts the value back, and leaving the field with
  nothing typed keeps a value the program set meanwhile. The − and + buttons step it by `step=`, 1
  unless given, counting from what has been typed so far, and so do the up and down arrows while it
  has focus, and left and right on a gamepad in a `UI`.
- **A number field shows as many decimal places as its `step` has:** whole numbers with the step of
  1, and `0.50` with `step=0.25`. `decimals=` sets how many instead. The two ends of its range may
  be given either way round, and an infinite one is no limit. A step it can't use stops the program
  when the field is updated, as a slider's does, and so does one too small to show in the places
  `decimals` gives.
- **A number field takes focus from the program** as a text field does, with `focus()` and
  `clear_focus()`, and its `placeholder=` shows once its number has been deleted, such as `1 to 8`.
- **A progress bar** shows how far something has got, such as a level loading or a health bar. Set
  its `value` as that moves on. Its range is 0 to 1, or the one given, as in `ProgressBar(30, 0,
  100)`. A value outside the range fills it no further than its ends, and `fraction()` gives how
  full it is.
- **A text field** is explained in [Typing](../interaction/typing.md#text-fields).
- **A control can carry its own label.** `label=` draws a line of text above a slider, a text field,
  a number field, a dropdown, a choice group, or a progress bar, as in `Slider(0.8,
  label="Volume")`. The label is at the top of the control's `rect`, and the control fills the rest,
  so give a `rect` of your own that much more height; a `UI` does so itself. A press on the label
  does nothing. To set the text beside the control instead, put a `Label` and the control in a
  `Row`.
- **A label** places its text by its `alignment`, or its style's `text_alignment` without one:
  against the left edge of `rect` unless given, in its middle with `Align.CENTER`, and so on. A
  newline in its text starts a new line.
- **A label with `wrap=True` wraps its text to its width**, such as a paragraph on a card, and in a
  `UI` is as tall as the lines that makes. It prefers the width of its text on one line, so hold it
  narrower: `ui.add(Label(story, wrap=True), card, width=300)`, or a column or a panel with a width
  of its own. In a row, add it with `width=0, grow=1` to take the room left over.
- **A picture** shows an image, such as a logo above a menu or a portrait beside a form. Added to a
  `UI` without a `rect`, it takes its image's own size, as a label takes its text's. To draw an
  image in a game's world, such as a sprite, use `canvas.image` instead (see
  [Images](../media/images.md)).
- **A picture keeps its image's proportions.** When `rect` has another shape than the image, such as
  the full width of a column, the image is scaled evenly until it fits, and centred. Its `scaling`
  chooses another way, and its `alignment` places the image in the room left, as a label's places
  its text:

  | `scaling` | The image | Cut off at the rect's edges |
  |---|---|---|
  | `Scaling.FIT` (unless told otherwise) | Scaled evenly until all of it fits | Nothing |
  | `Scaling.COVER` | Scaled evenly until it covers the whole rect | What reaches past them |
  | `Scaling.STRETCH` | Scaled across and up each on its own, to fill the rect exactly | Nothing |
  | `Scaling.OFF` | At its own size | What reaches past them |

  ```mojo
  # In `__init__`, building the `ui` field, with a `photo: Image` and a `logo: Image`:
  _ = ui.add(Picture(photo, Rectangle((-100, 0), 64, 64), scaling=Scaling.COVER))  # a square avatar
  _ = ui.add(Picture(logo, Rectangle((0, 200), 300, 80), alignment=Align.LEFT))  # against the left
  ```

  See [lib/examples/pictures](../../../lib/examples/pictures/main.mojo), which shows each `scaling`
  side by side.
- **A label, a picture, a progress bar, and a panel react to nothing.** A panel's `content_color()`
  is the colour for text on it (see [Panels](themes.md#panels)).

`just_changed()` reports only what the player did. A value the program sets, such as `slider.value =
0.5`, isn't a change.

Each widget's look can be changed with a `Style`: a button, a label, a picture, or a panel takes one
as `style`, and every other widget takes one for each of its parts, such as a slider's `handle`.
[Themes and styling](themes.md) explains both.

## Keeping widgets together in a UI

A screen of widgets, such as a settings menu, is easier kept together than one field at a time. **A
`UI` keeps widgets together**, updates them all in one call, and draws them in another. It also does
what single widgets can't do on their own: it lays them out, gives them a shared look, lets only the
one on top react where they overlap, and moves focus between them (see [Focus and
navigation](focus.md)).

```mojo
from create import *


struct Settings(Program):
    var ui: UI
    var volume: WidgetHandle[Slider]
    var done: WidgetHandle[Button]

    def __init__(out self, mut app: App, mut canvas: Canvas):
        var ui = UI()
        var card = ui.add(Panel())  # fits round what is inside it
        var volume = ui.add(Slider(0.8, label="Volume"), card)
        var done = ui.add(Button("Done"), card)
        self.ui = ui^
        self.volume = volume
        self.done = done

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        self.ui.update(app, canvas)
        canvas.draw(self.ui)
        if self.ui[self.volume].just_changed():
            print("volume", self.ui[self.volume].value)
        if self.ui[self.done].just_clicked():
            app.window.close()


def main() raises:
    run[Settings]("Settings")
```

- **`ui.add(widget)`** adds a widget, and **`ui.add(widget, parent)`** adds it inside a panel, a
  column, or a row; adding one inside anything else doesn't compile. Each returns a `WidgetHandle`,
  kept to reach the widget again. A handle belongs to the `UI` that made it: using it on another
  stops the program with a message saying so. A widget added later, or inside another, is drawn on
  top.
- **`ui[handle]` is the widget itself**, inside the `UI`, to ask or change: `self.ui[self.done]
  .just_clicked()`, or `self.ui[self.done].text = "Close"`.
- **`ui.get(handle)` is a copy of the widget, to read.** In a method that changes the `UI`, such as
  `update`, two widgets can't both be reached through `ui[...]` in one expression: `Vector(ui[x]
  .value, ui[y].value)` doesn't compile, since each is the widget inside the `UI`. Read them with
  `get`, `Vector(ui.get(x).value, ui.get(y).value)`, or each into a variable first.
- **`ui.update(app, canvas)`** updates every widget, and **`canvas.draw(ui)`** draws them all.

**Where widgets overlap, only the one on top reacts to the pointer.** A panel covers what is beneath
it, so a click on its background doesn't reach a button behind it. A label lets the pointer through
to whatever is under it.

**Screen or world is where you draw the `UI`.** A menu that should stay put on the screen while the
camera moves is updated and drawn inside `canvas.overlay()`, which suspends the camera. A button
above a treasure chest is drawn without it, under the camera, and moves and zooms with the world:

```mojo
# In `update`, with `menu: UI` and `chest_ui: UI` fields:
self.chest_ui.update(app, canvas)  # in the world, through the camera
canvas.draw(self.chest_ui)
with canvas.overlay():  # on the screen, whatever the camera is doing
    self.menu.update(app, canvas)
    canvas.draw(self.menu)
```

## Laying out widgets

**A widget given no `rect` is placed by the `UI`.** A widget added with a `rect` goes where it says,
so a button can sit over a chest or in a corner of the screen. **A `rect` is measured from what the
widget is added to:** inside a panel, column, row, or scroll area, from that container's centre; at
the top level, from the origin. One added without a `rect` is placed for you, by what it is added
inside:

- **`Column(rect)`** places the widgets in it one under the other, from the top down, each as tall
  as it prefers and stretched across the column's width: a button, checkbox, slider, or text field
  is the `UI`'s `control_height` tall, 40 unless changed, and a label as tall as its text. `gap=`
  sets the space between them, the `UI`'s `spacing` unless given.
- **`Row(rect)`** places them side by side, from the left, each as wide as it prefers and stretched
  across the row's height. In a column, a row is as tall as its tallest widget.
- **`Space(amount)`** leaves room in a column, twice the `UI`'s `spacing` unless given, such as to
  set the buttons apart from the settings above them.
- **A panel stacks what is added inside it as a column does**, down its inside, short of its edges
  by its `padding`: twice the `UI`'s `spacing` unless given, as in `Panel(padding=8)`. It takes a
  `gap` and an `align` as a column does, and `grow` and `Space` work in it the same way. A column or
  row added inside it is one widget among the others, as tall as what is in it; add it with `grow=1`
  to fill the rest of the panel's height.
- **A horizontal panel sets them side by side instead, as a row does**, from the left of its inside:
  `Panel(orientation=Orientation.HORIZONTAL)` suits a toolbar. Its `align`, and `grow` and `Space`
  in it, then work as they do in a row.
- **A widget added with a `rect` is placed by hand.** At the top level, its `rect` is where it is.
  Inside a column, row, panel, or scroll area, its `rect` is measured from that container: its
  position is how far it is from the container's centre, as if the container were upright. So it
  moves, turns, and scrolls with the container, and takes no room in it. A widget placed by hand
  stays so: it doesn't go back into the column.
- **`ui[handle].rect` is where a widget is on the canvas**, as the last layout left it, or, before
  the tree's first `update`, the `rect` it was added with. Setting it moves the widget there at the
  next `update`, wherever the widget is: one inside a container is then placed by hand from there,
  and moves with the container from then on. A widget at the top level that the `UI` sizes keeps the
  size it prefers, and moves to the new position.
- **Setting `ui[handle]` to a new widget replaces the old one where it is**, when the new one has no
  `rect` of its own: `self.ui[self.play] = Button("Resume")` keeps the button's place, and is drawn
  from the next `update`.
- **`ui.place(handle, rect)` moves a widget measured from its container**, at the tree's next
  `update`, as if it had been added with `rect`: a widget the `UI` placed is then placed by hand,
  and the widgets after it close up. So `ui.place(close, Rectangle((-105, 55), 24, 24))` puts a
  button in a sign's top-left corner, wherever the sign is. Don't hand `ui.place` a rect read from
  `ui[handle].rect`: that is on the canvas, not measured from the container.
- **A scroll area scrolls only as far as its stack goes.** A widget placed by hand in it scrolls
  with the stack, but doesn't make it any taller, so one placed below the stack can't be scrolled
  to.
- **A widget, panel, column, or row with no `rect` and nothing to place it** takes the size it
  prefers, centred on the origin. A panel with no size fits round what it stacks, and a column round
  its widgets.

**How a widget fits in a column, row, panel, or scroll area is set when it is added**, with keywords
on `ui.add`. They are for a widget the `UI` places: given with a widget that has a `rect` of its
own, any but `page=` stops the program.

- **`width=` and `height=` set the size it starts from**, in place of the one it prefers:
  `ui.add(Button("OK"), buttons, width=120)`. Two buttons given the same `width` are as wide as each
  other, whatever their text. A negative size stops the program.
- **`grow=` shares out the room left over.** Once every widget in a column or row has the size it
  starts from, what is left of the column's height, or the row's width, goes to the widgets added
  with a `grow`, in proportion to it. A slider beside a label with `grow=1` takes the rest of the
  row. Two widgets with `grow=1` and `grow=3` take a quarter and three quarters of what is left, and
  with `width=0` as well they take exactly a quarter and three quarters of the row. When nothing is
  left over, nothing grows.
- **A `Space` that grows is a spring.** `ui.add(Space(), column, grow=1)` pushes what comes after it
  to the bottom of the column; one before and one after a widget centre it.
- **`align=` sets it at the width it prefers across a column, or the height across a row**, rather
  than stretched. `Column(align=Align.CENTER)` does so for every widget in the column, centring
  each, and `Align.LEFT` or `Align.RIGHT` sets them against a side; a row reads `Align.TOP`,
  `CENTER`, or `BOTTOM` the same way. `align=` on `ui.add` sets one widget apart from the rest:
  `ui.add(Button("Back"), column, align=Align.LEFT)`. A widget given a `width` in a column, or a
  `height` in a row, is centred unless it is aligned.

```mojo
# In `__init__`, building the `ui` field: a card of settings.
var card = ui.add(Panel())
_ = ui.add(Label("Settings", style=Style(font_size=22)), card)
var line = ui.add(Row(), card)
_ = ui.add(Label("Volume"), line, width=80)
var volume = ui.add(Slider(0.8, 0, 1), line, grow=1)  # the rest of the line
_ = ui.add(Space(), card)
var buttons = ui.add(Row(), card)
_ = ui.add(Space(), buttons, grow=1)  # pushes the buttons to the right
var ok = ui.add(Button("OK"), buttons, width=100)
var cancel = ui.add(Button("Cancel"), buttons, width=100)
```

A toolbar is a horizontal panel, with its buttons straight inside it:

```mojo
# In `__init__`, building the `ui` field: a toolbar.
var toolbar = ui.add(Panel(orientation=Orientation.HORIZONTAL))
var open = ui.add(Button("Open"), toolbar)
var save = ui.add(Button("Save"), toolbar)
```

Columns and rows nest, so a row of columns is a grid. The `UI` lays out again every frame, before it
reads the pointer, so a widget whose text changes is resized at once, and is clicked where it was
just placed.

The same cuts, without the widgets, are `Rectangle`'s `inset`, `rows`, and `columns`, for laying out
what you draw on the canvas (see [Shapes](../geometry/shapes.md#rectangle)).

### Scroll areas

**A `ScrollArea` shows part of a list that is taller than the room it has**, such as a long list of
levels in a menu. It stacks what is added inside it as a column does, with a `gap` and an `align`
like a column's, as tall as its widgets, and is a window onto the stack. What falls outside the
window is neither drawn nor clicked.

```mojo
# In `__init__`: a list of levels, never taller than 240.
var window = ui.add(ScrollArea(max_height=240), column)
for name in ["Forest", "Caves", "Castle", "Sky", "Moon"]:
    _ = ui.add(Button(name), window)
```

- **Its size:** with no `rect` of its own, a scroll area is as wide as its widest widget, and its
  scroll bar when it has one, and as tall as the stack, up to `max_height`, with a little room all
  round the stack so a focused widget's ring is never cut at its edges. In a column or row it can
  also take a `height`, or `grow` into the room left over, like any other widget.
- **The wheel and the scroll bar scroll it.** While the stack is taller than the window, a scroll
  bar runs down the window's right edge, and the stack leaves room for it. Turning the mouse wheel
  over the window scrolls it by a control's height a notch: in a scroll area inside another, the
  inner one scrolls. Dragging the bar's thumb scrolls it too, and holds the mouse until the button
  is let go, as dragging a slider does. Its look is set as other widgets' parts are, with `track=`
  and `thumb=` (see [Themes and styling](themes.md)).
- **`offset` is how far down the stack the window shows**, from 0 at the top. Set it to scroll from
  code, such as `self.ui[self.window].offset = 0` to go back to the top. Each layout keeps it
  between 0 and as far as the stack goes, so setting it too far shows the end of the stack.
- **`ui.scroll_to(handle)` brings a widget into view**, scrolling each scroll area it is in by the
  least that shows all of it, such as to show the level just unlocked. Moving focus onto a widget
  with Tab, the arrows, or a gamepad does the same (see [Focus and navigation](focus.md#focus)). It
  takes effect at the tree's next `update`.

### Switching pages with tabs

**Add each tab's page to the tabs, with `page=`.** `ui.add(Column(), tabs, page=0)` adds the page of
the first tab. The selected tab's page shows beneath the tabs and the others are hidden, so the tabs
switch their pages themselves, in the same frame a tab is clicked:

```mojo
# In `__init__`, building the `ui` field:
var tabs = ui.add(Tabs(["General", "Audio"]), column)
var general = ui.add(Column(), tabs, page=0)
_ = ui.add(TextField(placeholder="Your name"), general)
var audio = ui.add(Column(), tabs, page=1)
_ = ui.add(Slider(0.8, 0, 1), audio)
```

- **The tabs and their selected page take room as one** in what the tabs are in, the page a gap
  beneath the strip. A hidden page takes no room, so a short page leaves room below it. Tabs given a
  `grow` give the room it brings to the page. At the top level with no `rect`, the tabs' strip is
  centred on the origin and the page hangs beneath it, so the strip stays put as pages change.
- **A page belongs to its tabs**: hiding, disabling, or removing the tabs does the same to their
  pages. `ui.set_visible` can still hide a page, which then stays hidden while its tab is selected.
- **A widget added to `Tabs` needs a `page`**, and a `page` given for any other parent, or a
  negative one, stops the program.

## Turning widgets

**A widget given a turned `rect` turns with it.** A `Rectangle`'s `rotation` turns it about its
centre (see [Shapes](../geometry/shapes.md)), and a widget given one is drawn as if the whole widget
were turned with it, its text included. It works where it is drawn: it is clicked, dragged, and
typed into there.

```mojo
# In `__init__`: a shop sign in the world, leaning a little, with a button on it.
var sign = ui.add(Panel(Rectangle((300, 120), 240, 140, rotation=0.1)))
_ = ui.add(Label("Shop", alignment=Align.CENTER), sign)
var buy = ui.add(Button("Buy"), sign)
# In the sign's top-right corner, wherever the sign is or turns.
var close = ui.add(Button("x", Rectangle((105, 55), 24, 24)), sign)
```

- **What a column, row, panel, or scroll area places turns with it**, laid out as it would be
  upright, so one turned panel turns every widget it places, and every widget in a column or row it
  places. A widget added with a `rect` of its own turns with it too, about the container's centre,
  since its `rect` is measured in the container's upright frame.
- **Its parts turn with it**: a slider's track and handle, a checkbox's box, the focus ring, a
  dropdown's open list, which opens below the field in the field's own frame, and its tooltip.
- **The arrows step it the way they point on the screen.** A slider turned a quarter
  counter-clockwise stands upright, so Up and Down step it, and Left and Right move focus. Text is
  the exception: in a text field, and a number field, Left and Right move the caret along the text,
  and Up and Down step a number field, however they are turned.

To turn a whole `UI` at once, as for a menu that tilts in, update and draw it inside a
`canvas.transform` block instead (see [A widget is a value](#a-widget-is-a-value)).

## Tooltips

**`ui.set_tooltip(handle, text)` shows `text` near a widget** while the pointer rests on it for half
a second, such as to say what a setting does. It also shows at once while the widget has focus from
the keyboard or a gamepad, so it can be read without a mouse. `ui.set_tooltip(handle, None)` takes
it away, and `ui.tooltip(handle)` reads it back.

```mojo
# In `__init__`, after adding the `difficulty` choice group:
ui.set_tooltip(difficulty, "How hard the enemies hit")
```

- **It is drawn over everything**, below the widget or above it where that leaves more room, and
  kept inside the screen from side to side. Below a turned widget means below in the widget's own
  frame, and the tooltip turns with it. It never takes the pointer.
- **A press hides it** until the pointer leaves the widget and rests on it again. None shows while a
  dropdown's list is open, so it never covers the options.
- **Any widget can have one**, a label, progress bar, or picture included, though they don't take
  the pointer: the tooltip shown is that of the widget drawn last under the pointer. One without a
  tooltip of its own lets the tooltip of the widget beneath it show, such as a button's under its
  label.
- **A widget with no tooltip of its own** shows the one of the column, row, or panel it is in, so a
  tooltip given to a column shows over every widget in it.
- **`ui.disable_tooltips()` switches every tooltip off** and `ui.enable_tooltips()` back on, each
  widget keeping its text meanwhile, such as for a setting that turns tooltips off.
  `ui.set_tooltips_enabled(shown)` takes a condition, such as whether a box is ticked.
- **Its look** is set with `ui.set_style(tooltip=...)`: a small box, in the text colour with its
  text in the surface colour unless styled, so it stands out from what it covers.

## The cursor

**A `UI` changes the cursor over its widgets**, so the pointer shows what it can do there: the hand
(`Cursor.HAND`) over a widget that can be clicked or dragged, and the I-beam (`Cursor.TEXT`) over a
text field and a number field's field. It shows while the widget is hovered, and while it is held,
so a slider dragged past its end keeps the hand.

- **The program's own cursor shows everywhere else**: over labels, panels, disabled widgets, and
  empty space. `app.window.cursor()` keeps reading back the program's own, and the `UI` never
  changes it, so a crosshair set for a game comes back as soon as the pointer leaves the menu.
- **A hidden cursor or a locked mouse wins**: while the program sets `Cursor.HIDDEN` or locks the
  mouse, the `UI` changes nothing.
- **`ui.disable_cursors()` turns it off**, for a game that draws a cursor of its own.

## Drawing your own things

**Draw your own things before or after the `UI`.** What is drawn before `canvas.draw(ui)` is beneath
every widget, and what is drawn after it is on top, such as an icon on a button. A widget's `rect`
says where it is:

```mojo
# In `update`, with `ui: UI` and `star: WidgetHandle[Button]` fields:
self.ui.update(app, canvas)
canvas.draw(self.ui)
var at = self.ui.get(self.star).rect.position
with canvas.style(fill=self.ui.color_scheme().on_primary):
    canvas.draw(Circle(at, 10))
```

**A widget of your own is a `Drawable` with an `update`**, built from the shapes, `Text`, and images
it is made of, each drawn in a style of its own (see [The
canvas](../drawing/canvas.md#your-own-types)). It can conform to `Widget`, `Hoverable`, and
`Clickable` to answer as the built-in widgets do, and it works anywhere a widget on its own does. It
can't be added to a `UI` yet, which holds only the built-in kinds: keep it in a field beside the
`UI`, and update and draw it there.

## Disabled widgets

**A widget whose `enabled` is `False` is drawn faded and reacts to nothing.** It never reports a
click or a change, and takes no focus, but still covers what is beneath it, so a click on it doesn't
fall through. In a `UI`, **`ui.disable(handle)`** disables a widget and everything inside it, such
as a whole panel, without changing each widget's own `enabled`, and `ui.enable(handle)` lets it
react again. `ui.is_enabled(handle)` is false for everything inside a disabled part of the `UI`, and
leaves the widget's own `enabled` out. `ui.set_enabled(handle, enabled)` takes a condition instead:

```mojo
# In `update`: grey the online section out while offline.
self.ui.set_enabled(self.online_panel, self.connected)
```

Labels and pictures in a disabled part of a `UI` fade along with the widgets, so the whole section
looks switched off.

## Hiding and removing widgets

**`ui.hide(handle)` hides a widget and everything inside it** until `ui.show(handle)` shows them
again, and `ui.set_visible(handle, visible)` takes a condition. `ui.is_visible(handle)` is false for
everything inside a hidden part, and for a page whose tab isn't selected. A hidden part of the tree
isn't drawn, reacts to nothing, and takes no focus; a widget that had focus loses it. It takes no
room either, so the widgets after it in a column or row close up. Each widget keeps its fields while
hidden, so a slider comes back at the value it had. The next `ui.update` finds a widget its place,
so one shown or added after `update` is drawn from the next frame:

```mojo
# In `update`: the advanced settings show while their box is ticked.
var ticked = self.ui[self.advanced].checked
self.ui.set_visible(self.advanced_settings, ticked)
```

**`ui.remove(handle)` takes a widget and everything inside it out of the `UI` for good**, such as an
item used up from an inventory, or the rows of a list being rebuilt. Hide a widget that will come
back, and remove one that won't. A removed widget's handle names nothing: using it stops the program
with a message saying so, so drop it along with the widget. A widget added later never takes over an
old handle, even when it takes the removed widget's place:

```mojo
# In `update`, with `ui: UI` and `items: List[WidgetHandle[Button]]` fields:
# the item clicked is used up.
for i in range(len(self.items)):
    if self.ui[self.items[i]].just_clicked():
        self.ui.remove(self.items.pop(i))
        break
```

## Running on demand

A tool built with widgets changes only when the user does something, so it can run its frames only
then, with `app.time.set_frame_mode(FrameMode.ON_DEMAND)` (see [Waiting for something to
happen](../motion/time.md#waiting-for-something-to-happen)). **Widgets keep working without asking
for frames:** a focused text field wakes the loop each time its caret blinks, a tooltip when the
pointer has rested long enough for it to show, and a held gamepad direction each time it repeats.
None of these is an event the program sees, so update and draw a `UI` on every `update`, as usual:

```mojo
# In `__init__`:
app.time.set_frame_mode(FrameMode.ON_DEMAND)

# In `update`, with a `ui: UI` field:
self.ui.update(app, canvas)
canvas.draw(self.ui)
```

**A widget clicked or changed asks for the next frame too.** The program acts on a click or a change
after `ui.update`, often after `canvas.draw(self.ui)` as well, such as showing a message for a
button just clicked, so what it does shows from the next frame. The `UI` asks for that frame, so it
shows at once. It asks too when it is drawn with a widget shown, added, or replaced since its
`update`, which the next frame finds a place for, whichever canvas it is drawn onto. A change made
after drawing for any other reason, such as a file finishing loading, shows from the next frame,
which an on-demand loop runs only for the next event: call `app.time.request_frame()` after making
it.

## One UI for widgets that belong together

Keep **one `UI` for every widget the player navigates together**: it is what Tab moves through, and
what decides which widget has focus. Several `UI`s are for groups that are separate, such as each
player's menu in a split-screen game, or a menu on the screen and buttons in the world. They take
turns at the keyboard and mouse (see [Focus and navigation](focus.md#several-uis)).
