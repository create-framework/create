"""What feeds a playback's stream, on SDL's audio thread.

Every playback is fed by a stream callback, `_feed`, from a `_Feed` on the
heap: the callback queues what the device asks for, as it asks, so a playback
is fed whatever the program's frame rate, or with no frames at all. It takes
the samples of a `Sound`, or renders a `Synth`'s with its `_Voice`, into a
scratch buffer, gives them the playback's volume and pan, and queues them. So
a fade, a pan, and a note's end all fall on the sample they should. A playback
scheduled on the audio clock queues silence until its time.
"""

from std.math import cos, exp

from create.math import PI
from ._analyser import _Ring
from ._sdl_audio import FlushAudioStream, PutAudioStreamData
from ._tap import _Tap
from ._voice import _GLIDE_SECONDS, _Voice
from .sound import Sound

comptime _SCRATCH_FRAMES = 1024
"""How many frames are worked out at a time, into the feed's scratch."""


struct _Feed(Movable):
    """What a playback's stream callback reads and writes, on SDL's audio
    thread. It lives on the heap, so its address holds while `_Slot`s move in
    their list. The callback runs with the stream locked, so the main thread
    reads or writes it only between `SDLAudio.lock` and `unlock`.

    Every length of time in it is counted in frames of the stream's input,
    which the device uses up `rate` of a second."""

    var sound: Sound
    """The sound playing: a copy, sharing its samples, that keeps them alive
    while the callback reads them. Empty for a synth."""
    var voice: Optional[_Voice]
    """The synth playing, rendered as the device asks; `None` for a sound."""
    var channels: Int
    """The channels of the stream's input: two, so that a mono sound can be
    panned, or a sound's own where it has more."""
    var scratch: List[Float32]
    """Where frames are worked out before they are queued: allocated here,
    since the callback can't allocate."""
    var looping: Bool
    """Whether the sound starts again at its end, rather than ending."""
    var put: PutAudioStreamData
    var flush: FlushAudioStream
    var offset: Int
    """The frame of the sound to queue next."""
    var origin: Int
    """The frame of the sound `fed` is counted from: where it was last moved
    to."""
    var fed: Int
    """Frames of the sound or the synth queued since `origin`."""
    var done: Bool
    """Whether the last frame has been queued: of a one-shot, of a synth that
    has faded out, or of a playback told to end."""
    var tap: Int
    """The address of the device's `_Tap`, whose clock `start` and
    `release_at` are times on."""
    var rate: Float64
    """The stream's input frames played each second: its sample rate times
    its speed."""
    var start: Float64
    """The time the playback starts at; -1 once its silence is worked out, or
    for one that starts at once."""
    var silence: Int
    """Frames of silence still to queue before the playback starts."""
    var release_at: Float64
    """The time the note is let go at, or -1 for none."""
    var held: Int
    """Frames still to queue before the note is let go, or -1 for no end."""
    var ending: Int
    """Frames still to queue before the playback stops, as it fades out, or
    -1 while nothing has stopped it."""
    var gain: Float64
    """The playback's own volume at the last frame."""
    var gain_target: Float64
    """The volume `gain` is fading to."""
    var gain_frames: Int
    """Frames left of the fade to `gain_target`."""
    var glide: Float64
    """The fraction of the way to its target each side's level moves in a
    frame, as the pan changes."""
    var sides: SIMD[DType.float64, 2]
    """How much of the left and the right channel plays, as panned."""
    var sides_target: SIMD[DType.float64, 2]
    var ring: _Ring
    """The latest frames queued, panned and mono, but before the volume, for
    `Audio.level(playback)` and `Audio.spectrum(playback)`."""

    def __init__(
        out self,
        sound: Sound,
        var voice: Optional[_Voice],
        *,
        looping: Bool,
        put: PutAudioStreamData,
        flush: FlushAudioStream,
        tap: Int,
        rate: Float64,
        gain: Float64,
        pan: Float64,
    ):
        """Feed `voice`, or `sound` where it is `None`, at once: `start`,
        `held`, and the others are set before the stream is bound."""
        self.sound = sound
        self.voice = voice^
        self.channels = max(sound._channels, 2)
        self.scratch = List[Float32](
            length=_SCRATCH_FRAMES * self.channels, fill=0.0
        )
        self.looping = looping
        self.put = put
        self.flush = flush
        self.offset = 0
        self.origin = 0
        self.fed = 0
        self.done = False
        self.tap = tap
        self.rate = rate
        self.start = -1.0
        self.silence = 0
        self.release_at = -1.0
        self.held = -1
        self.ending = -1
        self.gain = gain
        self.gain_target = gain
        self.gain_frames = 0
        self.glide = 1.0 - exp(-1.0 / (_GLIDE_SECONDS * rate))
        self.sides = _sides(pan)
        self.sides_target = self.sides
        self.ring = _Ring()

    def frame_bytes(self) -> Int:
        """Bytes in one frame of the stream's input, which is `Float32`."""
        return self.channels * 4

    def frames(self, seconds: Float64) -> Int:
        """How many frames play in `seconds`, held to what an `Int` can
        count: a time as good as for ever."""
        return Int(round(min(seconds * self.rate, 1e15)))

    def is_waiting(self) -> Bool:
        """Whether the playback hasn't reached its scheduled start."""
        return self.start >= 0.0 or self.silence > 0

    def set_rate(mut self, rate: Float64):
        """Play the stream's input at `rate` frames a second from now on, as
        its speed changes, so what is still to come, silence or a fade, takes
        as long as it would have."""
        var ratio = rate / self.rate
        self.silence = Int(Float64(self.silence) * ratio)
        self.gain_frames = Int(Float64(self.gain_frames) * ratio)
        if self.gain_frames == 0:
            self.gain = self.gain_target
        if self.ending > 0:
            self.ending = Int(Float64(self.ending) * ratio)
        self.glide = 1.0 - exp(-1.0 / (_GLIDE_SECONDS * rate))
        self.rate = rate

    def fade_to(mut self, gain: Float64, seconds: Float64):
        """Move the volume to `gain` in a straight line over `seconds`, or at
        once for 0."""
        self.gain_target = gain
        self.gain_frames = self.frames(seconds)
        if self.gain_frames == 0:
            self.gain = gain

    def fade_out(mut self, seconds: Float64):
        """Fade to silence over `seconds`, and end there, unless the playback
        already ends sooner."""
        var frames = self.frames(seconds)
        if 0 <= self.ending <= frames:
            return
        self.fade_to(0.0, seconds)
        self.ending = frames

    def set_pan(mut self, pan: Float64):
        """Glide to `pan`, or start at it, for a playback yet to start."""
        self.sides_target = _sides(pan)
        if self.fed == 0:
            self.sides = self.sides_target

    def position(self, queued: Int) -> Int:
        """The frame being heard, with `queued` frames still in the stream:
        of the sound, or for a synth since its start."""
        var frame = self.origin + max(self.fed - queued, 0)
        if self.voice:
            return frame
        var count = self.sound.frame_count()
        if self.looping and count > 0:
            return frame % count
        return min(frame, count)

    def move_to(mut self, frame: Int) -> Bool:
        """Carry on from `frame` of the sound, wherever a loop is in its
        rounds, and say whether it did: a playback told to end, which has
        queued the last of it, doesn't start again."""
        var count = self.sound.frame_count()
        if self.done and (self.looping or self.offset < count):
            return False
        self.offset = min(frame, count)
        if self.looping and self.offset == count:
            self.offset = 0
        self.origin = self.offset
        self.fed = 0
        self.done = False
        return True


