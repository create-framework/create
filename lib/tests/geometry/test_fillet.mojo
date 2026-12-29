from create.math import PI, Point
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_true,
)

from create.geometry._fillet import (
    _ARC,
    _FILLET,
    _SHARP,
    _vertex_max_radius,
    convex_rounded_corners,
    flattened,
    rounded_corners,
    rounded_sector_corners,
    rounded_vertices,
    corner_fillet,
    rect_corner_radius,
    triangle_corner_radius,
)


def test_rect_corner_radius_passes_through_when_it_fits() raises -> None:
    assert_almost_equal(rect_corner_radius(10.0, 100.0, 100.0), 10.0, atol=1e-9)


def test_rect_corner_radius_clamps_to_half_width() raises -> None:
    assert_almost_equal(rect_corner_radius(100.0, 40.0, 200.0), 20.0, atol=1e-9)


def test_rect_corner_radius_clamps_to_half_height() raises -> None:
    assert_almost_equal(rect_corner_radius(100.0, 200.0, 40.0), 20.0, atol=1e-9)


def test_rect_corner_radius_zero_stays_zero() raises -> None:
    assert_almost_equal(rect_corner_radius(0.0, 100.0, 100.0), 0.0, atol=1e-9)


def test_rect_corner_radius_negative_floors_at_zero() raises -> None:
    assert_almost_equal(rect_corner_radius(-5.0, 100.0, 100.0), 0.0, atol=1e-9)


def test_vertex_max_radius_matches_rect_at_a_right_angle() raises -> None:
    # A 90-degree vertex with legs of length 20 each bounds a fillet exactly
    # like a square rect's own `min(w, h) / 2` at that same angle.
    var r = _vertex_max_radius(0.0, 0.0, 20.0, 0.0, 0.0, 20.0)
    assert_almost_equal(r, 10.0, atol=1e-6)


def test_triangle_corner_radius_clamps_a_thin_triangle_without_dividing_by_zero() raises -> (
    None
):
    var r = triangle_corner_radius(100.0, 0.0, 0.0, 100.0, 0.5, 200.0, 0.0)
    assert_true(r >= 0.0)
    assert_true(r < 5.0)


def test_triangle_corner_radius_collinear_triple_is_zero() raises -> None:
    var r = triangle_corner_radius(50.0, 0.0, 0.0, 10.0, 0.0, 20.0, 0.0)
    assert_equal(r, 0.0)


def test_corner_fillet_on_a_known_right_angle_corner() raises -> None:
    # Vertex at the origin, edges running along +x and +y — a 90-degree
    # corner with radius 5. Tangent points sit exactly `r` back along each
    # edge; the centre sits at `r * sqrt(2)` along the bisector (1, 1)/sqrt(2).
    var result = corner_fillet(0.0, 0.0, 20.0, 0.0, 0.0, 20.0, 5.0)
    var cx = result[0]
    var cy = result[1]
    var tin_x = result[2]
    var tin_y = result[3]
    var tout_x = result[4]
    var tout_y = result[5]

    assert_almost_equal(tin_x, 5.0, atol=1e-6)
    assert_almost_equal(tin_y, 0.0, atol=1e-6)
    assert_almost_equal(tout_x, 0.0, atol=1e-6)
    assert_almost_equal(tout_y, 5.0, atol=1e-6)
    assert_almost_equal(cx, 5.0, atol=1e-6)
    assert_almost_equal(cy, 5.0, atol=1e-6)


def _assert_near(p: Point, q: Point) raises:
    assert_almost_equal(p.x, q.x, atol=1e-9)
    assert_almost_equal(p.y, q.y, atol=1e-9)


def _square() -> List[Point]:
    return [Point(0, 0), Point(20, 0), Point(20, 20), Point(0, 20)]


