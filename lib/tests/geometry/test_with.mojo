"""Each shape's `with`: a copy with the parts named changed, the rest kept."""

from std.testing import TestSuite, assert_almost_equal, assert_equal
from create.geometry import (
    Align,
    Capsule,
    Circle,
    Ellipse,
    Polygon,
    Rectangle,
    Sector,
    Triangle,
)
from create.math import Point


def test_with_nothing_is_the_same_shape() raises:
    var rectangle = Rectangle((1, 2), 3, 4, corner_radius=1, rotation=0.5)
    assert_equal(rectangle.with(), rectangle)
    var circle = Circle((1, 2), 3)
    assert_equal(circle.with(), circle)
    var ellipse = Ellipse((1, 2), 3, 4, rotation=0.5)
    assert_equal(ellipse.with(), ellipse)
    var capsule = Capsule((1, 2), (3, 4), 5)
    assert_equal(capsule.with(), capsule)
    var triangle = Triangle((1, 2), (3, 4), (5, 0), corner_radius=0.1)
    assert_equal(triangle.with(), triangle)
    var sector = Sector((1, 2), 3, 0.4, 0.5, corner_radius=0.1)
    assert_equal(sector.with(), sector)
    var polygon = Polygon((1, 2), (3, 4), (5, 0), corner_radius=0.1)
    assert_equal(polygon.with(), polygon)


def test_with_changes_only_the_parts_named() raises:
    var p = Point(9, 8)
    var circle = Circle((1, 2), 3)
    assert_equal(circle.with(position=p), Circle(p, 3))
    assert_equal(circle.with(radius=7), Circle((1, 2), 7))
    assert_equal(circle, Circle((1, 2), 3))

    var ellipse = Ellipse((1, 2), 3, 4, rotation=0.5)
    assert_equal(
        ellipse.with(position=p, width=7), Ellipse(p, 7, 4, rotation=0.5)
    )
    assert_equal(ellipse.with(height=7, rotation=0), Ellipse((1, 2), 3, 7))

    var capsule = Capsule((1, 2), (3, 4), 5)
    assert_equal(capsule.with(start=p), Capsule(p, (3, 4), 5))
    assert_equal(capsule.with(end=p, radius=7), Capsule((1, 2), p, 7))

    var triangle = Triangle((1, 2), (3, 4), (5, 0))
    assert_equal(triangle.with(a=p), Triangle(p, (3, 4), (5, 0)))
    assert_equal(triangle.with(b=p), Triangle((1, 2), p, (5, 0)))
    assert_equal(
        triangle.with(c=p, corner_radius=2),
        Triangle((1, 2), (3, 4), p, corner_radius=2),
    )

    var sector = Sector((1, 2), 3, 0.4, 0.5)
    assert_equal(sector.with(position=p, radius=7), Sector(p, 7, 0.4, 0.5))
    assert_equal(
        sector.with(start_angle=1, sweep_angle=2, corner_radius=0.5),
        Sector((1, 2), 3, 1, 2, corner_radius=0.5),
    )

    var polygon = Polygon((1, 2), (3, 4), (5, 0), corner_radius=0.1)
    var vertices: List[Point] = [(0, 0), (1, 0), (0, 1)]
    assert_equal(
        polygon.with(vertices=vertices.copy()),
        Polygon(vertices.copy(), corner_radius=0.1),
    )
    assert_equal(polygon.with(corner_radius=0), Polygon((1, 2), (3, 4), (5, 0)))

    var rectangle = Rectangle((1, 2), 3, 4, corner_radius=1, rotation=0.5)
    assert_equal(
        rectangle.with(position=p, height=7),
        Rectangle(p, 3, 7, corner_radius=1, rotation=0.5),
    )
    assert_equal(
        rectangle.with(width=7, corner_radius=0, rotation=0),
        Rectangle((1, 2), 7, 4),
    )


def test_a_rectangles_anchor_stays_in_place() raises:
    var bar = Rectangle((0, 0), 100, 10)
    assert_equal(
        bar.with(width=40, anchor=Align.LEFT), Rectangle((-30, 0), 40, 10)
    )
    var turned = Rectangle((3, 4), 100, 10, rotation=0.5)
    var corner = turned.anchor(Align.TOP_RIGHT)
    var changed = turned.with(
        width=40, height=30, rotation=1.2, anchor=Align.TOP_RIGHT
    )
    var kept = changed.anchor(Align.TOP_RIGHT)
    assert_almost_equal(kept.x, corner.x, atol=1e-12)
    assert_almost_equal(kept.y, corner.y, atol=1e-12)


def test_a_rectangles_anchor_goes_to_a_position_given() raises:
    assert_equal(
        Rectangle((5, 5), 100, 10).with(
            position=Point(0, 0), anchor=Align.LEFT
        ),
        Rectangle((50, 0), 100, 10),
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
