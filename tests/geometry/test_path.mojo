from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from create.geometry import Bezier, FillRule, Path
from create.math import PI, TAU, Point, Vector


def _assert_point_near(p: Point, q: Point, tol: Float64 = 1e-9) raises:
    assert_almost_equal(p.x, q.x, atol=tol)
    assert_almost_equal(p.y, q.y, atol=tol)


def _tab() -> Path:
    """A 100 by 40 rectangle whose top bulges up into a curve, to y = 77.5
    in the middle."""
    return (
        Path((-50, 0))
        .line_to((50, 0))
        .line_to((50, 40))
        .bezier_to((50, 90), (-50, 90), (-50, 40))
    )


def _ring(
    sweep: Float64 = TAU, fill_rule: FillRule = FillRule.EVEN_ODD
) -> Path:
    """A 200-unit square, counter-clockwise, with a circle of radius 30 in
    its middle, running counter-clockwise for a positive `sweep`."""
    return (
        Path((-100, -100), fill_rule=fill_rule)
        .line_to((100, -100))
        .line_to((100, 100))
        .line_to((-100, 100))
        .begin_at((30, 0))
        .arc_to((0, 0), sweep)
    )


def _square(position: Point, half: Float64) -> Path:
    return Path(position + Vector(-half, -half)).lines_to(
        [
            position + Vector(half, -half),
            position + Vector(half, half),
            position + Vector(-half, half),
        ]
    )


def test_outlines_are_begun_and_added_to() raises -> None:
    var tab = _tab()
    assert_equal(len(tab._outlines), 1)
    assert_equal(len(tab._outlines[0].segments), 3)
    assert_true(tab._outlines[0].segments[0].straight)
    assert_false(tab._outlines[0].segments[2].straight)
    var ring = _ring()
    assert_equal(len(ring._outlines), 2)
    assert_equal(len(Path()._outlines), 0)
    assert_equal(len(Path((1, 2))._outlines), 1)


def test_building_leaves_the_path_it_was_called_on() raises -> None:
    var start = Path((0, 0))
    var longer = start.line_to((10, 0))
    assert_equal(len(start._outlines[0].segments), 0)
    assert_equal(len(longer._outlines[0].segments), 1)


def test_lines_to_matches_line_to_one_at_a_time() raises -> None:
    var one_at_a_time = Path((0, 0)).line_to((10, 0)).line_to((10, 10))
    var at_once = Path((0, 0)).lines_to([Point(10, 0), Point(10, 10)])
    assert_true(one_at_a_time == at_once)


def test_beziers_to_joins_a_gap_with_a_line() raises -> None:
    var curve = Bezier((10, 0), (10, 5), (5, 10), (0, 10))
    var path = Path((0, 0)).beziers_to([curve])
    ref segments = path._outlines[0].segments
    assert_equal(len(segments), 2)
    assert_true(segments[0].straight)
    assert_equal(segments[0].curve.end, Point(10, 0))
    assert_true(segments[1].curve == curve)
    # No gap, no line.
    assert_equal(
        len(Path((10, 0)).beziers_to([curve])._outlines[0].segments), 1
    )


def test_a_quadratic_is_kept_as_its_cubic() raises -> None:
    var path = Path((0, 0)).quadratic_to((3, 3), (6, 0))
    var curve = path._outlines[0].segments[0].curve
    _assert_point_near(curve.control1, Point(2, 2))
    _assert_point_near(curve.control2, Point(4, 2))
    assert_equal(
        String(path),
        (
            "Path(Point(0.0, 0.0)).bezier_to(Point(2.0, 2.0), Point(4.0,"
            " 2.0), Point(6.0, 0.0))"
        ),
    )


def test_prints_as_the_calls_that_build_it() raises -> None:
    assert_equal(String(Path()), "Path()")
    assert_equal(
        String(Path(fill_rule=FillRule.NONZERO)),
        "Path(fill_rule=FillRule.NONZERO)",
    )
    var path = (
        Path((0, 0), fill_rule=FillRule.NONZERO)
        .line_to((1, 0))
        .begin_at((5, 5))
        .line_to((6, 5))
    )
    assert_equal(
        String(path),
        (
            "Path(Point(0.0, 0.0),"
            " fill_rule=FillRule.NONZERO).line_to(Point(1.0,"
            " 0.0)).begin_at(Point(5.0, 5.0)).line_to(Point(6.0, 5.0))"
        ),
    )


def test_equality_compares_outlines_and_rule() raises -> None:
    assert_true(_tab() == _tab())
    assert_true(_tab() != _tab().line_to((0, 0)))
    assert_true(_ring() != _ring(fill_rule=FillRule.NONZERO))
    assert_true(
        _ring().with(fill_rule=FillRule.NONZERO)
        == _ring(fill_rule=FillRule.NONZERO)
    )


def test_contains_follows_the_curve() raises -> None:
    var tab = _tab()
    assert_true(tab.contains((0, 20)))
    assert_true(tab.contains((0, 70)))  # under the bulge
    assert_false(tab.contains((0, 80)))  # above it
    assert_false(tab.contains((45, 70)))  # beside it, where it curves down
    assert_true(tab.contains((50, 20)))  # on an edge
    assert_true(tab.contains((-50, 40)))  # closed back to the start


