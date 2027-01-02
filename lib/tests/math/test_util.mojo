from std.testing import (
    TestSuite,
    assert_equal,
    assert_almost_equal,
    assert_true,
)
from create.math.util import (
    lerp,
    map,
    inverse_lerp,
    smoothstep,
    move_towards,
    angle_difference,
    sign,
    fractional_part,
    wrap,
    degrees,
    radians,
)
from std.math import isnan, isinf
from create.math import PI, TAU


def test_lerp_start() raises -> None:
    assert_equal(lerp(0.0, 10.0, 0.0), 0.0)


def test_lerp_end() raises -> None:
    assert_equal(lerp(0.0, 10.0, 1.0), 10.0)


def test_lerp_midpoint() raises -> None:
    assert_equal(lerp(0.0, 10.0, 0.5), 5.0)


def test_lerp_negative_range() raises -> None:
    assert_equal(lerp(-10.0, 10.0, 0.5), 0.0)


def test_lerp_extrapolates() raises -> None:
    assert_equal(lerp(0.0, 10.0, 2.0), 20.0)


def test_map_low() raises -> None:
    assert_equal(map(0.0, 0.0, 10.0, 0.0, 100.0), 0.0)


def test_map_high() raises -> None:
    assert_equal(map(10.0, 0.0, 10.0, 0.0, 100.0), 100.0)


def test_map_midpoint() raises -> None:
    assert_equal(map(5.0, 0.0, 10.0, 0.0, 100.0), 50.0)


def test_map_different_ranges() raises -> None:
    assert_equal(map(1.0, 0.0, 4.0, 0.0, 1.0), 0.25)


def test_map_inverted_output() raises -> None:
    assert_equal(map(0.0, 0.0, 1.0, 1.0, 0.0), 1.0)
    assert_equal(map(1.0, 0.0, 1.0, 1.0, 0.0), 0.0)


def test_inverse_lerp_low() raises -> None:
    assert_equal(inverse_lerp(0.0, 0.0, 10.0), 0.0)


def test_inverse_lerp_high() raises -> None:
    assert_equal(inverse_lerp(10.0, 0.0, 10.0), 1.0)


def test_inverse_lerp_mid() raises -> None:
    assert_equal(inverse_lerp(5.0, 0.0, 10.0), 0.5)


def test_smoothstep_below_low() raises -> None:
    assert_equal(smoothstep(-1.0, 0.0, 1.0), 0.0)


def test_smoothstep_above_high() raises -> None:
    assert_equal(smoothstep(2.0, 0.0, 1.0), 1.0)


def test_smoothstep_at_its_ends() raises -> None:
    assert_equal(smoothstep(0.0, 0.0, 1.0), 0.0)
    assert_equal(smoothstep(1.0, 0.0, 1.0), 1.0)


def test_smoothstep_midpoint() raises -> None:
    assert_equal(smoothstep(0.5, 0.0, 1.0), 0.5)


def test_smoothstep_is_smooth() raises -> None:
    # smoothstep should be monotonically increasing
    var prev = smoothstep(0.0, 0.0, 1.0)
    for i in range(1, 11):
        var cur = smoothstep(Float64(i) / 10.0, 0.0, 1.0)
        assert_true(cur >= prev)
        prev = cur


def test_sign_positive() raises -> None:
    assert_equal(sign(5.0), 1.0)
    assert_equal(sign(0.001), 1.0)


def test_sign_negative() raises -> None:
    assert_equal(sign(-3.0), -1.0)


def test_sign_zero() raises -> None:
    assert_equal(sign(0.0), 0.0)


def test_fractional_part_positive() raises -> None:
    assert_almost_equal(fractional_part(3.75), 0.75, atol=1e-12)
    assert_almost_equal(fractional_part(1.0), 0.0, atol=1e-12)


def test_fractional_part_negative() raises -> None:
    # fractional_part(-0.25) = -0.25 - floor(-0.25) = -0.25 - (-1) = 0.75
    assert_almost_equal(fractional_part(-0.25), 0.75, atol=1e-12)


def test_wrap_basic() raises -> None:
    assert_almost_equal(wrap(7.0, 3.0), 1.0, atol=1e-12)
    assert_almost_equal(wrap(6.0, 3.0), 0.0, atol=1e-12)


