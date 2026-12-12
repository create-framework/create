"""Internal: a widget used on its own, outside a `UI`, updated and drawn
by the compiled library.

A widget's update and drawing reach much of `render` and the theme, which
would make every program that uses a widget compile them. So a widget's
public `update` and `draw_to` hand the widget to the library by address,
with its kind's number (`_Kind`), and the library updates or draws it as
itself. See `create/_native.mojo`.
"""

from std.os import abort
from std.reflection import SourceLocation

from create._native import (
    DIFFERENT_VERSION,
    Slot,
    address,
    check,
    entry,
    layout_of,
)
from create.app import Context
from create.render import Canvas
from ._kind import _Kind


comptime _DrawWidget = def(Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_widget_draw`: the widget's kind (`_Kind`), the widget's and the
`Canvas`'s addresses and the program's `layout_of[W](_STANDALONE_LAYOUT)`
for the widget's type `W`; `False`, having drawn nothing, if the layouts
differ."""

comptime _STANDALONE_LAYOUT = layout_of[Context, Canvas]()
"""What a widget's own layout is carried on from when it crosses on its
own: the layouts of the `Context` and the `Canvas` that cross with it."""

comptime _UpdateWidget = def(Int, Int, Int, Int, Int, Int, Int) thin abi(
    "C"
) -> Bool
"""`create_widget_update`: the widget's kind (`_Kind`), the widget's,
the `Context`'s and the `Canvas`'s addresses, the address of the `Slot`
holding the program's line, the program's
`layout_of[W](_STANDALONE_LAYOUT)` for the widget's type `W` and the
address of the error `String`; `False`, having written the error, if the
update raised or the layouts differ."""


@always_inline
def _update_through_library[
    W: _Kind
](
    mut widget: W,
    mut context: Context,
    mut canvas: Canvas,
    at: SourceLocation,
) raises:
    """Update `widget`, used on its own, in the library: a widget's public
    `update`. `at` is the program's line, which a mistake in the widget
    names."""
    # The location crosses in a slot, as in `UI.update`.
    var location = Slot(at)
    var error = Slot(String())
    var ok = entry[_UpdateWidget, "create_widget_update"]()(
        W._KIND,
        address(widget),
        address(context),
        address(canvas),
        location.address(),
        layout_of[W](_STANDALONE_LAYOUT),
        error.address(),
    )
    _ = location^  # passed by address only: kept alive past the call
    check(ok, error^)


@always_inline
def _draw_through_library[W: _Kind](widget: W, mut canvas: Canvas):
    """Draw `widget`, used on its own, in the library: a widget's
    `draw_to`."""
    # `draw_to` can't raise, as `Drawable` asks, so a library that can't
    # draw the widget ends the program, as drawing a `UI` through one does.
    var drawn: Bool
    try:
        drawn = entry[_DrawWidget, "create_widget_draw"]()(
            W._KIND,
            address(widget),
            address(canvas),
            layout_of[W](_STANDALONE_LAYOUT),
        )
    except e:
        abort(String(e))
    if not drawn:
        abort(DIFFERENT_VERSION)
