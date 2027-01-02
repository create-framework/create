"""The common maths functions: trigonometry, roots, logarithms, rounding,
clamping, and checks that a calculation gave a usable number.

Each takes any number, an `Int` as well as a `Float64`, and gives back a
`Float64`, as the rest of Create does; the checks give back a `Bool`. Given a
`Float32`, each calculates in `Float32` and gives one back. That overload has
a parameter nothing uses, since Mojo prefers one without parameters when a
call fits both: `sin(1)` fits both, and gives a `Float64`.
Reached through `from create import *`, or by name from `create.math`.
"""

import std.math
from std.sys import llvm_intrinsic
from std.sys.info import is_gpu

from ._not_on_gpu import refuse_float64_on_gpu
from .number import Number, Number32, NumberOf


def sin(angle: Number) -> Float64:
    """The sine of `angle`, in radians: the height of the point at that angle
    on a circle of radius 1, from -1 to 1."""
    refuse_float64_on_gpu["sin"]()
    return std.math.sin(Float64(angle))


def sin[_float32: Bool = True](angle: Number32) -> Float32:
    """`sin`, calculated in `Float32`."""
    return std.math.sin(angle._value)


def cos(angle: Number) -> Float64:
    """The cosine of `angle`, in radians: how far across the point at that
    angle on a circle of radius 1 is, from -1 to 1."""
    refuse_float64_on_gpu["cos"]()
    return std.math.cos(Float64(angle))


def cos[_float32: Bool = True](angle: Number32) -> Float32:
    """`cos`, calculated in `Float32`."""
    return std.math.cos(angle._value)


def tan(angle: Number) -> Float64:
    """The tangent of `angle`, in radians: its sine divided by its cosine,
    the slope of a line at that angle."""
    refuse_float64_on_gpu["tan"]()
    return std.math.tan(Float64(angle))


def tan[_float32: Bool = True](angle: Number32) -> Float32:
    """`tan`, calculated in `Float32`."""
    return std.math.tan(angle._value)


def asin(x: Number) -> Float64:
    """The angle, in radians, whose sine is `x`: the inverse of `sin`, from
    `-PI / 2` to `PI / 2`. NaN for `x` outside -1 to 1."""
    refuse_float64_on_gpu["asin"]()
    return std.math.asin(Float64(x))


def asin[_float32: Bool = True](x: Number32) -> Float32:
    """`asin`, calculated in `Float32`."""
    return std.math.asin(x._value)


def acos(x: Number) -> Float64:
    """The angle, in radians, whose cosine is `x`: the inverse of `cos`, from
    0 to `PI`. NaN for `x` outside -1 to 1."""
    refuse_float64_on_gpu["acos"]()
    return std.math.acos(Float64(x))


def acos[_float32: Bool = True](x: Number32) -> Float32:
    """`acos`, calculated in `Float32`."""
    return std.math.acos(x._value)


def atan2(y: Number, x: Number) -> Float64:
    """The angle, in radians, of the direction `x` across and `y` up, from
    `-PI` to `PI`, counter-clockwise from +x, and 0 when both are 0. `y` comes
    first. For a direction you have as a `Vector`, `vector.angle()` gives the
    same; from one `Point` to another, `point.angle_to(other)`."""
    refuse_float64_on_gpu["atan2"]()
    return _atan2(Float64(y), Float64(x))


def atan2[_float32: Bool = True](y: Number32, x: Number32) -> Float32:
    """`atan2`, calculated in `Float32`."""
    return _atan2(y._value, x._value)


def _atan2[
    dtype: DType, //
](y: Scalar[dtype], x: Scalar[dtype]) -> Scalar[dtype]:
    """`atan2`, in the precision it is given."""
    comptime assert dtype.is_floating_point(), "an angle is a float"
    # `std.math.atan2` tells -0.0 from 0.0, and gives PI or -PI when both are
    # 0 and `x` is -0.0, such as for `-Vector.ZERO`.
    if y == 0 and x == 0:
        return 0
    return std.math.atan2(y, x)


def sqrt(x: Number) -> Float64:
    """The square root of `x`: the number that gives `x` when multiplied by
    itself, so `sqrt(9)` is 3. NaN for a negative `x`."""
    refuse_float64_on_gpu["sqrt"]()
    return std.math.sqrt(Float64(x))


def sqrt[_float32: Bool = True](x: Number32) -> Float32:
    """`sqrt`, calculated in `Float32`."""
    return std.math.sqrt(x._value)


def exp(x: Number) -> Float64:
    """*e* (about 2.718) to the power of `x`: the curve of growth or decay,
    such as a value that halves at a steady rate."""
    refuse_float64_on_gpu["exp"]()
    # The maths library's, since `std.math.exp` is only right to about 10
    # digits in `Float64`.
    return llvm_intrinsic["llvm.exp", Float64](Float64(x))


def exp[_float32: Bool = True](x: Number32) -> Float32:
    """`exp`, calculated in `Float32`."""
    return std.math.exp(x._value)


def log(x: Number) -> Float64:
    """The natural logarithm of `x`, in base *e*: the power *e* must be raised
    to to give `x`, the inverse of `exp`. NaN for a negative `x`, and minus
    infinity for 0."""
    refuse_float64_on_gpu["log"]()
    return std.math.log(Float64(x))