def test_a_rounded_square_turns_a_quarter_at_each_corner() raises -> None:
    var turns = rounded_corners(_square(), 5.0)
    assert_equal(len(turns), 4)
    var centres: List[Point] = [
        Point(5, 5),
        Point(15, 5),
        Point(15, 15),
        Point(5, 15),
    ]
    for i in range(4):
        assert_equal(turns[i].kind, _FILLET)
        assert_almost_equal(turns[i].radius, 5.0)
        assert_almost_equal(turns[i].sweep, PI / 2.0, atol=1e-9)
        _assert_near(turns[i].center, centres[i])
    # Each turn ends on the edge the next begins on: joined by a straight
    # piece of it.
    _assert_near(turns[0].last(), Point(5, 0))
    _assert_near(turns[1].first(), Point(15, 0))


def test_a_corner_with_no_room_stays_sharp() raises -> None:
    for turn in rounded_corners(_square(), 0.0):
        assert_equal(turn.kind, _SHARP)
    # A vertex with an edge of no length beside it has no room to round.
    var repeated: List[Point] = [
        Point(0, 0),
        Point(20, 0),
        Point(20, 0),
        Point(20, 20),
        Point(0, 20),
    ]
    var turns = rounded_corners(repeated, 5.0)
    assert_equal(turns[1].kind, _SHARP)
    assert_equal(turns[2].kind, _SHARP)
    _assert_near(turns[1].center, Point(20, 0))
    assert_equal(turns[3].kind, _FILLET)


def test_a_rounded_sector_is_tip_fillet_arc_fillet() raises -> None:
    var turns = rounded_sector_corners(Point(0, 0), 40.0, 0.0, PI / 2.0, 5.0)
    assert_equal(len(turns), 4)
    assert_equal(turns[0].kind, _FILLET)
    assert_equal(turns[1].kind, _FILLET)
    assert_equal(turns[2].kind, _ARC)
    assert_equal(turns[3].kind, _FILLET)
    # The arc's ends meet the fillets on the sector's circle.
    _assert_near(turns[1].last(), turns[2].first())
    _assert_near(turns[2].last(), turns[3].first())
    var sharp = rounded_sector_corners(Point(0, 0), 40.0, 0.0, PI / 2.0, 0.0)
    assert_equal(len(sharp), 2)
    assert_equal(sharp[0].kind, _SHARP)
    assert_equal(sharp[1].kind, _ARC)


def test_flattening_the_turns_is_rounded_vertices() raises -> None:
    var turns = rounded_corners(_square(), 5.0)
    var points = flattened(turns, 0.1, 0.1)
    var expected = rounded_vertices(_square(), 5.0, 0.1)
    assert_equal(len(points), len(expected))
    for i in range(len(points)):
        assert_equal(points[i], expected[i])


def test_a_convex_shape_rounds_as_its_polygon_does() raises -> None:
    var inner: Array[Point, 4] = [
        Point(5, 5),
        Point(15, 5),
        Point(15, 15),
        Point(5, 15),
    ]
    var corners: Array[Point, 4] = [
        Point(0, 0),
        Point(20, 0),
        Point(20, 20),
        Point(0, 20),
    ]
    var convex = convex_rounded_corners(inner, corners, 5.0)
    var polygon = rounded_corners(_square(), 5.0)
    for i in range(4):
        _assert_near(convex[i].first(), polygon[i].first())
        _assert_near(convex[i].last(), polygon[i].last())


def test_a_vertex_partway_along_an_edge_stays_sharp() raises -> None:
    var vertices: List[Point] = [
        Point(0, 0),
        Point(10, 0),
        Point(20, 0),
        Point(20, 20),
        Point(0, 20),
    ]
    var turns = rounded_corners(vertices, 5.0)
    assert_equal(turns[1].kind, _SHARP)
    assert_equal(turns[1].center, Point(10, 0))
    assert_equal(turns[2].kind, _FILLET)
    _assert_near(turns[2].center, Point(15, 5))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
