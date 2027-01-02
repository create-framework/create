from std.testing import (
    TestSuite,
    assert_equal,
    assert_almost_equal,
    assert_true,
)
from create.math.point import Point, Point32
from create.math.vector import Vector, Vector32
from create.math import PI


def test_init_float() raises -> None:
    var p = Point(3.0, 4.0)
    assert_equal(p.x, 3.0)
    assert_equal(p.y, 4.0)


def test_init_int() raises -> None:
    var p = Point(3, 4)
    assert_equal(p.x, 3.0)
    assert_equal(p.y, 4.0)


def test_init_tuple_float() raises -> None:
    var p: Point = (1.5, 2.5)
    assert_equal(p.x, 1.5)
    assert_equal(p.y, 2.5)


def test_init_tuple_int() raises -> None:
    var p: Point = (3, 7)
    assert_equal(p.x, 3.0)
    assert_equal(p.y, 7.0)


def test_init_tuple_int_float() raises -> None:
    var p: Point = (3, 4.5)
    assert_equal(p.x, 3.0)
    assert_equal(p.y, 4.5)


def test_init_tuple_float_int() raises -> None:
    var p: Point = (3.5, 4)
    assert_equal(p.x, 3.5)
    assert_equal(p.y, 4.0)


def test_point_minus_point_is_a_displacement() raises -> None:
    """Position minus position is the vector between them, which is the one
    operation that motivates the type split."""
    var d: Vector = Point(4.0, 6.0) - Point(1.0, 2.0)
    assert_equal(d, Vector(3.0, 4.0))


def test_point_plus_vector_moves_the_point() raises -> None:
    var p = Point(1.0, 2.0) + Vector(3.0, 4.0)
    assert_equal(p, Point(4.0, 6.0))


def test_point_minus_vector_moves_the_point() raises -> None:
    var p = Point(4.0, 6.0) - Vector(3.0, 4.0)
    assert_equal(p, Point(1.0, 2.0))


def test_displacement_round_trip() raises -> None:
    """`a + (b - a) == b` — the two operators are inverses, which is what
    makes the algebra affine rather than arbitrary."""
    var a = Point(-3.0, 7.5)
    var b = Point(11.0, -2.25)
    assert_equal(a + (b - a), b)


def test_iadd_vector() raises -> None:
    var p = Point(1.0, 2.0)
    p += Vector(3.0, 4.0)
    assert_equal(p, Point(4.0, 6.0))


def test_isub_vector() raises -> None:
    var p = Point(4.0, 6.0)
    p -= Vector(3.0, 4.0)
    assert_equal(p, Point(1.0, 2.0))


def test_eq() raises -> None:
    assert_equal(Point(1.0, 2.0) == Point(1.0, 2.0), True)
    assert_equal(Point(1.0, 2.0) == Point(1.0, 3.0), False)


def test_ne() raises -> None:
    assert_equal(Point(1.0, 2.0) != Point(1.0, 3.0), True)
    assert_equal(Point(1.0, 2.0) != Point(1.0, 2.0), False)


def test_distance() raises -> None:
    assert_equal(Point(0.0, 0.0).distance(Point(3.0, 4.0)), 5.0)
    assert_equal(Point(1.0, 1.0).distance(Point(1.0, 1.0)), 0.0)


def test_distance_is_symmetric() raises -> None:
    var a = Point(-2.0, 5.0)
    var b = Point(4.0, -3.0)
    assert_almost_equal(a.distance(b), b.distance(a), atol=1e-9)


def test_angle_to_each_side() raises -> None:
    var center = Point(1, 1)
    assert_equal(center.angle_to(Point(5, 1)), 0.0)
    assert_almost_equal(center.angle_to(Point(1, 5)), PI / 2)
    assert_almost_equal(center.angle_to(Point(-3, 1)), PI)
    assert_almost_equal(center.angle_to(Point(1, -3)), -PI / 2)


def test_angle_to_is_the_direction_between() raises -> None:
    var a = Point(2, -1)
    var b = Point(-3, 4)
    assert_equal(a.angle_to(b), (b - a).angle())


def test_angle_to_the_same_point_is_zero() raises -> None:
    assert_equal(Point(3, 4).angle_to(Point(3, 4)), 0.0)


def test_distance_squared() raises -> None:
    assert_equal(Point(0.0, 0.0).distance_squared(Point(3.0, 4.0)), 25.0)


