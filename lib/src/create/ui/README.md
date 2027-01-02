# `create.ui` internals

`create.ui` is the widgets and the `UI` that keeps them together. A widget is a value: the program
keeps it, calls its `update` with the frame's input, draws it with `canvas.draw`, and asks it what
happened. A `UI` holds built-in widgets in a tree, and updates, lays out, and draws them in one call
each. This page is for working on the package: the [user guide](../../../../docs/guide/ui/README.md)
covers using it, and [ARCHITECTURE.md](../../../ARCHITECTURE.md) where it sits and the layering
rules.

## Files

| File | Role |
|---|---|
| `_theme.mojo` | `_Theme`: the colours, the `ui.set_style` styles (`_Styles`), the settings, and the surface, and one method per widget that resolves its parts' styles for its state; the state colours (`_stepped`, `_layer_opacity`, `_faded`) and `_content_on` |
| `_text_buffer.mojo` | `_TextBuffer`, the editing behind a text field: the text, the caret, the selection, and what each key does to them |
| `state_layers.mojo` | `StateLayers`, how strongly a widget shows its state |
| `focus_ring.mojo` | `FocusRing`, the ring around a focused widget |
| `ui.mojo` | `UI`, the widget tree: its `_Node`s, `add`, `remove`, and `visible`; `update` (layout, then the topmost widget under the pointer unless another tree holds the mouse, then focus moved for this frame's clicks, Tab, Escape, and gamepad, then every widget in drawing order with its `_Focus` and whether its part of the tree is disabled, each panel passing its surface down, then the device claims) and `draw`, the focus ring last; `wants_mouse` and `wants_keyboard`; focus and its navigation; tooltips |
| `_node.mojo` | `_Node`, a node of the tree: a `_Widget` variant of the built-in widgets and layout nodes, a parent, children, whether the tree enables and shows it, and its generation; `_Description`; `_describe_widget`, which turns what `_describe_kind` gives onto the canvas, `_describe_kind`, `_draw_widget`, `_update_widget`, `_measure_widget`, and `_place_widget`, the only code that knows which kinds of node a tree holds |
| `_tree_layout.mojo` | The tree's layout in two passes over its nodes, sizes from the inside out (`_measure_from`), then places from the top level in (`_place_from`, `_place_stack`), after taking in the rects the program set (`_take_moves`) |
| `_navigation.mojo` | `_Focus`, what the tree's focus means for a widget this frame (focused, keys act, activated, a gamepad's step); the readings of the built-in `UI_` actions that move it (`_keys`, `_pad`); the arrows' and the gamepad's push, with `_PadRepeat` repeating a held direction, and the nearest-in-a-direction choice |
| `widget_handle.mojo` | `WidgetHandle`, where a widget is in a `UI`: its index, its generation, and which `UI` made it |
| `_layout.mojo` | The sums of layout, on sizes and rects rather than the tree: `_UNSIZED`, the size a widget leaves for the tree to choose, `_sized`, `_Placement`, how a node fits in its column or row, the layout's sums (`_shares`, `_across`), and `_stack_size` and `_stack`, which measure and place what a column, row, panel, or scroll area stacks |
| `_frame.mojo` | A turned rect's own frame, where a widget draws and measures as if upright: `_Framed`, which draws a widget turned, `_upright`, `_frame_transform`, `_to_frame`, and `_from_frame`, `_pointer_in`, the pointer in a widget's frame, `_turned`, and `_in_frame` for a child placed in a turned parent; `_visible` and `_sticks_out`, which keep a popup on the canvas |
| `column.mojo`, `row.mojo`, `space.mojo`, `scroll_area.mojo` | `Column`, `Row`, `Space`, and `ScrollArea`, the tree's layout nodes |
| `orientation.mojo` | `Orientation`, which way a `Panel` lays out its children |
| `widget.mojo` | `Widget`, the trait every widget value shares: `update`, then drawn with `canvas.draw` |
| `hoverable.mojo`, `clickable.mojo` | `Hoverable` and `Clickable`, what can be asked of a widget after its `update` |
| `_pointer.mojo` | `_Pointer`, what the mouse did to a widget value: hovered, held, dragged this frame, and this frame's press and click, mouse or keyboard, kept between its `update`s; `_Clickable`, which answers `Clickable`'s queries from a widget's `_Pointer`, so each widget writes them only as `_pointer_state` |
| `_tree_widget.mojo` | `_TreeWidget`, what a `UI` asks of each widget it updates, measures, and places through one branch: `_update`, `_measure`, and `_place`, with the same signature in every widget; `_Changing`, a widget whose value a person changes, asked after its update whether it `just_changed` |
| `checkbox.mojo` | `Checkbox`, a widget value that owns whether it is ticked; its box, tick, and text placement |
| `switch.mojo` | `Switch`, a widget value that owns whether it is on; its track and handle, its text placed as a checkbox's is |
| `choice_group.mojo` | `ChoiceGroup`, a widget value that owns which option is chosen; its options' rows, circles, and the halo behind the one under the pointer |
| `tabs.mojo` | `Tabs`, a widget value that owns which tab is selected; the tabs' equal shares of its width, the indicator, and the layer over the tab under the pointer |
| `number_field.mojo` | `NumberField`, a widget value built from a `TextField` and two `Button`s of its own: what was typed becomes its value on Enter or as focus leaves, and the buttons, arrows and push step it |
| `dropdown.mojo` | `Dropdown`, a widget value that owns its chosen option and whether its list is open; where the list opens, its scrolling, and its field and list drawn apart, so a `UI` can draw the list last |
| `label.mojo` | `Label`, a widget value: text placed in a rectangle, and wrapped to its width when it `wrap`s |
| `_control_label.mojo` | `_label_height`, `_below_label`, and `_draw_label`: the room a control's own `label` takes at the top of its rect, where the control goes beneath it, and how it is drawn |
| `_text_size.mojo` | `_measure` and `_measure_height`, how big a widget's text is drawn; `_anchor`, the point of a rectangle text is anchored to |
| `picture.mojo` | `Picture`, a widget value: an image stretched to fill a rectangle, measured at the image's own size |
| `panel.mojo` | `Panel`, a widget value: a surface for widgets, with the colour for text on it |
| `slider.mojo` | `Slider`, a widget value that owns its value; the track's ends, the handle's place, and the value a drag or a key gives |
| `progress_bar.mojo` | `ProgressBar`, a widget value that shows a fraction and reacts to nothing |
| `button.mojo` | `Button`, a widget value, with its ready-made styles (`Button.FILLED` and the others, defined in `_theme.mojo` as `_BUTTON_FILLED` and so on, since `_theme.mojo` can't import `button.mojo`). A button, a label, and a panel take a `Style`, and the other widgets a `Style` for each of their parts |
| `text_field.mojo` | `TextField`, a widget value that owns a `_TextBuffer` and its own focus; `_offset_at`, the character boundary nearest a click |

## A widget on its own

**`update` reads the input; `draw` only draws.** A widget's `update(app, canvas)` finds the pointer
with `canvas.to_local`, so a widget under a camera or a transform is hit where it is drawn, and
feeds it to the widget's `_Pointer`, which keeps whether it is hovered and held and this frame's
press and click. A widget that hit-tests one shape does both with `_pointer.update_over`; one that
counts Enter, Space, or a gamepad's south button as a click passes `activated`, so `just_clicked()`
reports it. The queries `Clickable` declares, `is_hovered`, `just_pressed`, `is_pressed`, and
`just_clicked`, are written once, in `_Clickable`, from the `_Pointer` a widget's `_pointer_state`
gives: a number field gives its field's and buttons' together. It then resolves the widget's look
for that state from a `_Theme` and keeps it, so `draw` only places the parts and draws each in its
resolved style through `canvas._with_style`. Hover shows in the frame it happens. Anything that can
fail, such as measuring text, happens in `update`, since `draw` can't raise.

**Each widget's public `update` calls a private `_update`** with
`_Theme.default(canvas.color_scheme())`, in the canvas's colours, and no tree. A `UI` calls
`_update` itself, with its own theme, whether the widget is the topmost under the pointer (`free`),
what its focus means for it (`_Focus`) and whether its part of the tree is disabled, and the
program's line a mistake names (`at`), which only a slider uses. Every widget's `_update` has the
same signature, the one `_TreeWidget` requires, so the tree calls them all through one branch. A
widget's own `enabled` field is left as the program set it: the tree's `disabled` is a separate
argument, so enabling a part of the tree again restores each widget as it was.

**A widget used on its own reaches the compiled library too** (`_standalone.mojo`). Its public
`update` is `@always_inline` and hands the widget, the `App`, and the `Canvas` to
`create_widget_update` by address, with the widget's kind (`_KIND`); the library calls `_update`.
`_Framed`'s `draw`, and a dropdown's and a number field's, go through `create_widget_draw` the same
way. So a program that names a `Button` compiles its fields and queries, not its update or drawing.
The library refuses a program whose widget, `App`, `Canvas`, or widgets' looks have other sizes
(`_STANDALONE_LAYOUT`, `_LOOKS_LAYOUT`).

**A widget's look sits behind an `ArcPointer`,** and is worked out in the library. A constructor
starts from a blank look the library builds (`create_widget_blank_look`, `_blank_look`), and then
calls `create_widget_look` (`_Looked`, `_settle_look`), which resolves it from the widget's style.
Building the blank look in the library spares a program compiling a look's construction for every
kind of widget it builds. Kept inline, a look is a large value, and the optimiser's cost for every
move of a program's struct holding widgets grows faster than the number of such fields: one pointer
in its place keeps a program with many widgets quick to compile.

**A widget given a turned `rect` works in its rect's frame,** where the rect is upright, and never
turns anything itself:

- **Drawing.** A widget conforms to `_Framed` and draws its parts against the upright rect
  `_draw_upright` is given; `_Framed`'s `draw` draws them inside
  `canvas.transform(_frame_transform(rect))`, so its text, clips, and shadows turn with it, and the
  transform is the identity when the rect is upright.
- **The pointer.** `_update` measures the pointer as `_pointer_in(rect, app, canvas)` gives it,
  turned into the frame, against upright shapes: `_pointer.update_over(rect, shape, …)` does both
  for a widget hit in one shape. A slider's drag, a text field's caret, and an option or a tab under
  the pointer are all measured this way.
- **What leaves it.** `_ring()` and the hit shapes are upright too, and `_describe_widget` turns
  them with the rect onto the canvas for the tree.

So a new widget is turned by building it upright. Two draw themselves: a number field, whose parts
are widgets of their own with turned rects, and a dropdown, whose list is placed below the upright
field and turned with it, so it has a frame of its own and turns the pointer into each.
`test_every_widget_turns_whole`, in `lib/tests/ui/test_turned.mojo`, checks every kind: a widget
given a turned rect, focused, and hovered, must draw exactly as the same widget upright drawn
turned, so add a new widget to it.

**A widget is hit in the shape it last drew.** A button, a text field, and a dropdown's field are
hit in their rect rounded by the corner radius they were last drawn with (`_hit_shape`), so a
rounded corner's empty space misses them; tabs in each tab, and a number field in its field and its
two buttons, so the gaps between them miss it (`_hit_shapes`). The rest are hit in their whole rect,
so a checkbox is ticked by a click on its text. `_describe` passes these on as `hit_shapes`, which
`_topmost` tests.

## The tree

`UI` (`ui.mojo`) keeps a `_Node` for each widget, with its parent and children, and the widgets
themselves apart, in `_Widgets` (`_widgets.mojo`): each a `_Widget`, a `Variant` of every built-in
kind and the layout nodes, behind an `OwnedPointer`, by the node's index. A move, a copy, or a drop
of the `Variant` is one of every kind it holds, so the compiled library alone builds, reads, and
drops them: `ui.add` hands the widget over as itself, with its kind's number (`_Kind`, `_kind_of`),
the library keeps the widget's address in its node, which `ui[handle]` reads without a call, and
`ui.remove` and the `UI`'s destructor go through the library too. A program that uses a `UI`
therefore never works through every kind of widget, only the ones it names. The `Variant` is storage
only. Five functions in `_node.mojo` are the only code that knows which kinds it holds, each taking
a node's widget, matching its kind and handing it to that kind's own fields and methods:
`_describe_kind` (what layout, hit-testing, and focus need to know about a node: its kind, rect,
whether it takes the pointer or focus, its ring, its shapes upright), which `UI` reaches through
`_describe(index)` and `_describe_widget`, which turns the shapes onto the canvas, `_draw_widget`,
`_update_widget`, `_measure_widget`, and `_place_widget`. Each of the last four has one branch for
every widget that conforms to a trait, `_TreeWidget` or `_Framed`, written as a `comptime for` over
the `Variant`'s types, and branches of its own only for the layout nodes and the widgets that
differ, such as a panel, which passes its surface down, or a dropdown, whose list is drawn later. So
a new widget needs an arm in `_Widget`, the conformance, and a branch in `_describe_kind`, whose
answers differ for every kind. The public API never shows the `Variant`: `ui.add` returns a typed
`WidgetHandle[W]`, and `ui[handle]` is a reference to the `W` inside it.

**A hidden node is skipped, and a removed one frees its place.** `ui.set_visible` (or `ui.show` and
`ui.hide`) sets a node's `visible`. A page of `Tabs`, added with `page=` (`_Placement.page`), is
also hidden while its tab isn't selected: `_select_pages` sets its `unselected` at every layout, and
`update` lays out again in the frame a tab is selected, so the new page is drawn at once.
`_Node.shown()` says whether a node is neither, and every walk of the tree leaves a hidden node out
along with what is inside it: `_drawing_order`, which hit-testing, focus, and drawing go by, and
layout, where a hidden node takes no slot. `update` still updates a hidden node, as a disabled one,
so it lets go of the mouse and reports no click while hidden. A node shown or added after `update`
has no place until the next layout, so drawing leaves it out until then (`_Node.placed`).
`ui.remove` takes a node and what is inside it off their parent, swaps each widget for a `Space` so
it lets go of what it held, and frees its place in `_nodes` for the next node added. Each node
counts its `generation`, how many nodes had its place before it, and a `WidgetHandle` carries the
one it was made for, so `_index_of`, which every handle goes through, stops the program when a
handle outlives its widget rather than reaching the node that took its place. A handle also carries
its `UI`'s `_identity`, a number from a process-wide counter that no other `UI` ever has, so a
handle used on another `UI` stops the program too, even once the `UI` that made it is dropped. What
`ui.add` takes is checked when the program is compiled: the widget must be a kind `_Widget` holds,
and a parent a panel, column, row, or scroll area (`_holds_widgets`). `_check_tree` asserts that the
links agree, at every layout and around every removal: walking down from the roots reaches each node
in use exactly once, each child names its parent, a root has none, and a removed node is free and
linked to nothing. Its message names the first link that disagrees (`_tree_fault`), worked out only
when the assert fails.

`Slider.step` is a public field. An invalid step stops the program when the slider is updated. Both
`Slider.update` and `UI.update` pass the program's call location to the check.

**`update` runs in a fixed order:**

1. lay out every node (below);
2. find the topmost node under the pointer, walking the drawing order backwards and skipping a node
   whose `clips` leave the pointer out, unless another `UI` holds the mouse;
3. move focus for this frame's clicks, Tab, Escape, and gamepad (below), then bring what focus moved
   onto, or `scroll_to` named, into view, laying out again if a scroll area moved;
4. update every node in drawing order, a parent before what is inside it, each with its theme: a
   panel passes its surface and content colours down to what is inside it;
5. lay out again, if a scroll area moved;
6. renew or release the device claims.

`draw` draws every node in the same order, walking the tree from the roots so it can clip what is
inside a scroll area to its window, then the focus ring, so nothing covers it.

**The tree's `update` and `draw` run in the compiled library.** A program's `ui.update` calls
`create_ui_update` in `libcreate`, and `canvas.draw(ui)` calls `create_ui_draw`, so the program
doesn't compile the layout, hit-testing, focus, tooltips, and drawing behind them (see [The compiled
library](../../../ARCHITECTURE.md#the-compiled-library)). They call it through `entry` even in the
library's own build, where `entry` finds the library itself. The program's line crosses to `_update`
in a `_native.Slot`, so a stop inside it names the program's line. Each entry point also takes the
program's `_UI_LAYOUT`, a number made from the sizes of `UI`, its nodes, its styles, and every
widget's look (`_LOOKS_LAYOUT`), and the library refuses a `UI` whose number differs from its own:
`update` raises, and `draw`, which can't raise, ends the program, as it does when the library has no
`create_ui_draw`. A widget's own size is checked as it crosses, by `ui.add`.

## Layout

**Layout is two passes, every frame, before hit-testing.** `UI._lay_out` checks the tree and hands
its nodes, roots, drawing order, and theme to `_lay_out_tree` (`_tree_layout.mojo`), which changes
nothing but the nodes and their widgets. First every node is measured, from what is inside it
outwards: walking the drawing order backwards reaches every child before its parent. A widget's
`_measure` (through `_measure_widget`) gives the size it prefers in the theme (a control
`control_height` tall, a label as tall as its text); a column sums its children's heights with its
gaps, a row their widths, and a panel with no size sums its children as a column does, with its
padding round them. Then every node is placed, from the top level in. A column and a row follow one
rule along their length (`_shares`): each child starts from its measured size, and the room left
over goes to the children with a `grow`, in proportion to it; a column then hands strips down its
width from the top, and a row slots across its height from the left. Across, each child is
stretched, or, with an `align` of its own or its column's or row's, set at its measured size against
the side it names (`_across`); a child given a cross size and no `align` is centred. A panel places
its children as a column does, or as a row does when its `orientation` is `HORIZONTAL`
(`_place_stack`), in its inside, inset by its `padding` (twice the `spacing` unless set). A node's
`_Placement` is what `ui.add` was told about how it fits in its column or row: a `width` or `height`
given there replaces the measured one, so a column or row places it from that. A node added with no
size (`_UNSIZED`) is marked `sized_by_ui` and given its preferred size every frame, unless its
parent places it. A column, row, panel, or scroll area places only such children: a node added with
a size of its own is placed by hand, and takes no room. Tabs with pages measure as a column of their
strip and the selected page; `_split_tabs` gives the strip the top of their room at the height it
prefers, and the page the room a gap beneath it, which `_place_stack` fills as a column does. At the
top level, their rect is the strip alone, which stays where it is, and the page hangs beneath it.

**A child placed by hand is measured from its parent.** `ui.add` with a sized widget, and
`ui.place`, keep a node's rect in `_Node.local`: an offset from its parent's centre, in the parent's
upright frame, or from the origin at the top level. `_place_stack` places it every layout at
`_from_local(frame, local)`, where the frame is the parent's rect, or, for a scroll area, its window
moved by the offset, so it scrolls, and keeps that frame in `_Node.frame`; the roots are placed at
their `local` as it is. Either way the widget's own `rect` is overwritten with where it is on the
canvas, and the node is no longer `sized_by_ui`.

**A rect the program sets is taken in at the next layout.** Every node keeps in `_Node.laid` the
rect the last layout left its widget with (the one it was added with, before the first).
`_take_moves`, first in `_lay_out_tree`, finds each node whose widget's rect now differs, and places
it by hand there: its `local` is the new rect measured back from `_Node.frame` with `_to_local`, or
the rect itself at the top level and before the first layout. Widgets never set their own rect, so a
difference is always the program's. A root the tree sizes is left alone, since its rect is already
its own and it keeps the size it prefers. `ui.place` clears `laid`, so it wins over a rect set in
the same frame.

A widget the program assigns through its handle with no rect of its own, `ui[play] = Button("Go")`,
reads back `_UNSIZED`, whose sides are a hair below 0. No layout leaves a widget with that rect: an
empty column is 0 by 0, and moving one to the origin is a move like any other. `_take_moves` passes
it over, so it is placed as the old one was, and drawing leaves it out until then (`_laid_out`).

**A turned column, row, panel, or scroll area lays out as if upright.** Placing shares out and
aligns against `_upright(rect)`, as for an upright one, then turns each child's slot with `_turned`,
so nested containers turn together and measuring never sees a turn.

**A `ScrollArea` stacks its children as a column does (`_place_stack`), at the stack's full height,
moved up by its `offset`, inset all round by the focus ring's reach (`_Theme.ring_reach`), so a ring
is never cut at its edges.** With no size of its own it measures as that stack and the reach round
it, up to its `max_height`, and its bar when it has one. Whether it has one depends on the height it
is placed at, which `grow` or a row may make taller or shorter than it measured. So `_lay_out_tree`
measures it with the bar it had at the last layout, and does both passes again when placing changed
which scroll areas have a bar (`_measured_by`). A label that wraps is measured the same way, at the
width it was last placed with, since its height depends on it. Placing a label anew can change a
scroll area's bar, which changes the label's width in turn, so the passes repeat until nothing they
were measured by changes, at most `_MOST_PASSES` times. Placing the scroll area clamps the offset
between 0 and the stack's height less the window's. Every node keeps its `clips`, the windows of the
scroll areas it is in, outermost first and each turned as its area is, which placing sets from the
top level in. They are kept as a list rather than overlapped into one window, since two windows
turned differently overlap in a shape no rectangle holds. Hit-testing leaves out a node where any of
its clips leaves out the pointer (`_shows`), and drawing clips what is inside a scroll area with
`canvas.clip`, which nests, so one scroll area inside another shows only what both show; the focus
ring is drawn inside each of its widget's clips the same way (`_draw_ring_in`).

**A scroll area moves in its own update.** While its stack is taller than it, it reserves a bar
`scroll_bar_width()` wide down its right edge, and its stack is placed that much narrower. Its
`_update` drags its thumb with a `_Pointer`, as a slider is dragged, and takes the wheel when the
`UI` passes `wheel`: `_wheel_target` picks the innermost scroll area that can scroll, from the
topmost node under the pointer outwards. A scroll area takes the pointer, so the wheel reaches it
over the gaps between its widgets. When any scroll area moved (its update's `_Reply.scrolled`),
`update` lays the tree out again before it returns, so the stack is drawn where its bar says.

**Bringing a node into view waits for `update`.** `_focus_on` with a visible focus, and `scroll_to`,
keep the node in `_reveal`. `update` acts on it after moving focus and before any widget is updated:
`_scroll_into_view` walks out from the node, and moves each scroll area round it by the least that
puts the node's rect, as last placed and grown by the ring's reach, inside the area's window, moving
the rect along for the areas further out. So a widget's update sees where it is drawn, though hover
was found from where it was before.

**A widget can draw over everything: a popup.** `_describe` gives a node's `popup`, the area it
draws over everything else, such as a dropdown's open list. `draw` draws each popup after the whole
tree, through `_draw_popup`, outside any scroll area's clip, and before the focus ring. While a
popup is open, `_topmost` gives its owner for every pointer, so a click elsewhere reaches only the
owner, which closes it; the owner reports itself `held`, so it holds the mouse against other `UI`s
too.

**Tooltips are the tree's.** `_Node.tooltip` holds a node's text, set with `ui.set_tooltip`. After
the widgets are updated, `_place_tooltip` works out this frame's `_tip`: the tooltip
`_tooltip_under` finds: going down the drawing order from the top, the first node under the pointer
with a tooltip of its own, so a label or a progress bar shows its own, but no further than the
topmost node that takes the pointer, which shows its own or the nearest node round it that has one;
once the pointer has rested on it for `_TOOLTIP_DELAY` by the real clock and no press has hidden it,
or else the focused node's while its focus shows. None shows while a popup is open (`_popup_owner`).
It measures the text and places the box below the node in the node's own frame, turned with it, or
above it where that sticks out of the canvas less (`_sticks_out`), then moves it back inside the
canvas from side to side. `draw` draws it last, over the focus ring, its text turned with the box.
It never takes part in hit-testing. While `_tooltips` is off, `set_tooltips_enabled(False)`,
`_place_tooltip` leaves `_tip` empty and forgets `_tip_node`, so switched on again a tooltip waits
for the pointer to rest.

**What is timed wakes an on-demand loop.** In `FrameMode.ON_DEMAND` the loop runs a frame only for
an event or a request, and three things in `ui` change with time alone, by the real clock. Each asks
with `app.time._request_frame_at(time)` every frame it waits, since the requests last one frame: a
focused, enabled `TextField` for when its caret next turns on or off (a second after `last_change`,
then every half second), `_place_tooltip` for when a pending tooltip is due, and `_navigate` for a
held gamepad direction's next repeat (`_PadRepeat.next`), held on the d-pad or the stick alike. A
program can't see these wake-ups, which is why the guide has a program draw its `UI` every `update`.

**A widget clicked or changed asks for the next frame.** The program acts on a click or a change
after `update`, usually after drawing too, so what it does shows only in the next frame. After each
widget's update, `_update_widget` reports in `_Reply.acted` whether it was clicked (`Clickable`) or
its value changed (`_Changing`), and `update` calls `app.time.request_frame()` when one was, so an
on-demand loop runs that frame at once rather than at the next event.

**So does a widget drawing leaves out.** One shown, added, or replaced after `update` has no place
until the next layout, so `_draw_from` skips it and asks for a frame. `draw` isn't given the `App`,
so it asks through `Time._drawing_request`, a cell the `UI` takes hold of in `update`:
`_ask_for_layout` writes the frame the `UI` was last updated in, and `Time._asks_for_frame` counts
it only while that is the current frame. So it works whichever canvas the `UI` is drawn onto, and a
`UI` drawn without being updated doesn't keep the loop running for a layout that may never come.

**The cursor is asked for, not set.** `_describe` gives each widget's `cursor` for this frame: the
hand while a clickable widget or a scroll area's thumb is hovered or held, the I-beam while a text
field is, and for a number field whichever part is. After the widgets are updated, `_ask_for_cursor`
takes the last in drawing order that wants one, which is the one hovered or held, and asks for it
with `app.window._request_cursor`, unless `ui.disable_cursors()`. The request lasts the frame, so
the program's own cursor returns as soon as no `UI` asks.

## Focus and the devices

The `UI` keeps one focused node and how focus got there: `_focus_visible` (from the keyboard, a
gamepad, or `ui.focus`, so a ring shows) and `_focus_from_gamepad`. `_navigate` moves it before any
widget acts, along for Tab and towards an arrow or a gamepad's push. An arrow moves focus only while
keys act on it, and not when the focused widget takes the arrow itself (`_takes_arrow`: every arrow
for a text field's caret, and the arrows along the axis that steps a widget, its `arrow_axis`, as a
slider takes left and right). A gamepad's push is kept from moving focus the same way
(`_takes_push`, by the widget's `push_axis`). `_arrow_moved` keeps an arrow that moved focus from
also stepping the widget it lands on (a text field or a number field, whose keys act even on focus
from a click, reads it as `arrived`, and starts at `events_from`, so that what was typed after the
arrow in the same frame still reaches it), and a push that moved focus is cleared from `_pad_move`
for the same reason. A push the focused widget takes itself makes focus a click gave visible, so the
widget steps by it. `_focus_for` tells each node what focus means for it as a `_Focus`: whether keys
act on it (focus visible, not from a gamepad, and the keyboard not held by another `UI`), whether
Enter, Space, or the south button activated it, and which way a gamepad pushed on it (`push`), for
it to step along the axis it adjusts. A widget that `captures_keys`, such as a dropdown with its
list open, takes every arrow and push and has keys act on it however it got focus; Escape and the
east button then reach it as `back`, through `_back`, rather than clearing focus. A `TextField` on
its own keeps its own focus; in a tree, it takes the tree's. What its `focus` method asked for is
kept as `_focus_request` until its next update, and `_navigate` first acts on it
(`_take_focus_requests`), so `ui[field].focus()` works as `ui.focus(field)` does.

**Navigation reads the built-in `UI_` actions,** never keys or buttons by name, so a program that
rebinds `Action.UI_ACCEPT` or `Action.UI_UP` moves every widget's focus with its own controls.
`_keys` reads an action's keys and mouse buttons from every player's map, since the keyboard is
everyone's, and `_pad` reads its gamepad buttons from each pad that drives the tree, each by its own
player's map. `_navigate` first grows the maps of players whose pads are connected
(`app.input._grow_actions`), so a pad the program never named still drives a `UI`. The left stick
pushes as the d-pad does, whatever the bindings. A key the tree acted on, such as Escape leaving a
text field, is marked with `app.input._use_keys()`, so the run's own built-ins, full screen and
quit, don't act on it too.

**The arrows follow a turned widget.** A widget that steps with the arrows has its own forward
direction, right for a slider or tabs and down for a choice group or a dropdown's open list;
`_arrow_axis` turns it with the widget's rect and rounds it to the nearest arrow, and `_step_along`
reads that arrow and the gamepad's push along it. `_describe` gives the same axis as `arrow_axis`
and `push_axis`, so the arrows and pushes across it still move focus. A choice group's and a number
field's `push_axis` is right instead, so a gamepad's up and down go past them in a column without
changing them; a choice group turned so its options run across keeps its own axis. A text field's
and a number field's keys follow their text instead, since Left and Right move the caret. A key that
steps a number field never types into it, even a digit or a letter bound to `Action.UI_UP`
(`_TextBuffer.steps`). `_TextBuffer.update` stops at such a key, and the number field takes the step
before it applies the rest of the frame's typing, so a digit typed after the arrow goes in after the
new number.

**Several `UI`s take turns at the keyboard and mouse** through an opaque claim on each device
(`input`'s `_Claim`). A `UI` gets a claimant number from `Input._new_claimant()` on its first
`update`, claims the keyboard while `_holds_keys()` and the mouse while a widget is held, and renews
the claims every frame. A claim not renewed for a frame lapses, so a `UI` that stops updating can't
hold a device. A `UI` that sees a device claimed by another ignores it.

## Styling

**Every part of a widget is a shape drawn in a `Style`,** `drawing`'s own. A button, a label, and a
panel have one part; a slider, a checkbox, and a text field have several, each a field of the widget
(`handle`) and a keyword of `ui.set_style` (`slider_handle=`). What a part's style means follows
from the shape it is drawn as: a slider's track is a `Line`, so its stroke is the track; its handle
is a `Rectangle`, so its fill is the handle and its corner radius how round it is. A style has no
size, so a size that isn't the shape's own (the handle's) is a number on the widget, as
`TextField`'s `padding` is.

**A widget's look is resolved from a `_Theme` and its state.** `_Theme` (`_theme.mojo`) holds the
colours, the `ui.set_style` styles (`_Styles`), the settings, and the surface the widget sits on,
and one method per widget (`button`, `slider`, …) resolves every part for the widget's state:
hovered, pressed, dragged, focused, or disabled. A part's look is `own.over(kind).over(defaults)`:
the widget's own style for the part, over the `UI`'s style for that kind, over the defaults built
from the colours and settings. It is resolved with `_ResolvedStyle.apply(look, colors)`, so a
`ColorRole` in any of them becomes the theme's colour. A `UI` draws in `ui.set_color_scheme(scheme)`
if set, and otherwise in the canvas's colours, which `update` reads each frame. `Style.over` means
applying the base and then the style, so a part named on top switches on what the defaults switched
off. One part can take what it leaves unset from another: a slider's active track from its track, a
checkbox's ticked box from its box, a text field's placeholder from its text and its focused look
from its container. A widget's text keeps only the text parts of its style (`_text_look`), so a
shadow or outline given to a button belongs to its shape, not its letters.

**State colours step OKLCH lightness.** A hovered, pressed, or dragged part's paint, its fill for a
region and its stroke for a line or a point, is `_stepped`: its OKLCH lightness moved by the
`StateLayers` step towards its text colour, its chroma and hue kept. A widget with no fill of its
own draws a translucent layer whose opacity `_layer_opacity` chooses to move the surface's lightness
by the same step. The surface is what the widget sits on: the innermost panel's fill, or the
colours' `surface` outside any panel; disabled parts drawn solid, such as a slider's handle, are
mixed from it too. Disabled widgets fade their colours by `_faded`, which scales the colour's own
alpha, so a transparent colour stays transparent.

## Testing

Tests in `lib/tests/ui/` build widgets or a `UI`, an `App`, and an offscreen `Canvas` directly, and
feed input through the devices' `_` methods between frames, with the helpers in
`lib/tests/ui/_input.mojo` (`next_frame`, `point_at`, `press`, `release`, `press_key`,
`connect_pad`, `press_pad`). A widget answers in the frame it is updated, so a test sets the input,
updates, then asks. A fresh `App` has the mouse at the origin, so a test that wants nothing hovered
points away first. Tests reach internals such as `ui._focused` by path; the pixel tests read colours
with `canvas.color_at`.
