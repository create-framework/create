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


def test_playing() raises:
    var wrong = "playback must play a Synth, got a playback of a Sound"
    assert_stops(
        "stops_audio.mojo",
        "of-a-sound-read-oscillator",
        "Audio.oscillator: " + wrong,
    )
    assert_stops(
        "stops_audio.mojo", "of-a-sound-read-filter", "Audio.filter: " + wrong
    )
    assert_stops(
        "stops_audio.mojo",
        "of-a-sound-read-envelope",
        "Audio.envelope: " + wrong,
    )
    assert_stops(
        "stops_audio.mojo",
        "of-a-sound-envelope",
        "Audio.set_envelope: " + wrong,
    )
    assert_stops(
        "stops_audio.mojo",
        "of-a-synth-speed",
        (
            "Audio.set_speed: playback must play a Sound, got a playback of a"
            " Synth"
        ),
    )
    assert_stops(
        "stops_audio.mojo",
        "of-a-synth-position",
        (
            "Audio.set_position: playback must play a Sound, got a playback of"
            " a Synth"
        ),
    )
    assert_stops(
        "stops_audio.mojo",
        "speed-zero",
        "Audio.play: speed must be from 0.01 to 100, got 0.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "play-hold",
        "Audio.play: hold must be finite and 0 or more, got -1.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "release-at",
        "Audio.release: at must be a finite number, got inf",
    )
    assert_stops(
        "stops_audio.mojo",
        "nan-position",
        "Audio.set_position: position must be a number, got nan",
    )


def test_fades_and_pans() raises:
    assert_stops(
        "stops_audio.mojo",
        "fade-play",
        "Audio.play: fade must be finite and 0 or more, got -1.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "fade-loop",
        "Audio.loop: fade must be finite and 0 or more, got inf",
    )
    assert_stops(
        "stops_audio.mojo",
        "fade-stop",
        "Audio.stop: fade must be finite and 0 or more, got -1.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "fade-volume",
        "Audio.set_volume: fade must be finite and 0 or more, got -1.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "nan-pan-play",
        "Audio.play: pan must be a number, got nan",
    )
    assert_stops(
        "stops_audio.mojo",
        "nan-pan-loop",
        "Audio.loop: pan must be a number, got nan",
    )
    assert_stops(
        "stops_audio.mojo",
        "nan-pan-set",
        "Audio.set_pan: pan must be a number, got nan",
    )


def test_editing_a_sound() raises:
    assert_stops(
        "stops_audio.mojo",
        "crop-start",
        "Sound.crop: start must be finite and 0 or more, got -1.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "crop-end",
        "Sound.crop: end must be start or more, got start=0.5, end=0.25",
    )
    assert_stops(
        "stops_audio.mojo",
        "mix-at",
        "Sound.mix: at must be finite and 0 or more, got -1.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "mix-volume",
        "Sound.mix: volume must be finite and 0 or more, got nan",
    )


def test_save_extension() raises:
    assert_stops(
        "stops_audio.mojo",
        "save-extension",
        (
            'Sound.save: path must end in ".wav", ".flac", ".ogg", or ".mp3",'
            ' got "sound.aiff"'
        ),
    )


def test_oscillator() raises:
    assert_stops(
        "stops_audio.mojo",
        "oscillator-frequency",
        "Oscillator.sine: frequency must be finite and more than 0, got 0.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "oscillator-amplitude",
        "Oscillator.square: amplitude must be finite and 0 or more, got -1.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "oscillator-nan",
        (
            "Oscillator.sawtooth: frequency must be finite and more than 0,"
            " got nan"
        ),
    )
    assert_stops(
        "stops_audio.mojo",
        "noise-amplitude",
        (
            "Oscillator.pink_noise: amplitude must be finite and 0 or more, got"
            " -0.5"
        ),
    )
    assert_stops(
        "stops_audio.mojo",
        "triangle-frequency",
        (
            "Oscillator.triangle: frequency must be finite and more than 0, got"
            " -1.0"
        ),
    )
    assert_stops(
        "stops_audio.mojo",
        "white-noise-amplitude",
        (
            "Oscillator.white_noise: amplitude must be finite and 0 or more,"
            " got -1.0"
        ),
    )
    assert_stops(
        "stops_audio.mojo",
        "oscillator-with",
        "Oscillator.with: frequency must be finite and more than 0, got -5.0",
    )


