"""`center`, `rotate`, and `scale`: every shape and curve has an anchor that
turns and scales with it, and each keeps its kind, turns and scales about its
`center()` unless given `about`, and stays in place under turning repeated
many times."""
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from create.math import PI
from create.geometry import (
    Arc,
    Bezier,
    Capsule,
    Circle,
    Curve,
    Ellipse,
    Geometry,
    Line,
    Polygon,
    Rectangle,
    Sector,
    Region,
    Spline,
    Triangle,
)
from std.math import cos, sin
from create.math.point import Point
from create.math.vector import Vector


def _assert_near(p: Point, x: Float64, y: Float64) raises:
    assert_almost_equal(p.x, x, atol=1e-9)
    assert_almost_equal(p.y, y, atol=1e-9)


def _spun[S: Geometry](shape: S, steps: Int) -> S:
    var turned = shape.copy()
    for _ in range(steps):
        turned = turned.rotate(0.01)
    return turned^


def _assert_turns_in_place[S: Geometry](shape: S) raises:
    # Turning about its own centre, a thousand small steps leave the centre
    # where it was.
    var centre = shape.center()
    var spun = _spun(shape, 1000)
    _assert_near(spun.center(), centre.x, centre.y)


def test_every_shape_turns_in_place() raises -> None:
    _assert_turns_in_place(Circle((3.0, 4.0), 5.0))
    _assert_turns_in_place(Rectangle((3.0, 4.0), 20.0, 10.0))
    _assert_turns_in_place(Ellipse((3.0, 4.0), 20.0, 10.0))
    _assert_turns_in_place(Capsule((-3.0, 4.0), (17.0, 9.0), 2.0))
    _assert_turns_in_place(Triangle((0.0, 0.0), (30.0, 0.0), (5.0, 12.0)))
    _assert_turns_in_place(
        Polygon((0.0, 0.0), (30.0, 0.0), (40.0, 20.0), (-5.0, 12.0))
    )
    _assert_turns_in_place(Sector((3.0, 4.0), 20.0, 0.2, 1.3))


def _assert_pivots_on_its_centre[S: Geometry & Equatable](shape: S) raises:
    var centre = shape.center()
    assert_true(shape.rotate(0.7) == shape.rotate(0.7, about=centre))
    assert_true(shape.scale(1.5) == shape.scale(1.5, about=centre))


def test_the_pivot_defaults_to_the_centre() raises -> None:
    _assert_pivots_on_its_centre(Circle((3.0, 4.0), 5.0))
    _assert_pivots_on_its_centre(Rectangle((3.0, 4.0), 20.0, 10.0))
    _assert_pivots_on_its_centre(Ellipse((3.0, 4.0), 20.0, 10.0))
    _assert_pivots_on_its_centre(Capsule((-3.0, 4.0), (17.0, 9.0), 2.0))
    _assert_pivots_on_its_centre(Triangle((0.0, 0.0), (30.0, 0.0), (5.0, 12.0)))
    _assert_pivots_on_its_centre(
        Polygon((0.0, 0.0), (30.0, 0.0), (40.0, 20.0), (-5.0, 12.0))
    )
    _assert_pivots_on_its_centre(Sector((3.0, 4.0), 20.0, 0.2, 1.3))


def test_a_circle_orbits_a_pivot() raises -> None:
    var moon = Circle((10.0, 0.0), 3.0).rotate(PI / 2.0, about=(0.0, 0.0))
    _assert_near(moon.position, 0.0, 10.0)
    assert_equal(moon.radius, 3.0)
    assert_equal(Circle((10.0, 0.0), 3.0).rotate(1.0).position, Point(10, 0))


def test_a_rectangle_and_an_ellipse_add_to_their_rotation() raises -> None:
    var r = Rectangle((10.0, 0.0), 20.0, 10.0, corner_radius=2, rotation=0.25)
    var turned = r.rotate(PI / 2.0, about=(0.0, 0.0))
    _assert_near(turned.position, 0.0, 10.0)
    assert_almost_equal(turned.rotation, 0.25 + PI / 2.0)
    assert_equal(turned.width, 20.0)
    assert_equal(turned.corner_radius, 2.0)
    var e = Ellipse((10.0, 0.0), 20.0, 10.0).rotate(0.5)
    assert_equal(e.position, Point(10.0, 0.0))
    assert_equal(e.rotation, 0.5)


def test_a_sector_turns_its_start_angle() raises -> None:
    var s = Sector((10.0, 0.0), 20.0, 0.2, 1.3, corner_radius=1)
    var turned = s.rotate(PI, about=(0.0, 0.0))
    _assert_near(turned.position, -10.0, 0.0)
    assert_almost_equal(turned.start_angle, 0.2 + PI)
    assert_equal(turned.sweep_angle, 1.3)
    # Its own centre is its tip, so it turns about the tip.
    assert_equal(s.rotate(0.5).position, Point(10.0, 0.0))


