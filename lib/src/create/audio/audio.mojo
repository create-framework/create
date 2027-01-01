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
    AudioStreamCallback,
)
from ._voice import _Voice
from .sound import Sound
from .playback import Playback
from .synth import Synth
from .envelope import Envelope, _check_time
from .filter import Filter
from .oscillator import Oscillator, _check_frequency
from .sound_meter import SoundMeter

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
    # This playback's own volume, from `set_volume(id, ...)`, which its feed
    # may still be fading to; the stream's gain is `Audio`'s volume.
    var gain: Float64
    var pan: Float64
    # This playback's speed, from `set_speed(id, ...)`.
    var speed: Float64
    var paused: Bool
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
        self.pan = 0.0
        self.speed = 1.0
        self.paused = False
        self.feed = None
        self.sample_rate = 1
        self.analyser = None

    def reset(mut self):
        """Return this slot to the free state, bumping its generation so
        stale ids from before the reset fail `_valid`."""
        self.stream = 0
        self.generation += 1
        self.gain = 1.0
        self.pan = 0.0
        self.speed = 1.0
        self.paused = False
        self.feed = None
        self.sample_rate = 1
        self.analyser = None


struct Audio(Movable, SoundMeter):
    """Program-owned playback device. Construct once, hold as a Program field,
    call `play` from `update`. Where no audio device can be opened, it plays
    silently rather than raising, and `is_connected` is false.

    It needs nothing each frame: every playback is fed on SDL's audio thread,
    as the device asks, and a one-shot playback reads as stale once it has
    played to its end, its slot freed by the next `play`.

    Building one raises if it can't start at all, and `play` and `loop` raise
    if they can't start a playback. No call on a playback raises: on a stale
    one it does nothing.
    """

    var _sdl: SDLAudio
    # The one logical device every playback's stream is bound to, so SDL mixes
    # them; a playback is a cheap stream, not a device of its own.
    var _device: UInt32
    var _connected: Bool
    """Whether the device is a real one, not the silent stand-in."""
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
            # Keep audio usable on a server or in a headless recording.
            try:
                self._device = self._sdl.start()
                self._connected = True
            except:
                self._device = self._sdl.start_silent()
                self._connected = False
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

    def is_connected(self) -> Bool:
        """Whether sound plays on a real device: false where none could be
        opened when this `Audio` was built, so everything plays silently. Use
        it to tell the person running the program why they hear nothing."""
        return self._connected

    def volume(self) -> Float64:
        """The volume every playback plays at, `1.0` unless set."""
        return self._volume

    @always_inline
    def set_volume(mut self, volume: Number):
        """Set the volume every playback plays at, `0.0` silent and `1.0` as
        recorded; above `1.0` amplifies, and below `0.0` is silent too.
        Applies at once, to the playbacks already playing as well as later ones;
        each playback's own `set_volume(playback, ...)` scales it. The program
        stops if `volume` is NaN."""
        self._set_volume(
            _checked_number(
                "Audio.set_volume", "volume", volume, call_location()
            )
        )

    def _set_volume(mut self, volume: Float64):
        self._volume = max(volume, 0.0)
        for i in range(len(self._slots)):
            if self._slots[i].stream != 0:
                # SDL takes its gain as a Float32; the API stays in Float64
                # like every other fraction, and narrows here, at the boundary.
                self._sdl.set_gain(self._slots[i].stream, Float32(self._volume))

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
        """Whether the playback in a live slot has played to its end: one that
        is not paused, with nothing left to play. Its slot is freed by
        the next `play`, but it is stale from now on."""
        ref playback = self._slots[index]
        if playback.paused or not playback.feed:
            return False
        # `done` is written on the audio thread, under the stream's lock.
        self._sdl.lock(playback.stream)
        var done = playback.feed.value()[].done
        self._sdl.unlock(playback.stream)
        return done and self._sdl.drained(playback.stream)

    def _reap(mut self):
        """Free the slot of every playback that has played to its end."""
        for i in range(len(self._slots)):
            if self._slots[i].stream != 0 and self._finished(i):
                self._free_slot(i)

    @always_inline
    def play(
        mut self,
        sound: Sound,
        volume: Number = 1.0,
        *,
        speed: Number = 1.0,
        pan: Number = 0.0,
        at: OptionalNumber = None,
        fade: Number = 0.0,
    ) raises -> Playback:
        """Play `sound` once, as a new `Playback` at its own `volume`,
        `speed`, and `pan`; it is stale once the sound ends. Given `at`, a
        time on the audio clock (`time()`), it starts then, to the sample,
        rather than at once; a time already past starts it at once. Given
        `fade`, its volume rises from silence over that many seconds. The
        program stops unless `at` is finite, `speed` is from `0.01` to `100`,
        and `fade` is finite and 0 or more, and if `volume` or `pan` is NaN.
        """
        var start = self._clock_time("Audio.play", at, call_location())
        var gain = _checked_number(
            "Audio.play", "volume", volume, call_location()
        )
        var ratio = _checked_speed("Audio.play", speed, call_location())
        var side = _checked_number("Audio.play", "pan", pan, call_location())
        var rise = Float64(fade)
        _check_time("Audio.play", "fade", rise, call_location())
        try:
            return self._start_sound(
                sound, gain, ratio, side, False, start, rise
            )
        except e:
            raise Error("Audio.play: ", e)

    @always_inline
    def loop(
        mut self,
        sound: Sound,
        volume: Number = 1.0,
        *,
        speed: Number = 1.0,
        pan: Number = 0.0,
        at: OptionalNumber = None,
        fade: Number = 0.0,
    ) raises -> Playback:
        """Play `sound` over and over until stopped, as `Animator.loop` and
        `Tween.loop` repeat, as a new `Playback` at its own `volume`, `speed`,
        and `pan`.
        Like every playback, it is fed as the device asks, from a copy of
        `sound` that shares its samples. `at` and `fade` start it as they do
        for `play`, and the program stops for the same arguments."""
        var start = self._clock_time("Audio.loop", at, call_location())
        var gain = _checked_number(
            "Audio.loop", "volume", volume, call_location()
        )
        var ratio = _checked_speed("Audio.loop", speed, call_location())
        var side = _checked_number("Audio.loop", "pan", pan, call_location())
        var rise = Float64(fade)
        _check_time("Audio.loop", "fade", rise, call_location())
        try:
            return self._start_sound(
                sound, gain, ratio, side, True, start, rise
            )
        except e:
            raise Error("Audio.loop: ", e)

    @always_inline
    def play(
        mut self,
        synth: Synth,
        volume: Number = 1.0,
        *,
        pan: Number = 0.0,
        at: OptionalNumber = None,
        hold: OptionalNumber = None,
    ) raises -> Playback:
        """Play `synth` live, as a new `Playback` at its own `volume` and
        `pan`. Its envelope rises and holds at its sustain until the note is
        let go: after `hold` seconds, where given, or by `release(playback)`.
        The playback is stale once the release has
        faded out. An envelope with no sustain fades out by itself. The
        synth is rendered as the device asks, at the device's own sample
        rate. Given `at`, it starts then on the audio clock, as for playing a
        `Sound`. The program stops unless `at` is finite and `hold` is finite
        and 0 or more, and if `volume` or `pan` is NaN."""
        var start = self._clock_time("Audio.play", at, call_location())
        var gain = _checked_number(
            "Audio.play", "volume", volume, call_location()
        )
        var side = _checked_number("Audio.play", "pan", pan, call_location())
        var held = -1.0
        if hold:
            held = Float64(hold.value())
            _check_time("Audio.play", "hold", held, call_location())
        try:
            return self._start_synth(synth, gain, side, start, held)
        except e:
            raise Error("Audio.play: ", e)

    @always_inline
    def _clock_time(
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
        self._sdl.lock(slot.stream)
        ref feed = slot.feed.value()[]
        slot.analyser.value().read(feed.ring, feed.gain * self._volume)
        self._sdl.unlock(slot.stream)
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
        mut self,
        synth: Synth,
        volume: Float64,
        pan: Float64,
        start: Float64,
        hold: Float64,
    ) raises -> Playback:
        var feed = self._new_feed(
            Sound(_samples=List[Int16](), _channels=1, _sample_rate=1),
            _Voice(synth, self._sample_rate),
            False,
            Float64(self._sample_rate),
            volume,
            pan,
        )
        if hold >= 0.0:
            feed.held = feed.frames(hold)
        return self._start(feed^, self._sample_rate, volume, 1.0, pan, start)

    def _start_sound(
        mut self,
        sound: Sound,
        volume: Float64,
        speed: Float64,
        pan: Float64,
        loop: Bool,
        start: Float64,
        fade: Float64,
    ) raises -> Playback:
        var feed = self._new_feed(
            sound,
            None,
            loop,
            Float64(sound._sample_rate) * speed,
            0.0 if fade > 0.0 else volume,
            pan,
        )
        if fade > 0.0:
            feed.fade_to(max(volume, 0.0), fade)
        return self._start(feed^, sound._sample_rate, volume, speed, pan, start)

    def _new_feed(
        self,
        sound: Sound,
        var voice: Optional[_Voice],
        looping: Bool,
        rate: Float64,
        gain: Float64,
        pan: Float64,
    ) -> _Feed:
        return _Feed(
            sound,
            voice^,
            looping=looping,
            put=self._sdl.put_function(),
            flush=self._sdl.flush_function(),
            tap=Int(Pointer(to=self._tap[])),
            rate=rate,
            gain=max(gain, 0.0),
            pan=clamp(pan, -1.0, 1.0),
        )

    def _start(
        mut self,
        var feed: _Feed,
        sample_rate: Int,
        volume: Float64,
        speed: Float64,
        pan: Float64,
        start: Float64,
    ) raises -> Playback:
        """Play `feed`, whose samples are at `sample_rate`, from `start` on
        the audio clock, or at once for a time below 0. The volume, speed, and
        pan are the playback's settings, which `feed` starts at."""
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
            SDL_AUDIO_F32, Int32(feed.channels), Int32(sample_rate)
        )
        self._slots[index].stream = stream
        self._slots[index].gain = max(volume, 0.0)
        self._slots[index].speed = speed
        self._slots[index].pan = clamp(pan, -1.0, 1.0)
        self._slots[index].paused = False
        self._slots[index].sample_rate = sample_rate
        try:
            # Gain and speed are set before binding, so not one sample plays
            # otherwise.
            self._sdl.set_gain(stream, Float32(self._volume))
            self._sdl.set_frequency_ratio(stream, Float32(speed))
            feed.start = start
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

    def _free_slot(mut self, index: Int):
        # Destroyed first: once SDL_DestroyAudioStream returns, the callback
        # can't be running, so `reset` may free its feed.
        self._sdl.destroy_stream(self._slots[index].stream)
        self._slots[index].reset()

    @always_inline
    def release(mut self, playback: Playback, *, at: OptionalNumber = None):
        """Let go of the note `playback` plays: a synth's envelope fades it out
        over its release, and the playback is stale once it has. A playback
        of a `Sound` has no release, so it stops at once, as `stop` does.

        Given `at`, a time on the audio clock (`time()`), the note is let go
        then, to the sample, in place of any end it had been given before; a
        time already past lets it go at once. No-op if it is already stale, or
        already released. The program stops unless `at` is finite."""
        self._release(
            playback, self._clock_time("Audio.release", at, call_location())
        )

    def _release(mut self, playback: Playback, at: Float64):
        """`release`, at once for a time below 0."""
        var index = self._index_of(playback)
        if index < 0:
            return
        ref slot = self._slots[index]
        if at < 0.0 and not slot.feed.value()[].voice:
            self.stop(playback)
            return
        self._sdl.lock(slot.stream)
        ref feed = slot.feed.value()[]
        feed.held = -1
        feed.release_at = at
        if at < 0.0:
            feed.voice.value().release()
        self._sdl.unlock(slot.stream)

    def _index_of(self, playback: Playback) -> Int:
        """The slot of `playback`, or -1 if it is stale."""
        if not self._valid(playback._id):
            return -1
        return Self._decode(playback._id)[0]

    @always_inline
    def _synth_index(
        self, subject: StaticString, playback: Playback, at: SourceLocation
    ) -> Int:
        """The slot of `playback`, which must play a synth, or -1 if it is
        stale. A playback of a `Sound` stops the program: only the program
        can ask a sound for a synth's settings."""
        var index = self._index_of(playback)
        if index >= 0 and not self._slots[index].feed.value()[].voice:
            _stop(
                subject,
                "playback must play a Synth, got a playback of a Sound",
                at,
            )
        return index

    @always_inline
    def _sound_index(
        self, subject: StaticString, playback: Playback, at: SourceLocation
    ) -> Int:
        """The slot of `playback`, which must play a sound, or -1 if it is
        stale. A playback of a `Synth` stops the program."""
        var index = self._index_of(playback)
        if index >= 0 and self._slots[index].feed.value()[].voice:
            _stop(
                subject,
                "playback must play a Sound, got a playback of a Synth",
                at,
            )
        return index

    def _playing_synth(self, index: Int) -> Synth:
        """The settings of the synth in slot `index`, as asked for, read under
        its stream's lock, since its callback renders it on the audio thread.
        """
        ref slot = self._slots[index]
        self._sdl.lock(slot.stream)
        var synth = slot.feed.value()[].voice.value().synth
        self._sdl.unlock(slot.stream)
        return synth

    @always_inline
    def frequency(self, playback: Playback) -> Float64:
        """The frequency `playback`'s synth is playing at, or gliding to, in
        hertz; `0.0` once stale, or for noise. The program stops if
        `playback` plays a `Sound`."""
        var index = self._synth_index(
            "Audio.frequency", playback, call_location()
        )
        if index < 0:
            return 0.0
        return self._playing_synth(index).oscillator._frequency

    @always_inline
    def set_frequency(mut self, playback: Playback, frequency: Number):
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
        # The callback renders the voice on the audio thread.
        self._sdl.lock(slot.stream)
        slot.feed.value()[].voice.value().set_frequency(hz)
        self._sdl.unlock(slot.stream)

    @always_inline
    def oscillator(self, playback: Playback) -> Optional[Oscillator]:
        """The oscillator of `playback`'s synth, as played or last set; `None`
        once stale.

        So one part of it can be changed:

        ```mojo
        # In `update`, with a `note: Playback` field:
        if case .some(wave) = self.audio.oscillator(self.note):
            self.audio.set_oscillator(self.note, wave.with(amplitude=0.5))
        ```

        The program stops if `playback` plays a `Sound`."""
        var index = self._synth_index(
            "Audio.oscillator", playback, call_location()
        )
        if index < 0:
            return None
        return self._playing_synth(index).oscillator

    @always_inline
    def set_oscillator(mut self, playback: Playback, oscillator: Oscillator):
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
        # The callback renders the voice on the audio thread.
        self._sdl.lock(slot.stream)
        slot.feed.value()[].voice.value().set_oscillator(oscillator)
        self._sdl.unlock(slot.stream)

    @always_inline
    def filter(self, playback: Playback) -> Optional[Filter]:
        """The filter of `playback`'s synth, as played or last set,
        `Filter.NONE` where it has none; `None` once stale. The program stops
        if `playback` plays a `Sound`."""
        var index = self._synth_index("Audio.filter", playback, call_location())
        if index < 0:
            return None
        return self._playing_synth(index).filter

    @always_inline
    def set_filter(mut self, playback: Playback, filter: Filter):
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
        # The callback renders the voice on the audio thread.
        self._sdl.lock(slot.stream)
        slot.feed.value()[].voice.value().set_filter(filter)
        self._sdl.unlock(slot.stream)

    @always_inline
    def envelope(self, playback: Playback) -> Optional[Envelope]:
        """The envelope of `playback`'s synth, as played or last set; `None`
        once stale. The program stops if `playback` plays a `Sound`."""
        var index = self._synth_index(
            "Audio.envelope", playback, call_location()
        )
        if index < 0:
            return None
        return self._playing_synth(index).envelope

    @always_inline
    def set_envelope(mut self, playback: Playback, envelope: Envelope):
        """Change the envelope of `playback`'s synth, such as to let a held
        note go more slowly. The note stays in the stage it is in, as far
        through it as it was, and its level glides to the new envelope's over
        a few milliseconds. No-op if stale. The program stops if `playback`
        plays a `Sound`."""
        var index = self._synth_index(
            "Audio.set_envelope", playback, call_location()
        )
        if index < 0:
            return

        ref slot = self._slots[index]
        # The callback renders the voice on the audio thread.
        self._sdl.lock(slot.stream)
        slot.feed.value()[].voice.value().set_envelope(envelope)
        self._sdl.unlock(slot.stream)

    @always_inline
    def stop(mut self, playback: Playback, *, fade: Number = 0.0):
        """Stop and release `playback`. No-op if it is already stale.

        Given `fade`, it fades to silence over that many seconds first, and is
        stale once it has; one that is paused, or waiting for its time to
        start, stops at once. The program stops unless `fade` is finite and 0
        or more."""
        var seconds = Float64(fade)
        _check_time("Audio.stop", "fade", seconds, call_location())
        self._stop(playback, seconds)

    def _stop(mut self, playback: Playback, fade: Float64):
        var index = self._index_of(playback)
        if index < 0:
            return
        if fade == 0.0 or not self.is_playing(playback):
            self._free_slot(index)
            return
        ref slot = self._slots[index]
        self._sdl.lock(slot.stream)
        slot.feed.value()[].fade_out(fade)
        self._sdl.unlock(slot.stream)

    def stop_all(mut self):
        """Stop and release every playback, playing or paused."""
        for i in range(len(self._slots)):
            if self._slots[i].stream != 0:
                self._free_slot(i)

    def pause_all(mut self):
        """Pause every playing playback, as for a pause screen. Playbacks played
        afterwards play as usual, so the screen can have sounds of its own."""
        for i in range(len(self._slots)):
            if self._slots[i].stream != 0 and not self._finished(i):
                self._pause(i)

    def resume_all(mut self):
        """Resume every paused playback, whether `pause_all` or `pause` held it.
        """
        for i in range(len(self._slots)):
            if self._slots[i].stream != 0:
                self._resume(i)

    def pause(mut self, playback: Playback):
        """Hold `playback` where it is; `resume` continues it."""
        var index = self._index_of(playback)
        if index >= 0:
            self._pause(index)

    def _pause(mut self, index: Int):
        if self._slots[index].paused:
            return
        # Unbound, the stream keeps its queued samples but nothing pulls them.
        self._sdl.unbind_stream(self._slots[index].stream)
        self._slots[index].paused = True

    def volume(self, playback: Playback) -> Float64:
        """`playback`'s own volume, `1.0` unless set, or the one it is fading
        to; `0.0` once it is stale."""
        var index = self._index_of(playback)
        return self._slots[index].gain if index >= 0 else 0.0

    @always_inline
    def set_volume(
        mut self, playback: Playback, volume: Number, *, fade: Number = 0.0
    ):
        """Set `playback`'s own volume, which `volume()` scales: a playback at
        `0.5` under a volume of `0.5` plays at a quarter. Given `fade`, it
        moves there over that many seconds of playing rather than at once.
        Below `0.0` is silent, as for `volume()`. No-op if stale. The program
        stops if `volume` is NaN, and unless `fade` is finite and 0 or more.
        """
        var gain = _checked_number(
            "Audio.set_volume", "volume", volume, call_location()
        )
        var seconds = Float64(fade)
        _check_time("Audio.set_volume", "fade", seconds, call_location())
        self._set_volume(playback, gain, seconds)

    def _set_volume(
        mut self, playback: Playback, volume: Float64, fade: Float64
    ):
        var index = self._index_of(playback)
        if index < 0:
            return
        ref slot = self._slots[index]
        slot.gain = max(volume, 0.0)
        self._sdl.lock(slot.stream)
        slot.feed.value()[].fade_to(slot.gain, fade)
        self._sdl.unlock(slot.stream)

    def pan(self, playback: Playback) -> Float64:
        """Where `playback` sounds from, `-1.0` left to `1.0` right, `0.0`
        unless set, and once it is stale."""
        var index = self._index_of(playback)
        return self._slots[index].pan if index >= 0 else 0.0

    @always_inline
    def set_pan(mut self, playback: Playback, pan: Number):
        """Set where `playback` sounds from: `-1.0` is the left speaker alone,
        `1.0` the right alone, and `0.0` both, as recorded.

        It turns down the other side, so a stereo sound panned all the way
        plays one of its channels. It glides there over a few milliseconds, so
        a pan can follow something that moves every frame:

        ```mojo
        # In `update`, with `engine: Playback` and `car: Point` fields:
        self.audio.set_pan(self.engine, self.car.x / canvas.right())
        ```

        Beyond the range it stays at that side. A sound with more than two
        channels already gives each speaker its own, so its pan does nothing.
        No-op if stale. The program stops if `pan` is NaN."""
        self._set_pan(
            playback,
            _checked_number("Audio.set_pan", "pan", pan, call_location()),
        )

    def _set_pan(mut self, playback: Playback, pan: Float64):
        var index = self._index_of(playback)
        if index < 0:
            return
        ref slot = self._slots[index]
        slot.pan = clamp(pan, -1.0, 1.0)
        self._sdl.lock(slot.stream)
        slot.feed.value()[].set_pan(slot.pan)
        self._sdl.unlock(slot.stream)

    def speed(self, playback: Playback) -> Float64:
        """`playback`'s speed, `1.0` unless set, and always for a synth;
        `0.0` once it is stale."""
        var index = self._index_of(playback)
        return self._slots[index].speed if index >= 0 else 0.0

    @always_inline
    def set_speed(mut self, playback: Playback, speed: Number):
        """Set `playback`'s speed: `2.0` plays it twice as fast and an
        octave higher, `0.5` half as fast and an octave lower, as a record
        sped up or slowed down. No-op if stale.
        The program stops unless `speed` is from `0.01` to `100`, and if
        `playback` plays a `Synth`: use `set_frequency` to change a synth's
        pitch."""
        var ratio = _checked_speed("Audio.set_speed", speed, call_location())
        var index = self._sound_index(
            "Audio.set_speed", playback, call_location()
        )
        if index >= 0:
            self._set_speed(index, ratio)

    def _set_speed(mut self, index: Int, ratio: Float64):
        ref slot = self._slots[index]
        # Under the stream's lock, the callback sees the ratio and its
        # feed's rate change together, so a scheduled start keeps its time.
        self._sdl.lock(slot.stream)
        self._sdl.set_frequency_ratio(slot.stream, Float32(ratio))
        slot.feed.value()[].set_rate(Float64(slot.sample_rate) * ratio)
        self._sdl.unlock(slot.stream)
        slot.speed = ratio

    def position(self, playback: Playback) -> Float64:
        """How far into its sound `playback` is, in seconds of the sound at
        its own speed, as `sound.duration()` is: a loop's goes back to `0.0`
        each time round. For a synth, the seconds its note has played. `0.0`
        before it starts, and once it is stale."""
        var index = self._index_of(playback)
        if index < 0:
            return 0.0
        ref slot = self._slots[index]
        self._sdl.lock(slot.stream)
        ref feed = slot.feed.value()[]
        var frame = feed.position(
            self._sdl.queued(slot.stream) // feed.frame_bytes()
        )
        self._sdl.unlock(slot.stream)
        return Float64(frame) / Float64(slot.sample_rate)

    @always_inline
    def set_position(mut self, playback: Playback, position: Number):
        """Carry on `playback` from `position` seconds into its sound, such as
        to skip a track's introduction. Playing or paused, it stays so, and
        one waiting to start starts from there.

        Below `0.0` is the sound's start. Past its end, a one-shot ends and a
        loop starts again, so skipping ahead needs no check. No-op if stale.
        The program stops if `position` is NaN, and if `playback` plays a
        `Synth`, which has no place to move to."""
        var seconds = _checked_number(
            "Audio.set_position", "position", position, call_location()
        )
        var index = self._sound_index(
            "Audio.set_position", playback, call_location()
        )
        if index >= 0:
            self._set_position(index, seconds)

    def _set_position(mut self, index: Int, seconds: Float64):
        ref slot = self._slots[index]
        self._sdl.lock(slot.stream)
        ref feed = slot.feed.value()[]
        var frame = feed.sound._frame_at(max(seconds, 0.0))
        # A waiting playback has queued only silence, which it still needs.
        if feed.move_to(frame) and not feed.is_waiting():
            self._sdl.clear_stream(slot.stream)
        self._sdl.unlock(slot.stream)

    def resume(mut self, playback: Playback):
        """Continue a paused `playback` from where it was held."""
        var index = self._index_of(playback)
        if index >= 0:
            self._resume(index)

    def _resume(mut self, index: Int):
        if not self._slots[index].paused:
            return
        try:
            self._sdl.bind_stream(self._device, self._slots[index].stream)
        except:
            return  # still paused, as `is_paused` says
        self._slots[index].paused = False

    def is_playing(self, playback: Playback) -> Bool:
        """Whether `playback` is sounding: false while it is paused or waits
        for the time it was scheduled `at`, and once it is stale."""
        var index = self._index_of(playback)
        return (
            index >= 0
            and not self._slots[index].paused
            and not self._is_scheduled(index)
        )

    def is_waiting(self, playback: Playback) -> Bool:
        """Whether `playback` waits for the time it was scheduled `at`: false
        once it starts, and while it is paused."""
        var index = self._index_of(playback)
        return (
            index >= 0
            and not self._slots[index].paused
            and self._is_scheduled(index)
        )

    def _is_scheduled(self, index: Int) -> Bool:
        ref slot = self._slots[index]
        self._sdl.lock(slot.stream)
        var waiting = slot.feed.value()[].is_waiting()
        self._sdl.unlock(slot.stream)
        return waiting

    def is_paused(self, playback: Playback) -> Bool:
        """Whether `playback` is held by `pause`, waiting for `resume`. A playback
        that is not playing, waiting, or paused is stale: it has ended or been
        stopped."""
        var index = self._index_of(playback)
        return index >= 0 and self._slots[index].paused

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
    """`value`, stopping the program if it is NaN, which a clamp would turn
    into a value that looks right."""
    var number = Float64(value)
    if isnan(number):
        _stop(subject, String(name, " must be a number, got ", number), at)
    return number


@always_inline
def _checked_speed(
    subject: StaticString, speed: Number, at: SourceLocation
) -> Float64:
    var ratio = Float64(speed)
    if not (_MIN_SPEED <= ratio <= _MAX_SPEED):  # NaN included
        _stop(
            subject, String("speed must be from 0.01 to 100, got ", ratio), at
        )
    return ratio