def _sides(pan: Float64) -> SIMD[DType.float64, 2]:
    """How much of the left and the right channel plays at `pan`: all of both
    in the middle, and less of the one it moves away from, along a quarter of
    a cosine."""
    return SIMD[DType.float64, 2](
        cos(max(pan, 0.0) * PI / 2.0), cos(max(-pan, 0.0) * PI / 2.0)
    )


def _feed(userdata: Int, stream: Int, additional: Int32, total: Int32) abi("C"):
    """The stream callback of every playback: queue what the device asked for,
    `additional` bytes in the stream's format, of the `total` it will use, the
    rest being queued already. Runs on SDL's audio thread, so it must not
    raise or allocate."""
    var feed = Pointer[_Feed, MutUntrackedOrigin](unsafe_from_address=userdata)
    if feed[].done:
        return
    # Whole frames only, so every put starts on one.
    var frame = feed[].frame_bytes()
    var needed = (Int(additional) + frame - 1) // frame
    _read_clock(feed, max(Int(total) - Int(additional), 0) // frame)
    while needed > 0 and feed[].silence > 0:
        var count = min(needed, feed[].silence, _SCRATCH_FRAMES)
        for i in range(count * feed[].channels):
            feed[].scratch[i] = 0.0
        _queue(feed, stream, count)
        feed[].silence -= count
        needed -= count
    while needed > 0 and not feed[].done:
        needed -= _feed_some(feed, stream, needed)


def _read_clock(feed: Pointer[_Feed, MutUntrackedOrigin], queued: Int):
    """Work out how many frames are left before the playback starts, at its
    first request, and before its note is let go, from the audio clock, with
    `queued` frames in the stream ahead of the next one. This callback and the
    tap's run on the same audio thread, so it reads the clock without a lock.
    """
    var now = Pointer[_Tap, MutUntrackedOrigin](
        unsafe_from_address=feed[].tap
    )[].seconds()
    if feed[].start >= 0.0:
        feed[].silence = feed[].frames(max(feed[].start - now, 0.0))
        feed[].start = -1.0
    if feed[].release_at >= 0.0:
        # Worked out afresh each time, so a pause or a change of speed since
        # the last request leaves the note ending at its time.
        var wait = feed[].frames(max(feed[].release_at - now, 0.0))
        feed[].held = max(wait - queued - feed[].silence, 0)


def _feed_some(
    feed: Pointer[_Feed, MutUntrackedOrigin], stream: Int, needed: Int
) -> Int:
    """Queue up to `needed` frames, and return how many: as many as fit the
    scratch before the sound's end or the next thing to happen. Mark the feed
    done after its last."""
    if feed[].held == 0:
        feed[].held = -1
        feed[].release_at = -1.0
        if not feed[].voice:
            _finish(feed, stream)
            return 0
        feed[].voice.value().release()
    if feed[].ending == 0:
        _finish(feed, stream)
        return 0
    var count = min(needed, _SCRATCH_FRAMES)
    if feed[].held > 0:
        count = min(count, feed[].held)
    if feed[].ending > 0:
        count = min(count, feed[].ending)

    var ended: Bool
    if feed[].voice:
        ended = _render_voice(feed, count)
    else:
        var length = feed[].sound.frame_count()
        if length == 0 and feed[].looping:
            return needed  # nothing to play, over and over
        count = min(count, length - feed[].offset)
        _copy_sound(feed, count)
        feed[].offset += count
        ended = feed[].offset == length
        if ended and feed[].looping:
            feed[].offset = 0
            ended = False
    _shape(feed, count)
    _queue(feed, stream, count)
    feed[].fed += count
    if feed[].held > 0:
        feed[].held -= count
    if feed[].ending > 0:
        feed[].ending -= count
    if ended:
        _finish(feed, stream)
    return count


def _queue(feed: Pointer[_Feed, MutUntrackedOrigin], stream: Int, frames: Int):
    _ = feed[].put(
        stream,
        Int(feed[].scratch.unsafe_ptr()),
        Int32(frames * feed[].frame_bytes()),
    )


def _finish(feed: Pointer[_Feed, MutUntrackedOrigin], stream: Int):
    """Flush the stream, so the resampler gives up what it holds back, and be
    done."""
    _ = feed[].flush(stream)
    feed[].done = True


def _render_voice(
    feed: Pointer[_Feed, MutUntrackedOrigin], frames: Int
) -> Bool:
    """Render `frames` of the synth into the scratch, the same on both sides,
    and return whether its envelope has faded out."""
    ref voice = feed[].voice.value()
    for i in range(frames):
        var sample = Float32(voice.next())
        feed[].scratch[i * 2] = sample
        feed[].scratch[i * 2 + 1] = sample
    return voice.is_finished()


def _copy_sound(feed: Pointer[_Feed, MutUntrackedOrigin], frames: Int):
    """Copy the sound's next `frames` into the scratch, a mono sound's to both
    sides."""
    ref samples = feed[].sound._samples[]
    var channels = feed[].channels
    var own = feed[].sound._channels
    var first = feed[].offset * own
    for frame in range(frames):
        for channel in range(channels):
            var sample = samples[first + frame * own + min(channel, own - 1)]
            feed[].scratch[frame * channels + channel] = (
                Float32(sample) / 32768.0
            )


def _shape(feed: Pointer[_Feed, MutUntrackedOrigin], frames: Int):
    """Give the scratch's `frames` the playback's pan and volume, each moved
    on a frame at a time, and write them into the ring, mixed down to mono,
    between the two."""
    var channels = feed[].channels
    for frame in range(frames):
        var first = frame * channels
        # Only two channels have a left and a right to pan between.
        if channels == 2:
            feed[].sides += (feed[].sides_target - feed[].sides) * feed[].glide
            feed[].scratch[first] *= Float32(feed[].sides[0])
            feed[].scratch[first + 1] *= Float32(feed[].sides[1])
        if feed[].gain_frames > 0:
            feed[].gain += (feed[].gain_target - feed[].gain) / Float64(
                feed[].gain_frames
            )
            feed[].gain_frames -= 1
        var total: Float32 = 0.0
        for channel in range(channels):
            total += feed[].scratch[first + channel]
            feed[].scratch[first + channel] *= Float32(feed[].gain)
        feed[].ring.write(total / Float32(channels))
