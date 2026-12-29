from std.math import isfinite
from std.reflection import call_location, SourceLocation

from create._stop import _stop
from create.math import Number, OptionalNumber

comptime _SINE = 0
comptime _SQUARE = 1
comptime _TRIANGLE = 2
comptime _SAWTOOTH = 3
comptime _WHITE_NOISE = 4
comptime _PINK_NOISE = 5


@always_inline
def _check_frequency(
    subject: StaticString, frequency: Float64, at: SourceLocation
):
    if not (frequency > 0.0 and isfinite(frequency)):  # NaN included
        _stop(
            subject,
            String("frequency must be finite and more than 0, got ", frequency),
            at,
        )


@always_inline
def _check_amplitude(
    subject: StaticString, amplitude: Float64, at: SourceLocation
):
    if not (amplitude >= 0.0 and isfinite(amplitude)):  # NaN included
        _stop(
            subject,
            String("amplitude must be finite and 0 or more, got ", amplitude),
            at,
        )


struct Oscillator(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """The source of a synthesised sound: a waveform repeating at a
    `frequency`, or noise. It is where a `Synth` starts, and converts to one,
    so `audio.play(Oscillator.sine(440))` plays a tone.

    | Oscillator | Sounds |
    |---|---|
    | `sine` | Pure and soft, a single pitch with nothing above it |
    | `square` | Hollow and buzzy, as in old video games |
    | `triangle` | Between sine and square, like a soft flute |
    | `sawtooth` | Bright and brassy, the usual start of a synth lead or bass |
    | `white_noise` | A hiss, every pitch at once, for wind or a snare |
    | `pink_noise` | A deeper rush, like rain or the sea, weaker in the highs |

    The `frequency` is in hertz, repeats a second: 440 is the A above middle
    C, and doubling it plays an octave higher. The `amplitude` is how far the
    wave swings, `1.0` from `-1.0` to `1.0`. Square and sawtooth are
    band-limited, so a high note doesn't alias into notes that aren't there.
    """

    var _kind: Int
    var _frequency: Float64
    var _amplitude: Float64

    def __init__(
        out self, *, _kind: Int, _frequency: Float64, _amplitude: Float64
    ):
        self._kind = _kind
        self._frequency = _frequency
        self._amplitude = _amplitude

    @staticmethod
    @always_inline
    def sine(frequency: Number, amplitude: Number = 1.0) -> Self:
        """A sine wave at `frequency` hertz. The program stops unless
        `frequency` is finite and more than 0 and `amplitude` is finite and 0 or
        more."""
        return Self._wave(
            "Oscillator.sine", _SINE, frequency, amplitude, call_location()
        )

    @staticmethod
    @always_inline
    def square(frequency: Number, amplitude: Number = 1.0) -> Self:
        """A square wave at `frequency` hertz, half the time up and half down.
        The program stops unless `frequency` is finite and more than 0 and
        `amplitude` is finite and 0 or more."""
        return Self._wave(
            "Oscillator.square", _SQUARE, frequency, amplitude, call_location()
        )

    @staticmethod
    @always_inline
    def triangle(frequency: Number, amplitude: Number = 1.0) -> Self:
        """A triangle wave at `frequency` hertz, rising and falling in straight
        lines. The program stops unless `frequency` is finite and more than 0
        and `amplitude` is finite and 0 or more."""
        return Self._wave(
            "Oscillator.triangle",
            _TRIANGLE,
            frequency,
            amplitude,
            call_location(),
        )

    @staticmethod
    @always_inline
    def sawtooth(frequency: Number, amplitude: Number = 1.0) -> Self:
        """A sawtooth wave at `frequency` hertz, rising in a straight line and
        dropping at once. The program stops unless `frequency` is finite and
        more than 0 and `amplitude` is finite and 0 or more."""
        return Self._wave(
            "Oscillator.sawtooth",
            _SAWTOOTH,
            frequency,
            amplitude,
            call_location(),
        )

    @staticmethod
    @always_inline
    def white_noise(amplitude: Number = 1.0) -> Self:
        """White noise: random samples, every pitch equally loud. The program
        stops unless `amplitude` is finite and 0 or more."""
        var a = Float64(amplitude)
        _check_amplitude("Oscillator.white_noise", a, call_location())
        return Self(_kind=_WHITE_NOISE, _frequency=0.0, _amplitude=a)

    @staticmethod
    @always_inline
    def pink_noise(amplitude: Number = 1.0) -> Self:
        """Pink noise: white noise filtered so each octave is as loud as the
        next, which sounds deeper and more even. The program stops unless
        `amplitude` is finite and 0 or more."""
        var a = Float64(amplitude)
        _check_amplitude("Oscillator.pink_noise", a, call_location())
        return Self(_kind=_PINK_NOISE, _frequency=0.0, _amplitude=a)

    @staticmethod
    @always_inline
    def _wave(
        subject: StaticString,
        kind: Int,
        frequency: Number,
        amplitude: Number,
        at: SourceLocation,
    ) -> Self:
        var f = Float64(frequency)
        var a = Float64(amplitude)
        _check_frequency(subject, f, at)
        _check_amplitude(subject, a, at)
        return Self(_kind=kind, _frequency=f, _amplitude=a)

    def frequency(self) -> Float64:
        """The frequency, in hertz; `0.0` for noise, which has none."""
        return self._frequency

    def amplitude(self) -> Float64:
        """How far the wave swings either side of 0, `1.0` unless set."""
        return self._amplitude

    def _is_noise(self) -> Bool:
        """Whether this is white or pink noise, which has no frequency."""
        return self._kind == _WHITE_NOISE or self._kind == _PINK_NOISE

    @always_inline
    def `with`(
        self,
        *,
        frequency: OptionalNumber = None,
        amplitude: OptionalNumber = None,
    ) -> Self:
        """This oscillator with another `frequency` or `amplitude`, the same
        waveform. A part left out keeps its value. The program stops unless
        a `frequency` given is finite and more than 0, and an `amplitude`
        finite and 0 or more.
        Noise has no frequency, so one given to it is ignored."""
        var out = self
        if frequency:
            var f = Float64(frequency.value())
            _check_frequency("Oscillator.with", f, call_location())
            if not self._is_noise():
                out._frequency = f
        if amplitude:
            var a = Float64(amplitude.value())
            _check_amplitude("Oscillator.with", a, call_location())
            out._amplitude = a
        return out

    def __eq__(self, other: Self) -> Bool:
        return (
            self._kind == other._kind
            and self._frequency == other._frequency
            and self._amplitude == other._amplitude
        )

    def __ne__(self, other: Self) -> Bool:
        return not self == other

    def write_to[W: Writer](self, mut writer: W):
        if self._kind == _WHITE_NOISE:
            writer.write(
                "Oscillator.white_noise(amplitude=", self._amplitude, ")"
            )
            return
        if self._kind == _PINK_NOISE:
            writer.write(
                "Oscillator.pink_noise(amplitude=", self._amplitude, ")"
            )
            return
        var name: StaticString
        if self._kind == _SINE:
            name = "sine"
        elif self._kind == _SQUARE:
            name = "square"
        elif self._kind == _TRIANGLE:
            name = "triangle"
        else:
            name = "sawtooth"
        writer.write(
            "Oscillator.",
            name,
            "(",
            self._frequency,
            ", amplitude=",
            self._amplitude,
            ")",
        )
