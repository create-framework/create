from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)
from create.geometry import FillRule, Path
from create.math import Point
from create.drawing._svg_path import (
    _filled,
    _parse_path_data,
    _parse_points,
)


def _one(d: String) raises -> Path:
    """The one subpath `d` holds."""
    var subpaths = _parse_path_data(d)
    assert_equal(len(subpaths), 1)
    return subpaths[0].path.copy()


def _assert_same(a: Path, b: Path) raises:
    """That two paths print the same. A straight piece's control points can
    differ in the last digit, since the compiler works out a constant one
    without the fused multiply a program uses."""
    assert_equal(String(a), String(b))


def _assert_near(a: Point, b: Point) raises:
    assert_almost_equal(a.x, b.x, atol=1e-6)
    assert_almost_equal(a.y, b.y, atol=1e-6)


def test_lines_absolute_and_relative() raises -> None:
    var expected = Path((10, 20)).line_to((30, 20)).line_to((30, 50))
    _assert_same(_one("M10 20 L30 20 L30 50"), expected)
    _assert_same(_one("m10 20 l20 0 l0 30"), expected)
    _assert_same(_one("M10 20 H30 V50"), expected)
    _assert_same(_one("M10 20 h20 v30"), expected)


def test_numbers_after_a_move_are_lines() raises -> None:
    var expected = Path((10, 20)).line_to((30, 20)).line_to((30, 50))
    _assert_same(_one("M10 20 30 20 30 50"), expected)
    _assert_same(_one("m10 20 20 0 0 30"), expected)


def test_compact_numbers() raises -> None:
    _assert_same(_one("M1.5.5L-1-2"), Path((1.5, 0.5)).line_to((-1, -2)))
    _assert_same(_one("M1e1,2E-1 L+3 , 4"), Path((10, 0.2)).line_to((3, 4)))
    assert_equal(
        _one("M0 0L1.12345678901234567890 0"),
        Path((0, 0)).line_to((1.1234567890123457, 0)),
    )


def test_cubic_and_smooth_cubic() raises -> None:
    var expected = (
        Path((0, 0))
        .bezier_to((0, 10), (10, 10), (10, 0))
        .bezier_to((10, -10), (20, -10), (20, 0))
    )
    _assert_same(_one("M0 0 C0 10 10 10 10 0 S20 -10 20 0"), expected)
    _assert_same(_one("M0 0 c0 10 10 10 10 0 s10 -10 10 0"), expected)


def test_smooth_cubic_after_a_line_starts_at_the_point() raises -> None:
    assert_equal(
        _one("M0 0 L10 0 S20 10 20 0"),
        Path((0, 0)).line_to((10, 0)).bezier_to((10, 0), (20, 10), (20, 0)),
    )


def test_quadratic_and_smooth_quadratic() raises -> None:
    var expected = (
        Path((0, 0))
        .quadratic_to((5, 10), (10, 0))
        .quadratic_to((15, -10), (20, 0))
    )
    _assert_same(_one("M0 0 Q5 10 10 0 T20 0"), expected)
    _assert_same(_one("M0 0 q5 10 10 0 t10 0"), expected)
    # After something other than a quadratic, `T`'s control is the point.
    assert_equal(
        _one("M0 0 L10 0 T20 0"),
        Path((0, 0)).line_to((10, 0)).quadratic_to((10, 0), (20, 0)),
    )


def test_a_half_circle_arc() raises -> None:
    var path = _one("M0 0 A10 10 0 0 1 20 0")
    _assert_near(path.at(1.0), Point(20, 0))
    # Clockwise on screen, y down: through the top, at y = -10.
    var middle = path.at_distance(path.length() / 2.0)
    _assert_near(middle, Point(10, -10))
    for i in range(11):
        var p = path.at(Float64(i) / 10.0)
        assert_almost_equal(p.distance(Point(10, 0)), 10.0, atol=1e-4)


