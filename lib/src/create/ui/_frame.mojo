"""A rectangle's own frame: where a widget given a turned `rect` draws and
measures, as if the rect were upright.

A widget draws its upright self inside `_frame_transform(rect)`, which turns
it about the rect's centre: `_Framed` does that once for every widget. It
measures the pointer turned back into that frame, `_pointer_in(rect, …)`,
against upright shapes, and gives its ring and hit shapes upright too. A
column, row or panel turned the same way lays out against its upright rect,
and hands each child the rect `_turned` gives, so what is inside it turns
with it."""

from create.app import Context
from create.geometry import Rectangle
from create.math import Point, Transform, Vector
from create.drawing import Canvas, Drawable
from ._kind import _Kind
from ._standalone import _draw_through_library


trait _Framed(Drawable, _Kind):
    """A widget drawn in its rect's frame: it draws itself upright, and
    `_draw_framed`, written once here, turns it with its rect, so its text,
    clips and shadows turn too. `draw_to` has the library draw it, so that
    a program drawing a widget doesn't compile its drawing."""

    def _frame(self) -> Rectangle:
        """The rect it is drawn in, turned or not."""
        ...

    def _draw_upright(self, mut canvas: Canvas, rect: Rectangle):
        """Draw it against `rect`, `_frame()` made upright."""
        ...

    @always_inline
    def draw_to(self, mut canvas: Canvas):
        """Draw this onto `canvas`."""
        _draw_through_library(self, canvas)

    def _draw_framed(self, mut canvas: Canvas):
        """Draw it turned with its rect: `draw_to`, in the library."""
        var frame = self._frame()
        with canvas.transform(_frame_transform(frame)):
            self._draw_upright(canvas, _upright(frame))


def _upright(rect: Rectangle) -> Rectangle:
    """`rect` with its rotation taken away: the same centre, size and
    corners, upright."""
    var upright = rect.copy()
    upright.rotation = 0.0
    return upright^


def _frame_transform(rect: Rectangle) -> Transform:
    """The transform that turns `_upright(rect)` into `rect`: a turn by
    `rect.rotation` about its centre. With no rotation it changes nothing."""
    var centre = Vector(rect.position)
    return Transform(
        translation=centre - centre.rotate(rect.rotation),
        rotation=rect.rotation,
    )


def _to_frame(rect: Rectangle, point: Point) -> Point:
    """`point` turned back about `rect`'s centre, into the frame where `rect`
    is upright: where it falls on `_upright(rect)`. `_frame_transform(rect)`
    undone, as the same turn the other way, so no matrix is inverted."""
    if rect.rotation == 0.0:
        return point
    var back = rect.copy()
    back.rotation = -rect.rotation
    return _frame_transform(back).apply(point)


def _pointer_in(rect: Rectangle, context: Context, canvas: Canvas) -> Point:
    """The pointer, where `canvas` draws, turned into the frame where `rect`
    is upright: what a widget measures it against."""
    return _to_frame(rect, canvas.to_local(context.input.mouse_position))


def _from_frame(rect: Rectangle, point: Point) -> Point:
    """`point`, placed against `_upright(rect)`, turned with `rect` about its
    centre, as `_frame_transform(rect)` turns it: `_to_frame` undone."""
    if rect.rotation == 0.0:
        return point
    return _frame_transform(rect).apply(point)


def _in_frame(rect: Rectangle, other: Rectangle) -> Rectangle:
    """`other` as it sits in the frame where `rect` is upright: its centre
    turned back about `rect`'s, and `rect`'s rotation taken from its own.
    `_turned(rect, _in_frame(rect, other))` is `other` again."""
    if rect.rotation == 0.0:
        return other.copy()
    var placed = other.copy()
    placed.position = _to_frame(rect, other.position)
    placed.rotation = other.rotation - rect.rotation
    return placed^


def _turned(parent: Rectangle, child: Rectangle) -> Rectangle:
    """`child`, placed against `_upright(parent)`, turned with `parent`: its
    centre turned about `parent`'s, and its own rotation added to
    `parent`'s."""
    if parent.rotation == 0.0:
        return child.copy()
    var turned = child.copy()
    turned.position = _from_frame(parent, child.position)
    turned.rotation = child.rotation + parent.rotation
    return turned^


def _from_local(frame: Rectangle, local: Rectangle) -> Rectangle:
    """Where `local`, measured from `frame`'s centre as if `frame` were
    upright, is on the canvas: moved onto `frame`'s centre, then turned with
    it."""
    var moved = local.copy()
    moved.position = frame.position + Vector(local.position)
    return _turned(frame, moved)


def _to_local(frame: Rectangle, rect: Rectangle) -> Rectangle:
    """`rect`, on the canvas, measured from `frame`'s centre as if `frame`
    were upright: `_from_local` undone."""
    var local = _in_frame(frame, rect)
    local.position = Point(local.position - frame.position)
    return local^


def _visible(canvas: Canvas) -> Rectangle:
    """The part of the canvas on screen, in the current transform's frame:
    the bounds of its four corners there."""
    var corners = [
        canvas.to_local(Point(canvas.left(), canvas.bottom())),
        canvas.to_local(Point(canvas.right(), canvas.bottom())),
        canvas.to_local(Point(canvas.right(), canvas.top())),
        canvas.to_local(Point(canvas.left(), canvas.top())),
    ]
    var low = corners[0]
    var high = corners[0]
    for corner in corners:
        low = Point(min(low.x, corner.x), min(low.y, corner.y))
        high = Point(max(high.x, corner.x), max(high.y, corner.y))
    return Rectangle(
        Point((low.x + high.x) / 2, (low.y + high.y) / 2),
        high.x - low.x,
        high.y - low.y,
    )


def _sticks_out(rect: Rectangle, visible: Rectangle) -> Float64:
    """How far `rect`, turned or not, reaches past `visible`'s edges, summed
    over the four: 0 when it fits inside."""
    var b = rect.bounds()
    return (
        max(visible.left() - b.left(), 0.0)
        + max(b.right() - visible.right(), 0.0)
        + max(visible.bottom() - b.bottom(), 0.0)
        + max(b.top() - visible.top(), 0.0)
    )