def test_points_turn_about_the_pivot() raises -> None:
    var c = Capsule((0.0, 0.0), (10.0, 0.0), 2.0).rotate(PI / 2.0)
    _assert_near(c.start, 5.0, -5.0)
    _assert_near(c.end, 5.0, 5.0)
    var t = Triangle((0.0, 0.0), (6.0, 0.0), (0.0, 6.0)).rotate(
        PI, about=(0.0, 0.0)
    )
    _assert_near(t.b, -6.0, 0.0)
    _assert_near(t.c, 0.0, -6.0)
    var square = Polygon((-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0))
    var turned = square.rotate(PI / 2.0)
    _assert_near(turned.vertices[0], 1.0, -1.0)
    _assert_near(turned.vertices[3], -1.0, -1.0)


def test_scale_grows_sizes_and_distance_from_the_pivot() raises -> None:
    var r = Rectangle((10.0, 5.0), 20.0, 10.0, corner_radius=2, rotation=0.3)
    var big = r.scale(2.0, about=(0.0, 0.0))
    assert_equal(big.position, Point(20.0, 10.0))
    assert_equal(big.width, 40.0)
    assert_equal(big.height, 20.0)
    assert_equal(big.corner_radius, 4.0)
    assert_equal(big.rotation, 0.3)
    var c = Circle((3.0, 4.0), 5.0).scale(3)
    assert_equal(c.position, Point(3.0, 4.0))
    assert_equal(c.radius, 15.0)
    var s = Sector((0.0, 0.0), 10.0, 0.0, 1.0, corner_radius=1).scale(0.5)
    assert_equal(s.radius, 5.0)
    assert_equal(s.corner_radius, 0.5)
    var p = Polygon((0.0, 0.0), (4.0, 0.0), (4.0, 3.0)).scale(2.0)
    assert_almost_equal(p.area(), 24.0, atol=1e-9)
    var cap = Capsule((0.0, 0.0), (10.0, 0.0), 2.0).scale(2.0)
    _assert_near(cap.start, -5.0, 0.0)
    assert_equal(cap.radius, 4.0)


def test_a_factor_below_0_scales_as_0() raises -> None:
    var c = Circle((3.0, 4.0), 5.0)
    var none = c.scale(0.0, about=(1.0, 1.0))
    assert_equal(none.position, Point(1.0, 1.0))
    assert_equal(none.radius, 0.0)
    assert_true(c.scale(-2.0, about=(1.0, 1.0)) == none)
    var e = Ellipse((3.0, 4.0), 20.0, 10.0).scale(-1)
    assert_equal(e.width, 0.0)
    assert_equal(e.height, 0.0)


def test_a_turned_capsule_hits_what_it_missed_upright() raises -> None:
    var bat = Capsule((-20.0, 0.0), (20.0, 0.0), 2.0)
    var ball = Circle((0.0, 15.0), 3.0)
    assert_false(bat.intersects(ball))
    assert_true(bat.rotate(PI / 2.0).intersects(ball))


def test_a_pulsing_shape_overlaps_only_when_grown() raises -> None:
    var pickup = Ellipse((0.0, 0.0), 20.0, 10.0, rotation=0.4)
    var player = Circle((14.0, 0.0), 2.0)
    assert_false(pickup.intersects(player))
    assert_true(pickup.scale(1.5).intersects(player))


def test_a_line_and_an_arc_are_anchored_where_they_are_placed() raises -> None:
    var l = Line((0.0, 0.0), (10.0, 4.0))
    assert_equal(l.center(), l.midpoint())
    _assert_near(l.move_to((1.0, 1.0)).center(), 1.0, 1.0)
    var a = Arc((3.0, 4.0), 10.0, 0.0, 1.0)
    assert_equal(a.center(), Point(3.0, 4.0))


def test_a_straight_bezier_is_anchored_halfway_along() raises -> None:
    # Its speed changes along it, but as a wire its centroid is the middle
    # of the segment it covers.
    var b = Bezier((0.0, 0.0), (1.0, 0.0), (2.0, 0.0), (10.0, 0.0))
    _assert_near(b.center(), 5.0, 0.0)


def test_a_symmetric_bezier_is_anchored_on_its_axis() raises -> None:
    var arch = Bezier((-10.0, 0.0), (-5.0, 10.0), (5.0, 10.0), (10.0, 0.0))
    var c = arch.center()
    assert_almost_equal(c.x, 0.0, atol=1e-9)
    # Inside the arch, below its top at 7.5 and above its ends.
    assert_true(c.y > 0.0 and c.y < 7.5)


def _mapped(p: Point, angle: Float64, factor: Float64, about: Point) -> Point:
    return about + (p - about).rotate(angle) * factor


def test_a_bezier_anchor_turns_and_scales_with_it() raises -> None:
    var b = Bezier((-3.0, 1.0), (4.0, 12.0), (9.0, -6.0), (17.0, 2.0))
    var about = Point(5.0, -2.0)
    var moved = Bezier(
        _mapped(b.start, 1.1, 2.5, about),
        _mapped(b.control1, 1.1, 2.5, about),
        _mapped(b.control2, 1.1, 2.5, about),
        _mapped(b.end, 1.1, 2.5, about),
    )
    var expected = _mapped(b.center(), 1.1, 2.5, about)
    _assert_near(moved.center(), expected.x, expected.y)


