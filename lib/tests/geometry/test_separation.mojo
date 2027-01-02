"""The shortest move that takes one shape out of another: `separation`."""

from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_true,
)
from create.geometry import (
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
    Triangle,
)
from create.math import PI, TAU, Point, Random, Vector


def _assert_vector(
    actual: Vector, expected: Vector, tol: Float64 = 1e-9
) raises:
    assert_almost_equal(actual.x, expected.x, atol=tol)
    assert_almost_equal(actual.y, expected.y, atol=tol)


def test_a_circle_is_pushed_straight_out_of_a_wall() raises:
    var wall = Rectangle((0, 0), 20, 100)
    _assert_vector(Circle((14, 0), 5).separation(wall), Vector(1, 0))
    _assert_vector(Circle((-14, 0), 5).separation(wall), Vector(-1, 0))
    # Its centre inside, it still goes out by the nearest side.
    _assert_vector(Circle((8, 0), 5).separation(wall), Vector(7, 0))
    # And out of a corner along the line from it.
    _assert_vector(Circle((13, 54), 10).separation(wall), Vector(3, 4))


def test_two_boxes_part_along_the_shorter_overlap() raises:
    var a = Rectangle((0, 0), 10, 10)
    _assert_vector(a.separation(Rectangle((8, 3), 10, 10)), Vector(-2, 0))
    _assert_vector(a.separation(Rectangle((3, -8), 10, 10)), Vector(0, 2))


def test_shapes_apart_or_touching_stay_where_they_are() raises:
    var a = Rectangle((0, 0), 10, 10)
    assert_equal(a.separation(Rectangle((20, 0), 10, 10)), Vector.ZERO)
    _assert_vector(a.separation(Rectangle((10, 0), 10, 10)), Vector.ZERO)
    assert_equal(a.separation(Circle((9, 9), 5)), Vector.ZERO)
    assert_equal(a.separation(Ellipse((20, 0), 10, 10)), Vector.ZERO)
    assert_equal(a.separation(Shape()), Vector.ZERO)
    assert_equal(Shape().separation(a), Vector.ZERO)
    assert_equal(Polygon().separation(a), Vector.ZERO)


def test_two_circles_part_along_the_line_between_them() raises:
    _assert_vector(
        Circle((3, 4), 5).separation(Circle((0, 0), 5)), Vector(3, 4)
    )
    # With no line between them, one way is as short as another.
    var same = Circle((2, 2), 5).separation(Circle((2, 2), 3))
    assert_almost_equal(same.magnitude(), 8, atol=1e-9)


def test_a_circle_is_pushed_off_a_line() raises:
    _assert_vector(
        Circle((0, 3), 5).separation(Line((-50, 0), (50, 0))), Vector(0, 2)
    )
    var on_it = Circle((0, 0), 5).separation(Line((-50, 0), (50, 0)))
    assert_almost_equal(abs(on_it.y), 5, atol=1e-9)
    assert_almost_equal(on_it.x, 0, atol=1e-9)


def test_a_shape_in_a_notch_goes_the_nearest_way_out() raises:
    # A U, whose notch runs from x = -10 to 10 down to y = 0.
    var u = Polygon(
        (-30, -20),
        (30, -20),
        (30, 50),
        (10, 50),
        (10, 0),
        (-10, 0),
        (-10, 50),
        (-30, 50),
    )
    var box = Rectangle((8, 20), 6, 6)
    _assert_vector(box.separation(u), Vector(-1, 0), 1e-6)
    _assert_vector(u.separation(box), Vector(1, 0), 1e-6)
    _assert_vector(Rectangle((0, 2), 6, 6).separation(u), Vector(0, 1), 1e-6)
    # One too wide for the notch has to leave it altogether.
    _assert_vector(
        Rectangle((0, 45), 24, 20).separation(u), Vector(0, 15), 1e-6
    )
    # Clear inside the notch, it stays.
    assert_equal(Rectangle((0, 20), 6, 6).separation(u), Vector.ZERO)


def test_a_shape_in_a_rings_wall_goes_to_the_nearer_side() raises:
    var frame = Shape(Rectangle((0, 0), 100, 100)).add(
        Rectangle((0, 0), 60, 60)
    )
    _assert_vector(
        Rectangle((34, 0), 4, 4).separation(frame), Vector(-6, 0), 1e-6
    )
    _assert_vector(
        Rectangle((46, 0), 4, 4).separation(frame), Vector(6, 0), 1e-6
    )


