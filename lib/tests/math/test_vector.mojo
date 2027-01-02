from std.testing import (
    TestSuite,
    assert_equal,
    assert_almost_equal,
    assert_true,
)
from create.math.point import Point
from create.math.vector import Vector, Vector32
from std.math import isnan, isinf
from create.math import PI


def test_init_float() raises -> None:
    var v = Vector(3.0, 4.0)
    assert_equal(v.x, 3.0)
    assert_equal(v.y, 4.0)


def test_init_int() raises -> None:
    var v = Vector(3, 4)
    assert_equal(v.x, 3.0)
    assert_equal(v.y, 4.0)


def test_init_tuple() raises -> None:
    var v = Vector((1.5, 2.5))
    assert_equal(v.x, 1.5)
    assert_equal(v.y, 2.5)


def test_zero() raises -> None:
    var v = Vector.ZERO
    assert_equal(v.x, 0.0)
    assert_equal(v.y, 0.0)


def test_one() raises -> None:
    var v = Vector.ONE
    assert_equal(v.x, 1.0)
    assert_equal(v.y, 1.0)


def test_directions() raises -> None:
    assert_equal(Vector.UP, Vector(0.0, 1.0))
    assert_equal(Vector.DOWN, Vector(0.0, -1.0))
    assert_equal(Vector.LEFT, Vector(-1.0, 0.0))
    assert_equal(Vector.RIGHT, Vector(1.0, 0.0))
    assert_equal(Vector.UP, -Vector.DOWN)
    assert_equal(Vector.LEFT, -Vector.RIGHT)


def test_add() raises -> None:
    var c = Vector(1.0, 2.0) + Vector(3.0, 4.0)
    assert_equal(c.x, 4.0)
    assert_equal(c.y, 6.0)


def test_sub() raises -> None:
    var c = Vector(5.0, 3.0) - Vector(2.0, 1.0)
    assert_equal(c.x, 3.0)
    assert_equal(c.y, 2.0)


def test_mul_scalar() raises -> None:
    var v = Vector(2.0, 3.0) * 4.0
    assert_equal(v.x, 8.0)
    assert_equal(v.y, 12.0)


def test_div_scalar() raises -> None:
    var v = Vector(6.0, 4.0) / 2.0
    assert_equal(v.x, 3.0)
    assert_equal(v.y, 2.0)


def test_neg() raises -> None:
    var v = -Vector(1.0, -2.0)
    assert_equal(v.x, -1.0)
    assert_equal(v.y, 2.0)


def test_iadd() raises -> None:
    var v = Vector(1.0, 2.0)
    v += Vector(3.0, 4.0)
    assert_equal(v.x, 4.0)
    assert_equal(v.y, 6.0)


def test_isub() raises -> None:
    var v = Vector(5.0, 3.0)
    v -= Vector(2.0, 1.0)
    assert_equal(v.x, 3.0)
    assert_equal(v.y, 2.0)


def test_scalar_times_vector() raises -> None:
    """`s * v` compiles and agrees with `v * s`."""
    var v = Vector(3.0, -4.0)
    var dt = 2.0
    assert_equal(dt * v, Vector(6.0, -8.0))
    assert_equal(dt * v, v * dt)


def test_imul() raises -> None:
    var v = Vector(2.0, 3.0)
    v *= 4.0
    assert_equal(v.x, 8.0)
    assert_equal(v.y, 12.0)


def test_idiv() raises -> None:
    var v = Vector(6.0, 4.0)
    v /= 2.0
    assert_equal(v.x, 3.0)
    assert_equal(v.y, 2.0)


def test_eq() raises -> None:
    assert_equal(Vector(1.0, 2.0) == Vector(1.0, 2.0), True)
    assert_equal(Vector(1.0, 2.0) == Vector(1.0, 3.0), False)


def test_ne() raises -> None:
    assert_equal(Vector(1.0, 2.0) != Vector(1.0, 3.0), True)
    assert_equal(Vector(1.0, 2.0) != Vector(1.0, 2.0), False)


def test_magnitude() raises -> None:
    assert_equal(Vector(3.0, 4.0).magnitude(), 5.0)
    assert_equal(Vector(0.0, 0.0).magnitude(), 0.0)


def test_magnitude_squared() raises -> None:
    assert_equal(Vector(3.0, 4.0).magnitude_squared(), 25.0)


def test_normalize() raises -> None:
    var n = Vector(3.0, 4.0).normalize()
    assert_almost_equal(n.x, 0.6, atol=1e-9)
    assert_almost_equal(n.y, 0.8, atol=1e-9)


def test_dot_perpendicular() raises -> None:
    assert_equal(Vector(1.0, 0.0).dot(Vector(0.0, 1.0)), 0.0)


