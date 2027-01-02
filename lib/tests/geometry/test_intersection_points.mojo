"""Where two outlines meet: `intersection_points`."""

from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_true,
)
from create.geometry import (
    Arc,
    Bezier,
    Capsule,
    Circle,
    Ellipse,
    Geometry,
    Line,
    Path,
    Polygon,
    Rectangle,
    Sector,
    Shape,
    Spline,
    Triangle,
)
from create.math import PI, TAU, Point, Random, sqrt


def _assert_points(
    actual: List[Point], expected: List[Point], tol: Float64 = 1e-9
) raises:
    assert_equal(len(actual), len(expected))
    for i in range(len(actual)):
        assert_almost_equal(actual[i].x, expected[i].x, atol=tol)
        assert_almost_equal(actual[i].y, expected[i].y, atol=tol)


def test_two_lines_meet_where_they_cross() raises:
    var a = Line((0, 0), (10, 10))
    _assert_points(a.intersection_points(Line((0, 10), (10, 0))), [Point(5, 5)])
    _assert_points(a.intersection_points(Line((5, 5), (9, 0))), [Point(5, 5)])
    _assert_points(a.intersection_points(Line((0, 1), (10, 11))), [])
    _assert_points(a.intersection_points(Line((6, 0), (10, 4))), [])


def test_lines_along_each_other_give_the_ends_they_share() raises:
    var a = Line((0, 0), (10, 0))
    var ends: List[Point] = [(4, 0), (10, 0)]
    _assert_points(a.intersection_points(Line((15, 0), (4, 0))), ends)
    _assert_points(
        a.intersection_points(Line((10, 0), (15, 0))), [Point(10, 0)]
    )
    _assert_points(a.intersection_points(Line((11, 0), (15, 0))), [])
    _assert_points(a.intersection_points(Line((4, 0), (4, 0))), [Point(4, 0)])


def test_a_line_gives_its_crossings_from_its_start() raises:
    var wall = Rectangle((0, 0), 4, 10)
    _assert_points(
        Line((-9, 1), (9, 1)).intersection_points(wall),
        [Point(-2, 1), Point(2, 1)],
    )
    _assert_points(
        Line((9, 1), (-9, 1)).intersection_points(wall),
        [Point(2, 1), Point(-2, 1)],
    )
    _assert_points(
        Line((-9, 1), (0, 1)).intersection_points(wall), [Point(-2, 1)]
    )
    # Through two corners, each on two edges, but one place.
    _assert_points(
        Line((-4, -10), (4, 10)).intersection_points(wall),
        [Point(-2, -5), Point(2, 5)],
    )


def test_a_line_crosses_and_touches_a_circle() raises:
    var c = Circle((0, 0), 5)
    _assert_points(
        Line((-9, 3), (9, 3)).intersection_points(c),
        [Point(-4, 3), Point(4, 3)],
    )
    _assert_points(Line((-9, 5), (9, 5)).intersection_points(c), [Point(0, 5)])
    _assert_points(Line((-9, 6), (9, 6)).intersection_points(c), [])
    _assert_points(Line((-1, 0), (1, 0)).intersection_points(c), [])


def test_two_circles_cross_and_touch() raises:
    var a = Circle((0, 0), 5)
    _assert_points(
        a.intersection_points(Circle((6, 0), 5)), [Point(3, 4), Point(3, -4)]
    )
    _assert_points(
        a.intersection_points(Circle((8, 0), 3)), [Point(5, 0)], 1e-6
    )
    _assert_points(a.intersection_points(Circle((9, 0), 3)), [])
    _assert_points(a.intersection_points(Circle((1, 0), 2)), [])


def test_arcs_meet_only_within_their_sweeps() raises:
    var up = Arc((0, 0), 5, 0, PI)
    _assert_points(up.intersection_points(Circle((6, 0), 5)), [Point(3, 4)])
    _assert_points(up.intersection_points(Line((0, -9), (0, 9))), [Point(0, 5)])
    # Clockwise, the same points come the other way round.
    var back = Arc((0, 0), 5, PI, -PI)
    var flat = Line((-9, 3), (9, 3))
    _assert_points(up.intersection_points(flat), [Point(4, 3), Point(-4, 3)])
    _assert_points(back.intersection_points(flat), [Point(-4, 3), Point(4, 3)])
    # Arcs of one circle share a stretch, from one end to the other.
    _assert_points(
        up.intersection_points(Arc((0, 0), 5, PI / 2, PI)),
        [Point(0, 5), Point(-5, 0)],
    )


def test_a_rounded_corner_is_met_where_it_is_drawn() raises:
    var card = Rectangle((0, 0), 20, 20, corner_radius=5)
    # The corner's circle is centred at (5, 5), so the diagonal meets it
    # there and 5 further along.
    var reach = 5 + 5 / sqrt(2)
    _assert_points(
        Line((0, 0), (10, 10)).intersection_points(card), [Point(reach, reach)]
    )


