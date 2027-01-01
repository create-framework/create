"""`Sound.crop`, `join`, and `mix`."""

from std.testing import TestSuite, assert_almost_equal, assert_equal

from create.audio import Oscillator, Sound
from create.math import TAU, sin


def _steps(*values: Float64, channels: Int = 1, rate: Int = 10) -> Sound:
    """A sound of these samples, 10 a second unless given."""
    var samples = List[Float64]()
    for value in values:
        samples.append(value)
    return Sound.from_samples(samples, channels, rate)


def _check(sound: Sound, *expected: Float64) raises:
    """Check every sample of `sound`, a frame at a time."""
    assert_equal(sound.frame_count() * sound.channels(), len(expected))
    for i in range(len(expected)):
        var frame = i // sound.channels()
        assert_almost_equal(
            sound.sample(frame, i % sound.channels()), expected[i], atol=1e-4
        )


def test_crop_keeps_the_part_between_two_times() raises:
    var sound = _steps(0.1, 0.2, 0.3, 0.4, 0.5)
    _check(sound.crop(0.1, 0.3), 0.2, 0.3)
    _check(sound.crop(0.3), 0.4, 0.5)
    _check(sound.crop(end=0.2), 0.1, 0.2)
    _check(sound, 0.1, 0.2, 0.3, 0.4, 0.5)  # unchanged


def test_crop_keeps_only_what_is_inside_the_sound() raises:
    var sound = _steps(0.1, 0.2, 0.3)
    _check(sound.crop(0.2, 1e300), 0.3)
    assert_equal(sound.crop(5).frame_count(), 0)
    assert_equal(sound.crop(0.1, 0.1).frame_count(), 0)


def test_crop_keeps_whole_frames() raises:
    var stereo = _steps(0.1, -0.1, 0.2, -0.2, 0.3, -0.3, channels=2)
    _check(stereo.crop(0.1, 0.2), 0.2, -0.2)


def test_join_plays_one_after_the_other() raises:
    _check(_steps(0.1, 0.2).join(_steps(0.3)), 0.1, 0.2, 0.3)
    _check(_steps(0.1).join(_steps()), 0.1)


def test_a_mono_sound_joins_a_stereo_one_in_both_channels() raises:
    var joined = _steps(0.1).join(_steps(0.2, -0.2, channels=2))
    assert_equal(joined.channels(), 2)
    _check(joined, 0.1, 0.1, 0.2, -0.2)


def test_mix_adds_the_sounds_from_a_time() raises:
    var sound = _steps(0.1, 0.2, 0.3)
    _check(sound.mix(_steps(0.5)), 0.6, 0.2, 0.3)
    _check(sound.mix(_steps(0.4, 0.4), at=0.2, volume=0.5), 0.1, 0.2, 0.5, 0.2)
    _check(sound.mix(_steps(0.4), at=0.4), 0.1, 0.2, 0.3, 0.0, 0.4)
    _check(sound.mix(_steps(), at=5), 0.1, 0.2, 0.3)


def test_mix_clips_what_is_too_loud() raises:
    _check(_steps(0.9, -0.9).mix(_steps(0.9, -0.9)), 1.0, -1.0)


def test_sounds_of_two_sample_rates_keep_their_length_and_pitch() raises:
    var low = Sound.synthesize(
        Oscillator.sine(440, amplitude=0.5), hold=0.1, sample_rate=22050
    )
    var silence = Sound.from_samples([0.0], sample_rate=48000)
    var joined = low.join(silence)
    assert_equal(joined.sample_rate(), 48000)
    assert_almost_equal(joined.duration(), low.duration(), atol=1e-4)
    # Away from its fades, the converted wave is the same sine.
    for frame in range(1000, 1200):
        var wave = 0.5 * sin(TAU * 440.0 * Float64(frame) / 48000.0)
        assert_almost_equal(joined.sample(frame), wave, atol=0.002)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