def test_a_bezier_of_no_length_is_anchored_at_its_point() raises -> None:
    var dot = Bezier((2.0, 3.0), (2.0, 3.0), (2.0, 3.0), (2.0, 3.0))
    assert_equal(dot.center(), Point(2.0, 3.0))


def test_a_closed_spline_round_a_circle_is_anchored_in_its_middle() raises -> (
    None
):
    var points = List[Point]()
    for i in range(8):
        var angle = PI / 4.0 * Float64(i)
        points.append(Point(3.0 + 10.0 * cos(angle), -2.0 + 10.0 * sin(angle)))
    var ring = Spline(points^, closed=True)
    _assert_near(ring.center(), 3.0, -2.0)


def test_a_spline_anchor_turns_with_it_and_moves_to() raises -> None:
    var points: List[Point] = [
        (0.0, 0.0),
        (10.0, 5.0),
        (20.0, -3.0),
        (25.0, 8.0),
    ]
    var s = Spline(points.copy())
    var about = Point(-4.0, 7.0)
    var turned = List[Point]()
    for p in points:
        turned.append(_mapped(p, 0.8, 1.0, about))
    var expected = _mapped(s.center(), 0.8, 1.0, about)
    _assert_near(Spline(turned^).center(), expected.x, expected.y)
    _assert_near(s.move_to((1.0, 2.0)).center(), 1.0, 2.0)
    _assert_near(
        Bezier((0.0, 0.0), (3.0, 9.0), (6.0, 9.0), (9.0, 0.0))
        .move_to((1.0, 2.0))
        .center(),
        1.0,
        2.0,
    )
    assert_equal(Spline(List[Point]()).center(), Point(0.0, 0.0))


def _wavy() -> Spline:
    return Spline([(0.0, 0.0), (10.0, 5.0), (20.0, -3.0), (25.0, 8.0)])


def test_every_curve_turns_in_place() raises -> None:
    _assert_turns_in_place(Line((0.0, 0.0), (10.0, 4.0)))
    _assert_turns_in_place(Arc((3.0, 4.0), 10.0, 0.3, 2.0))
    _assert_turns_in_place(
        Bezier((-3.0, 1.0), (4.0, 12.0), (9.0, -6.0), (17.0, 2.0))
    )
    _assert_turns_in_place(_wavy())


def test_a_curve_pivots_on_its_centre() raises -> None:
    _assert_pivots_on_its_centre(Line((0.0, 0.0), (10.0, 4.0)))
    _assert_pivots_on_its_centre(Arc((3.0, 4.0), 10.0, 0.3, 2.0))
    _assert_pivots_on_its_centre(
        Bezier((-3.0, 1.0), (4.0, 12.0), (9.0, -6.0), (17.0, 2.0))
    )
    _assert_pivots_on_its_centre(_wavy())


def _assert_samples_map[
    C: Curve
](curve: C, moved: C, angle: Float64, factor: Float64, about: Point) raises:
    # The mapped curve passes through the mapped points, at the same `t`.
    var ts: List[Float64] = [0.0, 0.3, 0.55, 0.8, 1.0]
    for t in ts:
        var expected = _mapped(curve.at(t), angle, factor, about)
        _assert_near(moved.at(t), expected.x, expected.y)


def _assert_maps[C: Curve](curve: C) raises:
    var about = Point(-4.0, 7.0)
    _assert_samples_map(curve, curve.rotate(0.8, about=about), 0.8, 1.0, about)
    _assert_samples_map(curve, curve.scale(1.7, about=about), 0.0, 1.7, about)


def test_a_turned_or_scaled_curve_passes_through_the_mapped_points() raises -> (
    None
):
    _assert_maps(Line((0.0, 0.0), (10.0, 4.0)))
    _assert_maps(Arc((3.0, 4.0), 10.0, 0.3, 2.0))
    _assert_maps(Bezier((-3.0, 1.0), (4.0, 12.0), (9.0, -6.0), (17.0, 2.0)))
    _assert_maps(_wavy())
    _assert_maps(Spline(_wavy().points.copy(), alpha=0.0, closed=True))


def test_a_curve_keeps_its_kind() raises -> None:
    var a = Arc((10.0, 0.0), 5.0, 0.3, 2.0).rotate(PI, about=(0.0, 0.0))
    _assert_near(a.position, -10.0, 0.0)
    assert_almost_equal(a.start_angle, 0.3 + PI)
    assert_equal(a.sweep_angle, 2.0)
    assert_equal(Arc((10.0, 0.0), 5.0, 0.3, 2.0).scale(3).radius, 15.0)
    var s = Spline(_wavy().points.copy(), alpha=1.0, closed=True).rotate(1.0)
    assert_equal(s.alpha, 1.0)
    assert_true(s.closed)
    var l = Line((0.0, 0.0), (10.0, 0.0)).scale(-1.0)
    assert_equal(l.start, Point(5.0, 0.0))
    assert_equal(l.end, Point(5.0, 0.0))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