def test_synthesize() raises:
    assert_stops(
        "stops_audio.mojo",
        "synthesize-hold",
        "Sound.synthesize: hold must be finite and 0 or more, got -1.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "synthesize-infinite",
        "Sound.synthesize: hold must be finite and 0 or more, got inf",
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


def test_infinite_settings() raises:
    assert_stops(
        "stops_audio.mojo",
        "oscillator-infinite",
        "Oscillator.sine: frequency must be finite and more than 0, got inf",
    )
    assert_stops(
        "stops_audio.mojo",
        "amplitude-infinite",
        (
            "Oscillator.white_noise: amplitude must be finite and 0 or more,"
            " got inf"
        ),
    )
    assert_stops(
        "stops_audio.mojo",
        "low-pass-infinite",
        "Filter.low_pass: cutoff must be finite and more than 0, got inf",
    )
    assert_stops(
        "stops_audio.mojo",
        "resonance-infinite",
        "Filter.high_pass: resonance must be finite and more than 0, got inf",
    )


def test_filter() raises:
    assert_stops(
        "stops_audio.mojo",
        "low-pass-cutoff",
        "Filter.low_pass: cutoff must be finite and more than 0, got 0.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "high-pass-resonance",
        "Filter.high_pass: resonance must be finite and more than 0, got -1.0",
    )
    assert_stops(
        "stops_audio.mojo",
        "filter-with",
        "Filter.with: cutoff must be finite and more than 0, got nan",
    )


def test_synth_settings() raises:
    assert_stops(
        "stops_audio.mojo",
        "set-frequency",
        (
            "Audio.set_frequency: frequency must be finite and more than 0,"
            " got 0.0"
        ),
    )
    comptime of_a_sound = (
        ": playback must play a Synth, got a playback of a Sound"
    )
    assert_stops(
        "stops_audio.mojo",
        "set-frequency-of-a-sound",
        "Audio.set_frequency" + of_a_sound,
    )
    assert_stops(
        "stops_audio.mojo",
        "of-a-sound-frequency",
        "Audio.frequency" + of_a_sound,
    )
    assert_stops(
        "stops_audio.mojo",
        "of-a-sound-oscillator",
        "Audio.set_oscillator" + of_a_sound,
    )
    assert_stops(
        "stops_audio.mojo",
        "of-a-sound-filter",
        "Audio.set_filter" + of_a_sound,
    )


def test_a_time_on_the_audio_clock() raises:
    assert_stops(
        "stops_audio.mojo",
        "play-at",
        "Audio.play: at must be a finite number, got nan",
    )
    assert_stops(
        "stops_audio.mojo",
        "play-at-infinite",
        "Audio.play: at must be a finite number, got inf",
    )
    assert_stops(
        "stops_audio.mojo",
        "loop-at",
        "Audio.loop: at must be a finite number, got nan",
    )


def test_a_nan_speed() raises:
    assert_stops(
        "stops_audio.mojo",
        "nan-speed-play",
        "Audio.play: speed must be from 0.01 to 100, got nan",
    )
    assert_stops(
        "stops_audio.mojo",
        "nan-speed-loop",
        "Audio.loop: speed must be from 0.01 to 100, got nan",
    )
    assert_stops(
        "stops_audio.mojo",
        "nan-speed-set",
        "Audio.set_speed: speed must be from 0.01 to 100, got nan",
    )


def test_a_nan_volume() raises:
    assert_stops(
        "stops_audio.mojo",
        "nan-volume-play",
        "Audio.play: volume must be a number, got nan",
    )
    assert_stops(
        "stops_audio.mojo",
        "nan-volume-loop",
        "Audio.loop: volume must be a number, got nan",
    )
    assert_stops(
        "stops_audio.mojo",
        "nan-volume-synth",
        "Audio.play: volume must be a number, got nan",
    )
    assert_stops(
        "stops_audio.mojo",
        "nan-volume-set-playback",
        "Audio.set_volume: volume must be a number, got nan",
    )
    assert_stops(
        "stops_audio.mojo",
        "nan-volume-set",
        "Audio.set_volume: volume must be a number, got nan",
    )


def test_analysis() raises:
    assert_stops(
        "stops_audio.mojo",
        "spectrum-bands",
        "Audio.spectrum: bands must be more than 0, got 0",
    )
    assert_stops(
        "stops_audio.mojo",
        "playback-spectrum-bands",
        "Audio.spectrum: bands must be more than 0, got -1",
    )
    assert_stops(
        "stops_audio.mojo",
        "smoothing",
        "Audio.set_smoothing: half_life must be 0 or more, got -1.0",
    )


def test_microphone() raises:
    assert_stops(
        "stops_audio.mojo",
        "microphone-spectrum",
        "Microphone.spectrum: bands must be more than 0, got 0",
    )
    assert_stops(
        "stops_audio.mojo",
        "microphone-smoothing",
        "Microphone.set_smoothing: half_life must be 0 or more, got nan",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