def test_arc_flags_pick_the_arc() raises -> None:
    # A radius of 10 between points 10 apart: the large arc goes the long
    # way round, and the sweep flag picks the side.
    var small = _one("M0 0 A10 10 0 0 1 10 0")
    var large = _one("M0 0 a10 10 0 1 1 10 0")
    assert_true(large.length() > 3.0 * small.length())
    var other_side = _one("M0 0 A10 10 0 0 0 10 0")
    assert_true(small.at(0.5).y < 0.0)
    assert_true(other_side.at(0.5).y > 0.0)
    _assert_near(large.at(1.0), Point(10, 0))


def test_arc_flags_without_separators() raises -> None:
    assert_equal(_one("M0 0a10 10 0 0110 0"), _one("M0 0 a10 10 0 0 1 10 0"))


def test_arc_radii_too_small_are_scaled_up() raises -> None:
    var path = _one("M0 0 A1 1 0 0 1 20 0")
    _assert_near(path.at(1.0), Point(20, 0))
    _assert_near(path.at_distance(path.length() / 2.0), Point(10, -10))


def test_a_turned_elliptical_arc_ends_on_its_end() raises -> None:
    var path = _one("M5 5 A20 10 30 1 0 40 25")
    _assert_near(path.at(0.0), Point(5, 5))
    _assert_near(path.at(1.0), Point(40, 25))


def test_an_arc_with_a_zero_radius_is_a_line() raises -> None:
    _assert_same(_one("M0 0 A0 10 0 0 1 20 0"), Path((0, 0)).line_to((20, 0)))


def test_closed_and_open_subpaths() raises -> None:
    var subpaths = _parse_path_data("M0 0 L10 0 L10 10 Z M20 0 L30 0")
    assert_equal(len(subpaths), 2)
    assert_true(subpaths[0].closed)
    assert_false(subpaths[1].closed)
    _assert_same(subpaths[1].path, Path((20, 0)).line_to((30, 0)))


def test_a_line_after_close_starts_where_the_subpath_began() raises -> None:
    var subpaths = _parse_path_data("M5 5 L10 5 L10 10 z l5 0")
    assert_equal(len(subpaths), 2)
    _assert_same(subpaths[1].path, Path((5, 5)).line_to((10, 5)))
    # A relative move after a close is from where the subpath began.
    var moved = _parse_path_data("M5 5 L10 5 Z m1 1 l1 0")
    assert_equal(moved[1].path, Path((6, 6)).line_to((7, 6)))


def test_a_square_with_a_hole() raises -> None:
    var shape = _filled(
        _parse_path_data("M0 0 H30 V30 H0 Z M10 10 H20 V20 H10 Z"),
        FillRule.EVEN_ODD,
    )
    assert_true(shape.contains(Point(5, 5)))
    assert_false(shape.contains(Point(15, 15)))
    assert_almost_equal(shape.area(), 800.0, atol=1e-6)


def test_points() raises -> None:
    var points = _parse_points(" 0,0 10 0, 10 , 10 -5-5 ")
    assert_equal(len(points), 4)
    assert_equal(points[2], Point(10, 10))
    assert_equal(points[3], Point(-5, -5))
    with assert_raises(contains="an x without its y"):
        _ = _parse_points("0 0 10")


def test_malformed_path_data_raises() raises -> None:
    with assert_raises(contains="path data starts with a move"):
        _ = _parse_path_data("L10 10")
    with assert_raises(contains="expected a number"):
        _ = _parse_path_data("M10")
    with assert_raises(contains="expected a flag"):
        _ = _parse_path_data("M0 0 A10 10 0 2 1 5 5")
    with assert_raises(contains="unknown command 'X'"):
        _ = _parse_path_data("M0 0 X10 10")
    with assert_raises(contains="character 6"):
        _ = _parse_path_data("M0 0 #")


def test_empty_path_data_has_no_subpaths() raises -> None:
    assert_equal(len(_parse_path_data("")), 0)
    assert_equal(len(_parse_path_data("  ")), 0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