def log[_float32: Bool = True](x: Number32) -> Float32:
    """`log`, calculated in `Float32`."""
    return std.math.log(x._value)


def log(x: Number, *, base: Number) -> Float64:
    """The logarithm of `x` in `base`: the power `base` must be raised to to
    give `x`, so `log(1000, base=10)` is 3 and `log(8, base=2)` is 3. Exact
    when `x` is a whole power of `base`, so `Int(log(243, base=3))` is 5,
    not 4. A base below 1, such as 0.5, works; a base of 0 or less, or of
    exactly 1, has no logarithm and gives NaN."""
    refuse_float64_on_gpu["log"]()
    return _log(x, base)


def log[_float32: Bool = True](x: Number32, *, base: Number32) -> Float32:
    """`log` in `base`, calculated in `Float32`."""
    return _log(x, base)


def _log[
    dtype: DType, //
](x: NumberOf[dtype], base: NumberOf[dtype]) -> Scalar[dtype]:
    comptime assert dtype.is_floating_point(), "a logarithm is a float"
    var number = x._value
    var base_number = base._value
    if base_number <= 0 or base_number == 1:
        return std.math.nan[dtype]()
    # NVIDIA's cards have no `llvm.log2`, so on a card base 2 is divided out
    # below, like any other base.
    comptime if not is_gpu():
        if base_number == 2:
            # The maths library's, since `std.math.log2` is only right to about
            # 10 digits in `Float64`.
            return llvm_intrinsic["llvm.log2", Scalar[dtype]](number)
    if base_number == 10:
        return std.math.log10(number)
    var power = std.math.log(number) / std.math.log(base_number)
    # Dividing two logarithms can land just beside a whole number, such as
    # 4.999999999999999 for 243 in base 3; take the whole number when it
    # gives `x` back exactly.
    var whole = std.math.round(power)
    if base_number**whole == number:
        return whole
    return power


def floor(x: Number) -> Float64:
    """`x` rounded down to a whole number: `floor(2.7)` is 2, and
    `floor(-0.5)` is -1. Gives a `Float64`, so `floor(x / size) * size` snaps
    to a grid; `Int(floor(x))` gives an index."""
    refuse_float64_on_gpu["floor"]()
    return std.math.floor(Float64(x))


def floor[_float32: Bool = True](x: Number32) -> Float32:
    """`floor`, calculated in `Float32`."""
    return std.math.floor(x._value)


def ceiling(x: Number) -> Float64:
    """`x` rounded up to a whole number: `ceiling(1.2)` is 2, and
    `ceiling(-1.2)` is -1. Other languages call it `ceil`. Gives a
    `Float64`, as `floor` does."""
    refuse_float64_on_gpu["ceiling"]()
    return std.math.ceil(Float64(x))


def ceiling[_float32: Bool = True](x: Number32) -> Float32:
    """`ceiling`, calculated in `Float32`."""
    return std.math.ceil(x._value)


def clamp(value: Number, low: Number, high: Number) -> Float64:
    """`value` kept within `low` to `high`: `low` when it is below, `high` when
    it is above, and `value` itself in between. Gives a `Float64`, even for
    `Int`s, so `Int(clamp(index, 0, len(items) - 1))` gives an index. A `value`
    of NaN gives NaN, which is no index. With `low` above `high`, there is
    nothing between them, and it gives `low`."""
    refuse_float64_on_gpu["clamp"]()
    return _clamped(Float64(value), Float64(low), Float64(high))


def clamp[
    _float32: Bool = True
](value: Number32, low: Number32, high: Number32) -> Float32:
    """`clamp`, calculated in `Float32`."""
    return _clamped(value._value, low._value, high._value)


@always_inline
def _clamped[
    dtype: DType
](value: Scalar[dtype], low: Scalar[dtype], high: Scalar[dtype]) -> Scalar[
    dtype
]:
    """`clamp` of any float. Mojo's own gives `high` for NaN; here both
    comparisons are false for it, so it comes through."""
    var kept = high if value > high else value
    return low if kept < low else kept


def is_nan(x: Number) -> Bool:
    """Whether `x` is NaN, "not a number": what a calculation with no answer
    gives, such as zero divided by zero or `sqrt(-1)`. NaN is not equal even to
    itself, so comparing with `==` can't find it."""
    refuse_float64_on_gpu["is_nan"]()
    return std.math.isnan(Float64(x))


def is_nan[_float32: Bool = True](x: Number32) -> Bool:
    """`is_nan` for a `Float32`."""
    return std.math.isnan(x._value)


def is_infinite(x: Number) -> Bool:
    """Whether `x` is infinity or minus infinity, such as a number other than
    zero divided by zero gives."""
    refuse_float64_on_gpu["is_infinite"]()
    return std.math.isinf(Float64(x))


def is_infinite[_float32: Bool = True](x: Number32) -> Bool:
    """`is_infinite` for a `Float32`."""
    return std.math.isinf(x._value)


def is_finite(x: Number) -> Bool:
    """Whether `x` is an ordinary number: neither NaN nor infinite. The check
    to make before using a result that may have divided by zero."""
    refuse_float64_on_gpu["is_finite"]()
    return std.math.isfinite(Float64(x))


def is_finite[_float32: Bool = True](x: Number32) -> Bool:
    """`is_finite` for a `Float32`."""
    return std.math.isfinite(x._value)
