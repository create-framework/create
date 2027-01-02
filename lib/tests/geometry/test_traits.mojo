from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_true,
    assert_almost_equal,
)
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
    Path,
    Region,
    Shape,
    Spline,
    Triangle,
)
from create.math import PI, Point, Vector, is_infinite


# Each helper is generic over one trait, so every shape below reaching it
# is checked by the compiler to conform, and the result is checked here.
def _moves_with_its_bounds[S: Geometry](shape: S) raises:
    var before = shape.bounds()
    var moved = shape.move_by(Vector(3.0, -2.0))
    var after = moved.bounds()
    # A verb returns a new shape and leaves this one where it was.
    assert_equal(shape.bounds().position, before.position)
    assert_almost_equal(after.position.x, before.position.x + 3.0, atol=1e-9)
    assert_almost_equal(after.position.y, before.position.y - 2.0, atol=1e-9)
    assert_almost_equal(after.width, before.width, atol=1e-9)
    assert_almost_equal(after.height, before.height, atol=1e-9)
    var far = Point(100.0, 100.0)
    assert_true(after.contains(moved.closest_point(far)))


def _holds_its_center[S: Region](shape: S) raises:
    assert_true(shape.contains(shape.center()))
    assert_true(shape.area() > 0.0)
    var moved = shape.move_to((10.0, 10.0))
    assert_true(moved.contains((10.0, 10.0)))
    assert_true(shape.contains(shape.center()))


def _runs_end_to_end[C: Curve](curve: C) raises:
    var start = curve.at(0.0)
    var end = curve.at(1.0)
    assert_equal(curve.at_distance(0.0), start)
    var far_end = curve.at_distance(curve.length())
    assert_almost_equal(far_end.x, end.x, atol=1e-6)
    assert_almost_equal(far_end.y, end.y, atol=1e-6)
    var points = curve.to_points(tolerance=0.01)
    assert_equal(points[0], start)
    assert_true(curve.tangent(0.5).magnitude() > 0.0)
    var curves = curve.to_beziers()
    assert_almost_equal(curves[0].start.x, start.x, atol=1e-9)
    assert_almost_equal(curves[0].start.y, start.y, atol=1e-9)


def test_every_shape_moves_with_its_bounds() raises -> None:
    _moves_with_its_bounds(Rectangle((0.0, 0.0), 4.0, 2.0))
    _moves_with_its_bounds(Circle((1.0, 1.0), 2.0))
    _moves_with_its_bounds(Ellipse((1.0, 1.0), 6.0, 2.0))
    _moves_with_its_bounds(Capsule((0.0, 0.0), (4.0, 3.0), 1.0))
    _moves_with_its_bounds(Triangle((0.0, 0.0), (4.0, 0.0), (1.0, 3.0)))
    _moves_with_its_bounds(Sector((0.0, 0.0), 3.0, 0.0, PI / 2.0))
    _moves_with_its_bounds(Polygon.regular(Point(0.0, 0.0), 2.0, sides=5))
    _moves_with_its_bounds(Line((0.0, 0.0), (4.0, 3.0)))
    _moves_with_its_bounds(Arc((0.0, 0.0), 2.0, 0.0, PI))
    _moves_with_its_bounds(
        Bezier((0.0, 0.0), (0.0, 4.0), (4.0, 4.0), (4.0, 0.0))
    )
    _moves_with_its_bounds(
        Spline([Point(0.0, 0.0), Point(2.0, 3.0), Point(5.0, 1.0)])
    )


def _measures_to_its_closest_point[S: Geometry](shape: S) raises:
    for p in [Point(100.0, 50.0), Point(-3.0, 9.0)]:
        assert_equal(shape.distance(p), p.distance(shape.closest_point(p)))
        assert_true(shape.distance(p) > 0.0)
    assert_almost_equal(
        shape.distance(shape.closest_point((100.0, 50.0))), 0.0, atol=1e-12
    )