def test_dot_parallel() raises -> None:
    assert_equal(Vector(2.0, 3.0).dot(Vector(4.0, 5.0)), 23.0)


def test_cross_is_positive_counter_clockwise() raises -> None:
    assert_equal(Vector.RIGHT.cross(Vector.UP), 1.0)
    assert_equal(Vector.UP.cross(Vector.RIGHT), -1.0)


def test_cross_is_the_parallelogram_area() raises -> None:
    assert_equal(Vector(2.0, 3.0).cross(Vector(4.0, 5.0)), -2.0)


def test_cross_of_parallel_vectors_is_exactly_zero() raises -> None:
    var v = Vector(0.1, 0.7)
    assert_equal(v.cross(v), 0.0)
    assert_equal(v.cross(v * 2.0), 0.0)  # doubling is exact


def test_distance() raises -> None:
    assert_equal(Vector(0.0, 0.0).distance(Vector(3.0, 4.0)), 5.0)
    assert_equal(Vector(1.0, 1.0).distance(Vector(1.0, 1.0)), 0.0)


def test_distance_squared() raises -> None:
    assert_equal(Vector(0.0, 0.0).distance_squared(Vector(3.0, 4.0)), 25.0)


def test_lerp_endpoints() raises -> None:
    var a = Vector(0.0, 0.0)
    var b = Vector(10.0, 20.0)
    var r0 = a.lerp(b, 0.0)
    assert_equal(r0.x, 0.0)
    assert_equal(r0.y, 0.0)
    var r1 = a.lerp(b, 1.0)
    assert_equal(r1.x, 10.0)
    assert_equal(r1.y, 20.0)


def test_lerp_midpoint() raises -> None:
    var r = Vector(0.0, 0.0).lerp(Vector(10.0, 20.0), 0.5)
    assert_equal(r.x, 5.0)
    assert_equal(r.y, 10.0)


def test_write_to_contains_type_name() raises -> None:
    var v = Vector(3.0, 4.0)
    var s = String(v)
    assert_true(s.startswith("Vector("))
    assert_true(s.endswith(")"))


def test_normalize_zero_vector_is_zero() raises -> None:
    assert_equal(Vector.ZERO.normalize(), Vector.ZERO)
    assert_equal((-Vector.ZERO).normalize(), Vector.ZERO)
    assert_equal(Vector32.ZERO.normalize(), Vector32.ZERO)


def test_normalize_passes_nan_through() raises -> None:
    var zero: Float64 = 0
    assert_true(isnan(Vector(zero / zero, 0).normalize().x))


def test_div_by_zero() raises -> None:
    var v = Vector(3.0, 0.0) / 0.0
    assert_true(isinf(v.x))
    assert_true(isnan(v.y))


def test_idiv_by_zero() raises -> None:
    var v = Vector(3.0, 0.0)
    v /= 0.0
    assert_true(isinf(v.x))
    assert_true(isnan(v.y))


def test_xy_returns_the_components() raises -> None:
    var t = Vector(1.5, 2.5).xy()
    assert_equal(t[0], 1.5)
    assert_equal(t[1], 2.5)


def test_xy_converts_back_to_a_vector() raises -> None:
    var v = Vector(1.5, 2.5)
    var back = Vector(v.xy())
    assert_equal(back, v)


def test_xy_destructures() raises -> None:
    var (x, y) = Vector(1.5, 2.5).xy()
    assert_equal(x, 1.5)
    assert_equal(y, 2.5)


def test_constructs_from_a_point() raises -> None:
    """The displacement from the origin to the position."""
    var p = Point(1.5, -2.5)
    assert_equal(Vector(p), p - Point(0.0, 0.0))


def test_float_tuple_still_takes_the_tuple_constructor() raises -> None:
    """A `Point` constructor beside the tuple one must not make a float
    tuple ambiguous."""
    assert_equal(Vector((1.5, 2.5)), Vector(1.5, 2.5))


def _assert_close(a: Vector, b: Vector) raises:
    assert_almost_equal(a.x, b.x, atol=1e-12)
    assert_almost_equal(a.y, b.y, atol=1e-12)


def test_from_angle_follows_the_y_up_convention() raises -> None:
    _assert_close(Vector.from_angle(0.0), Vector.RIGHT)
    _assert_close(Vector.from_angle(PI / 2.0), Vector.UP)
    _assert_close(Vector.from_angle(-PI / 2.0), Vector.DOWN)


def test_from_angle_takes_a_length() raises -> None:
    _assert_close(Vector.from_angle(PI, 3.0), Vector(-3.0, 0.0))


def test_angle_reads_the_heading_back() raises -> None:
    assert_almost_equal(Vector.UP.angle(), PI / 2.0)
    assert_almost_equal(Vector.from_angle(2.5, 4.0).angle(), 2.5)
    assert_equal(Vector.ZERO.angle(), 0.0)


