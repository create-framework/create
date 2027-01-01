"""Raw SDL3 audio bindings via `std.ffi._DLHandle`.

Internal only: nothing here is re-exported from the package `__init__`.
Mirrors the FFI idiom of `create/app/_platform/_sdl.mojo`: opaque `Int` handles
for everything SDL returns a pointer for, `get_error()` on every failure, and
its own `load_library("libSDL3", 0)` rather than importing the window's, since
`audio` has no business depending on the platform window. A second `dlopen`
of the same shared object returns the same handle, and SDL ref-counts
`SDL_InitSubSystem`/`SDL_QuitSubSystem` per subsystem, so `SDL_INIT_AUDIO`
here coexists safely with the window's `SDL_INIT_VIDEO`.

`SDL_AudioSpec` is `{ SDL_AudioFormat format; int channels; int freq; }`:
three packed 4-byte fields, no padding (verified against
`SDL3/SDL_audio.h`). Everywhere a `SDL_AudioSpec*` is needed, a
`List[Int32](length=3)` stands in for it.

A call on a live stream, such as `lock` or `set_gain`, doesn't raise: SDL
refuses one only for a null stream or a value out of range, which `Audio` and
`Microphone` never pass, so a refusal is a bug of Create's, and asserted.

`SDL_LoadWAV`'s `Uint8 **audio_buf` out-param is a pointer-to-pointer, one
level deeper than any existing binding handles. It's read back with
`Pointer[UInt8, MutUntrackedOrigin](unsafe_from_address=...)`.
"""

from std.ffi import _DLHandle
from std.memory import unsafe_memcpy

from create._bytes import cstr as _cstr
from create._library import load_library

comptime SDL_INIT_AUDIO: UInt32 = 0x00000010
comptime SDL_AUDIO_S16: Int32 = 0x8010
comptime SDL_AUDIO_F32: Int32 = 0x8120
comptime SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK: UInt32 = 0xFFFFFFFF
comptime SDL_AUDIO_DEVICE_DEFAULT_RECORDING: UInt32 = 0xFFFFFFFE
comptime SDL_HINT_OVERRIDE: Int32 = 2

comptime PutAudioStreamData = def(Int, Int, Int32) thin abi("C") -> Bool
"""`SDL_PutAudioStreamData(stream, buf, len)`, as a function pointer: what an
audio stream callback calls, on SDL's audio thread, where no `_DLHandle` is."""
comptime FlushAudioStream = def(Int) thin abi("C") -> Bool
"""`SDL_FlushAudioStream(stream)`, as a function pointer, for the same
reason."""
comptime GetAudioStreamData = def(Int, Int, Int32) thin abi("C") -> Int32
"""`SDL_GetAudioStreamData(stream, buf, len)`, as a function pointer, for a
recording stream's callback: the bytes it took, or -1."""
comptime MutexCall = def(Int) thin abi("C") -> None
"""`SDL_LockMutex(mutex)`, `SDL_UnlockMutex` or `SDL_DestroyMutex`, as a
function pointer, for a callback on the audio thread and a destructor."""
comptime AudioPostmixCallback = def(Int, Int, Int, Int32) thin abi("C") -> None
"""`SDL_AudioPostmixCallback(userdata, spec, buffer, buflen)`: the device's
mix, `buflen` bytes of `Float32`, after every stream is mixed in."""
comptime AudioStreamCallback = def(Int, Int, Int32, Int32) thin abi("C") -> None
"""`SDL_AudioStreamCallback(userdata, stream, additional_amount,
total_amount)`."""


