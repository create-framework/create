from std.math import isfinite
from std.reflection import call_location, SourceLocation

from create._stop import _stop
from create.math import Number, OptionalNumber


@always_inline
def _check_time(
    subject: StaticString,
    name: StaticString,
    seconds: Float64,
    at: SourceLocation,
):
    if not (seconds >= 0.0 and isfinite(seconds)):  # NaN included
        _stop(
            subject,
            String(name, " must be finite and 0 or more, got ", seconds),
            at,
        )


@always_inline
def _check_sustain(subject: StaticString, sustain: Float64, at: SourceLocation):
    if not (sustain >= 0.0 and sustain <= 1.0):  # NaN included
        _stop(
            subject,
            String("sustain must be from 0 to 1, got ", sustain),
            at,
        )


struct Envelope(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """How a synth's volume rises and falls over a note, in four stages.

    The stages are known by their initials, ADSR:

    1. **Attack:** from silence up to full volume, over `attack` seconds.
    2. **Decay:** down to the `sustain` level, over `decay` seconds.
    3. **Sustain:** held at `sustain`, from `0.0` to `1.0`, for as long as the
       note is held.
    4. **Release:** down to silence, over `release` seconds, once the note is
       let go: by `audio.release(playback)`, or at the end of the `hold`
       given to `audio.play` or `Sound.synthesize`.

    A note whose `sustain` is `0.0` fades out at the end of its decay without
    being let go, like a plucked string or a drum. The default, `Envelope()`,
    fades in and out over 5 ms and holds full volume between, so a synth
    starts and stops without a click.

    The program stops unless each time is finite and 0 or more, and `sustain` is from 0
    to 1.
    """

    var _attack: Float64
    var _decay: Float64
    var _sustain: Float64
    var _release: Float64

    @always_inline
    def __init__(
        out self,
        attack: Number = 0.005,
        decay: Number = 0.0,
        sustain: Number = 1.0,
        release: Number = 0.005,
    ):
        self._attack = Float64(attack)
        self._decay = Float64(decay)
        self._sustain = Float64(sustain)
        self._release = Float64(release)
        self._check("Envelope", call_location())

    @always_inline
    def _check(self, subject: StaticString, at: SourceLocation):
        _check_time(subject, "attack", self._attack, at)
        _check_time(subject, "decay", self._decay, at)
        _check_sustain(subject, self._sustain, at)
        _check_time(subject, "release", self._release, at)

    def attack(self) -> Float64:
        """The seconds from silence to full volume."""
        return self._attack

    def decay(self) -> Float64:
        """The seconds from full volume down to the sustain level."""
        return self._decay

    def sustain(self) -> Float64:
        """The level held while the note is, from `0.0` to `1.0`."""
        return self._sustain

    def release(self) -> Float64:
        """The seconds from the note's level down to silence, once let go."""
        return self._release

    @always_inline
    def `with`(
        self,
        *,
        attack: OptionalNumber = None,
        decay: OptionalNumber = None,
        sustain: OptionalNumber = None,
        release: OptionalNumber = None,
    ) -> Self:
        """This envelope with some of its stages changed; a stage left out
        keeps its value. The program stops as the constructor does."""
        var out = self
        if attack:
            out._attack = Float64(attack.value())
        if decay:
            out._decay = Float64(decay.value())
        if sustain:
            out._sustain = Float64(sustain.value())
        if release:
            out._release = Float64(release.value())
        out._check("Envelope.with", call_location())
        return out

    def __eq__(self, other: Self) -> Bool:
        return (
            self._attack == other._attack
            and self._decay == other._decay
            and self._sustain == other._sustain
            and self._release == other._release
        )

    def __ne__(self, other: Self) -> Bool:
        return not self == other

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "Envelope(attack=",
            self._attack,
            ", decay=",
            self._decay,
            ", sustain=",
            self._sustain,
            ", release=",
            self._release,
            ")",
        )
