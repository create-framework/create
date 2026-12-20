from .oscillator import Oscillator


struct Synth(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """A synthesised sound, built from parts: an `oscillator` makes the
    wave. Play one live with `audio.play(synth)`, or render it into a
    `Sound` with `Sound.synthesize(synth, duration)`.

    An `Oscillator` converts to a `Synth` of just that oscillator, so either
    can be passed where a `Synth` is taken. A value: changing a field of one
    changes nothing already playing; `audio`'s setters change a playing synth.
    """

    var oscillator: Oscillator
    """Makes the wave."""

    @implicit
    def __init__(out self, oscillator: Oscillator):
        self.oscillator = oscillator

    def __eq__(self, other: Self) -> Bool:
        return self.oscillator == other.oscillator

    def __ne__(self, other: Self) -> Bool:
        return not self == other

    def write_to[W: Writer](self, mut writer: W):
        writer.write("Synth(oscillator=", self.oscillator, ")")
