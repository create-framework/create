"""Raw `libmpg123` bindings via `std.ffi._DLHandle`, decoding MP3. Same idiom
as `_sndfile.mojo`, whose own MP3 decoder is libmpg123 too, but stops at the
length libmpg123 gives for the file. A file without a Xing header doesn't say
its length, and one guessed from the first frame's bitrate is wrong where the
bitrate varies. Here a file is decoded until it ends, whatever its length is
given as.
"""

from std.ffi import _DLHandle

from create._bytes import cstr as _cstr
from create._library import load_library
from ._pcm import _append_pcm

comptime _OK: Int32 = 0
comptime _DONE: Int32 = -12
comptime _ADD_FLAGS: Int32 = 2
"""`MPG123_ADD_FLAGS`: the parameter that turns flags on."""
comptime _RESYNC_LIMIT: Int32 = 14
"""`MPG123_RESYNC_LIMIT`: the parameter for how many bytes that aren't MP3 to
look past for more that are, before giving up with an error."""
comptime _FLAGS = 0x20 | 0x400 | 0x1000000
"""`MPG123_QUIET`, which prints nothing; `MPG123_FORCE_FLOAT`, which decodes to
`Float32`; and `MPG123_NO_FRANKENSTEIN`, which ends at a change of format rather
than decode what follows as if it were the same sound. Removing an encoder's
padding (`MPG123_GAPLESS`) is on by default."""
comptime _CHUNK_SAMPLES = 8192


struct MPG123:
    var lib: _DLHandle

    def __init__(out self) raises:
        try:
            self.lib = load_library("libmpg123", 0)
        except:
            raise Error("cannot start the MP3 decoder (libmpg123 unavailable)")

    def load(self, path: String) raises -> Tuple[List[Int16], Int32, Int32]:
        """Decode an MP3 file to interleaved S16 PCM. Returns (samples,
        channels, sample_rate)."""
        # Needed before 1.27, and does nothing from then on.
        _ = self.lib.call["mpg123_init", Int32]()
        var handle = self.lib.call["mpg123_new", Int](Int(0), Int(0))
        if handle == 0:
            raise Error("cannot start the MP3 decoder")
        try:
            var decoded = self._decode(handle, path)
            self.lib.call["mpg123_delete"](handle)
            return decoded^
        except e:
            self.lib.call["mpg123_delete"](handle)
            raise e^

    def _decode(
        self, handle: Int, path: String
    ) raises -> Tuple[List[Int16], Int32, Int32]:
        var rate = List[Int](length=1, fill=0)
        var channels = List[Int32](length=1, fill=0)
        var encoding = List[Int32](length=1, fill=0)
        var cpath = _cstr(path)
        if (
            self.lib.call["mpg123_param2", Int32](
                handle, _ADD_FLAGS, Int(_FLAGS), Float64(0)
            )
            != _OK
            # -1 looks to the end of the file, so a tag there ends the sound.
            or self.lib.call["mpg123_param2", Int32](
                handle, _RESYNC_LIMIT, Int(-1), Float64(0)
            )
            != _OK
            or self.lib.call["mpg123_open", Int32](handle, cpath.unsafe_ptr())
            != _OK
            or self.lib.call["mpg123_getformat", Int32](
                handle,
                rate.unsafe_ptr(),
                channels.unsafe_ptr(),
                encoding.unsafe_ptr(),
            )
            != _OK
        ):
            raise Error("cannot decode the sound (", self._reason(handle), ")")

        var samples = List[Int16]()
        var chunk = List[Float32](length=_CHUNK_SAMPLES, fill=0)
        var bytes = List[Int](length=1, fill=0)
        var status = _OK
        while status == _OK:
            status = self.lib.call["mpg123_read", Int32](
                handle,
                chunk.unsafe_ptr(),
                _CHUNK_SAMPLES * 4,
                bytes.unsafe_ptr(),
            )
            _append_pcm(samples, chunk, bytes[0] // 4)
        if status != _DONE:
            raise Error("cannot read the samples (", self._reason(handle), ")")
        return samples^, channels[0], Int32(rate[0])

    def _reason(self, handle: Int) -> String:
        """The library's explanation of the last failure."""
        return String(
            unsafe_from_utf8_ptr=self.lib.call[
                "mpg123_strerror", Pointer[UInt8, MutUntrackedOrigin]
            ](handle)
        )
