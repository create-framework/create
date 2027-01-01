"""Synthesis, checked offline through `Sound.synthesize`: the samples a synth
renders, which a live synth plays too."""

from std.math import sqrt
from create.math import TAU
from std.testing import (
    TestSuite,
    assert_equal,
    assert_true,
    assert_almost_equal,
)

from create.audio import Envelope, Filter, Oscillator, Sound, Synth
from create.audio._voice import _Voice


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


def _raw(oscillator: Oscillator, duration: Float64) -> List[Float64]:
    """The oscillator's samples with no fade in or out."""
    return _samples(
        Sound.synthesize(
            Synth(oscillator, envelope=Envelope(attack=0, release=0)), duration
        )
    )


def test_synthesize_lasts_the_duration() raises:
    var sound = Sound.synthesize(
        Synth(Oscillator.sine(440), envelope=Envelope(attack=0, release=0)),
        hold=0.5,
    )
    assert_equal(sound.frame_count(), _RATE // 2)
    # The default envelope adds its 5 ms release.
    var faded = Sound.synthesize(Oscillator.sine(440), hold=0.5)
    assert_true(
        faded.frame_count() >= _RATE // 2 + 220
        and faded.frame_count() <= _RATE // 2 + 221
    )
    assert_equal(sound.channels(), 1)
    assert_equal(sound.sample_rate(), _RATE)
    var other = Sound.synthesize(
        Synth(Oscillator.sine(440), envelope=Envelope(attack=0, release=0)),
        hold=0.25,
        sample_rate=22050,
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
        var samples = _samples(Sound.synthesize(wave, hold=1))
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
        var peak = _peak(_samples(Sound.synthesize(wave, hold=0.1)))
        assert_almost_equal(peak, 0.5, atol=0.01)


def test_a_square_sits_at_its_amplitude_away_from_its_edges() raises:
    var samples = _raw(Oscillator.square(100, amplitude=0.5), 0.1)
    # 441 samples a cycle: a quarter in is high, three quarters low.
    assert_almost_equal(samples[110], 0.5, atol=0.001)
    assert_almost_equal(samples[330], -0.5, atol=0.001)


def test_a_sawtooth_rises_and_a_triangle_rises_then_falls() raises:
    var saw = _raw(Oscillator.sawtooth(100), 0.1)
    assert_true(saw[100] < saw[200] and saw[200] < saw[300])
    var tri = _raw(Oscillator.triangle(100), 0.1)
    assert_true(tri[0] < tri[50] and tri[50] < tri[100])
    assert_true(tri[150] > tri[200] and tri[200] > tri[250])
    assert_almost_equal(tri[110], 1.0, atol=0.01)


def test_a_high_sawtooth_stays_in_range() raises:
    # PolyBLEP rounds the drop, so it never overshoots far past the amplitude.
    var peak = _peak(
        _samples(Sound.synthesize(Oscillator.sawtooth(5000), hold=0.1))
    )
    assert_true(peak <= 1.0)


def test_white_noise_averages_about_zero() raises:
    var samples = _samples(Sound.synthesize(Oscillator.white_noise(), hold=1))
    var total = 0.0
    for s in samples:
        total += s
    assert_true(abs(total / Float64(len(samples))) < 0.02)
    assert_true(_rms(samples) > 0.5)
    assert_true(_peak(samples) <= 1.0)


def test_pink_noise_is_weaker_in_the_highs_than_white() raises:
    var white = _samples(Sound.synthesize(Oscillator.white_noise(), hold=1))
    var pink = _samples(Sound.synthesize(Oscillator.pink_noise(), hold=1))
    var white_ratio = _difference_rms(white) / _rms(white)
    var pink_ratio = _difference_rms(pink) / _rms(pink)
    assert_true(pink_ratio < white_ratio * 0.5)
    assert_true(_rms(pink) > 0.05)


def _levels(envelope: Envelope, duration: Float64) -> List[Float64]:
    """The envelope's level, sample by sample: a 1 Hz square wave is 1 for its
    first half second, so each sample is the envelope's level."""
    return _samples(
        Sound.synthesize(
            Synth(Oscillator.square(1), envelope=envelope), duration
        )
    )


def _at(levels: List[Float64], seconds: Float64) -> Float64:
    return levels[Int(seconds * Float64(_RATE))]


def test_an_envelope_rises_decays_sustains_and_releases() raises:
    var levels = _levels(
        Envelope(attack=0.1, decay=0.1, sustain=0.5, release=0.1), 0.3
    )
    assert_true(len(levels) >= _RATE * 4 // 10 - 1)
    assert_true(len(levels) <= _RATE * 4 // 10 + 1)
    assert_almost_equal(_at(levels, 0.0), 0.0, atol=0.001)
    assert_almost_equal(_at(levels, 0.05), 0.5, atol=0.01)
    assert_almost_equal(_at(levels, 0.1), 1.0, atol=0.01)
    assert_almost_equal(_at(levels, 0.15), 0.75, atol=0.01)
    assert_almost_equal(_at(levels, 0.25), 0.5, atol=0.01)
    assert_almost_equal(_at(levels, 0.35), 0.25, atol=0.01)
    assert_true(abs(levels[len(levels) - 1]) < 0.01)


def test_a_release_before_the_attack_ends_falls_from_where_it_was() raises:
    var levels = _levels(Envelope(attack=0.2, release=0.1), 0.1)
    assert_almost_equal(_at(levels, 0.099), 0.5, atol=0.01)
    assert_almost_equal(_at(levels, 0.15), 0.25, atol=0.01)
    for i in range(1, len(levels)):
        assert_true(abs(levels[i] - levels[i - 1]) < 0.001)


def test_an_envelope_without_sustain_ends_by_itself() raises:
    var levels = _levels(Envelope(attack=0, decay=0.1, sustain=0), 1.0)
    assert_true(len(levels) >= _RATE // 10 - 1)
    assert_true(len(levels) <= _RATE // 10 + 1)


def test_an_envelope_of_no_time_holds_full_volume() raises:
    var levels = _levels(Envelope(attack=0, decay=0, release=0), 0.01)
    assert_equal(len(levels), _RATE // 100)
    # The first sample is the square's rising edge, which PolyBLEP rounds.
    for i in range(1, len(levels)):
        assert_almost_equal(levels[i], 1.0, atol=0.001)


def test_envelope_with_and_printing() raises:
    var envelope = Envelope().with(release=0.5, sustain=0.25)
    assert_equal(envelope.release(), 0.5)
    assert_equal(envelope.sustain(), 0.25)
    assert_equal(envelope.attack(), 0.005)
    assert_equal(
        String(envelope),
        "Envelope(attack=0.005, decay=0.0, sustain=0.25, release=0.5)",
    )


def _filtered_rms(wave: Oscillator, filter: Filter) -> Float64:
    """The RMS of `wave` through `filter`, once the filter has settled."""
    var samples = _samples(
        Sound.synthesize(
            Synth(wave, filter, Envelope(attack=0, release=0)), hold=0.3
        )
    )
    var settled = List[Float64]()
    for i in range(_RATE // 10, len(samples)):
        settled.append(samples[i])
    return _rms(settled)


def test_a_low_pass_cuts_what_is_above_its_cutoff() raises:
    var low_pass = Filter.low_pass(1000)
    var full = _rms(_raw(Oscillator.sine(250), 0.3))
    assert_true(_filtered_rms(Oscillator.sine(250), low_pass) > full * 0.95)
    assert_true(_filtered_rms(Oscillator.sine(4000), low_pass) < full * 0.1)
    assert_true(_filtered_rms(Oscillator.sine(2000), low_pass) < full * 0.35)


def test_a_high_pass_cuts_what_is_below_its_cutoff() raises:
    var high_pass = Filter.high_pass(1000)
    var full = _rms(_raw(Oscillator.sine(4000), 0.3))
    assert_true(_filtered_rms(Oscillator.sine(4000), high_pass) > full * 0.95)
    assert_true(_filtered_rms(Oscillator.sine(250), high_pass) < full * 0.1)


def test_resonance_boosts_the_cutoff() raises:
    var wave = Oscillator.sine(1000, amplitude=0.05)
    var plain = _filtered_rms(wave, Filter.low_pass(1000))
    var resonant = _filtered_rms(wave, Filter.low_pass(1000, resonance=10))
    assert_true(resonant > plain * 5)


def test_a_cutoff_past_the_highest_pitch_stays_finite() raises:
    var samples = _samples(
        Sound.synthesize(
            Synth(Oscillator.sawtooth(440), filter=Filter.low_pass(100000)),
            hold=0.1,
        )
    )
    for sample in samples:
        assert_true(sample >= -1.0 and sample <= 1.0)
    assert_true(_rms(samples) > 0.3)


def test_filter_with_and_printing() raises:
    var filter = Filter.high_pass(500).with(resonance=2)
    assert_equal(filter.cutoff(), 500.0)
    assert_equal(filter.resonance(), 2.0)
    assert_equal(String(filter), "Filter.high_pass(500.0, resonance=2.0)")
    assert_true(Filter.NONE.with(cutoff=100) == Filter.NONE)
    assert_equal(String(Filter.NONE), "Filter.NONE")


def _render(mut voice: _Voice, count: Int) -> List[Float64]:
    var out = List[Float64](capacity=count)
    for _ in range(count):
        out.append(voice.next())
    return out^


def _largest_step(samples: List[Float64]) -> Float64:
    var step = 0.0
    for i in range(1, len(samples)):
        step = max(step, abs(samples[i] - samples[i - 1]))
    return step


def test_a_change_of_frequency_glides_without_a_jump() raises:
    var voice = _Voice(Oscillator.sine(440), _RATE)
    var before = _render(voice, _RATE // 10)
    voice.set_frequency(880)
    var after = _render(voice, _RATE // 50)  # 20 ms
    assert_almost_equal(voice.frequency, 880.0, rtol=0.02)
    var joined = before^
    joined.extend(after^)
    # A sine at 880 Hz moves at most this much between samples.
    var step = TAU * 880.0 / Float64(_RATE)
    assert_true(_largest_step(joined) <= step * 1.01)


def test_a_change_of_waveform_carries_the_phase_on() raises:
    var voice = _Voice(Oscillator.sine(100), _RATE)
    _ = _render(voice, 100)
    var phase = voice.phase
    voice.set_oscillator(Oscillator.triangle(100))
    _ = voice.next()
    assert_almost_equal(voice.phase, phase + 100.0 / Float64(_RATE), atol=1e-9)


def test_a_change_of_cutoff_glides() raises:
    var voice = _Voice(
        Synth(Oscillator.sawtooth(110), filter=Filter.low_pass(500)), _RATE
    )
    _ = _render(voice, _RATE // 10)
    voice.set_filter(Filter.low_pass(2000))
    _ = _render(voice, 10)
    assert_true(voice.cutoff > 500.0 and voice.cutoff < 2000.0)
    _ = _render(voice, _RATE // 50)
    assert_almost_equal(voice.cutoff, 2000.0, rtol=0.02)


def test_a_filter_added_while_playing_starts_at_its_cutoff() raises:
    var voice = _Voice(Oscillator.sawtooth(110), _RATE)
    _ = _render(voice, 100)
    voice.set_filter(Filter.high_pass(3000))
    assert_equal(voice.cutoff, 3000.0)


def _level_step(mut voice: _Voice, count: Int) -> Float64:
    """The furthest the envelope's level moves between two of the next `count`
    samples."""
    var step = 0.0
    for _ in range(count):
        var before = voice.level
        _ = voice.next()
        step = max(step, abs(voice.level - before))
    return step


def test_a_change_of_envelope_glides_to_the_new_sustain() raises:
    var voice = _Voice(Oscillator.sine(440), _RATE)
    _ = _render(voice, _RATE // 10)
    assert_equal(voice.level, 1.0)
    voice.set_envelope(Envelope(sustain=0.25))
    assert_true(_level_step(voice, _RATE // 10) < 0.005)
    assert_equal(voice.level, 0.25)


def test_a_change_of_envelope_keeps_the_place_in_its_stage() raises:
    var voice = _Voice(
        Synth(Oscillator.sine(440), envelope=Envelope(attack=0.2)), _RATE
    )
    _ = _render(voice, _RATE // 10)
    voice.set_envelope(Envelope(attack=0.4))
    assert_true(_level_step(voice, _RATE // 10) < 0.001)
    assert_almost_equal(voice.level, 0.75, atol=0.01)
    # An attack that is over at once still glides to full volume.
    voice.set_envelope(Envelope(attack=0))
    assert_true(_level_step(voice, _RATE // 10) < 0.005)
    assert_equal(voice.level, 1.0)


def test_an_envelope_changed_to_no_sustain_or_release_fades_out() raises:
    var held = _Voice(Oscillator.sine(440), _RATE)
    _ = _render(held, _RATE // 10)
    held.set_envelope(Envelope(sustain=0))
    assert_true(_level_step(held, _RATE // 10) < 0.005)
    assert_true(held.is_finished())
    var released = _Voice(
        Synth(Oscillator.sine(440), envelope=Envelope(release=1)), _RATE
    )
    _ = _render(released, _RATE // 10)
    released.release()
    _ = _render(released, _RATE // 10)
    released.set_envelope(Envelope(release=0))
    assert_true(_level_step(released, _RATE // 10) < 0.005)
    assert_true(released.is_finished())


def test_an_envelope_set_before_the_first_sample_is_the_note_s() raises:
    var voice = _Voice(Oscillator.sine(440), _RATE)
    voice.set_envelope(Envelope(attack=0))
    _ = voice.next()
    assert_equal(voice.level, 1.0)


def test_an_oscillator_converts_to_a_synth() raises:
    var synth: Synth = Oscillator.sine(440)
    assert_true(synth.oscillator == Oscillator.sine(440))
    assert_equal(
        String(synth),
        (
            "Synth(oscillator=Oscillator.sine(440.0, amplitude=1.0),"
            " filter=Filter.NONE, envelope=Envelope(attack=0.005, decay=0.0,"
            " sustain=1.0, release=0.005))"
        ),
    )


def test_synth_with_keeps_the_parts_left_out() raises:
    var synth = Synth(
        Oscillator.sawtooth(55), Filter.low_pass(400), Envelope(release=0.3)
    )
    assert_true(synth.with() == synth)
    var brighter = synth.with(filter=Filter.low_pass(1200))
    assert_equal(brighter.filter.cutoff(), 1200.0)
    assert_true(brighter.oscillator == synth.oscillator)
    assert_true(brighter.envelope == synth.envelope)
    var other = synth.with(
        oscillator=Oscillator.sine(110), envelope=Envelope(attack=1)
    )
    assert_equal(other.oscillator.frequency(), 110.0)
    assert_equal(other.envelope.attack(), 1.0)
    assert_true(other.filter == synth.filter)
    assert_equal(synth.filter.cutoff(), 400.0)  # unchanged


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