def test_every_shape_measures_its_distance_from_a_point() raises -> None:
    _measures_to_its_closest_point(Rectangle((0.0, 0.0), 4.0, 2.0))
    _measures_to_its_closest_point(Circle((1.0, 1.0), 2.0))
    _measures_to_its_closest_point(Ellipse((1.0, 1.0), 6.0, 2.0))
    _measures_to_its_closest_point(Capsule((0.0, 0.0), (4.0, 3.0), 1.0))
    _measures_to_its_closest_point(Triangle((0, 0), (4, 0), (1, 3)))
    _measures_to_its_closest_point(Sector((0.0, 0.0), 3.0, 0.0, PI / 2.0))
    _measures_to_its_closest_point(Polygon.regular((0, 0), 2.0, sides=5))
    _measures_to_its_closest_point(Shape(Circle((0.0, 0.0), 2.0)))
    _measures_to_its_closest_point(Line((0.0, 0.0), (4.0, 3.0)))
    _measures_to_its_closest_point(Arc((0.0, 0.0), 2.0, 0.0, PI))
    _measures_to_its_closest_point(Bezier((0, 0), (0, 4), (4, 4), (4, 0)))
    _measures_to_its_closest_point(Spline((0, 0), (2, 3), (5, 1)))
    _measures_to_its_closest_point(Path((0, 0), (2, 3), (5, 1)))


def test_the_distance_to_a_shape_is_0_inside_it() raises -> None:
    assert_equal(Circle((0.0, 0.0), 5.0).distance((3.0, 0.0)), 0.0)
    assert_equal(Circle((0.0, 0.0), 5.0).distance((8.0, 0.0)), 3.0)
    # A hole is outside, so the distance there is to its edge.
    var ring = Shape(Rectangle((0, 0), 10, 10)).add(Rectangle((0, 0), 6, 6))
    assert_equal(ring.distance((0.0, 1.0)), 2.0)


def test_the_distance_to_no_points_is_infinite() raises -> None:
    assert_true(is_infinite(Shape().distance((0.0, 0.0))))
    assert_true(is_infinite(Polygon(List[Point]()).distance((0.0, 0.0))))


def test_every_shape_holds_its_center() raises -> None:
    _holds_its_center(Rectangle((0.0, 0.0), 4.0, 2.0))
    _holds_its_center(Circle((1.0, 1.0), 2.0))
    _holds_its_center(Ellipse((1.0, 1.0), 6.0, 2.0))
    _holds_its_center(Capsule((0.0, 0.0), (4.0, 3.0), 1.0))
    _holds_its_center(Triangle((0.0, 0.0), (4.0, 0.0), (1.0, 3.0)))
    _holds_its_center(Polygon.regular(Point(0.0, 0.0), 2.0, sides=5))
    # A sector's center() is its tip, on its boundary; move_to places it.
    _holds_its_center(Sector((0.0, 0.0), 3.0, 0.0, PI / 2.0))


def test_every_curve_runs_end_to_end() raises -> None:
    _runs_end_to_end(Line((0.0, 0.0), (4.0, 3.0)))
    _runs_end_to_end(Arc((0.0, 0.0), 2.0, 0.0, PI))
    _runs_end_to_end(Bezier((0.0, 0.0), (0.0, 4.0), (4.0, 4.0), (4.0, 0.0)))
    _runs_end_to_end(
        Spline([Point(0.0, 0.0), Point(2.0, 3.0), Point(5.0, 1.0)])
    )


def test_shapes_contain_a_curve_wholly_inside() raises -> None:
    # A bulge reaching y = 3 between ends at y = 0: inside a box to y = 4,
    # not one to y = 2, though both hold its ends.
    var bulge = Bezier((-2.0, 0.0), (-2.0, 4.0), (2.0, 4.0), (2.0, 0.0))
    assert_true(Rectangle((0.0, 1.0), 6.0, 6.0).contains(bulge))
    assert_equal(Rectangle((0.0, 0.0), 6.0, 4.0).contains(bulge), False)
    var arc = Arc((0.0, 0.0), 2.0, 0.0, PI)
    assert_true(Circle((0.0, 0.0), 2.1).contains(arc))
    assert_equal(Circle((0.0, -1.0), 2.5).contains(arc), False)
    var spline = Spline([Point(-1.0, 0.0), Point(0.0, 1.0), Point(1.0, 0.0)])
    assert_true(
        Triangle((-4.0, -1.0), (4.0, -1.0), (0.0, 4.0)).contains(spline)
    )
    assert_true(Polygon.regular(Point(0.0, 0.0), 3.0, sides=6).contains(arc))
    assert_true(Sector((0.0, 0.0), 3.0, 0.0, PI).contains(arc))
    assert_equal(Sector((0.0, 0.0), 3.0, 0.0, PI / 2.0).contains(arc), False)


