from std.memory import OwnedPointer
from std.reflection import call_location

from create._native import DIFFERENT_VERSION, entry, layout_of
from create._stop import _stop
from create.math import Number
from ._analyser import _Analyser, _level_of, _spectrum_of
from ._feed import _Feed
from ._listener import _Listener
from ._tap import _Tap
from .sound import Sound
from .sound_meter import SoundMeter
from .synth import Synth
from ._sdl_audio import AudioStreamCallback, SDLAudio

comptime _Layout = def() thin abi("C") -> Int
"""`create_audio_layout`, as `Audio` reads it."""
comptime _SAMPLE_RATE = 48000
"""The rate the microphone is recorded at; SDL converts the device's own."""


struct Microphone(Movable, SoundMeter):
    """The computer's microphone, listened to: how loud it is, and how strong
    each pitch in it is, for visuals that react to a voice, a clap, or music
    in the room. It can also record what it hears, as a `Sound`.

    Build one in `__init__` and keep it as a field; it listens from then on,
    on SDL's audio thread, whatever the frame rate. `level()` and
    `spectrum()` measure the latest sound, as `Audio`'s do for what plays.
    Where no recording device can be opened, it hears silence rather than
    raising, so the program still runs, and `is_connected` is false. On macOS,
    the system asks the person
    running the program for permission to use the microphone the first
    time.
    """

    var _sdl: SDLAudio
    var _stream: Int
    """The recording stream, or 0 where none could be opened."""
    var _connected: Bool
    """Whether the stream records from a real device, not the silent
    stand-in."""
    var _listener: OwnedPointer[_Listener]
    var _analyser: _Analyser

    def __init__(out self) raises:
        try:
            self._sdl = SDLAudio()
            self._connected = True
            try:
                self._sdl.init()
            except:
                self._connected = False
                self._sdl.init_silent()
        except e:
            raise Error("Microphone: ", e)
        self._analyser = _Analyser(_SAMPLE_RATE)
        self._stream = 0
        var listen: AudioStreamCallback
        try:
            if (
                entry[_Layout, "create_audio_layout"]()()
                != layout_of[_Feed, _Tap, Synth, _Analyser, _Listener]()
            ):
                raise Error(DIFFERENT_VERSION)
            self._listener = OwnedPointer(
                _Listener(self._sdl.get_function(), self._sdl.put_function())
            )
            listen = entry[AudioStreamCallback, "create_microphone_listen"]()
        except e:
            self._sdl.quit()
            raise Error("Microphone: ", e)
        try:
            var stream = self._sdl.open_recording(
                Int32(_SAMPLE_RATE), listen, Int(Pointer(to=self._listener[]))
            )
            self._stream = stream
            self._sdl.resume_stream_device(stream)
        except:
            # No recording device: it hears silence.
            self._connected = False
            if self._stream != 0:
                self._sdl.destroy_stream(self._stream)
                self._stream = 0

    def is_connected(self) -> Bool:
        """Whether it listens to a real microphone: false where none could be
        opened when this `Microphone` was built, so it hears only silence. A
        microphone the system doesn't let the program hear still counts as
        connected."""
        return self._connected

    def start_recording(mut self) raises:
        """Keep everything heard from now on, until `stop_recording` gives it
        as a `Sound`.

        ```mojo
        # In `update`, with `microphone: Microphone` and `voice: Sound` fields:
        if app.input.just_pressed(Key.R):
            self.microphone.start_recording()
        if app.input.just_released(Key.R):
            self.voice = self.microphone.stop_recording()
        ```

        It records whatever the frame rate, and takes about 12 MB of memory a
        minute. A recording already being made is dropped, and a new one
        started. Raises if there is no memory for one.
        """
        var recording: Int
        try:
            recording = self._sdl.create_recording(Int32(_SAMPLE_RATE))
        except e:
            raise Error("Microphone.start_recording: ", e)
        var dropped = self._swap_recording(recording)
        if dropped != 0:
            self._sdl.destroy_stream(dropped)

    def stop_recording(mut self) -> Sound:
        """End the recording being made, and return it: mono, at 48,000
        samples a second. It is empty, lasting 0 seconds, if none was being
        made, or there is no microphone to hear."""
        var samples = List[Int16]()
        var recording = self._swap_recording(0)
        if recording != 0:
            samples = self._sdl.take_samples(recording)
            self._sdl.destroy_stream(recording)
        return Sound(_samples=samples^, _channels=1, _sample_rate=_SAMPLE_RATE)

    def is_recording(self) -> Bool:
        """Whether a recording started by `start_recording` is being made."""
        # Only the main thread writes it, so it is read without the lock.
        return self._listener[].recording != 0

    def _swap_recording(mut self, recording: Int) -> Int:
        """Have the callback record into the stream `recording`, 0 for none,
        and return the one it recorded into before."""
        if self._stream != 0:
            self._sdl.lock(self._stream)
        var before = self._listener[].recording
        self._listener[].recording = recording
        if self._stream != 0:
            self._sdl.unlock(self._stream)
        return before

    def level(mut self) -> Float64:
        """How loud the microphone is, from `0.0`, silent, to `1.0`: the root
        mean square of about the last 20 ms, as `Audio.level()` measures.
        Smoothed over time, as `set_smoothing` sets."""
        self._read()
        try:
            return _level_of(self._analyser)
        except:
            return 0.0

    @always_inline
    def spectrum(mut self, bands: Int = 64) -> List[Float64]:
        """How strong each pitch is in what the microphone hears: `bands`
        numbers from the lowest pitches to the highest, each from `0.0` to
        `1.0`, spaced and measured as `Audio.spectrum()`'s are. The program
        stops unless `bands` is more than 0."""
        if bands < 1:
            _stop(
                "Microphone.spectrum",
                String("bands must be more than 0, got ", bands),
                call_location(),
            )
        self._read()
        try:
            return _spectrum_of(self._analyser, bands)
        except:
            return List[Float64](length=bands, fill=0.0)

    def smoothing(self) -> Float64:
        """How smoothly `level` and `spectrum` follow the sound: the seconds a
        reading takes to move half way to a new one, `0.05` unless set."""
        return self._analyser.smoothing

    @always_inline
    def set_smoothing(mut self, half_life: Number):
        """Set how smoothly `level` and `spectrum` follow the sound, as the
        seconds a reading takes to move half way to a new one. The program
        stops unless `half_life` is 0 or more."""
        var seconds = Float64(half_life)
        if not seconds >= 0.0:  # NaN included
            _stop(
                "Microphone.set_smoothing",
                String("half_life must be 0 or more, got ", seconds),
                call_location(),
            )
        self._analyser.smoothing = seconds

    def _read(mut self):
        """Copy the latest samples, under the stream's lock, which the
        callback writes them under."""
        if self._stream == 0:
            return
        self._sdl.lock(self._stream)
        self._analyser.read(self._listener[].ring)
        self._sdl.unlock(self._stream)

    def __deinit__(deinit self):
        if self._stream != 0:
            self._sdl.destroy_stream(self._stream)
        if self._listener[].recording != 0:
            self._sdl.destroy_stream(self._listener[].recording)
        try:
            self._sdl.quit()
        except:
            pass
        # Freed last: the callback writes into it until the stream is destroyed,
        # and a field used no further is freed before the body runs.
        _ = self._listener^