def test_degrees_from_radians() raises -> None:
    assert_almost_equal(degrees(PI), 180.0, atol=1e-9)
    assert_almost_equal(degrees(0.0), 0.0, atol=1e-12)


def test_radians_from_degrees() raises -> None:
    assert_almost_equal(radians(180.0), PI, atol=1e-12)
    assert_almost_equal(radians(0.0), 0.0, atol=1e-12)


def test_degrees_radians_roundtrip() raises -> None:
    assert_almost_equal(degrees(radians(90.0)), 90.0, atol=1e-9)
    assert_almost_equal(radians(degrees(1.0)), 1.0, atol=1e-9)


def test_wrap_negative_numerator() raises -> None:
    # floor(-1/3) = -1, so -1 - (-1)*3 = 2
    assert_almost_equal(wrap(-1.0, 3.0), 2.0, atol=1e-12)


def test_wrap_negative_large() raises -> None:
    # floor(-7/3) = -3, so -7 - (-3)*3 = 2
    assert_almost_equal(wrap(-7.0, 3.0), 2.0, atol=1e-12)


def test_lerp_out_of_range_extrapolates_below() raises -> None:
    assert_equal(lerp(0.0, 10.0, -1.0), -10.0)


def test_map_extrapolates_outside_input() raises -> None:
    # value outside [in_low, in_high] extrapolates linearly
    assert_almost_equal(map(15.0, 0.0, 10.0, 0.0, 100.0), 150.0, atol=1e-9)


def test_inverse_lerp_outside_range() raises -> None:
    assert_almost_equal(inverse_lerp(-5.0, 0.0, 10.0), -0.5, atol=1e-12)
    assert_almost_equal(inverse_lerp(15.0, 0.0, 10.0), 1.5, atol=1e-12)


def test_fractional_part_at_integer() raises -> None:
    assert_almost_equal(fractional_part(5.0), 0.0, atol=1e-12)
    assert_almost_equal(fractional_part(0.0), 0.0, atol=1e-12)


def test_degrees_quarter_turn() raises -> None:
    assert_almost_equal(degrees(PI / 2.0), 90.0, atol=1e-9)


def test_radians_quarter_turn() raises -> None:
    assert_almost_equal(radians(90.0), PI / 2.0, atol=1e-12)


# Degenerate-input contract: in_low == in_high divides by zero. At the pinned
# value that's 0/0 = nan; anywhere else it's a nonzero numerator over zero,
# which is +/-inf.
def test_map_degenerate_equal_input_range_at_value() raises -> None:
    assert_true(isnan(map(5.0, 5.0, 5.0, 0.0, 100.0)))


def test_map_degenerate_equal_input_range_away_from_value() raises -> None:
    assert_true(isinf(map(6.0, 5.0, 5.0, 0.0, 100.0)))


def test_inverse_lerp_degenerate_equal_range_at_value() raises -> None:
    assert_true(isnan(inverse_lerp(5.0, 5.0, 5.0)))


def test_inverse_lerp_degenerate_equal_range_away_from_value() raises -> None:
    assert_true(isinf(inverse_lerp(6.0, 5.0, 5.0)))


def test_smoothstep_degenerate_equal_ends() raises -> None:
    # A step, which has reached 1 at the ends themselves.
    assert_equal(smoothstep(3.0, 3.0, 3.0), 1.0)
    assert_equal(smoothstep(5.0, 3.0, 3.0), 1.0)
    assert_equal(smoothstep(1.0, 3.0, 3.0), 0.0)
    assert_equal(smoothstep(3, Float32(3), 3), 1.0)


def test_smoothstep_passes_nan_through() raises -> None:
    var zero: Float64 = 0
    var nan = zero / zero
    assert_true(isnan(smoothstep(nan, 0, 1)))
    assert_true(isnan(smoothstep(0.5, nan, 1)))
    assert_true(isnan(smoothstep(0.5, 0, nan)))
    assert_true(isnan(smoothstep(nan, 3, 3)))
    assert_true(isnan(smoothstep(Float32(nan), Float32(0), 1)))


def test_wrap_by_zero() raises -> None:
    assert_true(isnan(wrap(5.0, 0.0)))
    assert_true(isnan(wrap(0.0, 0.0)))
    assert_true(isnan(wrap(-5.0, 0.0)))


