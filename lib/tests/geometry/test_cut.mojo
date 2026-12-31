from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from create.geometry import (
    Arc,
    Circle,
    Line,
    Path,
    Rectangle,
    Region,
    Shape,
    Spline,
)
from create.math import PI, Point


def _square() -> Rectangle:
    """A 100-wide square centred on the origin."""
    return Rectangle((0, 0), 100, 100)


def _ring() -> Shape:
    """A circle of radius 80 with a hole of radius 40, both about the
    origin."""
    return Shape(Circle((0, 0), 80)).add(Circle((0, 0), 40))


def _has_curves(shape: Shape) -> Bool:
    for outline in shape._outlines:
        for segment in outline.segments:
            if not segment.straight:
                return True
    return False


# Cutting through


def test_cut_square_across_gives_left_above_and_right_below() raises -> None:
    var halves = _square().cut(Line((-80, 10), (80, 10)))
    ref left = halves[0]
    ref right = halves[1]
    assert_equal(left.area(), 4000.0)
    assert_equal(right.area(), 6000.0)
    assert_equal(len(left._outlines), 1)
    assert_equal(len(right._outlines), 1)
    assert_true(left.contains(Point(0, 40)))
    assert_false(left.contains(Point(0, -40)))
    assert_true(right.contains(Point(0, -40)))
    assert_false(right.contains(Point(0, 40)))


def test_cut_curve_run_backwards_swaps_the_sides() raises -> None:
    var halves = _square().cut(Line((80, 10), (-80, 10)))
    ref left = halves[0]
    ref right = halves[1]
    assert_equal(left.area(), 6000.0)
    assert_equal(right.area(), 4000.0)


def test_cut_through_two_corners() raises -> None:
    var halves = _square().cut(Line((-80, -80), (80, 80)))
    ref left = halves[0]
    ref right = halves[1]
    assert_equal(left.area(), 5000.0)
    assert_equal(right.area(), 5000.0)
    assert_equal(len(left._outlines[0].segments), 2)
    assert_true(left.contains(Point(-30, 30)))


def test_cut_circle_through_its_centre_halves_it() raises -> None:
    var halves = Circle((0, 0), 50).cut(Line((-60, -60), (60, 60)))
    ref left = halves[0]
    ref right = halves[1]
    var half = Circle((0, 0), 50).area() / 2
    assert_almost_equal(left.area(), half, rtol=1e-3)
    assert_almost_equal(right.area(), half, rtol=1e-3)
    assert_true(left.contains(Point(-20, 20)))
    assert_true(right.contains(Point(20, -20)))


def test_cut_keeps_the_shapes_curves() raises -> None:
    var halves = Circle((0, 0), 50).cut(Line((-60, 0), (60, 0)))
    ref left = halves[0]
    ref right = halves[1]
    assert_true(_has_curves(left))
    assert_true(_has_curves(right))


def test_cut_along_an_arc_leaves_arcs() raises -> None:
    # A quarter circle of radius 100 about the square's bottom-left corner,
    # from its right edge round to its top.
    var arc = Arc((-50, -50), 100, 0, PI / 2)
    var halves = _square().cut(arc)
    ref left = halves[0]
    ref right = halves[1]
    var quarter = PI * 100 * 100 / 4
    assert_almost_equal(left.area(), quarter, rtol=1e-3)
    assert_almost_equal(right.area(), 10000 - quarter, rtol=1e-3)
    assert_true(_has_curves(left))
    assert_true(_has_curves(right))


def test_cut_along_a_path_of_lines() raises -> None:
    # Down the middle, then out to the right.
    var path = Path((0, 80)).line_to((0, 0)).line_to((80, 0))
    var halves = _square().cut(path)
    ref left = halves[0]
    ref right = halves[1]
    assert_equal(left.area(), 2500.0)
    assert_equal(right.area(), 7500.0)
    assert_true(left.contains(Point(25, 25)))


def test_cut_along_a_spline() raises -> None:
    var spline = Spline([Point(-80, 0), Point(0, 20), Point(80, 0)])
    var halves = _square().cut(spline)
    ref left = halves[0]
    ref right = halves[1]
    assert_almost_equal(left.area() + right.area(), 10000, rtol=1e-6)
    assert_true(left.area() < 5000)
    assert_true(left.contains(Point(0, 40)))
    assert_true(right.contains(Point(0, -40)))


def test_cut_crossing_several_times_gives_several_pieces() raises -> None:
    # A zigzag that leaves through the top and comes back in.
    var wave = (
        Path((-80, 0)).line_to((-20, 80)).line_to((20, 80)).line_to((80, 0))
    )
    var halves = _square().cut(wave)
    ref left = halves[0]
    ref right = halves[1]
    assert_equal(len(left._outlines), 2)
    assert_equal(len(right._outlines), 1)
    assert_almost_equal(left.area() + right.area(), 10000, rtol=1e-9)
    assert_true(left.contains(Point(-48, 48)))
    assert_true(left.contains(Point(48, 48)))
    assert_true(right.contains(Point(0, 45)))


# Holes


