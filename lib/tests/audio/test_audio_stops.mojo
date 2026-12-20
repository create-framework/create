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


def test_oscillator() raises:
    assert_stops(
        "stops_audio.mojo",
        "oscillator-frequency",
        "Oscillator.sine: frequency must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "oscillator-amplitude",
        "Oscillator.square: amplitude must be 0 or more, got -1.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "oscillator-nan",
        "Oscillator.sawtooth: frequency must be more than 0, got nan",
    )
    assert_stops(
        "stops_audio.mojo",
        "noise-amplitude",
        "Oscillator.pink_noise: amplitude must be 0 or more, got -0.5",
    )
    assert_stops(
        "stops_audio.mojo",
        "triangle-frequency",
        "Oscillator.triangle: frequency must be more than 0, got -1.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "white-noise-amplitude",
        "Oscillator.white_noise: amplitude must be 0 or more, got -1.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "oscillator-with",
        "Oscillator.with: frequency must be more than 0, got -5.0",
    )


def test_synthesize() raises:
    assert_stops(
        "stops_audio.mojo",
        "synthesize-duration",
        "Sound.synthesize: duration must be finite and 0 or more, got -1.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "synthesize-infinite",
        "Sound.synthesize: duration must be finite and 0 or more, got inf",
    )
    assert_stops(
        "stops_audio.mojo",
        "synthesize-sample-rate",
        "Sound.synthesize: sample_rate must be more than 0, got 0",
    )


def test_envelope() raises:
    assert_stops(
        "stops_audio.mojo",
        "envelope-attack",
        "Envelope: attack must be finite and 0 or more, got -1.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "envelope-sustain",
        "Envelope: sustain must be from 0 to 1, got 2.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "envelope-release",
        "Envelope: release must be finite and 0 or more, got nan",
    )
    assert_stops(
        "stops_audio.mojo",
        "envelope-infinite",
        "Envelope: release must be finite and 0 or more, got inf",
    )
    assert_stops(
        "stops_audio.mojo",
        "envelope-with",
        "Envelope.with: decay must be finite and 0 or more, got -1.0",
    )


def test_filter() raises:
    assert_stops(
        "stops_audio.mojo",
        "low-pass-cutoff",
        "Filter.low_pass: cutoff must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "high-pass-resonance",
        "Filter.high_pass: resonance must be more than 0, got -1.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "filter-with",
        "Filter.with: cutoff must be more than 0, got nan",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
