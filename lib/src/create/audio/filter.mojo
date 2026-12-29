from std.math import isfinite
from std.reflection import call_location, SourceLocation

from create._stop import _stop
from create.math import Number, OptionalNumber

comptime _NO_FILTER = 0
comptime _LOW_PASS = 1
comptime _HIGH_PASS = 2


@always_inline
def _check_cutoff(subject: StaticString, cutoff: Float64, at: SourceLocation):
    if not (cutoff > 0.0 and isfinite(cutoff)):  # NaN included
        _stop(
            subject,
            String("cutoff must be finite and more than 0, got ", cutoff),
            at,
        )


@always_inline
def _check_resonance(
    subject: StaticString, resonance: Float64, at: SourceLocation
):
    if not (resonance > 0.0 and isfinite(resonance)):  # NaN included
        _stop(
            subject,
            String("resonance must be finite and more than 0, got ", resonance),
            at,
        )


struct Filter(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """What a synth lets through of its oscillator's sound, by pitch.

    | Filter | Lets through |
    |---|---|
    | `Filter.low_pass(cutoff)` | What is below `cutoff` hertz, so the sound is darker, muffled as through a wall |
    | `Filter.high_pass(cutoff)` | What is above `cutoff` hertz, so the sound is thinner, as through a telephone |
    | `Filter.NONE` | Everything, the default |

    Both fall away gradually past the cutoff, by 12 dB an octave. The
    `resonance` boosts the pitches around the cutoff: `0.707`, the default,
    boosts nothing, and higher values give the sharp, singing tone of a
    synthesiser sweeping its filter. A cutoff above half the sample rate is
    held just below it, the highest pitch the samples can hold.
    """

    var _kind: Int
    var _cutoff: Float64
    var _resonance: Float64

    comptime NONE = Filter(_kind=_NO_FILTER, _cutoff=0.0, _resonance=0.707)
    """No filter: the oscillator's sound passes unchanged."""

    def __init__(
        out self, *, _kind: Int, _cutoff: Float64, _resonance: Float64
    ):
        self._kind = _kind
        self._cutoff = _cutoff
        self._resonance = _resonance

    @staticmethod
    @always_inline
    def low_pass(cutoff: Number, resonance: Number = 0.707) -> Self:
        """A filter letting through what is below `cutoff` hertz. The program
        stops unless `cutoff` and `resonance` are finite and more than 0."""
        return Self._make(
            "Filter.low_pass", _LOW_PASS, cutoff, resonance, call_location()
        )

    @staticmethod
    @always_inline
    def high_pass(cutoff: Number, resonance: Number = 0.707) -> Self:
        """A filter letting through what is above `cutoff` hertz. The program
        stops unless `cutoff` and `resonance` are finite and more than 0."""
        return Self._make(
            "Filter.high_pass", _HIGH_PASS, cutoff, resonance, call_location()
        )

    @staticmethod
    @always_inline
    def _make(
        subject: StaticString,
        kind: Int,
        cutoff: Number,
        resonance: Number,
        at: SourceLocation,
    ) -> Self:
        var c = Float64(cutoff)
        var r = Float64(resonance)
        _check_cutoff(subject, c, at)
        _check_resonance(subject, r, at)
        return Self(_kind=kind, _cutoff=c, _resonance=r)

    def cutoff(self) -> Float64:
        """The pitch, in hertz, where the filter starts to cut; `0.0` for
        `Filter.NONE`."""
        return self._cutoff

    def resonance(self) -> Float64:
        """How much the pitches around the cutoff are boosted, `0.707` unless
        set."""
        return self._resonance

    @always_inline
    def `with`(
        self,
        *,
        cutoff: OptionalNumber = None,
        resonance: OptionalNumber = None,
    ) -> Self:
        """This filter with another `cutoff` or `resonance`; a part left out
        keeps its value. `Filter.NONE` stays no filter. The program stops
        unless a part given is finite and more than 0."""
        var out = self
        if cutoff:
            var c = Float64(cutoff.value())
            _check_cutoff("Filter.with", c, call_location())
            if self._kind != _NO_FILTER:
                out._cutoff = c
        if resonance:
            var r = Float64(resonance.value())
            _check_resonance("Filter.with", r, call_location())
            if self._kind != _NO_FILTER:
                out._resonance = r
        return out

    def __eq__(self, other: Self) -> Bool:
        return (
            self._kind == other._kind
            and self._cutoff == other._cutoff
            and self._resonance == other._resonance
        )

    def __ne__(self, other: Self) -> Bool:
        return not self == other

    def write_to[W: Writer](self, mut writer: W):
        if self._kind == _NO_FILTER:
            writer.write("Filter.NONE")
            return
        var name: StaticString = "low_pass"
        if self._kind == _HIGH_PASS:
            name = "high_pass"
        writer.write(
            "Filter.",
            name,
            "(",
            self._cutoff,
            ", resonance=",
            self._resonance,
            ")",
        )
