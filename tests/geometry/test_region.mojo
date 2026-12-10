from std.testing import TestSuite, assert_equal, assert_false, assert_true
from create.geometry import Polygon
from create.geometry._region import (
    _Region,
    _contains_point,
    _holds_strictly,
    _pieces,
)
from create.math import PI, Point, Vector


def _square(half: Float64, clockwise: Bool) -> List[Point]:
    """A square about the origin, its corners counter-clockwise unless
    `clockwise`."""
    var corners: List[Point] = [
        Point(-half, -half),
        Point(half, -half),
        Point(half, half),
        Point(-half, half),
    ]
    if clockwise:
        corners.reverse()
    return corners^


def _ring(even_odd: Bool, hole_clockwise: Bool) -> _Region:
    """A 20-unit square with a 10-unit square in its middle."""
    var loops: List[List[Point]] = [
        _square(10.0, False),
        _square(5.0, hole_clockwise),
    ]
    return _Region(loops, even_odd=even_odd)


def _pentagram() -> List[Point]:
    var points = List[Point]()
    for i in range(5):
        points.append(
            Point(0, 0)
            + Vector.from_angle(PI / 2 + Float64(i) * 4 * PI / 5, 10)
        )
    return points^


def test_even_odd_makes_a_hole_whichever_way_it_winds() raises -> None:
    for clockwise in [False, True]:
        var ring = _ring(True, clockwise)
        assert_false(_contains_point(ring, Point(0, 0)))
        assert_true(_contains_point(ring, Point(7.5, 0)))
        assert_false(_contains_point(ring, Point(20, 0)))


def test_nonzero_makes_a_hole_only_when_wound_the_other_way() raises -> None:
    assert_true(_contains_point(_ring(False, False), Point(0, 0)))
    assert_false(_contains_point(_ring(False, True), Point(0, 0)))
    assert_true(_contains_point(_ring(False, True), Point(7.5, 0)))


def test_the_hole_edge_is_boundary() raises -> None:
    var ring = _ring(True, False)
    assert_true(_contains_point(ring, Point(5, 0)))
    assert_false(_holds_strictly(ring, Point(5, 0)))
    assert_true(_holds_strictly(ring, Point(7.5, 0)))
    assert_false(_holds_strictly(ring, Point(0, 0)))


def test_an_even_odd_ring_is_all_rim() raises -> None:
    var pieces = _pieces(_ring(True, False))
    assert_equal(len(pieces[0]), 8)
    assert_equal(len(pieces[1]), 0)


def test_a_pentagram_has_seams_only_under_nonzero() raises -> None:
    var loops: List[List[Point]] = [_pentagram()]
    var nonzero = _pieces(_Region(loops, even_odd=False))
    assert_equal(len(nonzero[0]), 10)
    assert_equal(len(nonzero[1]), 5)
    var even_odd = _pieces(_Region(loops, even_odd=True))
    assert_equal(len(even_odd[0]), 15)
    assert_equal(len(even_odd[1]), 0)
    # Under even-odd, the doubly wound centre is a hole.
    assert_false(_contains_point(_Region(loops, even_odd=True), Point(0, 0)))
    assert_true(_contains_point(_Region(loops, even_odd=False), Point(0, 0)))


def test_one_loop_matches_the_polygon() raises -> None:
    var loops: List[List[Point]] = [_pentagram()]
    var region = _Region(loops, even_odd=False)
    var polygon = Polygon(_pentagram())
    for x in range(-12, 13, 3):
        for y in range(-12, 13, 3):
            var p = Point(x, y)
            assert_equal(_contains_point(region, p), polygon.contains(p))
            assert_equal(_holds_strictly(region, p), polygon._holds_strictly(p))


def test_a_loop_is_built_a_point_at_a_time() raises -> None:
    var region = _Region(even_odd=True)
    region.begin_loop(Point(0, 0))
    region.append_point(Point(10, 0))
    region.append_point(Point(10, 10))
    region.begin_loop(Point(20, 0))
    region.append_point(Point(30, 0))
    region.append_point(Point(30, 10))
    assert_equal(region._edge_count(), 6)
    assert_equal(region._edge(2).end, Point(0, 0))
    assert_equal(region._edge(5).end, Point(20, 0))
    assert_equal(region._next(5), 3)
    assert_true(_contains_point(region, Point(25, 1)))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
