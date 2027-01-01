from std.testing import TestSuite, assert_equal, assert_false, assert_true
from create.geometry import Polygon
from create.geometry._rings import (
    _Rings,
    _contains_point,
    _holds_strictly,
    _pieces,
)
from create.math import PI, Point, Transform, Vector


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


def _ring(even_odd: Bool, hole_clockwise: Bool) -> _Rings:
    """A 20-unit square with a 10-unit square in its middle."""
    var loops: List[List[Point]] = [
        _square(10.0, False),
        _square(5.0, hole_clockwise),
    ]
    return _Rings(loops, even_odd=even_odd)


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
    assert_equal(len(pieces.rim), 8)
    assert_equal(len(pieces.seams), 0)


def test_a_pentagram_has_seams_only_under_nonzero() raises -> None:
    var loops: List[List[Point]] = [_pentagram()]
    var nonzero = _pieces(_Rings(loops, even_odd=False))
    assert_equal(len(nonzero.rim), 10)
    assert_equal(len(nonzero.seams), 5)
    var even_odd = _pieces(_Rings(loops, even_odd=True))
    assert_equal(len(even_odd.rim), 15)
    assert_equal(len(even_odd.seams), 0)
    # Under even-odd, the doubly wound centre is a hole.
    assert_false(_contains_point(_Rings(loops, even_odd=True), Point(0, 0)))
    assert_true(_contains_point(_Rings(loops, even_odd=False), Point(0, 0)))


def test_edges_that_cancel_are_no_piece() raises -> None:
    # The smaller rectangle's top edge lies along the larger one's, with
    # nothing inside on either side of the two: a U with an open mouth.
    for turned in [0.0, 0.3, 2.0]:
        var m = Transform(rotation=turned)
        var loops: List[List[Point]] = [
            [Point(-20, 0), Point(20, 0), Point(20, 30), Point(-20, 30)],
            [Point(-5, 10), Point(5, 10), Point(5, 30), Point(-5, 30)],
        ]
        for ref loop in loops:
            for ref p in loop:
                p = m.apply(p)
        var pieces = _pieces(_Rings(loops, even_odd=True))
        assert_equal(len(pieces.rim), 8)
        assert_equal(len(pieces.seams), 0)
        assert_equal(len(pieces.bare), 0)


def test_many_edges_through_one_point_share_it() raises -> None:
    # Lines through the middle, each two crossing a rounding error away from
    # where the others do: about 40,000 cuts in one place. Comparing each with
    # every other would take minutes.
    var points = List[Point]()
    for i in range(201):
        var angle = Float64(i) * PI * 202 / 201
        points.append(Point(3, 7) + Vector.from_angle(angle, 100))
        points.append(Point(3, 7) - Vector.from_angle(angle, 100))
    var loops: List[List[Point]] = [points^]
    var pieces = _pieces(_Rings(loops, even_odd=True))
    var middles = List[Point]()
    for piece in pieces.rim:
        for p in [piece.start, piece.end]:
            if p.distance(Point(3, 7)) < 1e-6 and p not in middles:
                middles.append(p)
    assert_equal(len(middles), 1)


def test_a_line_there_and_back_is_bare() raises -> None:
    var flat: List[List[Point]] = [[Point(0, 0), Point(10, 5)]]
    var line = _pieces(_Rings(flat, even_odd=False))
    assert_equal(len(line.rim), 0)
    assert_equal(len(line.bare), 2)
    # A spike out of a triangle's corner.
    var spiked: List[List[Point]] = [
        [Point(0, 0), Point(10, 0), Point(20, 0), Point(10, 0), Point(0, 10)]
    ]
    var pieces = _pieces(_Rings(spiked, even_odd=True))
    assert_equal(len(pieces.rim), 3)
    assert_equal(len(pieces.bare), 2)


def test_a_line_into_a_hole_and_back_is_bare() raises -> None:
    # The outer square's own winding is alike on both sides of the line, and
    # the hole takes it away from both.
    var outer: List[Point] = [
        Point(-10, -10),
        Point(10, -10),
        Point(10, 0),
        Point(0, 0),
        Point(10, 0),
        Point(10, 10),
        Point(-10, 10),
    ]
    for even_odd in [True, False]:
        var loops: List[List[Point]] = [outer.copy(), _square(5.0, True)]
        var pieces = _pieces(_Rings(loops, even_odd=even_odd))
        assert_equal(len(pieces.bare), 2)
        for piece in pieces.bare:
            assert_equal(piece.length(), 5.0)


def test_loops_that_cancel_inside_themselves_are_no_piece() raises -> None:
    # A pentagram winds twice round its middle, so it is inside on both sides
    # of the pentagon there, but it is the other loop that cancels it.
    var reversed = _pentagram()
    reversed.reverse()
    var loops: List[List[Point]] = [_pentagram(), reversed^]
    var pieces = _pieces(_Rings(loops, even_odd=False))
    assert_equal(len(pieces.rim), 0)
    assert_equal(len(pieces.seams), 0)
    assert_equal(len(pieces.bare), 0)


def test_pieces_meeting_in_one_place_share_their_ends() raises -> None:
    # Three lines through one point, which each two of them find for
    # themselves, rounded differently: every end is still two pieces' or more.
    var region = Polygon.star((0.1, 0.2), 10.0, 0.0, 7).vertices.copy()
    var loops: List[List[Point]] = [region^]
    for turned in [0.1, 0.7]:
        var m = Transform(rotation=turned)
        var corners = List[Point]()
        for k in range(3):
            var out = Vector.from_angle(Float64(k) * 2.1, 9)
            corners.append(m.apply(Point(1, 1) + out))
            corners.append(m.apply(Point(1, 1) - out))
        loops.append(corners^)
    var pieces = _pieces(_Rings(loops, even_odd=True))
    for piece in pieces.rim:
        var arriving = 0
        var leaving = 0
        for other in pieces.rim:
            arriving += 1 if other.end == piece.end else 0
            leaving += 1 if other.start == piece.end else 0
        assert_true(arriving > 0)
        assert_equal(arriving, leaving)


def test_one_loop_matches_the_polygon() raises -> None:
    var loops: List[List[Point]] = [_pentagram()]
    var region = _Rings(loops, even_odd=False)
    var polygon = Polygon(_pentagram())
    for x in range(-12, 13, 3):
        for y in range(-12, 13, 3):
            var p = Point(x, y)
            assert_equal(_contains_point(region, p), polygon.contains(p))
            assert_equal(_holds_strictly(region, p), polygon._holds_strictly(p))


def test_a_loop_is_built_a_point_at_a_time() raises -> None:
    var region = _Rings(even_odd=True)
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
