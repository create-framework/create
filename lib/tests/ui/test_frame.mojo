"""A rectangle's own frame: the transform that turns its upright self into
it, points turned back into it, and rects laid out in it turned with it."""
from std.testing import TestSuite, assert_almost_equal, assert_equal

from create import *
from create.ui._frame import (
    _frame_transform,
    _from_frame,
    _in_frame,
    _to_frame,
    _turned,
    _upright,
)

# A quarter turn about (50, 20): the 200 x 40 bar stands upright, its
# upright right end at the top.
comptime _UP = Rectangle((50, 20), 200, 40, rotation=PI / 2)
comptime _ODD = Rectangle((-30, 10), 120, 60, rotation=PI / 6)


def _assert_near(got: Point, expected: Point) raises:
    assert_almost_equal(got.x, expected.x, atol=1e-9)
    assert_almost_equal(got.y, expected.y, atol=1e-9)


def test_upright_takes_away_only_the_rotation() raises -> None:
    var turned = Rectangle((50, 20), 200, 40, corner_radius=6, rotation=1.0)
    assert_equal(
        _upright(turned), Rectangle((50, 20), 200, 40, corner_radius=6)
    )


def test_the_transform_turns_about_the_centre() raises -> None:
    var t = _frame_transform(_UP)
    _assert_near(t.apply(Point(50, 20)), Point(50, 20))  # the centre stays
    # The upright right end turns to the top.
    _assert_near(t.apply(Point(150, 20)), Point(50, 120))


def test_the_transform_moves_each_corner_to_its_turned_one() raises -> None:
    var upright = _upright(_ODD)
    var t = _frame_transform(_ODD)
    var corners = upright._points()
    var turned = _ODD._points()
    for i in range(4):
        _assert_near(t.apply(corners[i]), turned[i])


def test_to_frame_undoes_the_transform() raises -> None:
    var t = _frame_transform(_ODD)
    for p in [Point(0, 0), Point(40, -25), Point(-100, 70)]:
        _assert_near(_to_frame(_ODD, t.apply(p)), p)


def test_from_frame_is_the_transform_and_undoes_to_frame() raises -> None:
    var t = _frame_transform(_ODD)
    for p in [Point(0, 0), Point(40, -25), Point(-100, 70)]:
        _assert_near(_from_frame(_ODD, p), t.apply(p))
        _assert_near(_from_frame(_ODD, _to_frame(_ODD, p)), p)


def test_to_frame_measures_against_the_upright_rect() raises -> None:
    # Up the turned bar is along the upright one.
    _assert_near(_to_frame(_UP, Point(50, 100)), Point(130, 20))
    assert_equal(
        _upright(_UP).contains(_to_frame(_UP, Point(50, 100))),
        _UP.contains(Point(50, 100)),
    )


def test_with_no_rotation_nothing_moves() raises -> None:
    var rect = Rectangle((50, 20), 200, 40)
    var child = Rectangle((10, 5), 30, 10, rotation=0.25)
    assert_equal(_frame_transform(rect), Transform())
    assert_equal(_to_frame(rect, Point(3, 4)), Point(3, 4))
    assert_equal(_turned(rect, child), child)


def test_turned_places_a_child_where_the_drawing_turns_it() raises -> None:
    var child = Rectangle((-60, 10), 40, 12)  # against the upright parent
    var turned = _turned(_ODD, child)
    assert_almost_equal(turned.rotation, PI / 6)
    var t = _frame_transform(_ODD)
    _assert_near(turned.position, t.apply(child.position))
    var corners = child._points()
    var turned_corners = turned._points()
    for i in range(4):
        _assert_near(turned_corners[i], t.apply(corners[i]))


def test_in_frame_undoes_turned() raises -> None:
    var child = Rectangle((-60, 10), 40, 12, rotation=0.2)
    var back = _in_frame(_ODD, _turned(_ODD, child))
    _assert_near(back.position, child.position)
    assert_almost_equal(back.rotation, child.rotation)


def test_turned_adds_the_rotations() raises -> None:
    var child = Rectangle((50, 20), 30, 10, rotation=PI / 6)
    var turned = _turned(_UP, child)
    assert_almost_equal(turned.rotation, PI / 2 + PI / 6)
    _assert_near(turned.position, Point(50, 20))  # the centres coincide


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
