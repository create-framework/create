from std.testing import TestSuite, assert_false, assert_true
from create.geometry import (
    Capsule,
    Circle,
    Ellipse,
    Shape,
    Polygon,
    Rectangle,
    Sector,
    Region,
    Triangle,
)
from create.math import PI, Vector


# Every pair of shapes, in both orders, through the one generic `overlaps`:
# each shape below covers the origin, so any two overlap there, and none
# overlaps a copy of another moved far away.
def _pair[A: Region, B: Region](a: A, b: B) raises:
    assert_true(a.overlaps(b))
    assert_true(b.overlaps(a))
    var far = b.move_by(Vector(1000.0, 0.0))
    assert_false(a.overlaps(far))
    assert_false(far.overlaps(a))


def _against_every_shape[A: Region](a: A, rounded: Bool) raises:
    var r = 2.0 if rounded else 0.0
    _pair(a, Circle((0, 0), 10))
    _pair(a, Rectangle((0, 0), 20, 10, corner_radius=r))
    _pair(a, Triangle((-10, -5), (10, -5), (0, 10), corner_radius=r))
    _pair(a, Capsule((-10, 0), (10, 0), 4))
    _pair(a, Ellipse((0, 0), 30, 12))
    _pair(a, Sector((0, 0), 10, 0, PI / 2, corner_radius=r))
    _pair(a, Polygon((-6, -6), (6, -6), (6, 6), (-6, 6), corner_radius=r))
    _pair(a, _holed())


def _holed() -> Shape:
    """A path covering the origin, with a hole away from it."""
    return Shape(Circle((0, 0), 10)).add(Circle((5, 0), 2))


def _every_pair(rounded: Bool) raises:
    var r = 2.0 if rounded else 0.0
    _against_every_shape(Circle((0, 0), 10), rounded)
    _against_every_shape(Rectangle((0, 0), 20, 10, corner_radius=r), rounded)
    _against_every_shape(
        Triangle((-10, -5), (10, -5), (0, 10), corner_radius=r), rounded
    )
    _against_every_shape(Capsule((-10, 0), (10, 0), 4), rounded)
    _against_every_shape(Ellipse((0, 0), 30, 12), rounded)
    _against_every_shape(
        Sector((0, 0), 10, 0, PI / 2, corner_radius=r), rounded
    )
    _against_every_shape(
        Polygon((-6, -6), (6, -6), (6, 6), (-6, 6), corner_radius=r), rounded
    )
    _against_every_shape(_holed(), rounded)


def test_every_pair_of_shapes_overlaps_both_ways() raises:
    _every_pair(rounded=False)


def test_every_pair_of_rounded_shapes_overlaps_both_ways() raises:
    _every_pair(rounded=True)


def _apart[A: Region, B: Region](a: A, b: B) raises:
    assert_false(a.overlaps(b))
    assert_false(b.overlaps(a))


def _in_the_hole[S: Region](shape: S) raises:
    """`shape`, about the origin and within 20 of it, sits in a ring's hole
    without touching it, and in the ring's band it overlaps."""
    var ring = Shape(Circle((0, 0), 100)).add(Circle((0, 0), 50))
    _apart(ring, shape)
    _pair(ring, shape.move_by(Vector(75.0, 0.0)))


def test_a_shape_in_a_path_hole_overlaps_nothing() raises:
    _in_the_hole(Circle((0, 0), 10))
    _in_the_hole(Rectangle((0, 0), 20, 10, corner_radius=2))
    _in_the_hole(Triangle((-10, -5), (10, -5), (0, 10)))
    _in_the_hole(Capsule((-10, 0), (10, 0), 4))
    _in_the_hole(Ellipse((0, 0), 30, 12))
    _in_the_hole(Sector((0, 0), 10, 0, PI / 2))
    _in_the_hole(Polygon((-6, -6), (6, -6), (6, 6), (-6, 6)))
    _in_the_hole(Shape(Circle((0, 0), 10)))


def test_a_shape_round_a_whole_path_overlaps_it() raises:
    # No edges meet, but the path lies inside the shape.
    var small = Shape(Circle((0, 0), 5)).add(Circle((0, 0), 2))
    _pair(small, Circle((0, 0), 50))
    _pair(small, Rectangle((0, 0), 100, 100))
    _pair(small, Polygon((-50, -50), (50, -50), (0, 60)))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