def test_a_whole_disc_has_no_radii_to_meet() raises:
    var disc = Sector((0, 0), 5, 0, TAU)
    _assert_points(Line((2, -1), (2, 1)).intersection_points(disc), [])
    var half = Sector((0, 0), 5, 0, PI)
    _assert_points(
        Line((2, -1), (2, 1)).intersection_points(half), [Point(2, 0)]
    )


def test_shapes_sharing_an_edge_give_its_ends() raises:
    for turn in [0.0, 0.7]:
        var a = Rectangle((0, 0), 4, 4).rotate(turn, about=(0, 0))
        var b = Rectangle((4, 1), 4, 4).rotate(turn, about=(0, 0))
        var points = a.intersection_points(b)
        assert_equal(len(points), 2)
        assert_almost_equal(points[0].distance(points[1]), 3, atol=1e-9)


def test_a_shape_inside_another_meets_it_nowhere() raises:
    var inner = Circle((0, 0), 1)
    var outer = Rectangle((0, 0), 10, 10)
    assert_true(inner.intersects(outer))
    _assert_points(inner.intersection_points(outer), [])


def test_a_hole_has_an_outline_to_meet() raises:
    var frame = Shape(Rectangle((0, 0), 10, 10)).add(Rectangle((0, 0), 6, 6))
    _assert_points(
        Line((-9, 0), (9, 0)).intersection_points(frame),
        [Point(-5, 0), Point(-3, 0), Point(3, 0), Point(5, 0)],
    )


def test_nothing_meets_what_has_no_points() raises:
    _assert_points(Line((0, 0), (1, 1)).intersection_points(Shape()), [])
    _assert_points(Shape().intersection_points(Circle((0, 0), 1)), [])
    _assert_points(
        Polygon(List[Point]()).intersection_points(Circle((0, 0), 1)), []
    )


def _assert_on_both[
    A: Geometry, B: Geometry
](a: A, b: B, at_least: Int = 1) raises:
    """Every point is on the outlines of both, and `b` gives as many."""
    var points = a.intersection_points(b)
    assert_true(len(points) >= at_least)
    assert_equal(len(points), len(b.intersection_points(a)))
    for p in points:
        assert_true(a.distance(p) < 0.01)
        assert_true(b.distance(p) < 0.01)
        # On the outline rather than inside: a small step leaves the shape.
        assert_true(_is_by_an_edge(a, p))
        assert_true(_is_by_an_edge(b, p))


def _is_by_an_edge[G: Geometry](g: G, p: Point) -> Bool:
    for i in range(16):
        var angle = TAU * Float64(i) / 16
        var q = Point(p.x + 0.02, p.y)
        var around = Line(p, q).rotate(angle, about=p).end
        if not g.intersects(around):
            return True
    return False


def _assert_meets_others[G: Geometry](g: G) raises:
    _assert_on_both(g, Rectangle((8, 0), 12, 8, corner_radius=3))
    _assert_on_both(g, Ellipse((8, 1), 14, 8, rotation=0.3))
    _assert_on_both(g, Shape(Ellipse((8, 1), 14, 8)).add(Circle((9, 1), 1)))
    _assert_on_both(g, Line((1, 0.7), (14, 2)))
    _assert_on_both(g, Arc((8, 1), 6, 0, TAU))
    _assert_on_both(g, Bezier((1, 1), (4, 6), (8, -6), (14, 2)))


def test_every_kind_meets_others_on_both_outlines() raises:
    _assert_meets_others(Rectangle((0, 0), 10, 10, rotation=0.2))
    _assert_meets_others(Circle((0, 0), 5))
    _assert_meets_others(Ellipse((0, 0), 10, 12, rotation=0.2))
    _assert_meets_others(Capsule((0, -6), (0, 6), 5))
    _assert_meets_others(Triangle((-8, -9), (9, 0), (-8, 9)))
    _assert_meets_others(Sector((0, 0.1), 6, 2, 5.5))
    _assert_meets_others(Polygon.regular((0, 0), 6, sides=7))
    _assert_meets_others(Shape(Circle((0, 0), 5)))
    _assert_meets_others(Line((5, -20), (5.5, 20)))
    _assert_meets_others(Arc((0, 0), 5, -2, 4))
    _assert_meets_others(Bezier((5, -20), (5, 0), (6, 0), (5, 20)))
    _assert_meets_others(Spline((5, -20), (5.5, 0), (5, 20)))
    _assert_meets_others(Path((5, -20), (5.5, 0), (5, 20)))


def test_lines_cross_a_bezier_where_it_is() raises:
    # Followed by lines, within 1e-4 of its size of the curve itself.
    var random = Random(seed=4)
    var curve = Bezier((-50, 0), (-20, 90), (20, -90), (50, 0))
    for _ in range(50):
        var x = random.float(-45, 45)
        var points = Line((x, -99), (x, 99)).intersection_points(curve)
        assert_equal(len(points), 1)
        assert_true(curve.distance(points[0]) < 0.01)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
