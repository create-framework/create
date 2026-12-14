"""The common maths functions: trigonometry, roots, logarithms, rounding,
clamping, and checks that a calculation gave a usable number.

Each takes any number, an `Int` as well as a `Float64`, and gives back a
`Float64`, as the rest of Create does; the checks give back a `Bool`.
Reached through `from create import *`, or by name from `create.math`.
"""

import std.math

from .number import Number


def sin(angle: Number) -> Float64:
    """The sine of `angle`, in radians: the height of the point at that angle
    on a circle of radius 1, from -1 to 1."""
    return std.math.sin(Float64(angle))


def cos(angle: Number) -> Float64:
    """The cosine of `angle`, in radians: how far across the point at that
    angle on a circle of radius 1 is, from -1 to 1."""
    return std.math.cos(Float64(angle))


def tan(angle: Number) -> Float64:
    """The tangent of `angle`, in radians: its sine divided by its cosine,
    the slope of a line at that angle."""
    return std.math.tan(Float64(angle))


def asin(x: Number) -> Float64:
    """The angle, in radians, whose sine is `x`: the inverse of `sin`, from
    `-PI / 2` to `PI / 2`. NaN for `x` outside -1 to 1."""
    return std.math.asin(Float64(x))


def acos(x: Number) -> Float64:
    """The angle, in radians, whose cosine is `x`: the inverse of `cos`, from
    0 to `PI`. NaN for `x` outside -1 to 1."""
    return std.math.acos(Float64(x))


def atan2(y: Number, x: Number) -> Float64:
    """The angle, in radians, of the direction `x` across and `y` up, from
    `-PI` to `PI`, counter-clockwise from +x. `y` comes first. For a
    direction you have as a `Vector`, `vector.angle()` gives the same; from
    one `Point` to another, `point.angle_to(other)`."""
    return std.math.atan2(Float64(y), Float64(x))


def sqrt(x: Number) -> Float64:
    """The square root of `x`: the number that gives `x` when multiplied by
    itself, so `sqrt(9)` is 3. NaN for a negative `x`."""
    return std.math.sqrt(Float64(x))


def exp(x: Number) -> Float64:
    """*e* (about 2.718) to the power of `x`: the curve of growth or decay,
    such as a value that halves at a steady rate."""
    return std.math.exp(Float64(x))


def log(x: Number) -> Float64:
    """The natural logarithm of `x`, in base *e*: the power *e* must be raised
    to to give `x`, the inverse of `exp`. NaN for a negative `x`, and minus
    infinity for 0."""
    return std.math.log(Float64(x))


def log(x: Number, *, base: Number) -> Float64:
    """The logarithm of `x` in `base`: the power `base` must be raised to to
    give `x`, so `log(1000, base=10)` is 3 and `log(8, base=2)` is 3. Exact
    when `x` is a whole power of `base`, so `Int(log(243, base=3))` is 5,
    not 4. A base below 1, such as 0.5, works; a base of 0 or less, or of
    exactly 1, has no logarithm and gives NaN."""
    var number = Float64(x)
    var base_number = Float64(base)
    if base_number <= 0 or base_number == 1:
        return std.math.nan[DType.float64]()
    if base_number == 2:
        return std.math.log2(number)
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
    return std.math.floor(Float64(x))


def ceiling(x: Number) -> Float64:
    """`x` rounded up to a whole number: `ceiling(1.2)` is 2, and
    `ceiling(-1.2)` is -1. Other languages call it `ceil`. Gives a
    `Float64`, as `floor` does."""
    return std.math.ceil(Float64(x))


def clamp(value: Number, low: Number, high: Number) -> Float64:
    """`value` kept within `low` to `high`: `low` when it is below, `high` when
    it is above, and `value` itself in between. Gives a `Float64`, even for
    `Int`s, so `Int(clamp(index, 0, len(items) - 1))` gives an index."""
    return std.math.clamp(Float64(value), Float64(low), Float64(high))


def is_nan(x: Number) -> Bool:
    """Whether `x` is NaN, "not a number": what a calculation with no answer
    gives, such as zero divided by zero or `sqrt(-1)`. NaN is not equal even to
    itself, so comparing with `==` can't find it."""
    return std.math.isnan(Float64(x))


def is_infinite(x: Number) -> Bool:
    """Whether `x` is infinity or minus infinity, such as a number other than
    zero divided by zero gives."""
    return std.math.isinf(Float64(x))


def is_finite(x: Number) -> Bool:
    """Whether `x` is an ordinary number: neither NaN nor infinite. The check
    to make before using a result that may have divided by zero."""
    return std.math.isfinite(Float64(x))