def test_wrap_by_a_negative_period_is_nan() raises -> None:
    assert_true(isnan(wrap(5.0, -3.0)))
    assert_true(isnan(wrap(-1.0, -3.0)))
    assert_true(isnan(wrap(Float32(5), -3)))


def test_wrap_stays_below_the_period() raises -> None:
    assert_equal(wrap(Float32(-1e-9), 1), 0)
    assert_equal(wrap(-1e-20, 1.0), 0.0)
    for i in range(1, 20000):
        var period = Float32(0.1)
        var wrapped = wrap(Float32(i) * period, period)
        assert_true(
            wrapped >= 0 and wrapped < period, String(i, " gives ", wrapped)
        )


def test_fractional_part_stays_below_one() raises -> None:
    assert_equal(fractional_part(Float32(-1e-9)), 0)
    assert_equal(fractional_part(-1e-20), 0.0)


def test_sign_negative_zero() raises -> None:
    assert_equal(sign(-0.0), 0.0)


def test_move_towards_stops_at_the_target() raises -> None:
    assert_equal(move_towards(0, 10, 3), 3.0)
    assert_equal(move_towards(10, 0, 3), 7.0)
    assert_equal(move_towards(9, 10, 3), 10.0)
    assert_equal(move_towards(1, 0, 3), 0.0)
    assert_equal(move_towards(5, 5, 0), 5.0)
    assert_equal(move_towards(Float32(0), 1, 0.25), 0.25)


def test_move_towards_passes_nan_through() raises -> None:
    var zero: Float64 = 0
    var nan = zero / zero
    assert_true(isnan(move_towards(nan, 1, 2)))
    assert_true(isnan(move_towards(0, nan, 2)))
    assert_true(isnan(move_towards(0, 1, nan)))


def test_angle_difference_goes_the_short_way() raises -> None:
    assert_almost_equal(angle_difference(0, PI / 2), PI / 2, atol=1e-12)
    assert_almost_equal(angle_difference(PI / 2, 0), -PI / 2, atol=1e-12)
    # Across the half turn, where subtracting gives nearly a whole turn.
    assert_almost_equal(angle_difference(PI - 0.1, -PI + 0.1), 0.2, atol=1e-12)
    assert_almost_equal(angle_difference(-PI + 0.1, PI - 0.1), -0.2, atol=1e-12)
    # Whole turns make no difference.
    assert_almost_equal(angle_difference(5 * TAU, 1 - TAU), 1, atol=1e-12)
    assert_equal(abs(angle_difference(0, PI)), PI)
    assert_equal(angle_difference(0, 1e-20), 1e-20)
    assert_almost_equal(
        angle_difference(Float32(3), -3), Float32(TAU) - 6, atol=1e-6
    )


def _bits(x: Float64) -> Int:
    return 64


def _bits(x: Float32) -> Int:
    return 32


def test_a_float32_gives_a_float32() raises -> None:
    var x = Float32(0.25)
    assert_equal(_bits(lerp(0, 10, x)), 32)
    assert_equal(_bits(map(x, 0, 1, 0, 10)), 32)
    assert_equal(_bits(inverse_lerp(x, 0, 1)), 32)
    assert_equal(_bits(smoothstep(x, 0, 1)), 32)
    assert_equal(_bits(move_towards(x, 1, 2)), 32)
    assert_equal(_bits(angle_difference(x, 1)), 32)
    assert_equal(_bits(sign(x)), 32)
    assert_equal(_bits(fractional_part(x)), 32)
    assert_equal(_bits(wrap(x, 1)), 32)
    assert_equal(_bits(degrees(x)), 32)
    assert_equal(_bits(radians(x)), 32)
    assert_equal(lerp(0, 10, x), 2.5)
    assert_equal(map(x, 0, 1, 0, 8), 2)
    assert_equal(smoothstep(x, 0, 1), 0.15625)
    assert_equal(wrap(-x, 1), 0.75)


def test_other_numbers_give_a_float64() raises -> None:
    var count = 3
    assert_equal(_bits(lerp(0, 10, 0.5)), 64)
    assert_equal(_bits(map(count, 0, 10, 0, 1)), 64)
    assert_equal(_bits(smoothstep(0.5, 0, 1)), 64)
    assert_equal(_bits(sign(-2)), 64)
    assert_equal(_bits(wrap(count, 2)), 64)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
