# Runs with an SDL_AUDIO_DRIVER no SDL has, set in `main` before any
# `Microphone`, so starting audio fails as it does on a machine with none.

from std.os import setenv
from std.testing import TestSuite, assert_equal, assert_false

from create.audio import Microphone


def test_a_microphone_hears_silence_where_no_device_opens() raises -> None:
    var microphone = Microphone()
    assert_false(microphone.is_connected())
    assert_equal(microphone.level(), 0.0)
    assert_equal(len(microphone.spectrum()), 64)


def main() raises:
    _ = setenv("SDL_AUDIO_DRIVER", "no_such_driver", overwrite=True)
    TestSuite.discover_tests[__functions_in_module()]().run()
