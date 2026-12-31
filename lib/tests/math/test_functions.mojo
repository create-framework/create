from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from create.math import (
    PI,
    acos,
    asin,
    atan2,
    ceiling,
    clamp,
    cos,
    exp,
    floor,
    is_finite,
    is_infinite,
    is_nan,
    log,
    sin,
    sqrt,
    tan,
)


def test_trigonometry_at_known_angles() raises -> None:
    assert_equal(sin(0), 0.0)
    assert_equal(cos(0), 1.0)
    assert_equal(tan(0), 0.0)
    assert_almost_equal(sin(PI / 2), 1.0)
    assert_almost_equal(cos(PI), -1.0)
    assert_almost_equal(tan(PI / 4), 1.0)


def test_inverse_trigonometry() raises -> None:
    assert_almost_equal(asin(1), PI / 2)
    assert_almost_equal(acos(-1), PI)
    assert_equal(acos(1), 0.0)


def test_inverse_trigonometry_outside_its_range_is_nan() raises -> None:
    var above = asin(2)
    var below = acos(-2)
    assert_true(is_nan(above))
    assert_true(is_nan(below))


def test_atan2_takes_y_first() raises -> None:
    assert_equal(atan2(0, 1), 0.0)
    assert_almost_equal(atan2(1, 0), PI / 2)
    assert_almost_equal(atan2(0, -1), PI)
    assert_almost_equal(atan2(-1, 0), -PI / 2)


def test_atan2_of_no_direction_is_zero() raises -> None:
    assert_equal(atan2(0, 0), 0.0)
    assert_equal(atan2(0.0, -0.0), 0.0)
    assert_equal(atan2(-0.0, -0.0), 0.0)
    assert_equal(atan2(Float32(0.0), Float32(-0.0)), 0.0)


def test_sqrt() raises -> None:
    assert_equal(sqrt(9), 3.0)
    assert_equal(sqrt(0.25), 0.5)


def test_exp_and_log_undo_each_other() raises -> None:
    assert_equal(exp(0), 1.0)
    assert_equal(log(1), 0.0)
    assert_almost_equal(log(exp(2.5)), 2.5)


def test_log_in_base_2_and_10_is_exact() raises -> None:
    assert_equal(log(1000, base=10), 3.0)
    assert_equal(log(8, base=2), 3.0)
    assert_equal(Int(log(1000, base=10)), 3)
    assert_equal(Int(log(8, base=2)), 3)
    assert_equal(Int(log(1_000_000, base=10)), 6)


def test_exp_and_log_in_base_2_are_accurate_to_a_float64() raises -> None:
    # The nearest `Float64` to each answer; a last digit may still differ
    # between platforms' maths libraries.
    assert_almost_equal(exp(1), 2.718281828459045, atol=0, rtol=1e-15)
    assert_almost_equal(exp(2.5), 12.182493960703473, atol=0, rtol=1e-15)
    assert_almost_equal(exp(-700), 9.85967654375977e-305, atol=0, rtol=1e-15)
    assert_almost_equal(
        log(1.5, base=2), 0.5849625007211562, atol=0, rtol=1e-15
    )
    assert_almost_equal(log(10, base=2), 3.321928094887362, atol=0, rtol=1e-15)


def test_exp_and_log_in_base_2_at_the_extremes() raises -> None:
    var infinity = exp(1000)
    assert_true(is_infinite(infinity))
    assert_equal(exp(-1000), 0.0)
    assert_equal(log(infinity, base=2), infinity)
    assert_equal(log(0, base=2), -infinity)
    assert_true(is_nan(log(-1, base=2)))


def test_log_in_any_base() raises -> None:
    assert_almost_equal(log(81, base=3), 4.0)
    assert_almost_equal(log(0.5, base=4), -0.5)
    assert_almost_equal(log(10, base=3), 2.0959032742893844)


def test_log_of_a_whole_power_is_exact_in_any_base() raises -> None:
    assert_equal(log(243, base=3), 5.0)
    assert_equal(Int(log(243, base=3)), 5)
    assert_equal(Int(log(125, base=5)), 3)
    assert_equal(log(0.125, base=0.5), 3.0)


def test_log_in_a_base_with_no_logarithm_is_nan() raises -> None:
    assert_true(is_nan(log(8, base=1)))
    assert_true(is_nan(log(8, base=0)))
    assert_true(is_nan(log(8, base=-2)))


def test_floor_rounds_down() raises -> None:
    assert_equal(floor(2.7), 2.0)
    assert_equal(floor(-0.5), -1.0)
    assert_equal(floor(3), 3.0)


def test_floor_snaps_to_a_grid() raises -> None:
    var size: Float64 = 20
    assert_equal(floor(47.0 / size) * size, 40.0)


