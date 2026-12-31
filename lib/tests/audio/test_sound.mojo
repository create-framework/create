from std.os import makedirs
from std.os.path import exists
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)
from _saves import partial_files, remove_saved
from create.audio import Sound
from create.audio.sound import _LoadSound, _SaveSound
from create._native import (
    DIFFERENT_VERSION,
    Slot,
    address,
    entry,
    layout_of,
)
from create.files import source_path
from create.math import TAU, sin

comptime SCRATCH = "/tmp/create_test_sound/"


def _fixture(name: String) -> String:
    return source_path("../fixtures/" + name)


def _scratch(name: String) raises -> String:
    makedirs(SCRATCH, exist_ok=True)
    var path = SCRATCH + name
    remove_saved(path)
    return path


def _stereo_tone() -> Sound:
    """A quarter of a second of 440 Hz on the left and 660 Hz on the right,
    at 22050 samples a second."""
    var samples = List[Float64](capacity=11025)
    for i in range(5512):
        var t = Float64(i) / 22050.0
        samples.append(0.5 * sin(TAU * 440.0 * t))
        samples.append(0.25 * sin(TAU * 660.0 * t))
    return Sound.from_samples(samples, channels=2, sample_rate=22050)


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


def test_from_samples_takes_nan_as_silence() raises -> None:
    var zero: Float64 = 0
    var s = Sound.from_samples([zero / zero, 1.0])
    assert_equal(s._samples[][0], 0)
    assert_equal(s._samples[][1], 32767)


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
    var s = Sound(_samples=[Int16.min], _channels=1, _sample_rate=8000)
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


def test_load_a_flac_that_does_not_give_its_length() raises -> None:
    # A FLAC written to a pipe holds 0 for its frame count, which is unknown
    # when its header is written.
    var sound = _stereo_tone()
    var path = _scratch("unknown_length.flac")
    sound.save(path)
    var data: List[UInt8]
    with open(path, "r") as file:
        data = file.read_bytes()
    # The count is the low 4 bits of byte 21 and the 4 bytes after it.
    data[21] &= 0xF0
    for i in range(22, 26):
        data[i] = 0
    with open(path, "w") as file:
        file.write_bytes(data)
    var loaded = Sound.load(path)
    assert_equal(loaded.channels(), 2)
    assert_equal(loaded.frame_count(), sound.frame_count())
    for i in range(len(sound._samples[])):
        assert_equal(loaded._samples[][i], sound._samples[][i])


def test_load_a_variable_bitrate_mp3_that_does_not_give_its_length() raises -> (
    None
):
    # vbr_no_length.mp3 is 0.3 seconds of noise, whose frames are large, then
    # 2 seconds of a quiet tone, whose frames are small, with no Xing header:
    # its length guessed from its first frame is far too short.
    var s = Sound.load(_fixture("vbr_no_length.mp3"))
    assert_equal(s.channels(), 1)
    assert_equal(s.sample_rate(), 22050)
    assert_true(s.duration() >= 2.3, String(s.duration()))


def test_load_an_mp3_with_other_data_at_its_end() raises -> None:
    var data: List[UInt8]
    with open(_fixture("vbr_no_length.mp3"), "r") as file:
        data = file.read_bytes()
    for _ in range(5000):
        data.append(0)
    var path = _scratch("trailing.mp3")
    with open(path, "w") as file:
        file.write_bytes(data)
    assert_equal(
        Sound.load(path).frame_count(),
        Sound.load(_fixture("vbr_no_length.mp3")).frame_count(),
    )


def test_load_clips_a_peak_above_full_scale() raises -> None:
    # OGG and MP3 give back a wave clipped at full scale with peaks a little
    # above it. Wrapped round, one would jump to the other end of the range.
    var samples = List[Float64](capacity=22050)
    for i in range(22050):
        samples.append(3.0 * sin(TAU * 200.0 * Float64(i) / 44100.0))
    var sound = Sound.from_samples(samples)
    for extension in [".ogg", ".mp3"]:
        var path = _scratch(String("loud", extension))
        sound.save(path)
        var loaded = Sound.load(path)
        var peak = 0.0
        var jump = 0.0
        for frame in range(1, loaded.frame_count()):
            var sample = loaded.sample(frame)
            peak = max(peak, abs(sample))
            jump = max(jump, abs(sample - loaded.sample(frame - 1)))
        assert_equal(peak, 1.0)
        assert_true(jump < 0.5, String(extension, ": ", jump))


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


def test_save_as_wav_or_flac_keeps_every_sample() raises -> None:
    var sound = _stereo_tone()
    for extension in [".wav", ".FLAC"]:
        var path = _scratch(String("tone", extension))
        sound.save(path)
        var saved = Sound.load(path)
        assert_equal(saved.channels(), 2)
        assert_equal(saved.sample_rate(), 22050)
        assert_equal(saved.frame_count(), sound.frame_count())
        for i in range(len(sound._samples[])):
            assert_equal(saved._samples[][i], sound._samples[][i])


