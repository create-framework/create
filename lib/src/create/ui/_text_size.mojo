"""Internal: how big a widget's text is drawn, and where in a rectangle it is
anchored."""

from create.drawing import Canvas
from create.drawing._text import NO_WRAP
from create.drawing.style import _ResolvedStyle
from create.geometry import Align, Rectangle
from create.math import Point


def _measure(
    mut canvas: Canvas, text: String, look: _ResolvedStyle
) raises -> Float64:
    """How wide `text` is drawn in `look`'s font, size, and weight."""
    if not text:
        return 0
    with canvas._with_style(look):
        return canvas.text_width(text)


def _measure_height(
    mut canvas: Canvas,
    text: String,
    look: _ResolvedStyle,
    wrap: Float64 = NO_WRAP,
) raises -> Float64:
    """How tall `text` is drawn in `look`'s font and size, all its lines
    counted, those it wraps onto at a width of `wrap` included. An empty text
    is as tall as a line, so a label filled in later keeps its place."""
    with canvas._with_style(look):
        return canvas._measure_height(text, wrap)


def _anchor(rect: Rectangle, alignment: Align) -> Point:
    """The point of `rect` that text placed by `alignment` is anchored to:
    its centre, or the middle of the edge or the corner `alignment` names."""
    var x = rect.position.x
    var y = rect.position.y
    if (
        alignment == Align.LEFT
        or alignment == Align.TOP_LEFT
        or alignment == Align.BOTTOM_LEFT
    ):
        x -= rect.width / 2
    elif (
        alignment == Align.RIGHT
        or alignment == Align.TOP_RIGHT
        or alignment == Align.BOTTOM_RIGHT
    ):
        x += rect.width / 2
    if (
        alignment == Align.TOP
        or alignment == Align.TOP_LEFT
        or alignment == Align.TOP_RIGHT
    ):
        y += rect.height / 2
    elif (
        alignment == Align.BOTTOM
        or alignment == Align.BOTTOM_LEFT
        or alignment == Align.BOTTOM_RIGHT
    ):
        y -= rect.height / 2
    return Point(x, y)
