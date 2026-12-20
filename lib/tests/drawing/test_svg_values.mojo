from std.math import sqrt
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)
from create.color import Color
from create.math import Point, Transform
from create.drawing._svg_values import (
    _parse_color,
    _parse_length,
    _parse_transform,
)


def _color(text: String) raises -> Color:
    return _parse_color(text, Color.BLACK).value()


def _assert_near(a: Point, b: Point) raises:
    assert_almost_equal(a.x, b.x, atol=1e-9)
    assert_almost_equal(a.y, b.y, atol=1e-9)


def test_hex_colours() raises -> None:
    assert_equal(_color("#f80"), Color(255, 136, 0))
    assert_equal(_color("#F808"), Color(255, 136, 0, 136))
    assert_equal(_color("#12aBcD"), Color(0x12, 0xAB, 0xCD))
    assert_equal(_color(" #12abcd80 "), Color(0x12, 0xAB, 0xCD, 0x80))


def test_rgb_colours() raises -> None:
    assert_equal(_color("rgb(10, 20, 30)"), Color(10, 20, 30))
    assert_equal(_color("rgb(100%,50%,0%)"), Color(255, 128, 0))
    assert_equal(_color("rgba(10,20,30,0.5)"), Color(10, 20, 30, 128))
    assert_equal(_color("rgb(10 20 30 / 50%)"), Color(10, 20, 30, 128))
    assert_equal(_color("RGB(300, -5, 0)"), Color(255, 0, 0))


def test_named_colours() raises -> None:
    assert_equal(_color("red"), Color(255, 0, 0))
    assert_equal(_color("CornflowerBlue"), Color(100, 149, 237))
    assert_equal(_color("aliceblue"), Color(240, 248, 255))
    assert_equal(_color("yellowgreen"), Color(154, 205, 50))
    assert_equal(_color("transparent"), Color(0, 0, 0, 0))


def test_hue_colours() raises -> None:
    assert_equal(_color("hsl(120, 100%, 50%)"), Color(0, 255, 0))
    assert_equal(_color("hsl(0 100% 25%)"), Color(128, 0, 0))
    assert_equal(_color("hsl(0.5turn 100% 50%)"), Color(0, 255, 255))
    assert_equal(_color("hsla(240, 100%, 50%, 0.5)"), Color(0, 0, 255, 128))
    assert_equal(_color("hsl(240 100% 50% / 50%)"), Color(0, 0, 255, 128))
    assert_equal(_color("hsl(0, 0%, 100%)"), Color(255, 255, 255))
    assert_equal(_color("hwb(0 0% 0%)"), Color(255, 0, 0))
    assert_equal(_color("hwb(0 0% 100%)"), Color(0, 0, 0))
    assert_equal(_color("hwb(90 60% 60%)"), Color(128, 128, 128))
    with assert_raises(contains="unknown angle unit"):
        _ = _color("hsl(10px, 50%, 50%)")


def test_none_and_current_colour() raises -> None:
    assert_false(_parse_color("none", Color.BLACK))
    assert_equal(
        _parse_color("currentColor", Color(1, 2, 3)).value(), Color(1, 2, 3)
    )


def test_unknown_colours_raise() raises -> None:
    with assert_raises(contains="unknown colour 'reddish'"):
        _ = _color("reddish")
    with assert_raises(contains="unknown colour"):
        _ = _color("aliceblu")
    with assert_raises(contains="bad colour"):
        _ = _color("#12345")
    with assert_raises(contains="bad colour"):
        _ = _color("#ggg")


def test_lengths() raises -> None:
    assert_equal(_parse_length("12"), 12.0)
    assert_equal(_parse_length("12px"), 12.0)
    assert_equal(_parse_length("1in"), 96.0)
    assert_equal(_parse_length("72pt"), 96.0)
    assert_equal(_parse_length("1pc"), 16.0)
    assert_almost_equal(_parse_length("25.4mm"), 96.0)
    assert_almost_equal(_parse_length("2.54cm"), 96.0)
    assert_equal(_parse_length("1e2"), 100.0)
    with assert_raises(contains="unsupported unit '%'"):
        _ = _parse_length("50%")
    with assert_raises(contains="unsupported unit 'em'"):
        _ = _parse_length("2em")


def test_each_transform() raises -> None:
    var p = Point(1, 2)
    _assert_near(_parse_transform("translate(10 20)").apply(p), Point(11, 22))
    _assert_near(_parse_transform("translate(10)").apply(p), Point(11, 2))
    _assert_near(_parse_transform("scale(2, 3)").apply(p), Point(2, 6))
    _assert_near(_parse_transform("scale(2)").apply(p), Point(2, 4))
    _assert_near(
        _parse_transform("matrix(1 2 3 4 5 6)").apply(p), Point(12, 16)
    )
    # Clockwise on screen, y down: (1, 0) turns onto (0, 1).
    _assert_near(_parse_transform("rotate(90)").apply(Point(1, 0)), Point(0, 1))
    _assert_near(
        _parse_transform("rotate(90 10 10)").apply(Point(11, 10)),
        Point(10, 11),
    )
    _assert_near(_parse_transform("skewX(45)").apply(p), Point(3, 2))
    _assert_near(_parse_transform("skewY(45)").apply(p), Point(1, 3))


def test_a_list_applies_its_last_first() raises -> None:
    var t = _parse_transform("translate(10,0) scale(2)")
    _assert_near(t.apply(Point(1, 1)), Point(12, 2))
    var u = _parse_transform(" scale(2) , translate(10 0) ")
    _assert_near(u.apply(Point(1, 1)), Point(22, 2))
    _assert_near(_parse_transform("").apply(Point(1, 1)), Point(1, 1))


def test_bad_transforms_raise() raises -> None:
    with assert_raises(contains="'rotate' can't take 2 numbers"):
        _ = _parse_transform("rotate(1 2)")
    with assert_raises(contains="'shear' can't take 1 numbers"):
        _ = _parse_transform("shear(1)")
    with assert_raises(contains="expected '('"):
        _ = _parse_transform("scale 2")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