def test_angle_of_a_negative_zero_vector_is_zero() raises -> None:
    assert_equal((-Vector.ZERO).angle(), 0.0)
    assert_equal(Vector(-0.0, 0.0).angle(), 0.0)
    assert_equal(Vector(0.0, -0.0).angle(), 0.0)
    assert_equal((-Vector32.ZERO).angle(), 0.0)


def test_rotate_turns_counter_clockwise() raises -> None:
    _assert_close(Vector(2.0, 0.0).rotate(PI / 2.0), Vector(0.0, 2.0))
    _assert_close(Vector.UP.rotate(-PI / 2.0), Vector.RIGHT)


def test_rotate_keeps_the_length() raises -> None:
    var v = Vector(3.0, 4.0).rotate(1.234)
    assert_almost_equal(v.magnitude(), 5.0)


def test_rotate_leaves_self_alone() raises -> None:
    var v = Vector(3.0, 4.0)
    _ = v.rotate(1.0)
    assert_equal(v, Vector(3.0, 4.0))


def test_with_magnitude_keeps_the_direction() raises -> None:
    _assert_close(Vector(3.0, 4.0).with_magnitude(10.0), Vector(6.0, 8.0))


def test_with_magnitude_of_the_zero_vector_is_zero() raises -> None:
    assert_equal(Vector.ZERO.with_magnitude(2.0), Vector.ZERO)
    assert_equal(Vector32.ZERO.with_magnitude(2), Vector32.ZERO)


def test_limit_shortens_only_a_longer_vector() raises -> None:
    _assert_close(Vector(3.0, 4.0).limit(2.5), Vector(1.5, 2.0))
    assert_equal(Vector(3.0, 4.0).limit(5.0), Vector(3.0, 4.0))
    assert_equal(Vector(3.0, 4.0).limit(10.0), Vector(3.0, 4.0))
    assert_equal(Vector.ZERO.limit(1.0), Vector.ZERO)
    assert_equal(Vector(3.0, 4.0).limit(0), Vector.ZERO)


def test_move_towards_stops_at_the_target() raises -> None:
    var a = Vector(1, 1)
    var b = Vector(7, 9)  # 10 away
    _assert_close(a.move_towards(b, 5), Vector(4, 5))
    assert_equal(a.move_towards(b, 10), b)
    assert_equal(a.move_towards(b, 1000), b)
    assert_equal(a.move_towards(b, 0), a)
    assert_equal(a.move_towards(a, 0), a)
    assert_equal(Vector32(0, 0).move_towards(Vector32(3, 4), 10).y, 4)


def test_reflect_bounces_off_a_surface() raises -> None:
    # Falling to the right onto a floor: it goes on to the right, and up.
    assert_equal(Vector(3, -4).reflect(Vector.UP), Vector(3, 4))
    # The normal's side and magnitude make no difference.
    assert_equal(Vector(3, -4).reflect(Vector.DOWN), Vector(3, 4))
    assert_equal(Vector(3, -4).reflect(Vector(0, 25)), Vector(3, 4))
    # Off a wall leaning at 45 degrees, right turns to up.
    _assert_close(Vector.RIGHT.reflect(Vector(-1, 1)), Vector.UP)
    # Along the surface, nothing changes; nor does no surface.
    assert_equal(Vector(3, 0).reflect(Vector.UP), Vector(3, 0))
    assert_equal(Vector(3, -4).reflect(Vector.ZERO), Vector(3, -4))
    assert_equal(Vector32(3, -4).reflect(Vector32.UP), Vector32(3, 4))


def test_vector32_calculates_in_float32() raises -> None:
    var wave = Float32(0.5)
    # Each only compiles if the result is a Float32.
    var magnitude: Float32 = Vector32(3, 4).magnitude()
    var angle: Float32 = Vector32(0, wave).angle()
    assert_equal(magnitude, 5)
    assert_almost_equal(angle, Float32(PI / 2))
    assert_equal(2 * Vector32(wave, 1) * wave, Vector32(0.5, 1))
    assert_equal(Vector32(3, 4).limit(1).magnitude(), 1)
    var turned = Vector32.RIGHT.rotate(PI / 2)
    assert_almost_equal(turned.x, 0, atol=1e-6)
    assert_almost_equal(turned.y, 1)


def test_a_vector_converts_between_precisions() raises -> None:
    assert_equal(Vector32(Vector(0.1, 2)).x, Float32(0.1))
    assert_equal(Vector(Vector32(1.5, 2)), Vector(1.5, 2))
    assert_equal(String(Vector32(1, 2)), "Vector32(1.0, 2.0)")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
