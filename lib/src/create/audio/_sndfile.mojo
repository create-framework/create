"""Raw `libsndfile` bindings via `std.ffi._DLHandle`, decoding OGG, FLAC,
and the rest (anything but WAV, which stays on the zero-dependency
`SDL_LoadWAV` path in `_sdl_audio.mojo`, and MP3, which it recognises and hands
to `_mpg123.mojo`), and encoding WAV, FLAC, OGG, and MP3 for `Sound.save`. Same
idiom as `_sdl_audio.mojo`: opaque `Int` handles, own `_DLHandle`, raise with the library's own error string on every failure.

`SF_INFO` (from `sndfile.h`) is
`{ sf_count_t frames; int samplerate; int channels; int format; int sections; int seekable; }`
-- `sf_count_t` is `int64_t`, so `frames` sits at offset 0 (8 bytes),
`samplerate`/`channels`/`format`/`sections`/`seekable` are 4-byte `int`s
starting at offset 8, and the struct is 8-byte aligned (32 bytes total, one
int's worth of trailing padding).
"""

from std.ffi import _DLHandle

from create._bytes import cstr as _cstr
from create._library import load_library
from ._mpg123 import MPG123
from ._pcm import _append_pcm

comptime SFM_READ: Int32 = 0x10
comptime SFM_WRITE: Int32 = 0x20
comptime _SF_INFO_SIZE = 32
comptime _OFF_SAMPLERATE = 8
comptime _OFF_CHANNELS = 12
comptime _OFF_FORMAT = 16
comptime _CHUNK_FRAMES = 4096
"""How many frames are read or written in one call. libvorbis encodes all of
a call's frames on the stack, so a long sound in one call overflows it."""
comptime _VORBIS_MAX_CHANNELS = 255
comptime _VORBIS_MAX_SAMPLE_RATE = 200000
"""The most libvorbis encodes, in samples a second."""

# `SF_INFO.format`: a container's major format with an encoding's subtype.
comptime _SF_FORMAT_WAV: Int32 = 0x010000
comptime _SF_FORMAT_FLAC: Int32 = 0x170000
comptime _SF_FORMAT_OGG: Int32 = 0x200000
comptime _SF_FORMAT_MPEG: Int32 = 0x230000
comptime _SF_FORMAT_CONTAINER: Int32 = 0x0FFF0000
"""The bits of a format that hold its container's."""
comptime _SF_FORMAT_PCM_16: Int32 = 0x0002
comptime _SF_FORMAT_VORBIS: Int32 = 0x0060
comptime _SF_FORMAT_MPEG_LAYER_III: Int32 = 0x0082


def _is_mp3_sample_rate(sample_rate: Int) -> Bool:
    """Whether MPEG layer III has a place for `sample_rate`."""
    for rate in [8000, 11025, 12000, 16000, 22050, 24000, 32000, 44100, 48000]:
        if sample_rate == rate:
            return True
    return False


def sound_format(path: String) -> Int32:
    """The format a sound saved to `path` is written in, chosen by its
    extension, in any case: `.wav` and `.flac` hold 16-bit samples, `.ogg`
    Vorbis, and `.mp3` MPEG layer III. `0` for any other extension."""
    var lowered = path.lower()
    if lowered.endswith(".wav"):
        return _SF_FORMAT_WAV | _SF_FORMAT_PCM_16
    if lowered.endswith(".flac"):
        return _SF_FORMAT_FLAC | _SF_FORMAT_PCM_16
    if lowered.endswith(".ogg"):
        return _SF_FORMAT_OGG | _SF_FORMAT_VORBIS
    if lowered.endswith(".mp3"):
        return _SF_FORMAT_MPEG | _SF_FORMAT_MPEG_LAYER_III
    return 0


