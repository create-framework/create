"""`canvas.rotate` and `scale` about a point: it stays put, and the rest
turns or grows round it as a shape's own `rotate` and `scale` move it."""

from std.testing import TestSuite, assert_almost_equal

from create import *


def _assert_at(got: Point, want: Point) raises:
    assert_almost_equal(got.x, want.x, atol=1e-9)
    assert_almost_equal(got.y, want.y, atol=1e-9)


def test_a_turn_about_a_point_leaves_it_in_place() raises -> None:
    var canvas = Canvas(40, 40)
    canvas.translate(Vector(3, 4))
    canvas.rotate(PI / 2, about=(10, 0))
    _assert_at(canvas.to_screen((10, 0)), (13, 4))
    _assert_at(canvas.to_screen((12, 0)), (13, 6))


def test_a_scale_about_a_point_leaves_it_in_place() raises -> None:
    var canvas = Canvas(40, 40)
    with canvas.transform():
        canvas.scale(3, about=(10, -5))
        _assert_at(canvas.to_screen((10, -5)), (10, -5))
        _assert_at(canvas.to_screen((11, -4)), (13, -2))
    canvas.scale(-1, 2, about=(10, -5))
    _assert_at(canvas.to_screen((10, -5)), (10, -5))
    _assert_at(canvas.to_screen((11, -4)), (9, -3))


def test_about_is_the_current_origin_unless_given() raises -> None:
    var canvas = Canvas(40, 40)
    canvas.translate(Vector(3, 4))
    canvas.rotate(PI / 2)
    canvas.scale(2)
    _assert_at(canvas.to_screen((0, 0)), (3, 4))
    _assert_at(canvas.to_screen((1, 0)), (3, 6))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