struct SDLAudio:
    """Thin wrapper over the dynamically-loaded SDL3 library's audio API."""

    var lib: _DLHandle

    def __init__(out self) raises:
        try:
            self.lib = load_library("libSDL3", 0)
        except:
            raise Error("cannot use audio (SDL library unavailable)")

    def get_error(self) raises -> String:
        var ptr = self.lib.call[
            "SDL_GetError", Pointer[UInt8, MutUntrackedOrigin]
        ]()
        return String(unsafe_from_utf8_ptr=ptr)

    def init(self) raises:
        if not self.lib.call["SDL_InitSubSystem", Bool](SDL_INIT_AUDIO):
            raise Error("cannot start audio (", self.get_error(), ")")

    def start(self) raises -> UInt32:
        """Start the audio subsystem and open a device on the default
        playback device, or raise with the subsystem left stopped."""
        self.init()
        try:
            return self.open_device()
        except e:
            self.quit()
            raise e^

    def start_silent(self) raises -> UInt32:
        """`start` on SDL's dummy driver, which plays to nowhere: for a
        machine with no audio device, or none SDL can open."""
        var hint = String("SDL_AUDIO_DRIVER")
        var driver = String("dummy")
        _ = self.lib.call["SDL_SetHintWithPriority", Bool](
            hint.as_c_string_span().ptr(),
            driver.as_c_string_span().ptr(),
            SDL_HINT_OVERRIDE,
        )
        try:
            var device = self.start()
            _ = self.lib.call["SDL_ResetHint", Bool](
                hint.as_c_string_span().ptr()
            )
            return device
        except e:
            _ = self.lib.call["SDL_ResetHint", Bool](
                hint.as_c_string_span().ptr()
            )
            raise e^

    def init_silent(self) raises:
        """`init` on SDL's dummy driver, for a machine where no other driver
        starts."""
        var hint = String("SDL_AUDIO_DRIVER")
        var driver = String("dummy")
        _ = self.lib.call["SDL_SetHintWithPriority", Bool](
            hint.as_c_string_span().ptr(),
            driver.as_c_string_span().ptr(),
            SDL_HINT_OVERRIDE,
        )
        try:
            self.init()
        except e:
            _ = self.lib.call["SDL_ResetHint", Bool](
                hint.as_c_string_span().ptr()
            )
            raise e^
        _ = self.lib.call["SDL_ResetHint", Bool](hint.as_c_string_span().ptr())

    def quit(self) raises:
        self.lib.call["SDL_QuitSubSystem"](SDL_INIT_AUDIO)

    def load_wav(self, path: String) raises -> Tuple[List[Int16], Int32, Int32]:
        """Load a WAV file, converted to `SDL_AUDIO_S16` whatever its own
        sample format. Returns (samples, channels, sample_rate)."""
        var spec = List[Int32](length=3, fill=0)
        var buf_out = List[Int](length=1, fill=0)
        var len_out = List[Int32](length=1, fill=0)
        var cpath = _cstr(path)

        if not self.lib.call["SDL_LoadWAV", Bool](
            cpath.unsafe_ptr(),
            spec.unsafe_ptr(),
            buf_out.unsafe_ptr(),
            len_out.unsafe_ptr(),
        ):
            raise Error("cannot decode the WAV (", self.get_error(), ")")

        if spec[0] != SDL_AUDIO_S16:
            var target = List[Int32](length=3, fill=0)
            target[0] = SDL_AUDIO_S16
            target[1] = spec[1]
            target[2] = spec[2]
            var converted = List[Int](length=1, fill=0)
            var converted_len = List[Int32](length=1, fill=0)
            var ok = self.lib.call["SDL_ConvertAudioSamples", Bool](
                spec.unsafe_ptr(),
                buf_out[0],
                len_out[0],
                target.unsafe_ptr(),
                converted.unsafe_ptr(),
                converted_len.unsafe_ptr(),
            )
            self.lib.call["SDL_free"](buf_out[0])
            if not ok:
                raise Error(
                    "cannot convert the WAV samples (", self.get_error(), ")"
                )
            buf_out[0] = converted[0]
            len_out[0] = converted_len[0]

        var samples = List[Int16](length=Int(len_out[0]) // 2, fill=0)
        if len(samples) > 0:  # SDL gives a null buffer for no samples
            unsafe_memcpy(
                dest=samples.unsafe_ptr().unsafe_bitcast[UInt8](),
                src=Pointer[UInt8, MutUntrackedOrigin](
                    unsafe_from_address=buf_out[0]
                ),
                count=len(samples) * 2,
            )
        self.lib.call["SDL_free"](buf_out[0])
        return samples^, spec[1], spec[2]

    def open_device(self) raises -> UInt32:
        """Open a logical device on the default playback device, in its own
        preferred format. It starts unpaused; streams bound to it mix."""
        var device = self.lib.call["SDL_OpenAudioDevice", UInt32](
            SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, Int(0)
        )
        if device == 0:
            raise Error(
                "cannot open the playback device (", self.get_error(), ")"
            )
        return device

    def device_sample_rate(self, device: UInt32) -> Int:
        """The sample rate `device` mixes at, or 48000 if SDL can't say."""
        var spec = List[Int32](length=3, fill=0)
        var frames = List[Int32](length=1, fill=0)
        if (
            self.lib.call["SDL_GetAudioDeviceFormat", Bool](
                device, spec.unsafe_ptr(), frames.unsafe_ptr()
            )
            and spec[2] > 0
        ):
            return Int(spec[2])
        return 48000

    def close_device(self, device: UInt32):
        self.lib.call["SDL_CloseAudioDevice"](device)

    def pause_device(self, device: UInt32) raises:
        if not self.lib.call["SDL_PauseAudioDevice", Bool](device):
            raise Error(
                "cannot pause the playback device (", self.get_error(), ")"
            )

    def resume_device(self, device: UInt32) raises:
        if not self.lib.call["SDL_ResumeAudioDevice", Bool](device):
            raise Error(
                "cannot resume the playback device (", self.get_error(), ")"
            )

    def create_stream(
        self, format: Int32, channels: Int32, sample_rate: Int32
    ) raises -> Int:
        """A stream taking samples in this format; binding it to a device
        sets its output side to the device's format."""
        var spec = List[Int32](length=3, fill=0)
        spec[0] = format
        spec[1] = channels
        spec[2] = sample_rate
        var stream = self.lib.call["SDL_CreateAudioStream", Int](
            spec.unsafe_ptr(), Int(0)
        )
        if stream == 0:
            raise Error(
                "cannot create a playback stream (", self.get_error(), ")"
            )
        return stream

    def bind_stream(self, device: UInt32, stream: Int) raises:
        if not self.lib.call["SDL_BindAudioStream", Bool](device, stream):
            raise Error(
                "cannot connect the playback stream to the device (",
                self.get_error(),
                ")",
            )

    def unbind_stream(self, stream: Int):
        self.lib.call["SDL_UnbindAudioStream"](stream)

    def set_gain(self, stream: Int, gain: Float32):
        var ok = self.lib.call["SDL_SetAudioStreamGain", Bool](stream, gain)
        debug_assert(ok, "SDL cannot set the gain of a live stream")

    def set_frequency_ratio(self, stream: Int, ratio: Float32):
        var ok = self.lib.call["SDL_SetAudioStreamFrequencyRatio", Bool](
            stream, ratio
        )
        debug_assert(ok, "SDL cannot set the speed of a live stream")

    def frequency_ratio(self, stream: Int) raises -> Float32:
        var ratio = self.lib.call["SDL_GetAudioStreamFrequencyRatio", Float32](
            stream
        )
        if ratio == 0:
            raise Error(
                "cannot read the playback speed (", self.get_error(), ")"
            )
        return ratio

    def gain(self, stream: Int) raises -> Float32:
        var gain = self.lib.call["SDL_GetAudioStreamGain", Float32](stream)
        if gain < 0:
            raise Error(
                "cannot read the playback volume (", self.get_error(), ")"
            )
        return gain

    def drained(self, stream: Int) -> Bool:
        """Whether `stream` has nothing left to give the device: no input
        waiting and no converted output. A failed query counts as drained."""
        return (
            self.lib.call["SDL_GetAudioStreamQueued", Int32](stream) <= 0
            and self.lib.call["SDL_GetAudioStreamAvailable", Int32](stream) <= 0
        )

    def queued(self, stream: Int) -> Int:
        """The bytes of input `stream` still holds, which the device hasn't
        taken."""
        return max(
            Int(self.lib.call["SDL_GetAudioStreamQueued", Int32](stream)), 0
        )

    def put_function(self) -> PutAudioStreamData:
        return self.lib.get_function[PutAudioStreamData](
            "SDL_PutAudioStreamData"
        )

    def flush_function(self) -> FlushAudioStream:
        return self.lib.get_function[FlushAudioStream]("SDL_FlushAudioStream")

    def open_recording(
        self, sample_rate: Int32, callback: AudioStreamCallback, userdata: Int
    ) raises -> Int:
        """A stream from the default recording device, mono `Float32` at
        `sample_rate`, calling `callback` on the audio thread, with the
        stream locked, as the device records. The device starts paused;
        `resume_stream_device` starts it."""
        var spec = List[Int32](length=3, fill=0)
        spec[0] = SDL_AUDIO_F32
        spec[1] = 1
        spec[2] = sample_rate
        var stream = self.lib.call["SDL_OpenAudioDeviceStream", Int](
            SDL_AUDIO_DEVICE_DEFAULT_RECORDING,
            spec.unsafe_ptr(),
            callback,
            userdata,
        )
        if stream == 0:
            raise Error(
                "cannot open the recording device (", self.get_error(), ")"
            )
        return stream

    def create_recording(self, sample_rate: Int32) raises -> Int:
        """A stream to keep a recording in, bound to no device: it takes mono
        `Float32` and gives back 16-bit samples, at the same rate."""
        var source = List[Int32](length=3, fill=1)
        source[0] = SDL_AUDIO_F32
        source[2] = sample_rate
        var target = source.copy()
        target[0] = SDL_AUDIO_S16
        var stream = self.lib.call["SDL_CreateAudioStream", Int](
            source.unsafe_ptr(), target.unsafe_ptr()
        )
        if stream == 0:
            raise Error("cannot create a recording (", self.get_error(), ")")
        return stream

    def take_samples(self, stream: Int) -> List[Int16]:
        """Every 16-bit sample `stream` holds, taken out of it."""
        _ = self.lib.call["SDL_FlushAudioStream", Bool](stream)
        var samples = List[Int16]()
        while True:
            # SDL counts in an `Int32`, so a very long recording comes in parts.
            var bytes = Int(
                self.lib.call["SDL_GetAudioStreamAvailable", Int32](stream)
            )
            if bytes <= 1:
                return samples^
            var part = List[Int16](length=bytes // 2, fill=0)
            var taken = Int(
                self.lib.call["SDL_GetAudioStreamData", Int32](
                    stream, part.unsafe_ptr(), Int32(len(part) * 2)
                )
            )
            if taken <= 0:
                return samples^
            part.shrink(taken // 2)
            samples.extend(part^)

    def resume_stream_device(self, stream: Int) raises:
        if not self.lib.call["SDL_ResumeAudioStreamDevice", Bool](stream):
            raise Error(
                "cannot start the recording device (", self.get_error(), ")"
            )

    def get_function(self) -> GetAudioStreamData:
        return self.lib.get_function[GetAudioStreamData](
            "SDL_GetAudioStreamData"
        )

    def create_mutex(self) raises -> Int:
        var mutex = self.lib.call["SDL_CreateMutex", Int]()
        if mutex == 0:
            raise Error("cannot create a lock (", self.get_error(), ")")
        return mutex

    def mutex_function(self, name: StaticString) -> MutexCall:
        """`SDL_LockMutex`, `SDL_UnlockMutex` or `SDL_DestroyMutex`, by
        `name`."""
        return self.lib.get_function[MutexCall](String(name))

    def set_postmix_callback(
        self, device: UInt32, callback: AudioPostmixCallback, userdata: Int
    ) raises:
        """Call `callback` on the device's audio thread with each buffer it
        mixes, after the streams are mixed in."""
        if not self.lib.call["SDL_SetAudioPostmixCallback", Bool](
            device, callback, userdata
        ):
            raise Error(
                "cannot listen to the playback device (",
                self.get_error(),
                ")",
            )

    def set_get_callback(
        self, stream: Int, callback: AudioStreamCallback, userdata: Int
    ) raises:
        """Call `callback` on SDL's audio thread, with `stream` locked, each
        time the device wants more of it than is queued."""
        if not self.lib.call["SDL_SetAudioStreamGetCallback", Bool](
            stream, callback, userdata
        ):
            raise Error(
                "cannot set up the stream to request samples (",
                self.get_error(),
                ")",
            )

    def lock(self, stream: Int):
        """Hold `stream`'s lock, which its callback runs under, so the main
        thread can read what the callback writes."""
        var ok = self.lib.call["SDL_LockAudioStream", Bool](stream)
        debug_assert(ok, "SDL cannot lock a live stream")

    def unlock(self, stream: Int):
        var ok = self.lib.call["SDL_UnlockAudioStream", Bool](stream)
        debug_assert(ok, "SDL cannot unlock a live stream")

    def clear_stream(self, stream: Int):
        var ok = self.lib.call["SDL_ClearAudioStream", Bool](stream)
        debug_assert(ok, "SDL cannot clear a live stream")

    def destroy_stream(self, stream: Int):
        self.lib.call["SDL_DestroyAudioStream"](stream)
