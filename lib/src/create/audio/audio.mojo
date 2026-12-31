from std.math import clamp, isfinite, isnan
from std.memory import OwnedPointer
from std.reflection import call_location, SourceLocation

from create._native import DIFFERENT_VERSION, entry, layout_of
from create._stop import _stop
from create.math import Number, OptionalNumber
from ._analyser import _Analyser, _level_of, _spectrum_of
from ._feed import _Feed
from ._listener import _Listener
from ._tap import _Tap
from ._sdl_audio import (
    AudioPostmixCallback,
    SDLAudio,
    SDL_AUDIO_F32,
    SDL_AUDIO_S16,
    AudioStreamCallback,
)
from ._voice import _Voice
from .sound import Sound
from .playback import Playback
from .synth import Synth
from .filter import Filter
from .oscillator import Oscillator, _check_frequency

comptime _Layout = def() thin abi("C") -> Int
"""`create_audio_layout`: the library's
`layout_of[_Feed, _Tap, Synth, _Analyser, _Listener]()`."""
comptime _GEN_SHIFT = 32
comptime _INDEX_MASK: Int = 0xFFFFFFFF
comptime _MIN_SPEED = 0.01
comptime _MAX_SPEED = 100.0
"""The speeds SDL can resample at."""


struct _Slot(Movable):
    """One playback slot. `stream == 0` means free.

    Its samples are queued as the device asks, by `_feed` from `feed`.
    """

    var stream: Int
    var generation: Int
    # This playback's own volume, from `set_volume(id, ...)`; it plays at this times
    # `Audio`'s volume.
    var gain: Float64
    # This playback's speed, from `set_speed(id, ...)`.
    var speed: Float64
    var paused: Bool
    var looping: Bool
    var feed: Optional[OwnedPointer[_Feed]]
    var sample_rate: Int
    """The rate of the stream's input, which its feed's ring holds."""
    var analyser: Optional[_Analyser]
    """Measures this playback alone, made when it is first asked to."""

    def __init__(out self):
        self.stream = 0
        # Starts at 1, not 0: id 0 would otherwise be indistinguishable from
        # a zero-initialised `Int` field, so `_encode(0, 0) == 0` must never
        # be issuable. `reset` already bumps a recycled slot's generation, so
        # this only needs to hold for the append path.
        self.generation = 1
        self.gain = 1.0
        self.speed = 1.0
        self.paused = False
        self.looping = False
        self.feed = None
        self.sample_rate = 1
        self.analyser = None

    def reset(mut self):
        """Return this slot to the free state, bumping its generation so
        stale ids from before the reset fail `_valid`."""
        self.stream = 0
        self.generation += 1
        self.gain = 1.0
        self.speed = 1.0
        self.paused = False
        self.looping = False
        self.feed = None
        self.sample_rate = 1
        self.analyser = None


