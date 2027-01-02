# ScrollArea

```mojo
struct ScrollArea
```

A window onto widgets stacked as a column, showing the part that fits.

It stacks what is added inside it as a `Column` does, one under the
other, `gap` apart and across by `align`, as tall as they are. The
window shows the part of the stack `offset` down from its top; what
falls outside the window is neither drawn nor clicked. While the stack
is taller than the window, a scroll bar runs down the window's right
edge: the mouse wheel over the window scrolls it, and so does dragging
the bar's thumb.

```mojo
# In `__init__`: a list of levels, never taller than 240.
var window = ui.add(ScrollArea(max_height=240), column)
for name in ["Forest", "Caves", "Castle", "Sky", "Moon"]:
    _ = ui.add(Button(name), window)

# In `update`: back to the top.
self.ui[self.window].offset = 0
```

It leaves room round its stack for a focused widget's ring, so the
ring isn't cut at its edges. With no `rect` of its own it is as wide as
its widest widget, with room for the bar when the stack is taller than
it, and as tall as the stack, that room included, up to `max_height`. In a column or row it can `grow` to fill
the room left over, like any other widget.

A widget placed by hand in it, with a `rect` of its own, scrolls with
the stack but doesn't make it any taller, so the window scrolls only as
far as the stack goes.

The bar has two parts, each a line drawn in a style of its own:
`track`, the length the thumb runs along, and `thumb`, whose length
shows how much of the stack the window shows. The stroke of each is
its colour and thickness.

Implements `Container`, `Copyable`, `Deinitable`, `Movable`.

## Constants

- `Align = ColumnAlign`: What its `align` is, and that of a widget added inside it.

## Fields

- `rect: Rectangle`: Where the window is: given, or set by what it is in. A turned `rect` turns the window, its bar, and the widgets it shows.
- `offset: Float64`: How far down its stack the window shows, from 0 at the top. Each layout keeps it between 0 and as far as the stack goes.
- `max_height: OptionalNumber`: The tallest it grows to fit its stack, with no `rect` of its own: as tall as the stack when `None`.
- `gap: OptionalNumber`: What a `UI` leaves between each widget in it and the next: the `UI`'s `spacing` when `None`.
- `align: ColumnAlign`: Where a `UI` sets the widgets in it across it: at the left, centre, or right, each as wide as it prefers, or stretched across it.
- `track: Style`: The line the thumb runs along: its stroke is its colour and thickness.
- `thumb: Style`: The line whose length shows how much of the stack the window shows: its stroke is its colour and thickness.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    rect: Rectangle = Rectangle(Point(Number(0), Number(0)), Number(-1.0E-300), Number(-1.0E-300), anchor=Anchor.CENTER, corner_radius=OptionalNumber(0), rotation=OptionalNumber(0)),
    *,
    max_height: OptionalNumber = None,
    gap: OptionalNumber = None,
    align: ColumnAlign = ColumnAlign.STRETCH,
    track: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), line_spacing=OptionalNumber(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
    thumb: Style = Style(fill=OptionalFill(None), fill_enabled=Optional(None), stroke=OptionalColor(None), stroke_thickness=OptionalNumber(None), stroke_enabled=Optional(None), stroke_alignment=Optional(None), stroke_cap=Optional(None), stroke_join=Optional(None), stroke_dash=Optional(None), corner_radius=OptionalNumber(None), text_color=OptionalColor(None), font=Optional(None), font_size=OptionalNumber(None), font_weight=Optional(None), italic=Optional(None), line_spacing=OptionalNumber(None), text_alignment=Optional(None), tint=OptionalColor(None), opacity=OptionalNumber(None), blend_mode=Optional(None), shadow=OptionalColor(None), shadow_offset=Optional(None), shadow_blur=OptionalNumber(None), shadow_spread=OptionalNumber(None), shadow_inset=Optional(None), shadow_follows_transform=Optional(None), shadow_enabled=Optional(None)),
)
```