def _holds[S: Region, G: Geometry](shape: S, other: G) -> Bool:
    """`contains` as generic code calls it, knowing only the traits."""
    return shape.contains(other)


def _holds_what_is_small_and_near[S: Region](shape: S) raises:
    """`shape` covers the square of side 8 about the origin, and not the
    whole of any shape 30 across."""
    assert_true(_holds(shape, Rectangle((0, 0), 2, 2)))
    assert_true(_holds(shape, Circle((0, 0), 1)))
    assert_true(_holds(shape, Ellipse((0, 0), 2, 1)))
    assert_true(_holds(shape, Capsule((-1, 0), (1, 0), 1)))
    assert_true(_holds(shape, Triangle((-1, -1), (1, -1), (0, 1))))
    assert_true(_holds(shape, Sector((0, 0), 1, 0, PI)))
    assert_true(_holds(shape, Polygon.regular((0, 0), 1, sides=5)))
    assert_true(_holds(shape, Shape(Circle((0, 0), 1))))
    assert_true(_holds(shape, Line((-1, 0), (1, 1))))
    assert_true(_holds(shape, Arc((0, 0), 1, 0, PI)))
    assert_true(_holds(shape, Bezier((-1, 0), (0, 1), (1, 1), (1, 0))))
    assert_true(_holds(shape, Spline((-1, 0), (0, 1), (1, 0))))
    assert_true(_holds(shape, Path((-1, 0), (0, 1), (1, 0))))

    assert_false(_holds(shape, Rectangle((0, 0), 30, 30)))
    assert_false(_holds(shape, Circle((0, 0), 15)))
    assert_false(_holds(shape, Ellipse((0, 0), 30, 1)))
    assert_false(_holds(shape, Capsule((-15, 0), (15, 0), 1)))
    assert_false(_holds(shape, Triangle((-15, -1), (15, -1), (0, 1))))
    assert_false(_holds(shape, Sector((0, 0), 15, 0, PI)))
    assert_false(_holds(shape, Polygon.regular((0, 0), 15, sides=5)))
    assert_false(_holds(shape, Shape(Circle((0, 0), 15))))
    assert_false(_holds(shape, Line((-15, 0), (15, 1))))
    assert_false(_holds(shape, Arc((0, 0), 15, 0, PI)))
    assert_false(_holds(shape, Bezier((-15, 0), (0, 1), (1, 1), (15, 0))))
    assert_false(_holds(shape, Spline((-15, 0), (0, 1), (15, 0))))
    assert_false(_holds(shape, Path((-15, 0), (0, 1), (15, 0))))


def test_generic_code_asks_any_region_what_it_contains() raises -> None:
    _holds_what_is_small_and_near(Rectangle((0, 0), 10, 10))
    _holds_what_is_small_and_near(Circle((0, 0), 6))
    _holds_what_is_small_and_near(Ellipse((0, 0), 14, 12))
    _holds_what_is_small_and_near(Capsule((-1, 0), (1, 0), 6))
    _holds_what_is_small_and_near(Triangle((-13, -5), (13, -5), (0, 13)))
    _holds_what_is_small_and_near(Sector((0, -5), 11, 0, PI))
    _holds_what_is_small_and_near(Polygon.regular((0, 0), 7, sides=6))
    _holds_what_is_small_and_near(Shape(Rectangle((0, 0), 10, 10)))


def test_a_concave_polygon_rejects_a_curve_across_its_notch() raises -> None:
    # A U whose notch runs down to y = 0 between x = -1 and 1: the bulge's
    # ends sit in the arms, its middle crosses the notch.
    var u = Polygon(
        [
            Point(-3.0, -2.0),
            Point(3.0, -2.0),
            Point(3.0, 4.0),
            Point(1.0, 4.0),
            Point(1.0, 0.0),
            Point(-1.0, 0.0),
            Point(-1.0, 4.0),
            Point(-3.0, 4.0),
        ]
    )
    var across = Bezier((-2.0, 1.0), (-2.0, 3.0), (2.0, 3.0), (2.0, 1.0))
    var under = Bezier((-2.0, -1.0), (-1.0, -1.5), (1.0, -1.5), (2.0, -1.0))
    assert_equal(u.contains(across), False)
    assert_true(u.contains(under))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