def test_even_odd_makes_a_hole_whichever_way_it_runs() raises -> None:
    for sweep in [TAU, -TAU]:
        var ring = _ring(sweep)
        assert_false(ring.contains((0, 0)))
        assert_true(ring.contains((60, 0)))
        assert_true(ring.contains((30, 0)))  # on the hole's edge
        assert_false(ring.contains((150, 0)))


def test_nonzero_makes_a_hole_only_when_it_runs_the_other_way() raises -> None:
    assert_true(_ring(TAU, FillRule.NONZERO).contains((0, 0)))
    assert_false(_ring(-TAU, FillRule.NONZERO).contains((0, 0)))
    assert_true(_ring(TAU).with(fill_rule=FillRule.NONZERO).contains((0, 0)))


def test_area_takes_out_the_hole() raises -> None:
    var expected = 200.0 * 200.0 - PI * 30.0 * 30.0
    assert_almost_equal(_ring().area(), expected, rtol=1e-4)
    assert_almost_equal(_ring(-TAU).area(), expected, rtol=1e-4)
    assert_almost_equal(
        _ring(TAU, FillRule.NONZERO).area(), 200.0 * 200.0, rtol=1e-9
    )
    assert_equal(Path().area(), 0.0)
    assert_equal(Path((1, 1)).line_to((2, 2)).area(), 0.0)


def test_center_is_the_centroid_of_what_it_encloses() raises -> None:
    _assert_point_near(_ring().center(), Point(0, 0), 1e-6)
    _assert_point_near(
        _ring().move_by(Vector(10, 5)).center(), Point(10, 5), 1e-6
    )
    # A square with a square hole in its right half: the centroid moves left.
    var holed = _square(Point(0, 0), 10).add(_square(Point(5, 0), 2))
    var area = 400.0 - 16.0
    _assert_point_near(holed.center(), Point(-16.0 * 5.0 / area, 0), 1e-9)
    assert_equal(Path().center(), Point(0, 0))


def test_bounds_are_exact_round_the_curves() raises -> None:
    var b = _tab().bounds()
    assert_almost_equal(b.left(), -50.0)
    assert_almost_equal(b.right(), 50.0)
    assert_almost_equal(b.bottom(), 0.0)
    assert_almost_equal(b.top(), 77.5)
    assert_equal(Path().bounds().width, 0.0)


def test_closest_point_is_on_the_nearest_outline() raises -> None:
    var ring = _ring()
    assert_equal(ring.closest_point((60, 0)), Point(60, 0))
    # On the flattened circle, a chord's width from the true one.
    var in_hole = ring.closest_point((5, 0))
    assert_almost_equal(in_hole.distance(Point(0, 0)), 30.0, rtol=1e-3)
    assert_true(in_hole.x > 29.0)
    assert_equal(Path().closest_point((3, 4)), Point(3, 4))


def test_moving_turning_and_scaling() raises -> None:
    var tab = _tab()
    var moved = tab.move_by(Vector(100, 0))
    assert_true(moved.contains((100, 70)))
    assert_false(moved.contains((0, 70)))
    var turned = tab.rotate(PI / 2, about=Point(0, 0))
    assert_true(turned.contains((-70, 0)))
    assert_false(turned.contains((0, 70)))
    var scaled = tab.scale(2, about=Point(0, 0))
    assert_almost_equal(scaled.area(), 4.0 * tab.area(), rtol=1e-9)
    assert_almost_equal(scaled.bounds().top(), 155.0)
    var collapsed = tab.scale(-1, about=Point(3, 4))
    assert_equal(collapsed.area(), 0.0)
    assert_equal(collapsed.bounds().position, Point(3, 4))


def test_moving_keeps_the_flattening_with_the_curves() raises -> None:
    var delta = Vector(12.5, -3.0)
    var moved = _tab().move_by(delta)
    var built = (
        Path(Point(-50, 0) + delta)
        .line_to(Point(50, 0) + delta)
        .line_to(Point(50, 40) + delta)
        .bezier_to(
            Point(50, 90) + delta,
            Point(-50, 90) + delta,
            Point(-50, 40) + delta,
        )
    )
    assert_equal(len(moved._flat.points), len(built._flat.points))
    for i in range(len(moved._flat.points)):
        _assert_point_near(moved._flat.points[i], built._flat.points[i], 1e-9)


def test_paths_overlap_unless_one_sits_in_a_hole() raises -> None:
    var ring = _ring()
    var in_band = _square(Point(60, 0), 5)
    var in_hole = _square(Point(0, 0), 5)
    var touching = _square(Point(105, 0), 5)
    var far = _square(Point(500, 0), 5)
    assert_true(ring.overlaps(in_band) and in_band.overlaps(ring))
    assert_false(ring.overlaps(in_hole) or in_hole.overlaps(ring))
    assert_true(ring.overlaps(touching) and touching.overlaps(ring))
    assert_false(ring.overlaps(far) or far.overlaps(ring))
    # A path round the whole ring overlaps it, though no edges meet.
    var around = _square(Point(0, 0), 300)
    assert_true(ring.overlaps(around) and around.overlaps(ring))
    # Only a second outline of a path reaches the ring.
    var two = _square(Point(500, 0), 5).add(in_band)
    assert_true(ring.overlaps(two) and two.overlaps(ring))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