struct Audio(Movable):
    """Program-owned playback device. Construct once, hold as a Program field,
    call `play` from `update`. Where no audio device can be opened, it plays
    silently rather than raising.

    It needs nothing each frame: every playback is fed on SDL's audio thread,
    as the device asks, and a one-shot playback reads as stale once it has
    played to its end, its slot freed by the next `play`.
    """

    var _sdl: SDLAudio
    # The one logical device every playback's stream is bound to, so SDL mixes
    # them; a playback is a cheap stream, not a device of its own.
    var _device: UInt32
    var _slots: List[_Slot]
    var _volume: Float64
    var _sample_rate: Int
    """The rate the device mixes at, which a synth renders at."""
    var _tap: OwnedPointer[_Tap]
    """Counts the seconds the device mixes, for the audio clock."""
    var _output: _Analyser
    """Measures the device's mix, from the tap's ring."""
    var _feed_callback: AudioStreamCallback
    """Every playback's stream callback, from the compiled library, so a
    program compiles none of what runs on the audio thread."""

    def __init__(out self) raises:
        try:
            self._sdl = SDLAudio()
            self._device = Self._open_device(self._sdl)
        except e:
            raise Error("Audio: ", e)
        self._sample_rate = self._sdl.device_sample_rate(self._device)
        self._output = _Analyser(self._sample_rate)
        try:
            if (
                entry[_Layout, "create_audio_layout"]()()
                != layout_of[_Feed, _Tap, Synth, _Analyser, _Listener]()
            ):
                raise Error(DIFFERENT_VERSION)
            self._feed_callback = entry[
                AudioStreamCallback, "create_audio_feed"
            ]()
            self._tap = OwnedPointer(
                _Tap(
                    self._sample_rate,
                    self._sdl.create_mutex(),
                    self._sdl.mutex_function("SDL_LockMutex"),
                    self._sdl.mutex_function("SDL_UnlockMutex"),
                    self._sdl.mutex_function("SDL_DestroyMutex"),
                )
            )
            var postmix = entry[AudioPostmixCallback, "create_audio_postmix"]()
            self._sdl.set_postmix_callback(
                self._device, postmix, Int(Pointer(to=self._tap[]))
            )
        except e:
            self._sdl.close_device(self._device)
            self._sdl.quit()
            raise Error("Audio: ", e)
        self._slots = List[_Slot]()
        self._volume = 1.0

    @staticmethod
    def _open_device(sdl: SDLAudio) raises -> UInt32:
        # Keep audio usable on a server or in a headless recording.
        try:
            return sdl.start()
        except:
            return sdl.start_silent()

    def volume(self) -> Float64:
        """The volume every playback plays at, `1.0` unless set."""
        return self._volume

    @always_inline
    def set_volume(mut self, volume: Number) raises:
        """Set the volume every playback plays at, `0.0` silent and `1.0` as
        recorded; above `1.0` amplifies, and below `0.0` is silent too.
        Applies at once, to the playbacks already playing as well as later ones;
        each playback's own `set_volume(playback, ...)` scales it. The program
        stops if `volume` is NaN."""
        var gain = _checked_number(
            "Audio.set_volume", "volume", volume, call_location()
        )
        try:
            self._set_volume(gain)
        except e:
            raise Error("Audio.set_volume: ", e)

    def _set_volume(mut self, volume: Float64) raises:
        self._volume = max(volume, 0.0)
        for i in range(len(self._slots)):
            if self._slots[i].stream != 0:
                self._apply_gain(i)

    def _apply_gain(mut self, index: Int) raises:
        # SDL takes its gain as a Float32; the API stays in Float64 like
        # every other fraction, and narrows here, at the boundary.
        self._sdl.set_gain(
            self._slots[index].stream,
            Float32(self._volume * self._slots[index].gain),
        )

    @staticmethod
    def _encode(index: Int, generation: Int) -> Int:
        return (generation << _GEN_SHIFT) | index

    @staticmethod
    def _decode(id: Int) -> Tuple[Int, Int]:
        return id & _INDEX_MASK, id >> _GEN_SHIFT

    def _valid(self, id: Int) -> Bool:
        var parts = Self._decode(id)
        var index = parts[0]
        var generation = parts[1]
        return (
            index >= 0
            and index < len(self._slots)
            and self._slots[index].generation == generation
            and self._slots[index].stream != 0
            and not self._finished(index)
        )

    def _finished(self, index: Int) -> Bool:
        """Whether the playback in a live slot has played to its end: a one-shot
        that is not paused, with nothing left to play. Its slot is freed by
        the next `play`, but it is stale from now on."""
        ref playback = self._slots[index]
        if playback.looping or playback.paused or not playback.feed:
            return False
        # `done` is written on the audio thread, under the stream's lock.
        var done: Bool
        try:
            self._sdl.lock(playback.stream)
            done = playback.feed.value()[].done
            self._sdl.unlock(playback.stream)
        except:
            return False
        return done and self._sdl.drained(playback.stream)

    def _reap(mut self) raises:
        """Free the slot of every playback that has played to its end."""
        for i in range(len(self._slots)):
            if self._slots[i].stream != 0 and self._finished(i):
                self._free_slot(i)

    @always_inline
    def play(
        mut self,
        sound: Sound,
        volume: Number = 1.0,
        speed: Number = 1.0,
        at: OptionalNumber = None,
    ) raises -> Playback:
        """Play `sound` once, as a new `Playback` at its own `volume` and
        `speed`; it is stale once the sound ends. Given `at`, a time on the
        audio clock (`time()`), it starts then, to the sample, rather than at
        once; a time already past starts it at once. The program stops unless
        `at` is finite, and if `volume` or `speed` is NaN."""
        var start = self._start_time("Audio.play", at, call_location())
        var gain = _checked_number(
            "Audio.play", "volume", volume, call_location()
        )
        var ratio = _checked_number(
            "Audio.play", "speed", speed, call_location()
        )
        try:
            return self._start_sound(sound, gain, ratio, False, start)
        except e:
            raise Error("Audio.play: ", e)

    @always_inline
    def loop(
        mut self,
        sound: Sound,
        volume: Number = 1.0,
        speed: Number = 1.0,
        at: OptionalNumber = None,
    ) raises -> Playback:
        """Play `sound` over and over until stopped, as a new `Playback` at its
        own `volume` and `speed`, as `Animator.loop` and `Tween.loop` repeat.
        Like every playback, it is fed as the device asks, from a copy of
        `sound` that shares its samples. Given `at`, it starts then on the
        audio clock, as for `play`. The program stops unless `at` is finite,
        and if `volume` or `speed` is NaN."""
        var start = self._start_time("Audio.loop", at, call_location())
        var gain = _checked_number(
            "Audio.loop", "volume", volume, call_location()
        )
        var ratio = _checked_number(
            "Audio.loop", "speed", speed, call_location()
        )
        try:
            return self._start_sound(sound, gain, ratio, True, start)
        except e:
            raise Error("Audio.loop: ", e)

    @always_inline
    def play(
        mut self,
        synth: Synth,
        volume: Number = 1.0,
        at: OptionalNumber = None,
    ) raises -> Playback:
        """Play `synth` live, as a new `Playback` at its own `volume`: its
        envelope rises and holds at its sustain until `release(playback)`
        lets the note go, and the playback is stale once the release has
        faded out. An envelope with no sustain fades out by itself. The
        synth is rendered as the device asks, at the device's own sample
        rate. Given `at`, it starts then on the audio clock, as for playing a
        `Sound`. The program stops unless `at` is finite, and if `volume` is
        NaN."""
        var start = self._start_time("Audio.play", at, call_location())
        var gain = _checked_number(
            "Audio.play", "volume", volume, call_location()
        )
        try:
            return self._start_synth(synth, gain, start)
        except e:
            raise Error("Audio.play: ", e)

    @always_inline
    def _start_time(
        self,
        subject: StaticString,
        at: OptionalNumber,
        location: SourceLocation,
    ) -> Float64:
        """The time `at` names on the audio clock, at least 0, or -1 for none.
        """
        if not at:
            return -1.0
        var seconds = Float64(at.value())
        if not isfinite(seconds):
            _stop(
                subject,
                String("at must be a finite number, got ", seconds),
                location,
            )
        return max(seconds, 0.0)

    def time(self) -> Float64:
        """The audio clock: the seconds of sound the device has played since
        this `Audio` was built. It runs at the speakers' pace, whatever the
        frame rate, and neither pauses nor scales as `app.time` does, so a
        sequencer that schedules notes on it with `play(..., at=)` keeps
        time to the sample."""
        return self._tap[].mixed()

    def level(mut self) -> Float64:
        """How loud everything playing is, from `0.0`, silent, to `1.0`, as
        the speakers play it, overall volume included: the root mean square
        of about the last 20 ms, so a sine at full volume reads about
        `0.707`. Smoothed over time, as `set_smoothing` sets, so it doesn't
        flicker. Read it once a frame, such as to swell a shape with the
        music."""
        self._read_output()
        try:
            return _level_of(self._output)
        except:
            return 0.0

    @always_inline
    def spectrum(mut self, bands: Int = 64) -> List[Float64]:
        """How strong each pitch is in everything playing: `bands` numbers,
        from the lowest pitches to the highest, each from `0.0` to `1.0`, for
        a visualiser's bars. The bands are spaced as hearing is, each octave
        getting as many, from 20 Hz to 20 kHz, and each is measured in
        decibels, from -90 dB, which reads `0.0`, to -10 dB, which reads
        `1.0`. Smoothed over time, as `set_smoothing` sets. The program
        stops unless `bands` is more than 0."""
        if bands < 1:
            _stop(
                "Audio.spectrum",
                String("bands must be more than 0, got ", bands),
                call_location(),
            )
        self._read_output()
        try:
            return _spectrum_of(self._output, bands)
        except:
            return List[Float64](length=bands, fill=0.0)

    def level(mut self, playback: Playback) -> Float64:
        """How loud `playback` alone is, as `level()` measures everything
        playing, its own volume and the overall volume included; `0.0` while
        it is paused, and once it is stale."""
        var index = self._read_playback(playback)
        if index < 0:
            return 0.0
        try:
            return _level_of(self._slots[index].analyser.value())
        except:
            return 0.0

    @always_inline
    def spectrum(
        mut self, playback: Playback, bands: Int = 64
    ) -> List[Float64]:
        """How strong each pitch is in `playback` alone, as `spectrum()`
        measures everything playing; every band `0.0` while it is paused,
        and once it is stale. The program stops unless `bands` is more than 0.
        """
        if bands < 1:
            _stop(
                "Audio.spectrum",
                String("bands must be more than 0, got ", bands),
                call_location(),
            )
        var index = self._read_playback(playback)
        if index < 0:
            return List[Float64](length=bands, fill=0.0)
        try:
            return _spectrum_of(self._slots[index].analyser.value(), bands)
        except:
            return List[Float64](length=bands, fill=0.0)

    def _read_playback(mut self, playback: Playback) -> Int:
        """Copy `playback`'s latest samples into its slot's analyser, made if
        it has none yet, and return its slot, or -1 if it is silent: paused,
        when its ring holds what it last played, or stale."""
        if not self._valid(playback._id):
            return -1
        var index = Self._decode(playback._id)[0]
        ref slot = self._slots[index]
        if slot.paused:
            return -1
        if not slot.analyser:
            var analyser = _Analyser(slot.sample_rate)
            analyser.smoothing = self._output.smoothing
            slot.analyser = analyser^
        # Its samples play at its speed, so its pitches and seconds scale too.
        slot.analyser.value().sample_rate = (
            Float64(slot.sample_rate) * slot.speed
        )
        try:
            self._sdl.lock(slot.stream)
            slot.analyser.value().read(
                slot.feed.value()[].ring, slot.gain * self._volume
            )
            self._sdl.unlock(slot.stream)
        except:
            return -1
        return index

    def _read_output(mut self):
        self._tap[].lock(self._tap[].mutex)
        self._output.read(self._tap[].ring)
        self._output.sample_rate = Float64(self._tap[].rate)
        self._tap[].unlock(self._tap[].mutex)

    def smoothing(self) -> Float64:
        """How smoothly `level` and `spectrum`, of everything playing or of
        one playback, follow the sound: the seconds a
        reading takes to move half way to a new one, `0.05` unless set."""
        return self._output.smoothing

    @always_inline
    def set_smoothing(mut self, half_life: Number):
        """Set how smoothly `level` and `spectrum` follow the sound, as the
        seconds a reading takes to move half way to a new one: `0.0` follows
        at once, and flickers, and `0.2` is calm. The program stops unless
        `half_life` is 0 or more."""
        var seconds = Float64(half_life)
        if not seconds >= 0.0:  # NaN included
            _stop(
                "Audio.set_smoothing",
                String("half_life must be 0 or more, got ", seconds),
                call_location(),
            )
        self._output.smoothing = seconds
        for i in range(len(self._slots)):
            if self._slots[i].analyser:
                self._slots[i].analyser.value().smoothing = seconds

    def _start_synth(
        mut self, synth: Synth, volume: Float64, start: Float64
    ) raises -> Playback:
        var feed = _Feed(
            _Voice(synth, self._sample_rate),
            self._sdl.put_function(),
            self._sdl.flush_function(),
        )
        return self._start(
            feed^, SDL_AUDIO_F32, 1, self._sample_rate, volume, 1.0, start
        )

    def _start_sound(
        mut self,
        sound: Sound,
        volume: Float64,
        speed: Float64,
        loop: Bool,
        start: Float64,
    ) raises -> Playback:
        var feed = _Feed(
            sound,
            loop,
            self._sdl.put_function(),
            self._sdl.flush_function(),
        )
        return self._start(
            feed^,
            SDL_AUDIO_S16,
            sound._channels,
            sound._sample_rate,
            volume,
            speed,
            start,
        )

    def _start(
        mut self,
        var feed: _Feed,
        format: Int32,
        channels: Int,
        sample_rate: Int,
        volume: Float64,
        speed: Float64,
        start: Float64,
    ) raises -> Playback:
        # Frees what has ended, so the list grows only to the most playbacks
        # sounding at once.
        self._reap()
        var index = -1
        for i in range(len(self._slots)):
            if self._slots[i].stream == 0:
                index = i
                break
        if index == -1:
            self._slots.append(_Slot())
            index = len(self._slots) - 1

        var stream = self._sdl.create_stream(
            format, Int32(channels), Int32(sample_rate)
        )
        self._slots[index].stream = stream
        self._slots[index].gain = max(Float64(volume), 0.0)
        self._slots[index].speed = clamp(speed, _MIN_SPEED, _MAX_SPEED)
        self._slots[index].paused = False
        self._slots[index].looping = feed.looping
        self._slots[index].sample_rate = sample_rate
        try:
            # Gain and speed are set before binding, so not one sample plays
            # otherwise.
            self._apply_gain(index)
            self._sdl.set_frequency_ratio(
                stream, Float32(self._slots[index].speed)
            )

            if start >= 0.0:
                feed.schedule(
                    start,
                    Int(Pointer(to=self._tap[])),
                    Float64(sample_rate) * self._slots[index].speed,
                )
            # The callback is set before binding, so the device's first
            # request finds it.
            var owned = OwnedPointer(feed^)
            self._sdl.set_get_callback(
                stream, self._feed_callback, Int(Pointer(to=owned[]))
            )
            self._slots[index].feed = owned^
            self._sdl.bind_stream(self._device, stream)
        except e:
            self._free_slot(index)
            raise e^
        return Playback(_id=Self._encode(index, self._slots[index].generation))

    def _free_slot(mut self, index: Int) raises:
        # Destroyed first: once SDL_DestroyAudioStream returns, the callback
        # can't be running, so `reset` may free its feed.
        self._sdl.destroy_stream(self._slots[index].stream)
        self._slots[index].reset()

    def release(mut self, playback: Playback) raises:
        """Let go of the note `playback` plays: a synth's envelope fades it out
        over its release, and the playback is stale once it has. A playback
        of a `Sound` has no release, so it stops at once, as `stop` does.
        No-op if it is already stale, or already released."""
        var id = playback._id
        if not self._valid(id):
            return
        var index = Self._decode(id)[0]
        ref slot = self._slots[index]
        if not slot.feed or not slot.feed.value()[].voice:
            self.stop(playback)
            return
        try:
            self._sdl.lock(slot.stream)
            slot.feed.value()[].voice.value().release()
            self._sdl.unlock(slot.stream)
        except e:
            raise Error("Audio.release: ", e)

    @always_inline
    def _synth_index(
        self, subject: StaticString, playback: Playback, at: SourceLocation
    ) -> Int:
        """The slot of `playback`, which must play a synth, or -1 if it is
        stale. A playback of a `Sound` stops the program: only the program
        can ask a sound for a synth's settings."""
        if not self._valid(playback._id):
            return -1
        var index = Self._decode(playback._id)[0]
        ref slot = self._slots[index]
        if not slot.feed or not slot.feed.value()[].voice:
            _stop(
                subject,
                "playback must play a Synth, got a playback of a Sound",
                at,
            )
        return index

    @always_inline
    def frequency(self, playback: Playback) raises -> Float64:
        """The frequency `playback`'s synth is playing at, or gliding to, in
        hertz; `0.0` once stale, or for noise. The program stops if
        `playback` plays a `Sound`."""
        var index = self._synth_index(
            "Audio.frequency", playback, call_location()
        )
        if index < 0:
            return 0.0
        ref slot = self._slots[index]
        try:
            self._sdl.lock(slot.stream)
            var hz = (
                slot.feed.value()[].voice.value().synth.oscillator._frequency
            )
            self._sdl.unlock(slot.stream)
            return hz
        except e:
            raise Error("Audio.frequency: ", e)

    @always_inline
    def set_frequency(mut self, playback: Playback, frequency: Number) raises:
        """Change the frequency of `playback`'s synth, in hertz, such as to
        follow the mouse. It glides there over a few milliseconds, so a
        change every frame sounds smooth. Noise has no frequency, so it
        ignores it. No-op if stale. The program stops unless `frequency` is
        finite and more than 0, and if `playback` plays a `Sound`: use
        `set_speed` to change a sound's pitch."""
        var hz = Float64(frequency)
        _check_frequency("Audio.set_frequency", hz, call_location())
        var index = self._synth_index(
            "Audio.set_frequency", playback, call_location()
        )
        if index < 0:
            return

        ref slot = self._slots[index]
        try:
            # The callback renders the voice on the audio thread.
            self._sdl.lock(slot.stream)
            slot.feed.value()[].voice.value().set_frequency(hz)
            self._sdl.unlock(slot.stream)
        except e:
            raise Error("Audio.set_frequency: ", e)

    @always_inline
    def set_oscillator(
        mut self, playback: Playback, oscillator: Oscillator
    ) raises:
        """Change the oscillator of `playback`'s synth, such as to switch its
        waveform. The wave carries on from where it was, and its frequency
        and amplitude glide to the new oscillator's. No-op if stale. The
        program stops if `playback` plays a `Sound`."""
        var index = self._synth_index(
            "Audio.set_oscillator", playback, call_location()
        )
        if index < 0:
            return

        ref slot = self._slots[index]
        try:
            # The callback renders the voice on the audio thread.
            self._sdl.lock(slot.stream)
            slot.feed.value()[].voice.value().set_oscillator(oscillator)
            self._sdl.unlock(slot.stream)
        except e:
            raise Error("Audio.set_oscillator: ", e)

    @always_inline
    def set_filter(mut self, playback: Playback, filter: Filter) raises:
        """Change the filter of `playback`'s synth, such as to sweep its cutoff
        with the mouse: `audio.set_filter(note, Filter.low_pass(cutoff))`.
        The cutoff and resonance glide to the new ones over a few
        milliseconds. No-op if stale. The program stops if `playback` plays
        a `Sound`."""
        var index = self._synth_index(
            "Audio.set_filter", playback, call_location()
        )
        if index < 0:
            return

        ref slot = self._slots[index]
        try:
            # The callback renders the voice on the audio thread.
            self._sdl.lock(slot.stream)
            slot.feed.value()[].voice.value().set_filter(filter)
            self._sdl.unlock(slot.stream)
        except e:
            raise Error("Audio.set_filter: ", e)

    def stop(mut self, playback: Playback) raises:
        """Stop and release `playback`. No-op if it is already stale."""
        var id = playback._id
        if not self._valid(id):
            return
        try:
            self._free_slot(Self._decode(id)[0])
        except e:
            raise Error("Audio.stop: ", e)

    def stop_all(mut self) raises:
        """Stop and release every playback, playing or paused."""
        try:
            for i in range(len(self._slots)):
                if self._slots[i].stream != 0:
                    self._free_slot(i)
        except e:
            raise Error("Audio.stop_all: ", e)

    def pause_all(mut self):
        """Pause every playing playback, as for a pause screen. Playbacks played
        afterwards play as usual, so the screen can have sounds of its own."""
        for i in range(len(self._slots)):
            if (
                self._slots[i].stream != 0
                and not self._slots[i].paused
                and not self._finished(i)
            ):
                self._sdl.unbind_stream(self._slots[i].stream)
                self._slots[i].paused = True

    def resume_all(mut self) raises:
        """Resume every paused playback, whether `pause_all` or `pause` held it.
        """
        try:
            for i in range(len(self._slots)):
                if self._slots[i].stream != 0 and self._slots[i].paused:
                    self._sdl.bind_stream(self._device, self._slots[i].stream)
                    self._slots[i].paused = False
        except e:
            raise Error("Audio.resume_all: ", e)

    def pause(mut self, playback: Playback):
        """Hold `playback` where it is; `resume` continues it."""
        var id = playback._id
        if not self._valid(id):
            return
        var index = Self._decode(id)[0]
        if self._slots[index].paused:
            return
        # Unbound, the stream keeps its queued samples but nothing pulls them.
        self._sdl.unbind_stream(self._slots[index].stream)
        self._slots[index].paused = True

    def volume(self, playback: Playback) -> Float64:
        """`playback`'s own volume, `1.0` unless set; `0.0` once it is stale."""
        if not self._valid(playback._id):
            return 0.0
        return self._slots[Self._decode(playback._id)[0]].gain

    @always_inline
    def set_volume(mut self, playback: Playback, volume: Number) raises:
        """Set `playback`'s own volume, which `volume()` scales: a playback at
        `0.5` under a volume of `0.5` plays at a quarter. Below `0.0` is
        silent, as for `volume()`. No-op if stale. The program stops if
        `volume` is NaN."""
        var gain = _checked_number(
            "Audio.set_volume", "volume", volume, call_location()
        )
        try:
            self._set_volume(playback, gain)
        except e:
            raise Error("Audio.set_volume: ", e)

    def _set_volume(mut self, playback: Playback, volume: Float64) raises:
        var id = playback._id
        if not self._valid(id):
            return
        var index = Self._decode(id)[0]
        var previous = self._slots[index].gain
        self._slots[index].gain = max(volume, 0.0)
        try:
            self._apply_gain(index)
        except e:
            self._slots[index].gain = previous
            raise e^

    def speed(self, playback: Playback) -> Float64:
        """`playback`'s speed, `1.0` unless set; `0.0` once it is
        stale."""
        if not self._valid(playback._id):
            return 0.0
        return self._slots[Self._decode(playback._id)[0]].speed

    @always_inline
    def set_speed(mut self, playback: Playback, speed: Number) raises:
        """Set `playback`'s speed: `2.0` plays it twice as fast and an
        octave higher, `0.5` half as fast and an octave lower, as a record
        sped up or slowed down. Clamped to `0.01` to `100.0`. No-op if stale.
        The program stops if `speed` is NaN."""
        var ratio = _checked_number(
            "Audio.set_speed", "speed", speed, call_location()
        )
        try:
            self._set_speed(playback, ratio)
        except e:
            raise Error("Audio.set_speed: ", e)

    def _set_speed(mut self, playback: Playback, speed: Float64) raises:
        var id = playback._id
        if not self._valid(id):
            return
        var index = Self._decode(id)[0]
        var ratio = clamp(speed, _MIN_SPEED, _MAX_SPEED)
        ref slot = self._slots[index]
        # Under the stream's lock, the callback sees the ratio and its
        # feed's rate change together, so a scheduled start keeps its time.
        self._sdl.lock(slot.stream)
        try:
            self._sdl.set_frequency_ratio(slot.stream, Float32(ratio))
            if slot.feed:
                slot.feed.value()[].set_rate(Float64(slot.sample_rate) * ratio)
        finally:
            self._sdl.unlock(slot.stream)
        slot.speed = ratio

    def resume(mut self, playback: Playback) raises:
        """Continue a paused `playback` from where it was held."""
        var id = playback._id
        if not self._valid(id):
            return
        var index = Self._decode(id)[0]
        if not self._slots[index].paused:
            return
        try:
            self._sdl.bind_stream(self._device, self._slots[index].stream)
        except e:
            raise Error("Audio.resume: ", e)
        self._slots[index].paused = False

    def is_playing(self, playback: Playback) -> Bool:
        """Whether `playback` is sounding: false once paused or stale."""
        var id = playback._id
        if not self._valid(id):
            return False
        return not self._slots[Self._decode(id)[0]].paused

    def is_paused(self, playback: Playback) -> Bool:
        """Whether `playback` is held by `pause`, waiting for `resume`. A playback
        neither playing nor paused is stale: it has ended or been stopped."""
        var id = playback._id
        if not self._valid(id):
            return False
        return self._slots[Self._decode(id)[0]].paused

    def __deinit__(deinit self):
        try:
            self.stop_all()
            self._sdl.close_device(self._device)
            self._sdl.quit()
        except:
            pass
        # Freed last: the device's callback writes into it until the device is
        # closed, and a field used no further is freed before the body runs.
        _ = self._tap^


@always_inline
def _checked_number(
    subject: StaticString, name: StaticString, value: Number, at: SourceLocation
) -> Float64:
    """`value`, stopping the program if it is NaN, which the clamps to what SDL
    can play would turn into silence for a volume and the fastest for a speed.
    """
    var number = Float64(value)
    if isnan(number):
        _stop(subject, String(name, " must be a number, got ", number), at)
    return number
