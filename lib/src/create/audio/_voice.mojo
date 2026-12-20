"""The synthesis kernel: one `Synth`, rendered a sample at a time.

`_Voice` serves both `Sound.synthesize`, which renders a whole sound into a
list, and a live synth's stream callback, which renders what the device asks
for on SDL's audio thread. So nothing here may raise or allocate once the
voice is built.
"""

from std.math import sin, tan

from create.math import PI, Random, TAU
from .filter import _NO_FILTER, _LOW_PASS
from .oscillator import (
    Oscillator,
    _SINE,
    _SQUARE,
    _TRIANGLE,
    _SAWTOOTH,
    _WHITE_NOISE,
)
from .synth import Synth

comptime _ATTACK = 0
comptime _DECAY = 1
comptime _SUSTAIN = 2
comptime _RELEASE = 3
comptime _FINISHED = 4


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
    """One synth's state from sample to sample: the oscillator's phase, the
    noise generators', the filter's, and the envelope's stage."""

    var synth: Synth
    var sample_rate: Float64
    var phase: Float64
    """Where in its cycle the wave is, from 0 to 1."""
    var random: Random
    var pink: SIMD[DType.float64, 8]
    """Paul Kellet's pink noise filter's seven poles, and one spare."""
    var filter_state: SIMD[DType.float64, 2]
    """The state-variable filter's two integrators."""
    var filter_for: SIMD[DType.float64, 2]
    """The cutoff and resonance `coefficients` were worked out for."""
    var coefficients: SIMD[DType.float64, 4]
    """The filter's `a1`, `a2`, `a3` and `k`."""
    var stage: Int
    var position: Int
    """Samples into the stage."""
    var level: Float64
    """The envelope's level at the last sample."""
    var release_from: Float64
    """The level the release started at."""

    def __init__(out self, synth: Synth, sample_rate: Int):
        self.synth = synth
        self.sample_rate = Float64(sample_rate)
        self.phase = 0.0
        self.random = Random()
        self.pink = SIMD[DType.float64, 8](0.0)
        self.filter_state = SIMD[DType.float64, 2](0.0)
        self.filter_for = SIMD[DType.float64, 2](-1.0)
        self.coefficients = SIMD[DType.float64, 4](0.0)
        self.stage = _ATTACK
        self.position = 0
        self.level = 0.0
        self.release_from = 0.0

    def next(mut self) -> Float64:
        """The next sample."""
        var level = self._envelope()
        if self.stage == _FINISHED:
            return 0.0
        return self._filter(self._oscillate()) * level

    def _filter(mut self, sample: Float64) -> Float64:
        """`sample` through the synth's filter: a topology-preserving
        state-variable filter (Zavalishin's, in Andrew Simper's form), which
        stays stable while its cutoff changes from sample to sample."""
        ref filter = self.synth.filter
        if filter._kind == _NO_FILTER:
            return sample
        var settings = SIMD[DType.float64, 2](filter._cutoff, filter._resonance)
        if settings != self.filter_for:
            self.filter_for = settings
            var cutoff = min(filter._cutoff, self.sample_rate * 0.49)
            var g = tan(PI * cutoff / self.sample_rate)
            var k = 1.0 / filter._resonance
            var a1 = 1.0 / (1.0 + g * (g + k))
            var a2 = g * a1
            self.coefficients = SIMD[DType.float64, 4](a1, a2, g * a2, k)
        var c = self.coefficients
        var ic1 = self.filter_state[0]
        var ic2 = self.filter_state[1]
        var v3 = sample - ic2
        var v1 = c[0] * ic1 + c[1] * v3
        var v2 = ic2 + c[1] * ic1 + c[2] * v3
        self.filter_state = SIMD[DType.float64, 2](
            2.0 * v1 - ic1, 2.0 * v2 - ic2
        )
        if filter._kind == _LOW_PASS:
            return v2
        return sample - c[3] * v1 - v2

    def release(mut self):
        """Let go of the note: fade from the level it is at to silence over the
        envelope's release."""
        if self.stage >= _RELEASE:
            return
        self.stage = _RELEASE
        self.position = 0
        self.release_from = self.level

    def is_finished(self) -> Bool:
        """Whether the envelope has faded out, so the voice is silent for good.
        """
        return self.stage == _FINISHED

    def _samples(self, seconds: Float64) -> Int:
        return Int(round(seconds * self.sample_rate))

    def _envelope(mut self) -> Float64:
        """The envelope's level for this sample, moving it on a sample. Each
        stage lasts a whole number of samples; one of none is skipped."""
        ref envelope = self.synth.envelope
        while True:
            if self.stage == _ATTACK:
                var length = self._samples(envelope._attack)
                if self.position < length:
                    self.level = Float64(self.position) / Float64(length)
                    break
                self._enter(_DECAY)
            elif self.stage == _DECAY:
                var length = self._samples(envelope._decay)
                if self.position < length:
                    var t = Float64(self.position) / Float64(length)
                    self.level = 1.0 - (1.0 - envelope._sustain) * t
                    break
                self._enter(_SUSTAIN)
            elif self.stage == _SUSTAIN:
                if envelope._sustain == 0.0:
                    self._enter(_FINISHED)
                    continue
                self.level = envelope._sustain
                return self.level
            elif self.stage == _RELEASE:
                var length = self._samples(envelope._release)
                if self.position < length:
                    var t = Float64(self.position) / Float64(length)
                    self.level = self.release_from * (1.0 - t)
                    break
                self._enter(_FINISHED)
            else:
                self.level = 0.0
                return 0.0
        self.position += 1
        return self.level

    def _enter(mut self, stage: Int):
        self.stage = stage
        self.position = 0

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
