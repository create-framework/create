"""Sample checks that stop at the program's call."""

from std.testing import TestSuite

from _stops import assert_stops


def test_sample_format() raises:
    assert_stops(
        "stops_audio.mojo",
        "channels",
        "Sound.from_samples: channels must be more than 0, got 0",
    )
    assert_stops(
        "stops_audio.mojo",
        "sample-rate",
        "Sound.from_samples: sample_rate must be more than 0, got 0",
    )
    assert_stops(
        "stops_audio.mojo",
        "frames",
        (
            "Sound.from_samples: samples must hold whole frames, got 3 samples"
            " for 2 channels"
        ),
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