struct SndFile:
    var lib: _DLHandle

    def __init__(out self) raises:
        try:
            self.lib = load_library("libsndfile", 1)
        except:
            raise Error(
                "cannot start the sound decoder (libsndfile unavailable)"
            )

    def load(self, path: String) raises -> Tuple[List[Int16], Int32, Int32]:
        """Decode an audio file to interleaved S16 PCM. Returns (samples, channels, sample_rate).
        """
        var info = List[UInt8](length=_SF_INFO_SIZE, fill=0)
        var cpath = _cstr(path)
        var handle = self.lib.call["sf_open", Int](
            cpath.unsafe_ptr(), SFM_READ, info.unsafe_ptr()
        )
        if handle == 0:
            var err = self.lib.call[
                "sf_strerror", Pointer[UInt8, MutUntrackedOrigin]
            ](Int(0))
            raise Error(
                "cannot decode the sound (",
                String(unsafe_from_utf8_ptr=err),
                ")",
            )

        var samplerate = (
            info.unsafe_ptr()
            .unsafe_offset(_OFF_SAMPLERATE)
            .unsafe_bitcast[Int32]()[]
        )
        var channels = (
            info.unsafe_ptr()
            .unsafe_offset(_OFF_CHANNELS)
            .unsafe_bitcast[Int32]()[]
        )

        var format = (
            info.unsafe_ptr()
            .unsafe_offset(_OFF_FORMAT)
            .unsafe_bitcast[Int32]()[]
        )
        if format & _SF_FORMAT_CONTAINER == _SF_FORMAT_MPEG:
            _ = self.lib.call["sf_close", Int32](handle)
            return MPG123().load(path)

        # Read until there is no more, rather than as many frames as the header
        # says: a FLAC written to a pipe doesn't say, and a header can be wrong.
        var samples = List[Int16]()
        var chunk = List[Float32](length=_CHUNK_FRAMES * Int(channels), fill=0)
        var read_frames: Int64
        while True:
            read_frames = self.lib.call["sf_readf_float", Int64](
                handle, chunk.unsafe_ptr(), Int64(_CHUNK_FRAMES)
            )
            if read_frames <= 0:
                break
            _append_pcm(samples, chunk, Int(read_frames) * Int(channels))
        if read_frames < 0 or self.lib.call["sf_error", Int32](handle) != 0:
            var reason = self.lib.call[
                "sf_strerror", Pointer[UInt8, MutUntrackedOrigin]
            ](handle)
            var detail = String(unsafe_from_utf8_ptr=reason)
            _ = self.lib.call["sf_close", Int32](handle)
            raise Error("cannot read the samples (", detail, ")")
        _ = self.lib.call["sf_close", Int32](handle)

        return samples^, channels, samplerate

    def save(
        self,
        path: String,
        samples: List[Int16],
        channels: Int,
        sample_rate: Int,
        format: Int32,
    ) raises:
        """Encode interleaved S16 PCM to `path` in `format`, from
        `sound_format`, and close it. A failure leaves whatever was written
        for the caller to remove.

        The samples go in as floats, which `libsndfile` scales back by 32767
        for a 16-bit file, so every sample of a WAV or FLAC is kept. Its
        MP3 encoder garbles 16-bit stereo samples written as integers.
        """
        # `sf_open` accepts a sound Vorbis can't hold. The first write then
        # fails, and `sf_close` crashes on the encoder that never started.
        if format & _SF_FORMAT_CONTAINER == _SF_FORMAT_OGG:
            if channels > _VORBIS_MAX_CHANNELS:
                raise Error(
                    "cannot encode the sound (OGG holds at most ",
                    _VORBIS_MAX_CHANNELS,
                    " channels, got ",
                    channels,
                    ")",
                )
            if sample_rate > _VORBIS_MAX_SAMPLE_RATE:
                raise Error(
                    "cannot encode the sound (OGG holds at most ",
                    _VORBIS_MAX_SAMPLE_RATE,
                    " samples a second, got ",
                    sample_rate,
                    ")",
                )
        var info = List[UInt8](length=_SF_INFO_SIZE, fill=0)
        var base = info.unsafe_ptr()
        base.unsafe_offset(_OFF_SAMPLERATE).unsafe_bitcast[Int32]()[] = Int32(
            sample_rate
        )
        base.unsafe_offset(_OFF_CHANNELS).unsafe_bitcast[Int32]()[] = Int32(
            channels
        )
        base.unsafe_offset(_OFF_FORMAT).unsafe_bitcast[Int32]()[] = format
        var cpath = _cstr(path)
        var handle = self.lib.call["sf_open", Int](
            cpath.unsafe_ptr(), SFM_WRITE, info.unsafe_ptr()
        )
        if handle == 0:
            if (
                format & _SF_FORMAT_CONTAINER == _SF_FORMAT_MPEG
                and not _is_mp3_sample_rate(sample_rate)
            ):
                raise Error(
                    (
                        "cannot encode the sound (MP3 holds only 8000, 11025,"
                        " 12000, 16000, 22050, 24000, 32000, 44100, or 48000"
                        " samples a second, got "
                    ),
                    sample_rate,
                    ")",
                )
            var err = self.lib.call[
                "sf_strerror", Pointer[UInt8, MutUntrackedOrigin]
            ](Int(0))
            raise Error(
                "cannot encode the sound (",
                String(unsafe_from_utf8_ptr=err),
                ")",
            )

        var frames = len(samples) // channels
        var floats = List[Float32](length=_CHUNK_FRAMES * channels, fill=0.0)
        var start = 0
        while start < frames:
            var count = min(_CHUNK_FRAMES, frames - start)
            for i in range(count * channels):
                floats[i] = Float32(samples[start * channels + i]) / 32767.0
            var written = self.lib.call["sf_writef_float", Int64](
                handle, floats.unsafe_ptr(), Int64(count)
            )
            if written != Int64(count):
                var reason = self.lib.call[
                    "sf_strerror", Pointer[UInt8, MutUntrackedOrigin]
                ](handle)
                var detail = String(unsafe_from_utf8_ptr=reason)
                _ = self.lib.call["sf_close", Int32](handle)
                raise Error("cannot write the samples (", detail, ")")
            start += count
        # Closing finishes the file: an encoder writes what it holds back.
        if self.lib.call["sf_close", Int32](handle) != 0:
            raise Error("cannot write the samples")
