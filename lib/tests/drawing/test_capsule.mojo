"""`canvas.capsule` and `Capsule`: where the fill and the stroke land along
the sides and round the ends, the gradient's box, and that a capsule clips
like any region.

Offscreen 120 x 100 canvases (origin centred, y up), antialiasing off, read
back with `color_at`.
"""
from std.testing import TestSuite, assert_equal, assert_true

from create import *

comptime _FILL = Color(0x40, 0x80, 0xFF)


def _canvas() raises -> Canvas:
    var canvas = Canvas(120, 100, antialiasing=Antialiasing.OFF)
    canvas.fill(_FILL)
    canvas.disable_stroke()
    return canvas^


def _inked(mut canvas: Canvas, p: Point) raises -> Bool:
    return canvas.color_at(p) != Color.TRANSPARENT


def test_fill_reaches_the_sides_and_ends() raises -> None:
    var canvas = _canvas()
    canvas.capsule((-30, 0), (30, 0), 15)
    assert_equal(canvas.color_at((0.5, 0.5)), _FILL)
    assert_true(_inked(canvas, (0.5, 13.5)), "inside the side")
    assert_true(not _inked(canvas, (0.5, 16.5)), "past the side")
    assert_true(_inked(canvas, (43.5, 0.5)), "inside the round end")
    assert_true(not _inked(canvas, (46.5, 0.5)), "past the round end")
    # In the bounds' corner but outside the round end.
    assert_true(not _inked(canvas, (42.5, 12.5)), "in the bounds' corner")
    assert_true(_inked(canvas, (-40.5, 7.5)), "inside the other end")


def test_draw_matches_the_named_method() raises -> None:
    var drawn = _canvas()
    var named = _canvas()
    drawn.stroke(Color.BLACK, 3)
    named.stroke(Color.BLACK, 3)
    drawn.draw(Capsule((-20.0, -10.0), (25.0, 15.0), 12.0))
    named.capsule((-20.0, -10.0), (25.0, 15.0), 12.0)
    var a = drawn.snapshot()
    var b = named.snapshot()
    for j in range(a.height()):
        for i in range(a.width()):
            assert_equal(a.pixel(i, j), b.pixel(i, j))


def test_stroke_is_inset_and_as_thick_round_the_ends() raises -> None:
    var canvas = _canvas()
    canvas.disable_fill()
    canvas.stroke(Color.BLACK, 6)
    canvas.capsule((-30, 0), (30, 0), 15)
    assert_true(_inked(canvas, (0.5, 11.5)), "stroke along the side")
    assert_true(not _inked(canvas, (0.5, 7.5)), "inside the stroke, side")
    # Round the end, 45 degrees up from the axis.
    var outward = Vector.from_angle(PI / 4.0, 1.0)
    var tip = Point(30.0, 0.0)
    assert_true(_inked(canvas, tip + outward * 11.5), "stroke round the end")
    assert_true(not _inked(canvas, tip + outward * 7.5), "inside it, the end")


def test_outside_stroke_grows_it() raises -> None:
    var canvas = _canvas()
    canvas.stroke(Color.BLACK, 6)
    canvas.stroke_alignment(StrokeAlign.OUTSIDE)
    canvas.capsule((-30, 0), (30, 0), 15)
    assert_equal(canvas.color_at((0.5, 13.5)), _FILL)
    assert_equal(canvas.color_at((0.5, 18.5)), Color.BLACK)
    assert_true(not _inked(canvas, (0.5, 22.5)), "past the outside stroke")


def test_gradient_spans_its_bounds() raises -> None:
    # Left to right over the bounds, x -45..45: red at the round end's tip,
    # blue at the other.
    var canvas = _canvas()
    canvas.fill(Gradient.linear(Color.RED, Color.BLUE, direction=Vector.RIGHT))
    canvas.capsule((-30, 0), (30, 0), 15)
    var left = canvas.color_at((-44.5, 0.5))
    var right = canvas.color_at((44.5, 0.5))
    assert_true(left.red > 245 and left.blue < 10, String(left))
    assert_true(right.blue > 245 and right.red < 10, String(right))


