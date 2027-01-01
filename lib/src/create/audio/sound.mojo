from std.math import clamp, isfinite, isnan
from std.memory import ArcPointer
from std.reflection import call_location

from std.os import abort

from create._native import (
    DIFFERENT_VERSION,
    Slot,
    address,
    check,
    entry,
    layout_of,
)
from create._path import (
    _caller_relative,
    _file_read_error,
    _open_file,
    _partial_file,
    _remove_if_there,
    _replace_with_partial,
    _sync_file,
)
from create._stop import _stop

from ._sdl_audio import SDLAudio
from ._sndfile import SndFile, sound_format
from ._voice import _Voice
from .synth import Synth
from create.math import Number, OptionalNumber


comptime _Synthesize = def(Int, Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_sound_synthesize`: the addresses of the `Synth` and of the
hold, the sample rate, the address of the `Optional[Sound]` to render
into, and the program's `layout_of[Synth, Sound]()`; `False` if the layouts
differ."""
comptime _CombineSounds = def(Int, Int, Int, Int, Int, Int) thin abi(
    "C"
) -> Bool
"""`create_sound_combine`: the addresses of the two `Sound`s, of the time the
second starts at in the first, below 0 to join it to the end, and of its
volume, the address of the `Optional[Sound]` to write, and the program's
`layout_of[Sound]()`; `False` if the layouts differ."""
comptime _LoadSound = def(Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_sound_load`: the address of the resolved path, of the
`Optional[Sound]` to load into, the program's `layout_of[Sound]()`, and the
address of the error `String`; `False`, having written the error, if the
file can't be read or decoded or the layouts differ."""
comptime _SaveSound = def(Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_sound_save`: the addresses of the `Sound` and of the resolved
path, the program's `layout_of[Sound]()`, and the address of the error
`String`; `False`, having written the error, if the file can't be written or
the layouts differ."""


struct Sound(Copyable, ImplicitlyCopyable, Movable):
    """Decoded samples, the asset, not a playing playback: 16-bit integers,
    channels interleaved, whatever the file held.

    Decoding happens once, at load; `Audio.play` reads the samples without
    touching the file again. Copying one is cheap, like copying an `Image`:
    the copies share the samples, and so does every playback playing it.
    """

    var _samples: ArcPointer[List[Int16]]
    var _channels: Int
    var _sample_rate: Int

    def __init__(
        out self,
        *,
        var _samples: List[Int16],
        _channels: Int,
        _sample_rate: Int,
    ):
        self._samples = ArcPointer(_samples^)
        self._channels = _channels
        self._sample_rate = _sample_rate

    def channels(self) -> Int:
        """How many channels the samples interleave: 1 mono, 2 stereo."""
        return self._channels

    def sample_rate(self) -> Int:
        """Samples per second, per channel."""
        return self._sample_rate

    def frame_count(self) -> Int:
        """How many frames the sound holds: one sample of every channel."""
        return len(self._samples[]) // self._channels

    def duration(self) -> Float64:
        """How long the sound plays, in seconds."""
        return Float64(self.frame_count()) / Float64(self._sample_rate)

    def sample(self, frame: Int, channel: Int = 0) -> Float64:
        """The sample of `channel` in `frame`, from `-1.0` to `1.0`, as
        `from_samples` takes them. Outside the sound it is `0.0`, silence."""
        if (
            frame < 0
            or frame >= self.frame_count()
            or channel < 0
            or channel >= self._channels
        ):
            return 0.0
        var value = self._samples[][frame * self._channels + channel]
        return max(Float64(value) / 32767.0, -1.0)

    @always_inline
    def crop(self, start: Number = 0.0, end: OptionalNumber = None) -> Sound:
        """The part of the sound from `start` to `end` seconds in, or to its
        end if `end` is left out, as a new sound.

        ```mojo
        # In `__init__`: one word of a recording.
        var hello = Sound.load("speech.wav").crop(1.2, 1.9)
        ```

        Only the part inside the sound is kept, so an `end` past its own is
        its end, and a part wholly outside it is empty. Cut in the middle of
        a wave, a sound can click. The program stops unless `start` is
        finite and 0 or more, and `end` is `start` or more.
        """
        var first = Float64(start)
        if not (first >= 0.0 and isfinite(first)):  # NaN included
            _stop(
                "Sound.crop",
                String("start must be finite and 0 or more, got ", first),
                call_location(),
            )
        var last = Float64(end.or_else(max(self.duration(), first)))
        if not last >= first:  # NaN included
            _stop(
                "Sound.crop",
                String(
                    "end must be start or more, got start=",
                    first,
                    ", end=",
                    last,
                ),
                call_location(),
            )
        return self._crop(first, last)

    def _crop(self, start: Float64, end: Float64) -> Sound:
        # Held to the sound first, so a time far past it can't overflow.
        var first = self._frame_at(start) * self._channels
        var last = self._frame_at(end) * self._channels
        return Sound(
            _samples=List[Int16](Span(self._samples[])[first:last]),
            _channels=self._channels,
            _sample_rate=self._sample_rate,
        )

    def _frame_at(self, seconds: Float64) -> Int:
        """The frame `seconds` in, or the one past the last beyond the end."""
        return Int(
            round(min(seconds, self.duration()) * Float64(self._sample_rate))
        )

    def join(self, other: Sound) -> Sound:
        """This sound with `other` after it, as a new sound. Two sounds of
        different kinds join too: the new one has as many channels as the one
        with more, and the higher of their sample rates."""
        return self._combine(other, -1.0, 1.0)

    @always_inline
    def mix(
        self, other: Sound, at: Number = 0.0, volume: Number = 1.0
    ) -> Sound:
        """This sound and `other` playing together, as a new sound, with
        `other` starting `at` seconds in, at `volume`.

        ```mojo
        # In `__init__`: a drum hit with a quieter echo half a second later.
        var echoed = hit.mix(hit, at=0.5, volume=0.4)
        ```

        The new sound lasts until both have ended. Where the two together are
        louder than a sample can hold, they are clipped, which sounds harsh:
        mix in quieter sounds to leave room. The sounds may differ in kind, as
        for `join`. The program stops unless `at` and `volume` are finite and
        0 or more."""
        var seconds = Float64(at)
        if not (seconds >= 0.0 and isfinite(seconds)):  # NaN included
            _stop(
                "Sound.mix",
                String("at must be finite and 0 or more, got ", seconds),
                call_location(),
            )
        var gain = Float64(volume)
        if not (gain >= 0.0 and isfinite(gain)):  # NaN included
            _stop(
                "Sound.mix",
                String("volume must be finite and 0 or more, got ", gain),
                call_location(),
            )
        return self._combine(other, seconds, gain)

    def _combine(self, other: Sound, at: Float64, volume: Float64) -> Sound:
        """`mix`, or `join` for an `at` below 0, worked out in the compiled
        library, so a program compiles none of it. This can't raise, so a
        library that can't ends the program."""
        var sound = Slot(Optional[Sound]())
        var start = at
        var gain = volume
        var combined: Bool
        try:
            combined = entry[_CombineSounds, "create_sound_combine"]()(
                address(self),
                address(other),
                address(start),
                address(gain),
                sound.address(),
                layout_of[Sound](),
            )
        except e:
            abort(String(e))
        # Passed by address only: kept alive past the call.
        _ = start
        _ = gain
        if not combined:
            abort(DIFFERENT_VERSION)
        var result = sound^.take()
        return result.take()

    @staticmethod
    @always_inline
    def load(path: String) raises -> Sound:
        """Load a WAV, OGG, FLAC, or MP3 file. Dispatches on the file's magic
        bytes, not its extension: `RIFF` (WAV) decodes via the zero-dependency
        `SDL_LoadWAV` path, MP3 via `libmpg123`, and everything else via
        `libsndfile`. Raises, naming `path`, when the file can't be read or holds no samples.

        A relative `path` is resolved against the directory of the calling
        source file, not the working directory, as `Image.load`'s is.
        """
        # The path is resolved here, where the program's line is known; the
        # library reads and decodes the file, which a program would
        # otherwise compile.
        var resolved = _caller_relative(path)
        var sound = Slot(Optional[Sound]())
        var error = Slot(String())
        try:
            var ok = entry[_LoadSound, "create_sound_load"]()(
                address(resolved),
                sound.address(),
                layout_of[Sound](),
                error.address(),
            )
            _ = resolved^  # passed by address only: kept alive past the call
            check(ok, error^)
        except e:
            raise Error("Sound.load: ", e)
        var loaded = sound^.take()
        return loaded.take()

    @staticmethod
    def _load(path: String) raises -> Sound:
        """`load`, from a path already resolved."""
        var header: List[UInt8]
        with _open_file(path, "r") as file:
            try:
                header = file.read_bytes(4)
            except e:
                raise _file_read_error(path, e)

        var sound: Sound
        try:
            sound = Sound._decode(path, header)
        except e:
            # A decoder may include the filename in its own explanation.
            var reason = String(e).replace(path, "the file")
            raise Error(reason, ": ", path)
        if len(sound._samples[]) == 0:
            raise Error("the file has no samples: ", path)
        return sound^

    @staticmethod
    def _decode(path: String, header: List[UInt8]) raises -> Sound:
        var decoded: Tuple[List[Int16], Int32, Int32]
        if (
            len(header) == 4
            and header[0] == 82
            and header[1] == 73
            and header[2] == 70
            and header[3] == 70
        ):
            decoded = SDLAudio().load_wav(path)
        else:
            decoded = SndFile().load(path)
        # Swapped out, since a tuple's element can't be moved out of it.
        var samples = List[Int16]()
        swap(samples, decoded[0])
        return Sound(
            _samples=samples^,
            _channels=Int(decoded[1]),
            _sample_rate=Int(decoded[2]),
        )

    @always_inline
    def save(self, path: String) raises:
        """Save the sound to a file, replacing anything there, in the format
        the file's extension names, in any case: WAV (`.wav`) or FLAC
        (`.flac`) keep every sample as it is, and OGG (`.ogg`) or MP3
        (`.mp3`) make a smaller file that loses a little of the sound.

        ```mojo
        sound.save(save_path("my-game", "recording.wav"))
        ```

        The save happens whole or not at all, as `save_text`'s does: a crash
        or a power cut during the save leaves the old file as it was. A
        missing folder on the way is created. A relative `path` is resolved
        against the directory of the calling source file, as `load`'s is. A
        file that can't be written raises, naming the file, and so does a
        sound the format can't hold, such as MP3 at a sample rate it has no
        place for.

        The program stops unless `path` ends in `.wav`, `.flac`, `.ogg`, or
        `.mp3`.
        """
        var resolved = _caller_relative(path)
        if sound_format(resolved) == 0:
            _stop(
                "Sound.save",
                String(
                    (
                        'path must end in ".wav", ".flac", ".ogg", or ".mp3",'
                        ' got "'
                    ),
                    path,
                    '"',
                ),
                call_location(),
            )
        var error = Slot(String())
        try:
            var ok = entry[_SaveSound, "create_sound_save"]()(
                address(self),
                address(resolved),
                layout_of[Sound](),
                error.address(),
            )
            _ = resolved^  # passed by address only: kept alive past the call
            check(ok, error^)
        except e:
            raise Error("Sound.save: ", e)

    def _save(self, path: String) raises:
        """`save`, to a path already resolved: the library's half."""
        var partial = _partial_file(path)
        try:
            SndFile().save(
                partial.path,
                self._samples[],
                self._channels,
                self._sample_rate,
                sound_format(path),
            )
        except e:
            _remove_if_there(partial.path)
            # An encoder may include the filename in its own explanation.
            var reason = String(e).replace(partial.path, "the file")
            raise Error(reason, ": ", path)
        _sync_file(path, partial.path)
        _replace_with_partial(path, partial)

    @staticmethod
    @always_inline
    def synthesize(
        synth: Synth, hold: Number, sample_rate: Int = 44100
    ) -> Self:
        """`synth` rendered into a mono sound at `sample_rate` samples a
        second, for a sound effect made without a file:
        `Sound.synthesize(Oscillator.square(220), hold=0.2)`. The note is
        held for `hold` seconds and then let go, as `audio.play(synth,
        hold=...)` plays it, so the sound's `duration()` is `hold` and the
        envelope's release; it ends sooner if the envelope
        fades out by itself first, as one with a `sustain` of 0 does. Noise
        differs each time it is rendered.

        The program stops unless `hold` is finite and 0 or more, and
        `sample_rate` is more than 0.
        """
        var seconds = Float64(hold)
        if not (seconds >= 0.0 and isfinite(seconds)):  # NaN included
            _stop(
                "Sound.synthesize",
                String("hold must be finite and 0 or more, got ", seconds),
                call_location(),
            )
        if sample_rate < 1:
            _stop(
                "Sound.synthesize",
                String("sample_rate must be more than 0, got ", sample_rate),
                call_location(),
            )
        # The library renders it, so a program compiles none of the kernel.
        # This can't raise, so a library that can't ends the program.
        var sound = Slot(Optional[Sound]())
        var rendered: Bool
        try:
            rendered = entry[_Synthesize, "create_sound_synthesize"]()(
                address(synth),
                address(seconds),
                sample_rate,
                sound.address(),
                layout_of[Synth, Sound](),
            )
        except e:
            abort(String(e))
        _ = seconds  # passed by address only: kept alive past the call
        if not rendered:
            abort(DIFFERENT_VERSION)
        var synthesized = sound^.take()
        return synthesized.take()

    @staticmethod
    def _synthesize(synth: Synth, hold: Float64, sample_rate: Int) -> Sound:
        var voice = _Voice(synth, sample_rate)
        var held = Int(round(hold * Float64(sample_rate)))
        var samples = List[Float64](capacity=held)
        for _ in range(held):
            var sample = voice.next()
            if voice.is_finished():
                break
            samples.append(sample)
        voice.release()
        while not voice.is_finished():
            var sample = voice.next()
            if voice.is_finished():
                break
            samples.append(sample)
        return Sound._from_samples(samples, 1, sample_rate)

    @staticmethod
    @always_inline
    def from_samples(
        samples: List[Float64], channels: Int = 1, sample_rate: Int = 44100
    ) -> Sound:
        """A sound of `samples`, from `-1.0` to `1.0`, such as a synthesized
        waveform. With more than one channel they interleave, a sample of each
        channel to a frame: left, right, left, right for stereo. A sample
        outside the range is clipped to it, and NaN is silent.

        The program stops unless `channels` and `sample_rate` are more
        than 0 and `samples` holds whole frames.
        """
        if channels < 1:
            _stop(
                "Sound.from_samples",
                String("channels must be more than 0, got ", channels),
                call_location(),
            )
        if sample_rate < 1:
            _stop(
                "Sound.from_samples",
                String("sample_rate must be more than 0, got ", sample_rate),
                call_location(),
            )
        if len(samples) % channels != 0:
            _stop(
                "Sound.from_samples",
                String(
                    "samples must hold whole frames, got ",
                    len(samples),
                    " samples for ",
                    channels,
                    " channels",
                ),
                call_location(),
            )
        return Sound._from_samples(samples, channels, sample_rate)

    @staticmethod
    def _from_samples(
        samples: List[Float64], channels: Int, sample_rate: Int
    ) -> Sound:
        var converted = List[Int16](capacity=len(samples))
        for sample in samples:
            var kept = 0.0 if isnan(sample) else clamp(sample, -1.0, 1.0)
            converted.append(Int16(round(kept * 32767.0)))
        return Sound(
            _samples=converted^,
            _channels=channels,
            _sample_rate=sample_rate,
        )
