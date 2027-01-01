# Requires SDL_AUDIO_DRIVER=dummy (set globally by the `test` pixi task), whose
# recording device hears silence.

from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from std.time import sleep

from create.audio import Audio, Microphone, Oscillator


def test_a_microphone_opens_and_hears_silence() raises -> None:
    var microphone = Microphone()
    # The dummy driver records too, so the stream opens.
    assert_true(microphone._stream != 0)
    sleep(0.1)
    assert_equal(microphone.level(), 0.0)
    var bands = microphone.spectrum(bands=16)
    assert_equal(len(bands), 16)
    for band in bands:
        assert_equal(band, 0.0)


def test_a_microphone_and_audio_open_together() raises -> None:
    var audio = Audio()
    var microphone = Microphone()
    var tone = audio.play(Oscillator.sine(440))
    sleep(0.1)
    assert_equal(microphone.level(), 0.0)
    audio.stop(tone)


def test_a_microphone_records_what_it_hears() raises -> None:
    var microphone = Microphone()
    assert_true(microphone.is_connected())
    assert_false(microphone.is_recording())
    assert_equal(microphone.stop_recording().frame_count(), 0)
    microphone.start_recording()
    assert_true(microphone.is_recording())
    for _ in range(300):
        sleep(0.01)
        ref listener = microphone._listener[]
        if microphone._sdl.queued(listener.recording) > 48000 * 4 // 10:
            break
    var sound = microphone.stop_recording()
    var longest = sound.duration()
    assert_false(microphone.is_recording())
    assert_equal(sound.channels(), 1)
    assert_equal(sound.sample_rate(), 48000)
    assert_true(longest >= 0.1 and longest < 3.0, String(longest))
    assert_equal(sound.sample(100), 0.0)


def test_a_recording_keeps_the_samples_heard() raises -> None:
    var microphone = Microphone()
    microphone.start_recording()
    var recording = microphone._swap_recording(0)
    var heard: List[Float32] = [0.0, 0.5, -0.5, 1.0, -1.0]
    _ = microphone._sdl.put_function()(
        recording, Int(heard.unsafe_ptr()), Int32(len(heard) * 4)
    )
    _ = heard^  # passed by address only: kept alive past the call
    assert_equal(microphone._swap_recording(recording), 0)
    var sound = microphone.stop_recording()
    assert_true(sound.frame_count() >= 5)
    assert_almost_equal(sound.sample(1), 0.5, atol=1e-3)
    assert_almost_equal(sound.sample(2), -0.5, atol=1e-3)
    assert_almost_equal(sound.sample(3), 1.0, atol=1e-3)
    assert_almost_equal(sound.sample(4), -1.0, atol=1e-3)


def test_starting_again_drops_the_recording_being_made() raises -> None:
    var microphone = Microphone()
    microphone.start_recording()
    microphone.start_recording()
    assert_true(microphone.is_recording())
    _ = microphone^  # dropped while it records


def test_smoothing_reads_back() raises -> None:
    var microphone = Microphone()
    assert_equal(microphone.smoothing(), 0.05)
    microphone.set_smoothing(0.5)
    assert_equal(microphone.smoothing(), 0.5)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