def test_ceiling_rounds_up() raises -> None:
    assert_equal(ceiling(1.2), 2.0)
    assert_equal(ceiling(-1.2), -1.0)
    assert_equal(ceiling(3), 3.0)


def test_checks_for_nan_and_infinity() raises -> None:
    # Dividing variables, since two literals divide at compile time, where
    # 1.0 / 0.0 gives NaN rather than infinity.
    var one: Float64 = 1
    var zero: Float64 = 0
    var nan = zero / zero
    var infinity = one / zero
    assert_true(is_nan(nan))
    assert_false(is_nan(infinity))
    assert_true(is_infinite(infinity))
    assert_true(is_infinite(-infinity))
    assert_false(is_infinite(nan))
    assert_false(is_finite(nan))
    assert_false(is_finite(infinity))
    assert_true(is_finite(1))
    assert_true(is_finite(-2.5))


def test_clamp_below_inside_and_above() raises -> None:
    assert_equal(clamp(-5, 0, 10), 0.0)
    assert_equal(clamp(4.5, 0, 10), 4.5)
    assert_equal(clamp(15, 0, 10), 10.0)


def test_clamp_passes_nan_through() raises -> None:
    var zero: Float64 = 0
    assert_true(is_nan(clamp(zero / zero, 0, 1)))
    assert_true(is_nan(clamp(Float32(zero / zero), 0, 1)))
    assert_equal(clamp(1 / zero, 0, 1), 1.0)
    assert_equal(clamp(-1 / zero, 0, 1), 0.0)


def test_clamp_gives_low_when_the_bounds_are_reversed() raises -> None:
    for value in [-5, 5, 15]:
        assert_equal(clamp(value, 10, 0), 10.0)


def test_take_int_variables() raises -> None:
    var i: Int = 4
    var low: Int = 0
    var high: Int = 3
    assert_equal(sin(i), sin(4.0))
    assert_equal(cos(i), cos(4.0))
    assert_equal(tan(i), tan(4.0))
    assert_equal(sqrt(i), 2.0)
    assert_equal(exp(i), exp(4.0))
    assert_equal(log(i), log(4.0))
    var two: Int = 2
    assert_equal(log(i, base=two), 2.0)
    assert_equal(floor(i), 4.0)
    assert_equal(ceiling(i), 4.0)
    assert_false(is_nan(i))
    assert_false(is_infinite(i))
    assert_true(is_finite(i))
    assert_equal(clamp(i, low, high), 3.0)
    var one: Int = 1
    assert_equal(asin(one), asin(1.0))
    assert_equal(atan2(one, low), atan2(1.0, 0.0))
    assert_equal(acos(one), 0.0)


def _bits(x: Float64) -> Int:
    return 64


def _bits(x: Float32) -> Int:
    return 32


def test_a_float32_gives_a_float32() raises -> None:
    var x = Float32(0.5)
    assert_equal(_bits(sin(x)), 32)
    assert_equal(_bits(cos(x)), 32)
    assert_equal(_bits(tan(x)), 32)
    assert_equal(_bits(asin(x)), 32)
    assert_equal(_bits(acos(x)), 32)
    assert_equal(_bits(atan2(1, x)), 32)
    assert_equal(_bits(sqrt(x)), 32)
    assert_equal(_bits(exp(x)), 32)
    assert_equal(_bits(log(x)), 32)
    assert_equal(_bits(log(x, base=2)), 32)
    assert_equal(_bits(floor(x)), 32)
    assert_equal(_bits(ceiling(x)), 32)
    assert_equal(_bits(clamp(x, 0, 1)), 32)
    assert_true(is_finite(x))
    assert_false(is_nan(x) or is_infinite(x))


def test_other_numbers_give_a_float64() raises -> None:
    var count = 3
    assert_equal(_bits(sin(1)), 64)
    assert_equal(_bits(sin(1.5)), 64)
    assert_equal(_bits(sin(count)), 64)
    assert_equal(_bits(sin(UInt8(3))), 64)
    assert_equal(_bits(atan2(1, 2.5)), 64)
    assert_equal(_bits(clamp(count, 0, 10)), 64)
    assert_equal(_bits(log(8, base=2)), 64)


def test_float32_results_match_float64_ones() raises -> None:
    for i in range(-9, 10):
        var x = Float64(i) / 10
        var y = Float32(x)
        assert_almost_equal(Float64(sin(y)), sin(x), atol=1e-6)
        assert_almost_equal(Float64(acos(y)), acos(x), atol=1e-6)
        assert_almost_equal(Float64(exp(y)), exp(x), atol=1e-6)
    assert_equal(log(Float32(8), base=2), 3)
    assert_equal(log(Float32(243), base=3), 5)


def main() raises -> None:
    TestSuite.discover_tests[__functions_in_module()]().run()
