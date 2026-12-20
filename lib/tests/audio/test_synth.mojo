"""Synthesis, checked offline through `Sound.synthesize`: the samples a synth
renders, which a live synth plays too."""

from std.math import sqrt
from std.testing import (
    TestSuite,
    assert_equal,
    assert_true,
    assert_almost_equal,
)

from create.audio import Oscillator, Sound, Synth


comptime _RATE = 44100


def _samples(sound: Sound) -> List[Float64]:
    var out = List[Float64](capacity=sound.frame_count())
    for i in range(sound.frame_count()):
        out.append(sound.sample(i))
    return out^


def _rising_crossings(samples: List[Float64]) -> Int:
    var count = 0
    for i in range(1, len(samples)):
        if samples[i - 1] < 0.0 and samples[i] >= 0.0:
            count += 1
    return count


def _peak(samples: List[Float64]) -> Float64:
    var peak = 0.0
    for s in samples:
        peak = max(peak, abs(s))
    return peak


def _rms(samples: List[Float64]) -> Float64:
    var total = 0.0
    for s in samples:
        total += s * s
    return sqrt(total / Float64(len(samples)))


def _difference_rms(samples: List[Float64]) -> Float64:
    """How much the samples move from one to the next: large for a sound with
    much in the highs."""
    var total = 0.0
    for i in range(1, len(samples)):
        var d = samples[i] - samples[i - 1]
        total += d * d
    return sqrt(total / Float64(len(samples) - 1))


def test_synthesize_lasts_the_duration() raises:
    var sound = Sound.synthesize(Oscillator.sine(440), duration=0.5)
    assert_equal(sound.frame_count(), _RATE // 2)
    assert_equal(sound.channels(), 1)
    assert_equal(sound.sample_rate(), _RATE)
    var other = Sound.synthesize(
        Oscillator.sine(440), duration=0.25, sample_rate=22050
    )
    assert_equal(other.frame_count(), 22050 // 4)


def test_each_waveform_repeats_at_its_frequency() raises:
    var waves: List[Oscillator] = [
        Oscillator.sine(220),
        Oscillator.square(220),
        Oscillator.triangle(220),
        Oscillator.sawtooth(220),
    ]
    for wave in waves:
        var samples = _samples(Sound.synthesize(wave, duration=1))
        var crossings = _rising_crossings(samples)
        assert_true(
            crossings >= 219 and crossings <= 221,
            String(wave, " crossed upwards ", crossings, " times"),
        )


def test_amplitude_sets_the_peak() raises:
    var waves: List[Oscillator] = [
        Oscillator.sine(100, amplitude=0.5),
        Oscillator.triangle(100, amplitude=0.5),
    ]
    for wave in waves:
        var peak = _peak(_samples(Sound.synthesize(wave, duration=0.1)))
        assert_almost_equal(peak, 0.5, atol=0.01)


def test_a_square_sits_at_its_amplitude_away_from_its_edges() raises:
    var samples = _samples(
        Sound.synthesize(Oscillator.square(100, amplitude=0.5), duration=0.1)
    )
    # 441 samples a cycle: a quarter in is high, three quarters low.
    assert_almost_equal(samples[110], 0.5, atol=0.001)
    assert_almost_equal(samples[330], -0.5, atol=0.001)


def test_a_sawtooth_rises_and_a_triangle_rises_then_falls() raises:
    var saw = _samples(Sound.synthesize(Oscillator.sawtooth(100), duration=0.1))
    assert_true(saw[100] < saw[200] and saw[200] < saw[300])
    var tri = _samples(Sound.synthesize(Oscillator.triangle(100), duration=0.1))
    assert_true(tri[0] < tri[50] and tri[50] < tri[100])
    assert_true(tri[150] > tri[200] and tri[200] > tri[250])
    assert_almost_equal(tri[110], 1.0, atol=0.01)


def test_a_high_sawtooth_stays_in_range() raises:
    # PolyBLEP rounds the drop, so it never overshoots far past the amplitude.
    var peak = _peak(
        _samples(Sound.synthesize(Oscillator.sawtooth(5000), duration=0.1))
    )
    assert_true(peak <= 1.0)


def test_white_noise_averages_about_zero() raises:
    var samples = _samples(
        Sound.synthesize(Oscillator.white_noise(), duration=1)
    )
    var total = 0.0
    for s in samples:
        total += s
    assert_true(abs(total / Float64(len(samples))) < 0.02)
    assert_true(_rms(samples) > 0.5)
    assert_true(_peak(samples) <= 1.0)


def test_pink_noise_is_weaker_in_the_highs_than_white() raises:
    var white = _samples(Sound.synthesize(Oscillator.white_noise(), duration=1))
    var pink = _samples(Sound.synthesize(Oscillator.pink_noise(), duration=1))
    var white_ratio = _difference_rms(white) / _rms(white)
    var pink_ratio = _difference_rms(pink) / _rms(pink)
    assert_true(pink_ratio < white_ratio * 0.5)
    assert_true(_rms(pink) > 0.05)


def test_an_oscillator_converts_to_a_synth() raises:
    var synth: Synth = Oscillator.sine(440)
    assert_true(synth.oscillator == Oscillator.sine(440))
    assert_equal(
        String(synth), "Synth(oscillator=Oscillator.sine(440.0, amplitude=1.0))"
    )


def test_with_changes_one_part() raises:
    var wave = Oscillator.square(220).with(amplitude=0.5)
    assert_equal(wave.frequency(), 220.0)
    assert_equal(wave.amplitude(), 0.5)
    assert_equal(wave.with(frequency=110).frequency(), 110.0)
    assert_equal(Oscillator.white_noise().with(frequency=110).frequency(), 0.0)
    assert_equal(
        String(Oscillator.pink_noise(0.5)),
        "Oscillator.pink_noise(amplitude=0.5)",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