def test_lerp_endpoints() raises -> None:
    var a = Point(0.0, 0.0)
    var b = Point(10.0, 20.0)
    assert_equal(a.lerp(b, 0.0), a)
    assert_equal(a.lerp(b, 1.0), b)


def test_lerp_midpoint() raises -> None:
    var r = Point(0.0, 0.0).lerp(Point(10.0, 20.0), 0.5)
    assert_equal(r, Point(5.0, 10.0))


def test_write_to_contains_type_name() raises -> None:
    var s = String(Point(3.0, 4.0))
    assert_true(s.startswith("Point("))
    assert_true(s.endswith(")"))


def test_xy_returns_the_components() raises -> None:
    var t = Point(1.5, 2.5).xy()
    assert_equal(t[0], 1.5)
    assert_equal(t[1], 2.5)


def test_xy_binds_back_to_a_point() raises -> None:
    var p = Point(1.5, 2.5)
    var back: Point = p.xy()
    assert_equal(back, p)


def test_vector_constructor_is_the_escape_hatch() raises -> None:
    """`Vector(p)` is how a program reaches the operations Point
    deliberately refuses: the displacement from the origin to `p`."""
    var v = Vector(Point(3.0, 4.0))
    assert_equal(v, Vector(3.0, 4.0))
    assert_equal(v.magnitude(), 5.0)


def test_constructs_from_a_vector() raises -> None:
    """`Point(v)` is the origin moved by `v`."""
    var v = Vector(1.5, -2.5)
    assert_equal(Point(v), Point(0.0, 0.0) + v)


def test_vector_round_trip() raises -> None:
    var p = Point(1.5, 2.5)
    assert_equal(Point(Vector(p)), p)


def test_subtracting_a_bare_tuple_is_a_displacement() raises -> None:
    """A bare tuple only converts to a `Point`, so `p - (1, 2)` is the
    displacement between two positions, not a move -- see the docstring."""
    var d: Vector = Point(4.0, 6.0) - (1.0, 2.0)
    assert_equal(d, Vector(3.0, 4.0))


def test_point32_takes_float32s_beside_written_numbers() raises -> None:
    var x = Float32(1.5)
    var both: Point32 = (x, x)
    var int_first: Point32 = (2, x)
    var int_last: Point32 = (x, 2)
    var float_first: Point32 = (0.5, x)
    var float_last: Point32 = (x, 0.5)
    assert_equal(both, Point32(1.5, 1.5))
    assert_equal(int_first, Point32(2, 1.5))
    assert_equal(int_last, Point32(1.5, 2))
    assert_equal(float_first, Point32(0.5, 1.5))
    assert_equal(float_last, Point32(1.5, 0.5))


def test_point32_calculates_in_float32() raises -> None:
    var point: Point32 = (3, 4)
    # Each only compiles if the result is a Float32.
    var distance: Float32 = point.distance((0, 0))
    var angle: Float32 = Point32(0, 0).angle_to((0, 2))
    assert_equal(distance, 5)
    assert_almost_equal(angle, Float32(PI / 2))
    assert_equal(point + Vector32(1, 0) - point, Vector32(1, 0))
    assert_equal(point.lerp((5, 8), 0.5), Point32(4, 6))


def test_a_point_converts_between_precisions() raises -> None:
    var point = Point(0.1, 2)
    assert_equal(Point32(point).x, Float32(0.1))
    assert_equal(Point(Point32(1.5, 2)), Point(1.5, 2))


def test_point32_prints_as_written() raises -> None:
    assert_equal(String(Point(1, 2)), "Point(1.0, 2.0)")
    assert_equal(String(Point32(1, 2)), "Point32(1.0, 2.0)")


def test_move_towards_stops_at_the_target() raises -> None:
    var a = Point(1, 1)
    var halfway = a.move_towards((7, 9), 5)
    assert_almost_equal(halfway.x, 4, atol=1e-12)
    assert_almost_equal(halfway.y, 5, atol=1e-12)
    assert_equal(a.move_towards((7, 9), 10.5), Point(7, 9))
    assert_equal(a.move_towards(a, 3), a)


def test_rotate_turns_about_a_point() raises -> None:
    var turned = Point(3, 1).rotate(PI / 2, about=(1, 1))
    assert_almost_equal(turned.x, 1, atol=1e-12)
    assert_almost_equal(turned.y, 3, atol=1e-12)
    assert_equal(Point(3, 1).rotate(2, about=(3, 1)), Point(3, 1))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
