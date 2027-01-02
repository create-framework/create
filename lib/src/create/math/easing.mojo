"""Easing curves for animation: the shape of a 0-to-1 fraction over time.

An easing curve reshapes a normalised fraction without changing its endpoints:
`ease(curve, 0.0)` is always 0 and `ease(curve, 1.0)` is always 1, but
everything between is bent. That is what separates a motion that starts and
stops like a physical object from one that moves at a constant rate.

The curves come in three flavours, and the prefix says which end is eased:
`IN_` starts slow and accelerates, `OUT_` starts fast and settles, `IN_OUT_`
does both. `OUT_` is the usual choice for anything responding to input, since
it moves immediately and decelerates into place.

Usable without a `Tween`: it is a plain function, so anything already holding
a fraction can bend it:

```mojo
var t = inverse_lerp(self.x, 0.0, 300.0)
canvas.circle((0.0, lerp(-200.0, 200.0, ease(Easing.OUT_CUBIC, t))), 20.0)
```

`smoothstep` in [util.mojo](util.mojo) is a near relative but a different
tool: it maps a *range* onto an eased 0..1, where `ease` reshapes a fraction
that is already normalised.
"""

from std.reflection import call_location

from create._stop import _stop
from ._not_on_gpu import refuse_float64_on_gpu
from .number import Number, Number32, NumberOf
from .functions import _clamped
from std.math import sin, cos, pow
from .constants import PI, TAU


