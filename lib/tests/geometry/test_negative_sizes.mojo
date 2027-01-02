"""A width, height, or radius below 0 counts as 0 in every test, as it does
drawn."""

from std.math import nan
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_true,
)
from create.geometry import (
    Align,
    Arc,
    Capsule,
    Circle,
    Ellipse,
    Geometry,
    Line,
    Polygon,
    Rectangle,
    Sector,
    Shape,
)
from create.math import PI, Point


def _assert_meets_as[A: Geometry, B: Geometry](negative: A, zero: B) raises:
    """`negative` meets the same things as `zero`, its size raised to 0."""
    _assert_agree(negative, zero, Rectangle((0, 0), 4, 4))
    _assert_agree(negative, zero, Rectangle((9, 0), 10, 10, rotation=0.3))
    _assert_agree(negative, zero, Rectangle((8, 0), 10, 10, corner_radius=2))
    _assert_agree(negative, zero, Circle((0, 0), 1))
    _assert_agree(negative, zero, Circle((7, 0), 3))
    _assert_agree(negative, zero, Ellipse((8, 0), 8, 6))
    _assert_agree(negative, zero, Capsule((6, -9), (6, 9), 2))
    _assert_agree(negative, zero, Sector((8, 0), 5, PI / 2, PI))
    _assert_agree(negative, zero, Polygon.regular((8, 0), 5, sides=5))
    _assert_agree(negative, zero, Shape(Circle((7, 0), 4)))
    _assert_agree(negative, zero, Line((4, -9), (4, 9)))
    _assert_agree(negative, zero, Line((-9, 0), (9, 0)))
    _assert_agree(negative, zero, Arc((0, 0), 4, 0, PI))
    assert_equal(negative.bounds(), zero.bounds())
    assert_equal(negative.closest_point((9, 7)), zero.closest_point((9, 7)))


def _assert_agree[
    A: Geometry, B: Geometry, C: Geometry
](negative: A, zero: B, other: C) raises:
    assert_equal(negative.intersects(other), zero.intersects(other))
    assert_equal(other.intersects(negative), zero.intersects(other))


def test_a_shape_of_negative_size_meets_what_one_of_size_0_does() raises:
    _assert_meets_as(Circle((0, 0), -5), Circle((0, 0), 0))
    _assert_meets_as(Ellipse((0, 0), -10, 6), Ellipse((0, 0), 0, 6))
    _assert_meets_as(Ellipse((0, 0), 6, -10), Ellipse((0, 0), 6, 0))
    _assert_meets_as(Rectangle((0, 0), -10, 6), Rectangle((0, 0), 0, 6))
    _assert_meets_as(Rectangle((0, 0), -10, -6), Rectangle((0, 0), 0, 0))
    _assert_meets_as(
        Rectangle((0, 0), 6, -10, rotation=0.5),
        Rectangle((0, 0), 6, 0, rotation=0.5),
    )
    _assert_meets_as(Capsule((0, 0), (2, 0), -5), Capsule((0, 0), (2, 0), 0))
    _assert_meets_as(Sector((0, 0), -5, 0, PI), Sector((0, 0), 0, 0, PI))
    _assert_meets_as(Arc((0, 0), -5, 0, PI), Arc((0, 0), 0, 0, PI))


def test_a_negative_size_holds_no_room() raises:
    assert_false(Circle((0, 0), -5).contains((3, 0)))
    assert_false(Ellipse((0, 0), -10, -10).contains((3, 0)))
    assert_false(Rectangle((0, 0), -10, -10).contains((3, 0)))
    assert_false(Capsule((0, 0), (0, 2), -5).contains((3, 0)))
    assert_false(Sector((0, 0), -5, 0, PI).contains((3, 1)))
    assert_false(Arc((0, 0), -5, 0, PI).intersects(Point(5, 0)))
    assert_equal(Circle((0, 0), -5).area(), 0)
    assert_equal(Ellipse((0, 0), -10, -10).area(), 0)
    assert_equal(Rectangle((0, 0), -10, -10).area(), 0)
    assert_equal(Capsule((0, 0), (0, 2), -5).area(), 0)
    assert_equal(Sector((0, 0), -5, 0, PI).area(), 0)
    assert_equal(Circle((0, 0), -5).diameter(), 0)
    assert_equal(Arc((0, 0), -5, 0, PI).length(), 0)
    # Nor does a shape hold more of one than the point it collapses to.
    assert_true(Circle((0, 0), 1).contains(Circle((0, 0), -5)))
    assert_true(Ellipse((0, 0), 2, 1).contains(Circle((0, 0), -5)))
    assert_true(Polygon.regular((0, 0), 1, 5).contains(Circle((0, 0), -5)))


def test_a_negative_size_keeps_the_field_it_was_given() raises:
    assert_equal(Circle((0, 0), -5).radius, -5)
    assert_equal(Rectangle((0, 0), -10, 6).width, -10)


def test_a_negative_width_stays_at_its_anchor() raises:
    var bar = Rectangle((10, 0), -5, 4, anchor=Align.LEFT)
    assert_equal(bar.left(), 10)
    assert_equal(bar.right(), 10)


def test_insetting_a_negative_size_starts_from_0() raises:
    assert_equal(Rectangle((0, 0), -10, 6).inset(-2).width, 4)


def test_a_size_of_nan_still_meets_nothing() raises:
    assert_false(Circle((0, 0), nan[DType.float64]()).contains((0, 0)))
    assert_false(Rectangle((0, 0), nan[DType.float64](), 4).contains((0, 0)))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
