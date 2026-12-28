from std.testing import TestSuite, assert_false, assert_true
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
    Region,
    Sector,
    Shape,
    Spline,
    Triangle,
)
from create.math import PI, Point, Vector


# Every pair of shapes and curves, in both orders, through the generic
# `intersects`: each one below passes through the origin or covers it, so
# any two meet there, and none meets a copy of another moved far away.
def _pair[A: Geometry, B: Geometry](a: A, b: B) raises:
    assert_true(a.intersects(b))
    assert_true(b.intersects(a))
    var far = b.move_by(Vector(1000.0, 0.0))
    assert_false(a.intersects(far))
    assert_false(far.intersects(a))


def _against_every_kind[A: Geometry](a: A, rounded: Bool) raises:
    var r = 2.0 if rounded else 0.0
    _pair(a, Circle((0, 0), 10))
    _pair(a, Rectangle((0, 0), 20, 10, corner_radius=r))
    _pair(a, Triangle((-10, -5), (10, -5), (0, 10), corner_radius=r))
    _pair(a, Capsule((-10, 0), (10, 0), 4))
    _pair(a, Ellipse((0, 0), 30, 12))
    _pair(a, Sector((-4, -4), 14, 0, PI / 2, corner_radius=r))
    _pair(a, Polygon((-6, -6), (6, -6), (6, 6), (-6, 6), corner_radius=r))
    _pair(a, _holed())
    _pair(a, _line())
    _pair(a, _arc())
    _pair(a, _bezier())
    _pair(a, _spline())
    _pair(a, _path())


def _holed() -> Shape:
    """A path covering the origin, with a hole away from it."""
    return Shape(Circle((0, 0), 10)).add(Circle((5, 0), 2))


# The curves cross the origin in different directions, none along another.
def _line() -> Line:
    return Line((-10, 0), (10, 0))


def _arc() -> Arc:
    """A half circle whose middle is the origin."""
    return Arc((0, -10), 10, 0, PI)


def _bezier() -> Bezier:
    return Bezier((-10, -10), (-5, 0), (5, 0), (10, 10))


def _spline() -> Spline:
    return Spline([Point(10, -10), Point(0, 0), Point(-10, 10)])


def _path() -> Path:
    return Path((0, -10)).line_to((0, 10)).line_to((5, 10))


def _every_pair(rounded: Bool) raises:
    var r = 2.0 if rounded else 0.0
    _against_every_kind(Circle((0, 0), 10), rounded)
    _against_every_kind(Rectangle((0, 0), 20, 10, corner_radius=r), rounded)
    _against_every_kind(
        Triangle((-10, -5), (10, -5), (0, 10), corner_radius=r), rounded
    )
    _against_every_kind(Capsule((-10, 0), (10, 0), 4), rounded)
    _against_every_kind(Ellipse((0, 0), 30, 12), rounded)
    _against_every_kind(
        Sector((-4, -4), 14, 0, PI / 2, corner_radius=r), rounded
    )
    _against_every_kind(
        Polygon((-6, -6), (6, -6), (6, 6), (-6, 6), corner_radius=r), rounded
    )
    _against_every_kind(_holed(), rounded)
    _against_every_kind(_line(), rounded)
    _against_every_kind(_arc(), rounded)
    _against_every_kind(_bezier(), rounded)
    _against_every_kind(_spline(), rounded)
    _against_every_kind(_path(), rounded)


def test_every_pair_intersects_both_ways() raises:
    _every_pair(rounded=False)


def test_every_pair_with_rounded_corners_intersects_both_ways() raises:
    _every_pair(rounded=True)


def _apart[A: Geometry, B: Geometry](a: A, b: B) raises:
    assert_false(a.intersects(b))
    assert_false(b.intersects(a))


def _in_the_hole[G: Geometry](shape: G) raises:
    """`shape`, about the origin and within 20 of it, sits in a ring's hole
    without touching it, and in the ring's band it meets it."""
    var ring = Shape(Circle((0, 0), 100)).add(Circle((0, 0), 50))
    _apart(ring, shape)
    _pair(ring, shape.move_by(Vector(75.0, 0.0)))


def test_a_hole_is_outside_the_shape() raises:
    _in_the_hole(Circle((0, 0), 10))
    _in_the_hole(Rectangle((0, 0), 20, 10, corner_radius=2))
    _in_the_hole(Triangle((-10, -5), (10, -5), (0, 10)))
    _in_the_hole(Capsule((-10, 0), (10, 0), 4))
    _in_the_hole(Ellipse((0, 0), 30, 12))
    _in_the_hole(Sector((0, 0), 10, 0, PI / 2))
    _in_the_hole(Polygon((-6, -6), (6, -6), (6, 6), (-6, 6)))
    _in_the_hole(Shape(Circle((0, 0), 10)))
    _in_the_hole(_line())
    _in_the_hole(_arc())
    _in_the_hole(_bezier())
    _in_the_hole(_spline())
    _in_the_hole(_path())


def test_a_shape_intersects_what_lies_wholly_inside_it() raises:
    # No edges meet, but the path lies inside the shape.
    var small = Shape(Circle((0, 0), 5)).add(Circle((0, 0), 2))
    _pair(small, Circle((0, 0), 50))
    _pair(small, Rectangle((0, 0), 100, 100))
    _pair(small, Polygon((-50, -50), (50, -50), (0, 60)))
    _pair(Circle((0, 0), 50), _line())
    _pair(Rectangle((0, 0), 100, 100), _spline())


def test_a_shape_and_a_curve_that_only_touch_intersect() raises:
    var floor = Line((-20, -10), (20, -10))
    assert_true(Circle((0, 0), 10).intersects(floor))
    assert_true(floor.intersects(Circle((0, 0), 10)))
    assert_true(Rectangle((0, 0), 20, 20).intersects(floor))
    assert_true(floor.intersects(Rectangle((0, 0), 20, 20)))
    _apart(Circle((0, 0), 9.99), floor)


def _meets_point[G: Geometry](geometry: G) raises:
    """Generic code asks a shape and a curve about a point alike."""
    assert_true(geometry.intersects(Point(0, 0)))
    assert_false(geometry.intersects(Point(1000, 0)))


def test_a_shape_intersects_a_point_inside_it_or_on_its_edge() raises:
    _meets_point(Circle((0, 0), 10))
    _meets_point(Rectangle((0, 0), 20, 10))
    _meets_point(Triangle((-10, -5), (10, -5), (0, 10)))
    _meets_point(Capsule((-10, 0), (10, 0), 4))
    _meets_point(Ellipse((0, 0), 30, 12))
    _meets_point(Sector((0, 0), 10, 0, PI / 2))
    _meets_point(Polygon((-6, -6), (6, -6), (6, 6), (-6, 6)))
    _meets_point(_holed())
    _meets_point(_line())
    _meets_point(_arc())
    _meets_point(_bezier())
    _meets_point(_spline())
    _meets_point(_path())
    assert_true(Circle((0, 0), 10).intersects((10, 0)))
    assert_false(_holed().intersects((5, 0)))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
