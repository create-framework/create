from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)
from create.audio import Sound
from create.audio.sound import _LoadSound
from create._native import (
    DIFFERENT_VERSION,
    Slot,
    address,
    entry,
    layout_of,
)
from create.files import source_path


def _fixture(name: String) -> String:
    return source_path("../fixtures/" + name)


def test_from_samples_scales_to_16_bit() raises -> None:
    var data: List[Float64] = [0.0, 1.0, -1.0, 0.5]
    var s = Sound.from_samples(data, channels=2, sample_rate=48000)
    assert_equal(len(s._samples[]), 4)
    assert_equal(s._samples[][0], 0)
    assert_equal(s._samples[][1], 32767)
    assert_equal(s._samples[][2], -32767)
    assert_equal(s._samples[][3], 16384)
    assert_equal(s.channels(), 2)
    assert_equal(s.sample_rate(), 48000)


def test_from_samples_clips_out_of_range() raises -> None:
    var data: List[Float64] = [2.0, -3.0]
    var s = Sound.from_samples(data)
    assert_equal(s._samples[][0], 32767)
    assert_equal(s._samples[][1], -32767)


def test_from_samples_defaults() raises -> None:
    var data: List[Float64] = [0.0, 0.0]
    var s = Sound.from_samples(data)
    assert_equal(s.channels(), 1)
    assert_equal(s.sample_rate(), 44100)


def test_frame_count_and_duration() raises -> None:
    var data = List[Float64](length=48000, fill=0.0)
    var s = Sound.from_samples(data, channels=2, sample_rate=24000)
    assert_equal(s.frame_count(), 24000)
    assert_equal(s.duration(), 1.0)


def test_sample_reads_back_what_from_samples_took() raises -> None:
    var data: List[Float64] = [0.0, 1.0, -1.0, 0.5]
    var s = Sound.from_samples(data, channels=2)
    assert_equal(s.sample(0), 0.0)
    assert_equal(s.sample(0, channel=1), 1.0)
    assert_equal(s.sample(1, channel=0), -1.0)
    assert_true(abs(s.sample(1, channel=1) - 0.5) < 1.0 / 32767.0)


def test_sample_outside_the_sound_is_silence() raises -> None:
    var data: List[Float64] = [1.0, 1.0]
    var s = Sound.from_samples(data)
    assert_equal(s.sample(-1), 0.0)
    assert_equal(s.sample(2), 0.0)
    assert_equal(s.sample(0, channel=1), 0.0)


def test_sample_of_int16_min_is_minus_one() raises -> None:
    var s = Sound(_samples=[Int16.MIN], _channels=1, _sample_rate=8000)
    assert_equal(s.sample(0), -1.0)


def test_load_wav() raises -> None:
    var s = Sound.load(_fixture("tone.wav"))
    assert_equal(s.channels(), 1)
    assert_equal(s.sample_rate(), 8000)
    assert_equal(s.frame_count(), 80)
    assert_equal(s.duration(), 0.01)
    assert_equal(s._samples[][0], 290)


def test_load_flac() raises -> None:
    var s = Sound.load(_fixture("tone.flac"))
    assert_equal(s.channels(), 1)
    assert_equal(s.sample_rate(), 8000)
    # Lossless, so this can assert exact sample values, not a tolerance --
    # and they match tone.wav's, since both are the same source signal.
    assert_equal(len(s._samples[]), 80)
    assert_equal(s._samples[][0], 290)


def test_load_dispatches_on_magic_bytes_not_extension() raises -> None:
    # tone_disguised.flac holds tone.wav's exact bytes under a `.flac` name --
    # `load` dispatches on the RIFF magic, not the extension, so this must
    # still take the WAV branch.
    var s = Sound.load(_fixture("tone_disguised.flac"))
    assert_equal(s.channels(), 1)
    assert_equal(s.sample_rate(), 8000)
    assert_equal(len(s._samples[]), 80)


def test_load_nonexistent_path_raises() raises:
    var path = _fixture("does_not_exist.wav")
    with assert_raises(
        contains=String(
            "Sound.load: cannot open the file (no such file or directory): ",
            path,
        )
    ):
        _ = Sound.load(path)


def _assert_decode_error(name: String, prefix: String) raises:
    var path = _fixture(name)
    try:
        _ = Sound.load(path)
    except e:
        var message = String(e)
        assert_true(message.startswith(prefix), message)
        assert_true(message.endswith(String("): ", path)), message)
        assert_equal(message.find(path), message.rfind(path))
        return
    raise Error("expected Sound.load to raise")


def test_load_corrupt_sound_raises_with_decoder_detail() raises:
    _assert_decode_error(
        "too_short.bin", "Sound.load: cannot decode the sound ("
    )


def test_load_truncated_wav_raises_with_decoder_detail() raises:
    _assert_decode_error("truncated.wav", "Sound.load: cannot decode the WAV (")


def test_load_converts_a_float_wav_to_16_bit() raises -> None:
    # tone_f32.wav is tone.wav's samples as 32-bit floats.
    var s = Sound.load(_fixture("tone_f32.wav"))
    var reference = Sound.load(_fixture("tone.wav"))
    assert_equal(s.channels(), 1)
    assert_equal(s.sample_rate(), 8000)
    assert_equal(len(s._samples[]), len(reference._samples[]))
    for i in range(len(s._samples[])):
        assert_true(
            abs(Int(s._samples[][i]) - Int(reference._samples[][i])) <= 1
        )


def test_load_a_file_with_no_samples_raises() raises -> None:
    # A valid WAV header around zero bytes of data.
    var path = _fixture("empty.wav")
    with assert_raises(
        contains=String("Sound.load: the file has no samples: ", path)
    ):
        _ = Sound.load(path)


def test_a_load_from_another_layout_is_refused() raises -> None:
    # The library reads and decodes the file, and refuses a program whose
    # `Sound` is laid out differently from its own rather than write one.
    var path = String("/nonexistent/a.wav")
    var sound = Slot(Optional[Sound]())
    var error = Slot(String())
    var ok = entry[_LoadSound, "create_sound_load"]()(
        address(path), sound.address(), layout_of[Sound]() + 1, error.address()
    )
    assert_false(ok)
    assert_equal(error^.take(), DIFFERENT_VERSION)
    assert_false(Bool(sound^.take()))
    _ = path^


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