struct Easing(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """Which curve `ease` applies. A `Tween` stores one as a field.

    A wrapped `Int` rather than a bare one so a stray number cannot be passed
    where a curve is expected.

    Other libraries often shorten two of the names: `QUADRATIC` is their
    "quad", and `EXPONENTIAL` their "expo".
    """

    var _value: Int

    comptime LINEAR = Easing(0)
    """No easing: the fraction passes through unchanged."""

    comptime IN_QUADRATIC = Easing(1)
    comptime OUT_QUADRATIC = Easing(2)
    comptime IN_OUT_QUADRATIC = Easing(3)

    comptime IN_CUBIC = Easing(4)
    comptime OUT_CUBIC = Easing(5)
    comptime IN_OUT_CUBIC = Easing(6)

    comptime IN_SINE = Easing(7)
    comptime OUT_SINE = Easing(8)
    comptime IN_OUT_SINE = Easing(9)

    comptime IN_EXPONENTIAL = Easing(10)
    comptime OUT_EXPONENTIAL = Easing(11)
    comptime IN_OUT_EXPONENTIAL = Easing(12)

    comptime IN_BACK = Easing(13)
    comptime OUT_BACK = Easing(14)
    comptime IN_OUT_BACK = Easing(15)

    comptime IN_ELASTIC = Easing(16)
    comptime OUT_ELASTIC = Easing(17)
    comptime IN_OUT_ELASTIC = Easing(18)

    comptime IN_BOUNCE = Easing(19)
    comptime OUT_BOUNCE = Easing(20)
    comptime IN_OUT_BOUNCE = Easing(21)

    @always_inline
    def __init__(out self, value: Int):
        """The curve numbered `value`, from 0 to 21 in the order of the
        constants, such as to step through them all. Any other number stops
        the program."""
        if not (0 <= value <= 21):
            _stop(
                "Easing",
                String("value must be from 0 to 21, got ", value),
                call_location(),
            )
        self._value = value

    def value(self) -> Int:
        """The curve's number, which `Easing(value)` turns back into it."""
        return self._value

    def __eq__(self, other: Easing) -> Bool:
        return self._value == other._value

    def __ne__(self, other: Easing) -> Bool:
        return self._value != other._value

    def write_to[W: Writer](self, mut writer: W):
        if self == Easing.LINEAR:
            writer.write("Easing.LINEAR")
        elif self == Easing.IN_QUADRATIC:
            writer.write("Easing.IN_QUADRATIC")
        elif self == Easing.OUT_QUADRATIC:
            writer.write("Easing.OUT_QUADRATIC")
        elif self == Easing.IN_OUT_QUADRATIC:
            writer.write("Easing.IN_OUT_QUADRATIC")
        elif self == Easing.IN_CUBIC:
            writer.write("Easing.IN_CUBIC")
        elif self == Easing.OUT_CUBIC:
            writer.write("Easing.OUT_CUBIC")
        elif self == Easing.IN_OUT_CUBIC:
            writer.write("Easing.IN_OUT_CUBIC")
        elif self == Easing.IN_SINE:
            writer.write("Easing.IN_SINE")
        elif self == Easing.OUT_SINE:
            writer.write("Easing.OUT_SINE")
        elif self == Easing.IN_OUT_SINE:
            writer.write("Easing.IN_OUT_SINE")
        elif self == Easing.IN_EXPONENTIAL:
            writer.write("Easing.IN_EXPONENTIAL")
        elif self == Easing.OUT_EXPONENTIAL:
            writer.write("Easing.OUT_EXPONENTIAL")
        elif self == Easing.IN_OUT_EXPONENTIAL:
            writer.write("Easing.IN_OUT_EXPONENTIAL")
        elif self == Easing.IN_BACK:
            writer.write("Easing.IN_BACK")
        elif self == Easing.OUT_BACK:
            writer.write("Easing.OUT_BACK")
        elif self == Easing.IN_OUT_BACK:
            writer.write("Easing.IN_OUT_BACK")
        elif self == Easing.IN_ELASTIC:
            writer.write("Easing.IN_ELASTIC")
        elif self == Easing.OUT_ELASTIC:
            writer.write("Easing.OUT_ELASTIC")
        elif self == Easing.IN_OUT_ELASTIC:
            writer.write("Easing.IN_OUT_ELASTIC")
        elif self == Easing.IN_BOUNCE:
            writer.write("Easing.IN_BOUNCE")
        elif self == Easing.OUT_BOUNCE:
            writer.write("Easing.OUT_BOUNCE")
        else:
            writer.write("Easing.IN_OUT_BOUNCE")


# Overshoot constant for the BACK curves, and its IN_OUT variant: the amount
# the curve pulls past its endpoint before returning. Penner's originals.
comptime _BACK_1 = 1.70158
comptime _BACK_2 = _BACK_1 * 1.525
comptime _BACK_3 = _BACK_1 + 1.0

# Period constants for the ELASTIC curves: one oscillation per third of the
# travel, halved again for the IN_OUT variant which fits two ends into one run.
comptime _ELASTIC_1 = TAU / 3.0
comptime _ELASTIC_2 = TAU / 4.5

# The four segments of the BOUNCE curve: each successive bounce is 1/2.75 of
# the remaining travel, at 7.5625 the steepness.
comptime _BOUNCE_N = 7.5625
comptime _BOUNCE_D = 2.75


def _out_bounce[dtype: DType, //](t: Scalar[dtype]) -> Scalar[dtype]:
    """The `OUT_BOUNCE` curve. The other three bounce variants are reflections
    of it, so it is written once here."""
    if t < 1.0 / _BOUNCE_D:
        return _BOUNCE_N * t * t
    if t < 2.0 / _BOUNCE_D:
        var u = t - 1.5 / _BOUNCE_D
        return _BOUNCE_N * u * u + 0.75
    if t < 2.5 / _BOUNCE_D:
        var u = t - 2.25 / _BOUNCE_D
        return _BOUNCE_N * u * u + 0.9375
    var u = t - 2.625 / _BOUNCE_D
    return _BOUNCE_N * u * u + 0.984375


def ease(curve: Easing, t: Number) -> Float64:
    """Reshape the fraction `t` by `curve`.

    `t` is clamped to 0..1 first, unlike `lerp`, easing does not extrapolate.
    The curves are not linear, so an out-of-range input does not continue the
    motion sensibly: `IN_EXPONENTIAL` at `t = 2.0` would return 1024.

    The `BACK` and `ELASTIC` curves deliberately leave 0..1 in the *middle* of
    their run, overshooting the target before settling. Anything consuming the
    result as a colour channel or an index has to clamp it. A `t` of NaN gives
    NaN.
    """
    refuse_float64_on_gpu["ease"]()
    return _ease(curve, t)


def ease[_float32: Bool = True](curve: Easing, t: Number32) -> Float32:
    """`ease`, calculated in `Float32`."""
    return _ease(curve, t)


def _ease[dtype: DType, //](curve: Easing, t: NumberOf[dtype]) -> Scalar[dtype]:
    comptime assert dtype.is_floating_point(), "a curve is a float"
    var x = _clamped(t._value, 0.0, 1.0)

    # Every curve keeps the endpoints. Answered here, since rounding leaves
    # some of the formulas just beside 0 or 1 there. NaN is answered here too,
    # since `pow` gives infinity for it.
    if not 0.0 < x < 1.0:
        return x

    if curve == Easing.LINEAR:
        return x

    if curve == Easing.IN_QUADRATIC:
        return x * x
    if curve == Easing.OUT_QUADRATIC:
        return 1.0 - (1.0 - x) * (1.0 - x)
    if curve == Easing.IN_OUT_QUADRATIC:
        if x < 0.5:
            return 2.0 * x * x
        var u = -2.0 * x + 2.0
        return 1.0 - u * u / 2.0

    if curve == Easing.IN_CUBIC:
        return x * x * x
    if curve == Easing.OUT_CUBIC:
        var u = 1.0 - x
        return 1.0 - u * u * u
    if curve == Easing.IN_OUT_CUBIC:
        if x < 0.5:
            return 4.0 * x * x * x
        var u = -2.0 * x + 2.0
        return 1.0 - u * u * u / 2.0

    if curve == Easing.IN_SINE:
        return 1.0 - cos(x * PI / 2.0)
    if curve == Easing.OUT_SINE:
        return sin(x * PI / 2.0)
    if curve == Easing.IN_OUT_SINE:
        return -(cos(PI * x) - 1.0) / 2.0

    if curve == Easing.IN_EXPONENTIAL:
        return pow(Scalar[dtype](2.0), 10.0 * x - 10.0)
    if curve == Easing.OUT_EXPONENTIAL:
        return 1.0 - pow(Scalar[dtype](2.0), -10.0 * x)
    if curve == Easing.IN_OUT_EXPONENTIAL:
        if x < 0.5:
            return pow(Scalar[dtype](2.0), 20.0 * x - 10.0) / 2.0
        return (2.0 - pow(Scalar[dtype](2.0), -20.0 * x + 10.0)) / 2.0

    if curve == Easing.IN_BACK:
        return _BACK_3 * x * x * x - _BACK_1 * x * x
    if curve == Easing.OUT_BACK:
        var u = x - 1.0
        return 1.0 + _BACK_3 * u * u * u + _BACK_1 * u * u
    if curve == Easing.IN_OUT_BACK:
        if x < 0.5:
            var u = 2.0 * x
            return u * u * ((_BACK_2 + 1.0) * u - _BACK_2) / 2.0
        var u = 2.0 * x - 2.0
        return (u * u * ((_BACK_2 + 1.0) * u + _BACK_2) + 2.0) / 2.0

    if curve == Easing.IN_ELASTIC:
        return -pow(Scalar[dtype](2.0), 10.0 * x - 10.0) * sin(
            (10.0 * x - 10.75) * _ELASTIC_1
        )
    if curve == Easing.OUT_ELASTIC:
        return (
            pow(Scalar[dtype](2.0), -10.0 * x)
            * sin((10.0 * x - 0.75) * _ELASTIC_1)
            + 1.0
        )
    if curve == Easing.IN_OUT_ELASTIC:
        var s = sin((20.0 * x - 11.125) * _ELASTIC_2)
        if x < 0.5:
            return -(pow(Scalar[dtype](2.0), 20.0 * x - 10.0) * s) / 2.0
        return pow(Scalar[dtype](2.0), -20.0 * x + 10.0) * s / 2.0 + 1.0

    if curve == Easing.IN_BOUNCE:
        return 1.0 - _out_bounce(1.0 - x)
    if curve == Easing.OUT_BOUNCE:
        return _out_bounce(x)
    if curve == Easing.IN_OUT_BOUNCE:
        if x < 0.5:
            return (1.0 - _out_bounce(1.0 - 2.0 * x)) / 2.0
        return (1.0 + _out_bounce(2.0 * x - 1.0)) / 2.0

    # Every curve has returned by now.
    return x
