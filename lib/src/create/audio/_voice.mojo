"""The synthesis kernel: one `Synth`, rendered a sample at a time.

`_Voice` serves both `Sound.synthesize`, which renders a whole sound into a
list, and a live synth's stream callback, which renders what the device asks
for on SDL's audio thread. So nothing here may raise or allocate once the
voice is built.
"""

from std.math import sin

from create.math import Random, TAU
from .oscillator import (
    Oscillator,
    _SINE,
    _SQUARE,
    _TRIANGLE,
    _SAWTOOTH,
    _WHITE_NOISE,
)
from .synth import Synth


@always_inline
def _poly_blep(t: Float64, dt: Float64) -> Float64:
    """The correction that rounds off a jump in a waveform at phase 0, over
    the sample either side of it, so the jump doesn't alias (PolyBLEP). `t`
    is the phase, from 0 to 1, and `dt` the phase a sample advances."""
    if t < dt:
        var x = t / dt
        return x + x - x * x - 1.0
    if t > 1.0 - dt:
        var x = (t - 1.0) / dt
        return x * x + x + x + 1.0
    return 0.0


struct _Voice(Movable):
    """One synth's state from sample to sample: the oscillator's phase and the
    noise generators'."""

    var synth: Synth
    var sample_rate: Float64
    var phase: Float64
    """Where in its cycle the wave is, from 0 to 1."""
    var random: Random
    var pink: SIMD[DType.float64, 8]
    """Paul Kellet's pink noise filter's seven poles, and one spare."""

    def __init__(out self, synth: Synth, sample_rate: Int):
        self.synth = synth
        self.sample_rate = Float64(sample_rate)
        self.phase = 0.0
        self.random = Random()
        self.pink = SIMD[DType.float64, 8](0.0)

    def next(mut self) -> Float64:
        """The next sample."""
        return self._oscillate()

    def _oscillate(mut self) -> Float64:
        ref oscillator = self.synth.oscillator
        var kind = oscillator._kind
        var amplitude = oscillator._amplitude
        if kind == _WHITE_NOISE:
            return amplitude * self._white()
        if kind > _WHITE_NOISE:
            return amplitude * self._pink()
        var t = self.phase
        var dt = min(oscillator._frequency / self.sample_rate, 0.5)
        self.phase += dt
        if self.phase >= 1.0:
            self.phase -= 1.0
        var value: Float64
        if kind == _SINE:
            value = sin(TAU * t)
        elif kind == _SQUARE:
            var other = t + 0.5
            if other >= 1.0:
                other -= 1.0
            value = (
                (1.0 if t < 0.5 else -1.0)
                + _poly_blep(t, dt)
                - _poly_blep(other, dt)
            )
        elif kind == _TRIANGLE:
            # Starts at 0 and rises, as sine does.
            var shifted = t + 0.75
            if shifted >= 1.0:
                shifted -= 1.0
            value = 4.0 * abs(shifted - 0.5) - 1.0
        else:
            value = 2.0 * t - 1.0 - _poly_blep(t, dt)
        return amplitude * value

    def _white(mut self) -> Float64:
        return self.random.float() * 2.0 - 1.0

    def _pink(mut self) -> Float64:
        """Paul Kellet's refined filter, which turns white noise pink to
        within 0.05 dB above 9.2 Hz at 44.1 kHz, scaled to swing about as far
        as white noise."""
        var white = self._white()
        var b = self.pink
        b[0] = 0.99886 * b[0] + white * 0.0555179
        b[1] = 0.99332 * b[1] + white * 0.0750759
        b[2] = 0.96900 * b[2] + white * 0.1538520
        b[3] = 0.86650 * b[3] + white * 0.3104856
        b[4] = 0.55000 * b[4] + white * 0.5329522
        b[5] = -0.7616 * b[5] - white * 0.0168980
        var pink = (
            b[0] + b[1] + b[2] + b[3] + b[4] + b[5] + b[6] + white * 0.5362
        )
        b[6] = white * 0.115926
        self.pink = b
        return pink * 0.11
