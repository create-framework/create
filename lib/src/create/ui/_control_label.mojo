"""Internal: a control's own label, the text above a slider, a field, or
another control that its `label` gives: how much of the control's rectangle it
takes, and how it is drawn there.

A control with a label keeps the room it takes, its `_label_room`, as of its
last update, and draws and hits itself in `_below_label` of its `rect`. With
no label the room is 0, and that is the whole of `rect`."""

from create.drawing import Canvas
from create.drawing.style import _ResolvedStyle
from create.geometry import Rectangle
from create.math import Point

from ._frame import _upright
from ._text_size import _anchor, _measure, _measure_height


comptime _LABEL_GAP = 4.0
"""The gap between a control's label and the control beneath it."""


def _label_height(
    mut canvas: Canvas, label: String, look: _ResolvedStyle
) raises -> Float64:
    """The room `label` takes above its control, the gap beneath it included:
    none when it is empty."""
    if not label:
        return 0
    return _measure_height(canvas, label, look) + _LABEL_GAP


def _with_label(
    mut canvas: Canvas,
    label: String,
    look: _ResolvedStyle,
    size: Tuple[Float64, Float64],
) raises -> Tuple[Float64, Float64]:
    """The size a control of `size` prefers with `label` above it."""
    return (
        max(size[0], _measure(canvas, label, look)),
        size[1] + _label_height(canvas, label, look),
    )


def _below_label(rect: Rectangle, room: Float64) -> Rectangle:
    """Where a control placed in `rect` is, in the frame where `rect` is
    upright: the whole of it short of the `room` its label takes at the
    top."""
    var control = _upright(rect)
    if room > 0:
        control.height = max(rect.height - room, 0.0)
        control.position = Point(
            rect.position.x,
            rect.position.y - rect.height / 2 + control.height / 2,
        )
    return control^


def _draw_label(
    mut canvas: Canvas,
    rect: Rectangle,
    label: String,
    room: Float64,
    look: _ResolvedStyle,
):
    """Draw `label` at the top of `rect`, which is upright, in the `room` it
    takes."""
    if room <= 0:
        return
    var height = room - _LABEL_GAP
    var strip = Rectangle(
        Point(rect.position.x, rect.top() - height / 2), rect.width, height
    )
    with canvas._with_style(look):
        canvas.text(label, _anchor(strip, look.text_alignment))
