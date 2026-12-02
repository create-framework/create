"""A rectangle's own frame: where a widget given a turned `rect` draws and
measures, as if the rect were upright.

A widget draws its upright self inside `_frame_transform(rect)`, which turns
it about the rect's centre, and turns the pointer back with `_to_frame`
before measuring it against `_upright(rect)`. A column, row or panel turned
the same way lays out against its upright rect, and hands each child the
rect `_turned` gives, so what is inside it turns with it."""

from create.geometry import Rectangle
from create.math import Point, Transform, Vector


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
    is upright: where it falls on `_upright(rect)`."""
    if rect.rotation == 0.0:
        return point
    return rect.position + (point - rect.position).rotate(-rect.rotation)


def _from_frame(rect: Rectangle, point: Point) -> Point:
    """`point`, placed against `_upright(rect)`, turned with `rect` about its
    centre: `_to_frame` undone."""
    if rect.rotation == 0.0:
        return point
    return rect.position + (point - rect.position).rotate(rect.rotation)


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