def test_a_point_capsule_covers_its_circle() raises -> None:
    var dot = _canvas()
    var circle = _canvas()
    dot.capsule((5, 5), (5, 5), 25)
    circle.circle((5, 5), 25)
    var a = dot.snapshot()
    var b = circle.snapshot()
    # The flattened ends sit a fraction of a pixel inside the true circle,
    # so pixels may differ only along its rim: centre (65, 45) in image
    # coordinates, radius 25.
    for j in range(a.height()):
        for i in range(a.width()):
            if a.pixel(i, j) != b.pixel(i, j):
                var d = Point(Float64(i) + 0.5, Float64(j) + 0.5).distance(
                    (65.0, 45.0)
                )
                assert_true(
                    d > 24.0 and d < 26.0,
                    "differs off the rim at " + String(i) + ", " + String(j),
                )


def _zero_radius(
    alignment: StrokeAlign, join: StrokeJoin = StrokeJoin.MITER
) raises -> Canvas:
    var canvas = _canvas()
    canvas.stroke(Color.BLACK, 4)
    canvas.stroke_alignment(alignment)
    canvas.stroke_join(join)
    canvas.capsule((-30, 0), (30, 0), 0)
    return canvas^


def test_zero_radius_has_no_inside_to_fill_or_stroke() raises -> None:
    var canvas = _zero_radius(StrokeAlign.INSIDE)
    assert_true(not _inked(canvas, (0.5, 0.5)), "on the spine")
    assert_true(not _inked(canvas, (0.5, 1.5)), "beside the spine")


def test_zero_radius_strokes_along_its_spine() raises -> None:
    # Centred, the 4-thick band runs 2 either side of the spine; outside,
    # 4 either side.
    var center = _zero_radius(StrokeAlign.CENTER)
    assert_equal(center.color_at((0.5, 1.5)), Color.BLACK)
    assert_equal(center.color_at((0.5, -1.5)), Color.BLACK)
    assert_true(not _inked(center, (0.5, 2.5)), "past the centred band")
    var outside = _zero_radius(StrokeAlign.OUTSIDE)
    assert_equal(outside.color_at((0.5, 3.5)), Color.BLACK)
    assert_true(not _inked(outside, (0.5, 4.5)), "past the outside band")


def test_zero_radius_keeps_its_ends_round_whatever_the_join() raises -> None:
    # Centred, 4 thick: a half disc of radius 2 past each end, as at any
    # radius.
    for join in [StrokeJoin.MITER, StrokeJoin.BEVEL, StrokeJoin.ROUND]:
        var canvas = _zero_radius(StrokeAlign.CENTER, join)
        assert_equal(canvas.color_at((31.5, 0.5)), Color.BLACK, String(join))
        assert_true(not _inked(canvas, (31.5, 1.5)), String(join))


def test_a_point_with_no_radius_strokes_a_dot() raises -> None:
    var canvas = _canvas()
    canvas.stroke(Color.BLACK, 4)
    canvas.stroke_alignment(StrokeAlign.CENTER)
    canvas.capsule((0, 0), (0, 0), 0)
    assert_equal(canvas.color_at((1.5, 0.5)), Color.BLACK)
    assert_true(not _inked(canvas, (1.5, 1.5)), "past the dot")


def test_capsule_clips() raises -> None:
    var canvas = _canvas()
    with canvas.clip(Capsule((-30, 0), (30, 0), 15)):
        canvas.background(Color.RED)
    assert_equal(canvas.color_at((0.5, 0.5)), Color.RED)
    assert_equal(canvas.color_at((43.5, 0.5)), Color.RED)
    assert_true(not _inked(canvas, (42.5, 12.5)), "clipped off the corner")
    assert_true(not _inked(canvas, (0.5, 20.5)), "clipped off above")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