def test_save_as_ogg_or_mp3_keeps_the_sound_close() raises -> None:
    # Both formats lose a little, and MP3 pads the start, so compare the
    # loudness rather than the samples.
    var sound = _stereo_tone()
    for extension in [".ogg", ".mp3"]:
        var path = _scratch(String("tone", extension))
        sound.save(path)
        var saved = Sound.load(path)
        assert_equal(saved.channels(), 2)
        assert_equal(saved.sample_rate(), 22050)
        assert_true(saved.frame_count() >= sound.frame_count())
        var peak = 0.0
        for frame in range(saved.frame_count()):
            peak = max(peak, abs(saved.sample(frame)))
        assert_true(abs(peak - 0.5) < 0.05, String(extension, ": ", peak))


def test_save_a_minute_as_ogg() raises -> None:
    # The Vorbis encoder works on the stack, so a long sound written whole
    # overflows it.
    var samples = List[Float64](capacity=60 * 44100 * 2)
    for i in range(60 * 44100):
        var value = 0.5 * sin(TAU * 440.0 * Float64(i) / 44100.0)
        samples.append(value)
        samples.append(value)
    var path = _scratch("minute.ogg")
    Sound.from_samples(samples, channels=2).save(path)
    assert_equal(Sound.load(path).frame_count(), 60 * 44100)


def test_save_replaces_a_file_and_leaves_nothing_beside_it() raises -> None:
    var path = _scratch("replaced.wav")
    with open(path, "w") as file:
        file.write("not a sound")
    _stereo_tone().save(path)
    assert_equal(Sound.load(path).frame_count(), 5512)
    assert_equal(len(partial_files(path)), 0)


def test_save_creates_missing_folders() raises -> None:
    var path = _scratch("new/folder/tone.wav")
    _stereo_tone().save(path)
    assert_equal(Sound.load(path).channels(), 2)


def test_save_to_a_folder_raises_naming_the_file() raises -> None:
    var path = String(SCRATCH, "a-folder.wav")
    makedirs(path, exist_ok=True)
    with assert_raises(
        contains=String(
            "Sound.save: cannot replace the file (is a directory): ", path
        )
    ):
        _stereo_tone().save(path)
    assert_equal(len(partial_files(path)), 0)


def test_save_of_a_sound_the_format_cannot_hold_raises() raises -> None:
    # MP3 has no place for 1000 samples a second.
    var path = _scratch("slow.mp3")
    var samples: List[Float64] = [0.0, 0.5, -0.5, 0.0]
    try:
        Sound.from_samples(samples, sample_rate=1000).save(path)
    except e:
        var message = String(e)
        assert_equal(
            message,
            String(
                (
                    "Sound.save: cannot encode the sound (MP3 holds only 8000,"
                    " 11025, 12000, 16000, 22050, 24000, 32000, 44100, or 48000"
                    " samples a second, got 1000): "
                ),
                path,
            ),
        )
        assert_false(exists(path))
        assert_equal(len(partial_files(path)), 0)
        return
    raise Error("expected Sound.save to raise")


def _assert_ogg_refused(sound: Sound, reason: String) raises -> None:
    var path = _scratch("refused.ogg")
    with assert_raises(
        contains=String(
            "Sound.save: cannot encode the sound (", reason, "): ", path
        )
    ):
        sound.save(path)
    assert_false(exists(path))
    assert_equal(len(partial_files(path)), 0)


def test_save_as_ogg_past_its_limits_raises() raises -> None:
    # libsndfile opens these files, then crashes closing them.
    var rate = "OGG holds at most 200000 samples a second, got "
    var mono = List[Float64](length=100, fill=0.5)
    _assert_ogg_refused(
        Sound.from_samples(mono, sample_rate=384000), rate + "384000"
    )
    _assert_ogg_refused(
        Sound.from_samples(mono, sample_rate=200001), rate + "200001"
    )
    _assert_ogg_refused(
        Sound.from_samples(List[Float64](), sample_rate=384000),
        rate + "384000",
    )
    var channels = "OGG holds at most 255 channels, got "
    for count in [256, 300]:
        var samples = List[Float64](length=count * 10, fill=0.5)
        _assert_ogg_refused(
            Sound.from_samples(samples, channels=count),
            String(channels, count),
        )


def test_save_as_ogg_at_its_limits() raises -> None:
    var samples = List[Float64](length=255 * 100, fill=0.5)
    var path = _scratch("limits.ogg")
    Sound.from_samples(samples, channels=255, sample_rate=200000).save(path)
    var saved = Sound.load(path)
    assert_equal(saved.channels(), 255)
    assert_equal(saved.sample_rate(), 200000)
    assert_equal(saved.frame_count(), 100)


def test_save_keeps_the_extremes() raises -> None:
    var samples: List[Float64] = [-1.0, 1.0, 0.0]
    var path = _scratch("extremes.wav")
    Sound.from_samples(samples).save(path)
    var saved = Sound.load(path)
    for i in range(3):
        assert_equal(saved.sample(i), samples[i])


def test_a_save_from_another_layout_is_refused() raises -> None:
    var sound = _stereo_tone()
    var path = String("/nonexistent/a.wav")
    var error = Slot(String())
    var ok = entry[_SaveSound, "create_sound_save"]()(
        address(sound), address(path), layout_of[Sound]() + 1, error.address()
    )
    assert_false(ok)
    assert_equal(error^.take(), DIFFERENT_VERSION)
    _ = sound^
    _ = path^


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
