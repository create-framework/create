from .envelope import Envelope
from .filter import Filter
from .oscillator import Oscillator


struct Synth(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """A synthesised sound, built from parts: an `oscillator` makes the
    wave, a `filter` shapes its tone, and an `envelope` shapes its volume
    over the note. Play one live
    with `audio.play(synth)`, or render it into a `Sound` with
    `Sound.synthesize(synth, hold)`.

    The parts are given in the order the sound passes through them:

    ```mojo
    var bass = Synth(
        Oscillator.sawtooth(55),
        Filter.low_pass(400),
        Envelope(decay=0.2, sustain=0.5),
    )
    var brighter = bass.with(filter=Filter.low_pass(1200))
    ```

    An `Oscillator` converts to a `Synth` of just that oscillator, with no
    filter and the default envelope, so either
    can be passed where a `Synth` is taken. A value: changing a field of one
    changes nothing already playing; `audio`'s setters change a playing synth.
    """

    var oscillator: Oscillator
    """Makes the wave."""
    var filter: Filter
    """Shapes the tone, after the oscillator: `Filter.NONE` unless set."""
    var envelope: Envelope
    """Shapes the volume over the note: a 5 ms fade in and out unless set."""

    @implicit
    def __init__(
        out self,
        oscillator: Oscillator,
        filter: Filter = Filter.NONE,
        envelope: Envelope = Envelope(),
    ):
        self.oscillator = oscillator
        self.filter = filter
        self.envelope = envelope

    def `with`(
        self,
        *,
        oscillator: Optional[Oscillator] = None,
        filter: Optional[Filter] = None,
        envelope: Optional[Envelope] = None,
    ) -> Self:
        """This synth with some of its parts changed; a part left out keeps
        its value."""
        return Self(
            oscillator.or_else(self.oscillator),
            filter.or_else(self.filter),
            envelope.or_else(self.envelope),
        )

    def __eq__(self, other: Self) -> Bool:
        return (
            self.oscillator == other.oscillator
            and self.filter == other.filter
            and self.envelope == other.envelope
        )

    def __ne__(self, other: Self) -> Bool:
        return not self == other

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "Synth(oscillator=",
            self.oscillator,
            ", filter=",
            self.filter,
            ", envelope=",
            self.envelope,
            ")",
        )
