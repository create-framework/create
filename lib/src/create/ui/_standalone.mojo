"""Internal: a widget used on its own, outside a `UI`, updated and drawn
by the compiled library.

A widget's update and drawing reach much of `drawing` and the theme, which
would make every program that uses a widget compile them. So a widget's
public `update` and `draw_to` hand the widget to the library by address,
with its kind's number (`_Kind`), and the library updates or draws it as
itself. See `create/_native.mojo`.
"""

from std.memory import ArcPointer
from std.os import abort
from std.reflection import SourceLocation

from create._native import (
    DIFFERENT_VERSION,
    Slot,
    address,
    check,
    entry,
    layout_of,
    take,
)
from create.app._window_state import _WindowState
from create.drawing import Canvas
from create.input._input_state import _InputState
from create.time._time_state import _TimeState
from ._kind import _Kind
from ._theme import _LOOKS_LAYOUT


comptime _DrawWidget = def(Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_widget_draw`: the widget's kind (`_Kind`), the widget's, and the
`Canvas`'s addresses and the program's `layout_of[W](_STANDALONE_LAYOUT)`
for the widget's type `W`; `False`, having drawn nothing, if the layouts
differ."""

comptime _SettleLook = def(Int, Int, Int) thin abi("C") -> Bool
"""`create_widget_look`: the widget's kind (`_Kind`), its address, and the
program's `layout_of[W](_STANDALONE_LAYOUT)` for its type `W`; `False`,
having changed nothing, if the layouts differ."""

comptime _BlankLook = def(Int, Int) thin abi("C") -> Int
"""`create_widget_blank_look`: the widget's kind (`_Kind`) and the
program's `layout_of[W](_STANDALONE_LAYOUT)` for its type `W`; the address
of the cell `hand_over` moved the kind's blank look into, or 0 if the
layouts differ."""

comptime _STANDALONE_LAYOUT = layout_of[
    _TimeState, _InputState, _WindowState, Canvas
](_LOOKS_LAYOUT)
"""What a widget's own layout is carried on from when it crosses on its
own: the layouts of the run's state, which the library reads
in place, of the `Canvas` that crosses with it, and of the looks (`_LOOKS_LAYOUT`)."""

comptime _UpdateWidget = def(Int, Int, Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_widget_update`: the widget's kind (`_Kind`), the widget's
and the `Canvas`'s addresses, the address of the `Slot`
holding the program's line, the program's
`layout_of[W](_STANDALONE_LAYOUT)` for the widget's type `W` and the
address of the error `String`; `False`, having written the error, if the
update raised or the layouts differ."""


@always_inline
def _update_through_library[
    W: _Kind
](mut widget: W, mut canvas: Canvas, at: SourceLocation,) raises:
    """Update `widget`, used on its own, in the library: a widget's public
    `update`. `at` is the program's line, which a mistake in the widget
    names."""
    # The location crosses in a slot, as in `UI.update`.
    var location = Slot(at)
    var error = Slot(String())
    var ok = entry[_UpdateWidget, "create_widget_update"]()(
        W._KIND,
        address(widget),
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


trait _Looked(_Kind):
    """A widget with a look worked out from its fields, which its
    constructor has the library work out.

    It keeps the look behind an `ArcPointer`. A look is several resolved
    styles, each dozens of fields, and a program keeping the widget in a
    field would otherwise spend seconds of its build optimising the moves
    of every one of them. The look is only ever replaced whole, never
    changed in place, so copies of a widget can share it."""

    comptime _Look: Deinitable & Movable
    """The type of its look, which its `_look` field keeps behind an
    `ArcPointer`. Naming it here ties `_blank_look`, the field, and what the
    program takes from the library to one type, so a mismatch fails to
    compile rather than reading one look as another."""

    @staticmethod
    def _blank_look() -> ArcPointer[Self._Look]:
        """A look of its kind holding placeholders: what its constructor
        starts from before `_settle_look` replaces it. The library builds
        it, so a program doesn't compile a look's construction for every
        kind of widget it builds."""
        ...

    def _settle_look(mut self):
        """Work out its look from its fields, in the default theme: what
        it looks like until its first `update`."""
        ...


@always_inline
def _look_through_library[W: _Looked](mut widget: W):
    """Have the library work out `widget`'s look, `_settle_look`: the end of
    a widget's constructor. Resolving a look's styles is much of `drawing`'s
    style code, which a program would otherwise compile with every widget
    it builds."""
    var settled: Bool
    try:
        settled = entry[_SettleLook, "create_widget_look"]()(
            W._KIND, address(widget), layout_of[W](_STANDALONE_LAYOUT)
        )
    except e:
        abort(String(e))
    if not settled:
        abort(DIFFERENT_VERSION)


@always_inline
def _blank_look_through_library[W: _Looked]() -> ArcPointer[W._Look]:
    """The blank look of `W`'s kind, `W._blank_look`, built by the library:
    the start of a widget's constructor, which `_look_through_library` then
    settles. The program compiles only moving the pointer out of its cell."""
    var cell: Int
    try:
        cell = entry[_BlankLook, "create_widget_blank_look"]()(
            W._KIND, layout_of[W](_STANDALONE_LAYOUT)
        )
    except e:
        abort(String(e))
    if cell == 0:
        abort(DIFFERENT_VERSION)
    return take[ArcPointer[W._Look]](cell)
