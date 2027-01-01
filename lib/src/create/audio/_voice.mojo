"""The synthesis kernel: one `Synth`, rendered a sample at a time.

`_Voice` serves both `Sound.synthesize`, which renders a whole sound into a
list, and a live synth's stream callback, which renders what the device asks
for on SDL's audio thread. So nothing here may raise or allocate once the
voice is built.
"""

from std.math import exp, sin, tan

from create.math import PI, Random, TAU
from .envelope import Envelope
from .filter import _NO_FILTER, _LOW_PASS
from .oscillator import (
    Oscillator,
    _SINE,
    _SQUARE,
    _TRIANGLE,
    _SAWTOOTH,
    _WHITE_NOISE,
)
from .filter import Filter
from .synth import Synth

comptime _GLIDE_SECONDS = 0.005
"""How quickly a setting changed while a synth plays moves to its new value:
the time constant of the one-pole smoothing, so it is 98% of the way there in
four times this."""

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
    noise generators', the filter's, and the envelope's stage.

    `synth` holds the settings asked for. The frequency, amplitude, cutoff,
    and resonance the voice renders with glide towards them, a little each
    sample, so a setting changed every frame doesn't click or zipper.
    """

    var synth: Synth
    var sample_rate: Float64
    var glide: Float64
    """The fraction of the way to its target a gliding setting moves in a
    sample."""
    var frequency: Float64
    var amplitude: Float64
    var cutoff: Float64
    var resonance: Float64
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
    var envelope_changed: Bool
    """Whether the envelope has changed since the last sample."""
    var offset: Float64
    """How far the level is from the envelope's own: what was left between
    the two when the envelope changed, fading away."""

    def __init__(out self, synth: Synth, sample_rate: Int):
        self.synth = synth
        self.sample_rate = Float64(sample_rate)
        self.glide = 1.0 - exp(-1.0 / (_GLIDE_SECONDS * self.sample_rate))
        self.frequency = synth.oscillator._frequency
        self.amplitude = synth.oscillator._amplitude
        self.cutoff = synth.filter._cutoff
        self.resonance = synth.filter._resonance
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
        self.envelope_changed = False
        self.offset = 0.0

    def next(mut self) -> Float64:
        """The next sample."""
        var level = self._envelope()
        if self.is_finished():
            return 0.0
        self._glide()
        return self._filter(self._oscillate()) * level

    def set_oscillator(mut self, oscillator: Oscillator):
        """Change the oscillator. The phase carries on, and the frequency and
        amplitude glide to the new ones; from noise, which has no frequency,
        the frequency starts at the new one."""
        if self.synth.oscillator._is_noise():
            self.frequency = oscillator._frequency
        self.synth.oscillator = oscillator

    def set_frequency(mut self, frequency: Float64):
        """Glide to `frequency`. Noise has none, so it keeps none."""
        if not self.synth.oscillator._is_noise():
            self.synth.oscillator._frequency = frequency

    def set_filter(mut self, filter: Filter):
        """Change the filter. Its cutoff and resonance glide to the new ones;
        from no filter, they start at them."""
        if self.synth.filter._kind == _NO_FILTER:
            self.cutoff = filter._cutoff
            self.resonance = filter._resonance
        self.synth.filter = filter

    def set_envelope(mut self, envelope: Envelope):
        """Change the envelope. The note stays as far through its stage as it
        was, and its level glides to the new envelope's."""
        var old = self._stage_seconds()
        self.synth.envelope = envelope
        var new = self._stage_seconds()
        # Before the first sample there is no level to glide from.
        if self.stage == _ATTACK and self.position == 0:
            return
        self.envelope_changed = True
        if old > 0.0:
            self.position = Int(round(Float64(self.position) * new / old))

    def _stage_seconds(self) -> Float64:
        """How long the stage the note is in lasts; 0 for one with no end of
        its own."""
        ref envelope = self.synth.envelope
        if self.stage == _ATTACK:
            return envelope._attack
        if self.stage == _DECAY:
            return envelope._decay
        if self.stage == _RELEASE:
            return envelope._release
        return 0.0

    def _glide(mut self):
        var g = self.glide
        ref oscillator = self.synth.oscillator
        ref filter = self.synth.filter
        self.frequency += (oscillator._frequency - self.frequency) * g
        self.amplitude += (oscillator._amplitude - self.amplitude) * g
        self.cutoff += (filter._cutoff - self.cutoff) * g
        self.resonance += (filter._resonance - self.resonance) * g

    def _filter(mut self, sample: Float64) -> Float64:
        """`sample` through the synth's filter: a topology-preserving
        state-variable filter (Zavalishin's, in Andrew Simper's form), which
        stays stable while its cutoff changes from sample to sample."""
        var kind = self.synth.filter._kind
        if kind == _NO_FILTER:
            return sample
        var settings = SIMD[DType.float64, 2](self.cutoff, self.resonance)
        if settings != self.filter_for:
            self.filter_for = settings
            var cutoff = min(self.cutoff, self.sample_rate * 0.49)
            var g = tan(PI * cutoff / self.sample_rate)
            var k = 1.0 / self.resonance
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
        if kind == _LOW_PASS:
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
        self.envelope_changed = False
        self.offset = 0.0

    def is_finished(self) -> Bool:
        """Whether the envelope has faded out, so the voice is silent for good.
        """
        return self.stage == _FINISHED and self.offset == 0.0

    def _samples(self, seconds: Float64) -> Int:
        return Int(round(seconds * self.sample_rate))

    def _envelope(mut self) -> Float64:
        """The note's level for this sample: the envelope's, moved on a
        sample, and what is left of the glide from an envelope it had before.
        """
        var before = self.level
        self._step_envelope()
        if self.envelope_changed:
            self.envelope_changed = False
            self.offset = before - self.level
        elif self.offset != 0.0:
            self.offset *= 1.0 - self.glide
            if abs(self.offset) < 1e-5:  # below what 16 bits can hold
                self.offset = 0.0
        self.level += self.offset
        return self.level

    def _step_envelope(mut self):
        """Set `level` to the envelope's for this sample, and move it on a
        sample. Each stage lasts a whole number of samples; one of none is
        skipped."""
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
                return
            elif self.stage == _RELEASE:
                var length = self._samples(envelope._release)
                if self.position < length:
                    var t = Float64(self.position) / Float64(length)
                    self.level = self.release_from * (1.0 - t)
                    break
                self._enter(_FINISHED)
            else:
                self.level = 0.0
                return
        self.position += 1

    def _enter(mut self, stage: Int):
        self.stage = stage
        self.position = 0

    def _oscillate(mut self) -> Float64:
        var kind = self.synth.oscillator._kind
        var amplitude = self.amplitude
        if kind == _WHITE_NOISE:
            return amplitude * self._white()
        if kind > _WHITE_NOISE:
            return amplitude * self._pink()
        var t = self.phase
        var dt = min(self.frequency / self.sample_rate, 0.5)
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
