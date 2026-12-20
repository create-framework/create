# Requires SDL_AUDIO_DRIVER=dummy (set globally by the `test` pixi task), whose
# recording device hears silence.

from std.testing import TestSuite, assert_equal, assert_true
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


def test_smoothing_reads_back() raises -> None:
    var microphone = Microphone()
    assert_equal(microphone.smoothing(), 0.05)
    microphone.set_smoothing(0.5)
    assert_equal(microphone.smoothing(), 0.5)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