def test_a_line_through_a_region_of_several_parts_leaves_them_all() raises:
    # The line lies along where the parts of the region meet.
    var plus = Shape(Rectangle((0, 0), 60, 20)).merge(Rectangle((0, 0), 20, 60))
    var move = Line((-5, 10), (5, 10)).separation(plus)
    assert_almost_equal(move.magnitude(), 15, atol=1e-5)


def test_an_outline_covering_no_room_is_still_left() raises:
    var spike = Shape(Rectangle((0, 0), 10, 10)).add(
        Path((20, 0), (40, 0)).close()
    )
    _assert_vector(
        Rectangle((30, 3), 8, 8).separation(spike), Vector(0, 1), 1e-6
    )


def _assert_shortest[
    A: Geometry, B: Geometry
](a: A, b: B, slack: Float64) raises:
    """Moved by the separation and then a touch, some way, `a` is clear of `b`,
    and no shorter move in any direction clears it."""
    var move = a.separation(b)
    var length = move.magnitude()
    if not a.intersects(b):
        assert_equal(length, 0)
        return
    # Where two edges meet in a corner, only some ways lead clear.
    var is_clear = False
    for i in range(48):
        var touch = Vector.from_angle(TAU * Float64(i) / 48, slack)
        if not a.move_by(move + touch).intersects(b):
            is_clear = True
            break
    assert_true(is_clear)
    for i in range(12):
        for part in [0.5, 1.0]:
            var shorter = (length - 2 * slack) * part
            if shorter <= 0:
                continue
            var way = Vector.from_angle(TAU * Float64(i) / 12, shorter)
            assert_true(a.move_by(way).intersects(b))
    assert_almost_equal(b.separation(a).magnitude(), length, atol=slack)


def _assert_leaves_every_kind[G: Geometry](g: G, slack: Float64) raises:
    var rough = 0.01
    _assert_shortest(g, Rectangle((6, 1), 12, 8, corner_radius=3), slack)
    _assert_shortest(g, Circle((6, 1), 6), slack)
    _assert_shortest(g, Capsule((4, 1), (12, 3), 2), slack)
    _assert_shortest(g, Triangle((1, 1), (14, -5), (13, 6)), slack)
    _assert_shortest(g, Line((-1, 0.7), (14, 2)), slack)
    _assert_shortest(g, Ellipse((7, 1), 14, 8, rotation=0.3), rough)
    _assert_shortest(g, Sector((4, 0.3), 9, 1, 5), rough)
    _assert_shortest(g, Polygon.star((6, 0.5), 8, 3, 5), rough)
    _assert_shortest(
        g, Shape(Ellipse((7, 1), 14, 10)).add(Circle((8, 1), 3)), rough
    )
    _assert_shortest(g, Bezier((-1, 1), (4, 9), (8, -9), (14, 2)), rough)
    _assert_shortest(g, Path((-1, 0.5), (4, 4), (14, 2)), rough)


def test_every_kind_is_left_the_shortest_way() raises:
    _assert_leaves_every_kind(Rectangle((0, 0), 10, 10, rotation=0.2), 1e-6)
    _assert_leaves_every_kind(Circle((0, 0), 5), 1e-6)
    _assert_leaves_every_kind(Line((2, -9), (3, 9)), 1e-6)
    _assert_leaves_every_kind(
        Shape(Circle((0, 0), 6)).add(Circle((0, 0), 4)), 0.01
    )
    _assert_leaves_every_kind(Path((2, -9), (4, 0), (1, 9)), 0.01)


def test_random_boxes_leave_a_random_polygon_the_shortest_way() raises:
    var random = Random(seed=12)
    for _ in range(40):
        var vertices = List[Point]()
        for _ in range(7):
            vertices.append(Point(random.float(-20, 20), random.float(-20, 20)))
        var box = Rectangle(
            (random.float(-15, 15), random.float(-15, 15)),
            random.float(1, 12),
            random.float(1, 12),
            rotation=random.float(0, PI),
        )
        _assert_shortest(box, Polygon(vertices^), 1e-5)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
