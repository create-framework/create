"""Scalar helpers for animation and ranges.

Reached through `from create import *`, or by name from `create.math`.
"""

from ._not_on_gpu import refuse_float64_on_gpu
from .number import Number, Number32, NumberOf
from .functions import _clamped
from std.math import floor
from .constants import PI


def lerp(a: Number, b: Number, t: Number) -> Float64:
    """Blend from `a` to `b`, `t` running 0 to 1. Not clamped: `t` outside that
    range extrapolates past either end."""
    refuse_float64_on_gpu["lerp"]()
    var start = Float64(a)
    return start + (Float64(b) - start) * Float64(t)


def lerp[
    _float32: Bool = True
](a: Number32, b: Number32, t: Number32) -> Float32:
    """`lerp`, calculated in `Float32`."""
    var start = a._value
    return start + (b._value - start) * t._value


def map(
    value: Number,
    in_low: Number,
    in_high: Number,
    out_low: Number,
    out_high: Number,
) -> Float64:
    """Re-scale `value` from one range onto another: a slider position to a
    world coordinate, say. Linear and unclamped."""
    refuse_float64_on_gpu["map"]()
    return _map(value, in_low, in_high, out_low, out_high)


def map[
    _float32: Bool = True
](
    value: Number32,
    in_low: Number32,
    in_high: Number32,
    out_low: Number32,
    out_high: Number32,
) -> Float32:
    """`map`, calculated in `Float32`."""
    return _map(value, in_low, in_high, out_low, out_high)


def _map[
    dtype: DType, //
](
    value: NumberOf[dtype],
    in_low: NumberOf[dtype],
    in_high: NumberOf[dtype],
    out_low: NumberOf[dtype],
    out_high: NumberOf[dtype],
) -> Scalar[dtype]:
    var low = in_low._value
    var start = out_low._value
    return start + (value._value - low) / (in_high._value - low) * (
        out_high._value - start
    )


def inverse_lerp(value: Number, low: Number, high: Number) -> Float64:
    """Where `value` sits in `[low, high]` as a 0-to-1 fraction. The inverse of
    `lerp`, and `map` with a 0..1 output range."""
    refuse_float64_on_gpu["inverse_lerp"]()
    var start = Float64(low)
    return (Float64(value) - start) / (Float64(high) - start)


def inverse_lerp[
    _float32: Bool = True
](value: Number32, low: Number32, high: Number32) -> Float32:
    """`inverse_lerp`, calculated in `Float32`."""
    var start = low._value
    return (value._value - start) / (high._value - start)


def smoothstep(value: Number, low: Number, high: Number) -> Float64:
    """Like `inverse_lerp`, but clamped to 0..1 and eased at both ends: the usual
    choice for a transition that should not start or stop abruptly. With `low`
    and `high` the same it steps from 0 to 1 there. NaN gives NaN."""
    refuse_float64_on_gpu["smoothstep"]()
    return _smoothstep(value, low, high)


def smoothstep[
    _float32: Bool = True
](value: Number32, low: Number32, high: Number32) -> Float32:
    """`smoothstep`, calculated in `Float32`."""
    return _smoothstep(value, low, high)


def _smoothstep[
    dtype: DType, //
](
    value: NumberOf[dtype], low: NumberOf[dtype], high: NumberOf[dtype]
) -> Scalar[dtype]:
    var x = value._value
    var start = low._value
    # Ends in the same place make a step, which has reached 1 there.
    # Dividing gives NaN there, and infinity to either side.
    if x == start and high._value == start:
        return 1.0
    var t = _clamped((x - start) / (high._value - start), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def sign(x: Number) -> Float64:
    """-1.0, 0.0, or 1.0 by the sign of `x`. Zero is its own case, not positive.
    """
    refuse_float64_on_gpu["sign"]()
    return _sign(x)


def sign[_float32: Bool = True](x: Number32) -> Float32:
    """`sign`, calculated in `Float32`."""
    return _sign(x)


def _sign[dtype: DType, //](x: NumberOf[dtype]) -> Scalar[dtype]:
    var number = x._value
    if number > 0.0:
        return 1.0
    if number < 0.0:
        return -1.0
    return 0.0


def fractional_part(x: Number) -> Float64:
    """The part after the decimal point, always positive: `fractional_part(-0.25)` is
    0.75, since it floors rather than truncating."""
    refuse_float64_on_gpu["fractional_part"]()
    return _fractional_part(x)


def fractional_part[_float32: Bool = True](x: Number32) -> Float32:
    """`fractional_part`, calculated in `Float32`."""
    return _fractional_part(x)


def _fractional_part[dtype: DType, //](x: NumberOf[dtype]) -> Scalar[dtype]:
    var number = x._value
    var part = number - floor(number)
    # Just below a whole number, the part rounds up to 1.
    return 0.0 if part == 1.0 else part


def wrap(value: Number, period: Number) -> Float64:
    """`value` wrapped into `[0, period)`. Floored, so a negative `value`
    wraps forward instead of staying negative: what an angle or a scrolling
    offset wants."""
    refuse_float64_on_gpu["wrap"]()
    return _wrap(value, period)


def wrap[_float32: Bool = True](value: Number32, period: Number32) -> Float32:
    """`wrap`, calculated in `Float32`."""
    return _wrap(value, period)


def _wrap[
    dtype: DType, //
](value: NumberOf[dtype], period: NumberOf[dtype]) -> Scalar[dtype]:
    var number = value._value
    var length = period._value
    var wrapped = number - floor(number / length) * length
    # Rounding can take a value beside a multiple of the period out of the
    # range at either end. A period of 0 still gives nan.
    var part = wrapped / length
    return 0.0 if part < 0.0 or part >= 1.0 else wrapped


def degrees(radians: Number) -> Float64:
    """`radians` in degrees. Rotations take radians, so this is for display."""
    refuse_float64_on_gpu["degrees"]()
    return Float64(radians) * (180.0 / PI)


def degrees[_float32: Bool = True](radians: Number32) -> Float32:
    """`degrees`, calculated in `Float32`."""
    return radians._value * (180.0 / PI)


def radians(degrees: Number) -> Float64:
    """`degrees` in radians, for feeding `rotate` an angle written in degrees.
    """
    refuse_float64_on_gpu["radians"]()
    return Float64(degrees) * (PI / 180.0)


def radians[_float32: Bool = True](degrees: Number32) -> Float32:
    """`radians`, calculated in `Float32`."""
    return degrees._value * (PI / 180.0)