def test_cut_through_a_ring_leaves_two_arches() raises -> None:
    var halves = _ring().cut(Line((-100, 0), (100, 0)))
    ref left = halves[0]
    ref right = halves[1]
    var half = _ring().area() / 2
    assert_equal(len(left._outlines), 1)
    assert_equal(len(right._outlines), 1)
    assert_almost_equal(left.area(), half, rtol=1e-3)
    assert_almost_equal(right.area(), half, rtol=1e-3)
    assert_true(left.contains(Point(0, 60)))
    assert_false(left.contains(Point(0, 20)))


def test_cut_missing_the_hole_keeps_it() raises -> None:
    var halves = _ring().cut(Line((-100, 60), (100, 60)))
    ref left = halves[0]
    ref right = halves[1]
    assert_equal(len(right._outlines), 2)
    assert_false(right.contains(Point(0, 0)))
    assert_true(right.contains(Point(0, -60)))
    assert_almost_equal(left.area() + right.area(), _ring().area(), rtol=1e-4)


def test_cut_one_wall_of_a_ring_leaves_it_whole() raises -> None:
    # From outside the ring into its hole: it opens, but nothing comes off.
    var halves = _ring().cut(Line((0, -100), (0, -20)))
    ref left = halves[0]
    ref right = halves[1]
    assert_almost_equal(left.area() + right.area(), _ring().area(), rtol=1e-6)
    assert_true(left.area() == 0.0 or right.area() == 0.0)


def test_cut_along_a_closed_curve_cuts_out_its_inside() raises -> None:
    # Counter-clockwise round a 40-wide square in the middle.
    var path = (
        Path((-20, -20))
        .line_to((20, -20))
        .line_to((20, 20))
        .line_to((-20, 20))
        .line_to((-20, -20))
    )
    var halves = _square().cut(path)
    ref left = halves[0]
    ref right = halves[1]
    assert_equal(len(left._outlines), 1)
    assert_equal(len(right._outlines), 2)
    assert_equal(left.area(), 1600.0)
    assert_equal(right.area(), 8400.0)
    assert_true(left.contains(Point(0, 0)))
    assert_false(right.contains(Point(0, 0)))
    assert_true(right.contains(Point(40, 40)))


def test_cut_along_a_circle_cuts_out_a_disc() raises -> None:
    var halves = _square().cut(Arc((0, 0), 20, 0, 2 * PI))
    ref left = halves[0]
    ref right = halves[1]
    var disc = Circle((0, 0), 20).area()
    assert_almost_equal(left.area(), disc, rtol=1e-3)
    assert_almost_equal(right.area(), 10000 - disc, rtol=1e-3)
    assert_false(right.contains(Point(0, 0)))


# Curves that don't cut through


def test_cut_missing_goes_to_the_side_it_is_on() raises -> None:
    var halves = _square().cut(Line((-80, -70), (80, -70)))
    ref left = halves[0]
    ref right = halves[1]
    assert_equal(left.area(), 10000.0)
    assert_equal(len(right._outlines), 0)
    assert_equal(right.area(), 0.0)
    assert_false(right.intersects(_square()))


def test_cut_ending_inside_cuts_nothing_off() raises -> None:
    var halves = _square().cut(Line((-80, 10), (20, 10)))
    ref left = halves[0]
    ref right = halves[1]
    assert_equal(left.area() + right.area(), 10000.0)
    assert_true(left.area() == 0.0 or right.area() == 0.0)
    var whole = halves[0].copy() if left.area() > 0 else halves[1].copy()
    assert_equal(len(whole._outlines), 1)
    assert_equal(len(whole._outlines[0].segments), 3)


def test_cut_wholly_inside_cuts_nothing_off() raises -> None:
    # The square's centre is below the line, on its right.
    var halves = _square().cut(Line((-20, 10), (20, 10)))
    ref left = halves[0]
    ref right = halves[1]
    assert_equal(len(left._outlines), 0)
    assert_equal(right.area(), 10000.0)


def test_cut_of_an_empty_shape_is_empty() raises -> None:
    var halves = Shape().cut(Line((-80, 0), (80, 0)))
    ref left = halves[0]
    ref right = halves[1]
    assert_equal(len(left._outlines), 0)
    assert_equal(len(right._outlines), 0)


def test_cut_along_a_point_cuts_nothing() raises -> None:
    var halves = _square().cut(Line((0, 0), (0, 0)))
    ref left = halves[0]
    ref right = halves[1]
    assert_equal(left.area(), 10000.0)
    assert_equal(right.area(), 0.0)


def test_cut_along_an_edge_cuts_nothing() raises -> None:
    var halves = _square().cut(Line((-80, 50), (80, 50)))
    ref left = halves[0]
    ref right = halves[1]
    assert_equal(left.area() + right.area(), 10000.0)
    assert_true(left.area() == 0.0 or right.area() == 0.0)


def test_cutting_with_a_point_out_of_reach_cuts_nothing_off() raises -> None:
    for far in [FloatLiteral.infinity, FloatLiteral.nan, 1e308, 1e160]:
        var whole = _square().cut(Line((-80, 0), (far, 0)))
        assert_almost_equal(whole[0].area() + whole[1].area(), 10000.0)
        assert_equal(len(whole[0]._outlines) + len(whole[1]._outlines), 1)
        var none = Circle((0, 0), far).cut(Line((-80, 0), (80, 0)))
        assert_equal(none[0].area() + none[1].area(), 0.0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
