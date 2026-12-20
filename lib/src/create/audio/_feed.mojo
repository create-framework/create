"""What feeds a playback's stream, on SDL's audio thread.

Every playback is fed by a stream callback, `_feed`, from a `_Feed` on the
heap: the callback queues what the device asks for, as it asks, so a playback
is fed whatever the program's frame rate, or with no frames at all. A
playback of a `Sound` queues the sound's own samples; a playback of a
`Synth` renders them with its `_Voice` as they are asked for. A playback
scheduled on the audio clock queues silence until its time.
"""

from ._analyser import _Ring
from ._sdl_audio import FlushAudioStream, PutAudioStreamData
from ._tap import _Tap
from ._voice import _Voice
from .sound import Sound

comptime _SCRATCH_FRAMES = 1024
"""How many samples a synth renders at a time, into the feed's scratch."""


struct _Feed(Movable):
    """What a playback's stream callback reads and writes, on SDL's audio
    thread. It lives on the heap, so its address holds while `_Slot`s move in
    their list. The callback runs with the stream locked, so the main thread
    reads or writes it only between `SDLAudio.lock` and `unlock`."""

    var sound: Sound
    """The sound playing: a copy, sharing its samples, that keeps them alive
    while the callback reads them. Empty for a synth."""
    var voice: Optional[_Voice]
    """The synth playing, rendered as the device asks; `None` for a sound."""
    var scratch: List[Float32]
    """Where a synth renders, and silence is queued from: allocated here,
    since the callback can't allocate."""
    var looping: Bool
    """Whether the sound starts again at its end, rather than ending."""
    var put: PutAudioStreamData
    var flush: FlushAudioStream
    var offset: Int
    """The byte of the sound's samples to queue next."""
    var fed: Int
    """Bytes queued so far, all told."""
    var done: Bool
    """Whether a one-shot has queued its last sample, or a synth has faded
    out. A looping feed is never done."""
    var start: Float64
    """The time, on the audio clock, the playback starts at; -1 once its
    silence is worked out, or for one that starts at once."""
    var tap: Int
    """The address of the device's `_Tap`, whose clock `start` is measured
    against."""
    var rate: Float64
    """The stream's input frames played each second: its sample rate times
    its speed."""
    var silence: Int
    """Bytes of silence still to queue before the playback starts."""
    var ring: _Ring
    """The latest samples queued, mono, for `Audio.level(playback)` and
    `Audio.spectrum(playback)`."""

    def __init__(
        out self,
        sound: Sound,
        looping: Bool,
        put: PutAudioStreamData,
        flush: FlushAudioStream,
    ):
        self.sound = sound
        self.voice = None
        self.scratch = List[Float32](length=_SCRATCH_FRAMES, fill=0.0)
        self.looping = looping
        self.put = put
        self.flush = flush
        self.offset = 0
        self.fed = 0
        self.done = False
        self.start = -1.0
        self.tap = 0
        self.rate = 1.0
        self.silence = 0
        self.ring = _Ring()

    def __init__(
        out self,
        var voice: _Voice,
        put: PutAudioStreamData,
        flush: FlushAudioStream,
    ):
        self.sound = Sound(_samples=List[Int16](), _channels=1, _sample_rate=1)
        self.voice = voice^
        self.scratch = List[Float32](length=_SCRATCH_FRAMES, fill=0.0)
        self.looping = False
        self.put = put
        self.flush = flush
        self.offset = 0
        self.fed = 0
        self.done = False
        self.start = -1.0
        self.tap = 0
        self.rate = 1.0
        self.silence = 0
        self.ring = _Ring()

    def schedule(mut self, start: Float64, tap: Int, rate: Float64):
        """Start at `start` seconds on the clock of the `_Tap` at address
        `tap`, rather than at once, with the stream's input played at `rate`
        frames a second."""
        self.start = start
        self.tap = tap
        self.rate = rate

    def set_rate(mut self, rate: Float64):
        """Play the stream's input at `rate` frames a second from now on, as
        its speed changes, so the silence still to queue lasts as long."""
        var frames = self.silence // self.frame_bytes()
        self.silence = (
            Int(Float64(frames) * rate / self.rate) * self.frame_bytes()
        )
        self.rate = rate

    def frame_bytes(self) -> Int:
        """Bytes in one frame of the stream's input."""
        if self.voice:
            return 4
        return self.sound._channels * 2

    def is_waiting(self) -> Bool:
        """Whether the playback hasn't reached its scheduled start."""
        return self.start >= 0.0 or self.silence > 0


def _feed(userdata: Int, stream: Int, additional: Int32, total: Int32) abi("C"):
    """The stream callback of every playback: queue what the device asked for,
    `additional` bytes in the stream's format. Runs on SDL's audio thread, so
    it must not raise or allocate."""
    var feed = Pointer[_Feed, MutUntrackedOrigin](unsafe_from_address=userdata)
    if feed[].done:
        return
    var needed = _queue_silence(feed, stream, Int(additional))
    if needed <= 0:
        return
    if feed[].voice:
        _feed_voice(feed, stream, needed)
    else:
        _feed_sound(feed, stream, needed)


def _queue_silence(
    feed: Pointer[_Feed, MutUntrackedOrigin], stream: Int, additional: Int
) -> Int:
    """Queue what is left of a scheduled playback's silence, up to
    `additional` bytes, and return how many bytes are still asked for. The
    silence is worked out at the first request, from the audio clock then:
    this callback and the tap's run on the same audio thread, so it reads the
    clock without a lock."""
    if feed[].start >= 0.0:
        var tap = Pointer[_Tap, MutUntrackedOrigin](
            unsafe_from_address=feed[].tap
        )
        var wait = max(feed[].start - tap[].seconds(), 0.0)
        var frames = Int(round(wait * feed[].rate))
        feed[].silence = frames * feed[].frame_bytes()
        feed[].start = -1.0
    var needed = additional
    if feed[].silence == 0:
        return needed
    for i in range(_SCRATCH_FRAMES):
        feed[].scratch[i] = 0.0
    var frame = feed[].frame_bytes()
    while needed > 0 and feed[].silence > 0:
        var asked = (needed + frame - 1) // frame * frame
        var count = min(
            feed[].silence, asked, _SCRATCH_FRAMES * 4 // frame * frame
        )
        _ = feed[].put(stream, Int(feed[].scratch.unsafe_ptr()), Int32(count))
        feed[].silence = max(feed[].silence - count, 0)
        needed -= count
    return needed


def _feed_sound(
    feed: Pointer[_Feed, MutUntrackedOrigin], stream: Int, additional: Int
):
    """Queue a sound's samples from where the last call left off. A looping
    feed goes round again at the end; a one-shot queues its last sample,
    flushes the stream so the resampler gives up what it holds back, and is
    done."""
    var samples = Int(feed[].sound._samples[].unsafe_ptr())
    var length = len(feed[].sound._samples[]) * 2
    if length == 0:
        feed[].done = not feed[].looping
        return
    # Whole frames only, so every put starts on one.
    var frame = feed[].sound._channels * 2
    var needed = (additional + frame - 1) // frame * frame
    while needed > 0:
        var count = min(length - feed[].offset, needed)
        _ = feed[].put(stream, samples + feed[].offset, Int32(count))
        _write_frames(feed, feed[].offset // 2, count // frame)
        feed[].offset += count
        feed[].fed += count
        needed -= count
        if feed[].offset == length:
            if not feed[].looping:
                _ = feed[].flush(stream)
                feed[].done = True
                return
            feed[].offset = 0


def _feed_voice(
    feed: Pointer[_Feed, MutUntrackedOrigin], stream: Int, additional: Int
):
    """Render a synth's samples, mono `Float32`, as many as asked, a scratch
    buffer at a time. Once its envelope has faded out, flush the stream and
    be done."""
    ref voice = feed[].voice.value()
    var needed = (additional + 3) // 4
    while needed > 0:
        var count = min(needed, _SCRATCH_FRAMES)
        for i in range(count):
            var sample = Float32(voice.next())
            feed[].scratch[i] = sample
            feed[].ring.write(sample)
        _ = feed[].put(
            stream, Int(feed[].scratch.unsafe_ptr()), Int32(count * 4)
        )
        feed[].fed += count * 4
        needed -= count
        if voice.is_finished():
            _ = feed[].flush(stream)
            feed[].done = True
            return


def _write_frames(
    feed: Pointer[_Feed, MutUntrackedOrigin], first: Int, frames: Int
):
    """Write `frames` of the sound's frames, from its sample `first`, into
    the feed's ring, each mixed down to mono."""
    ref samples = feed[].sound._samples[]
    var channels = feed[].sound._channels
    var scale = 1.0 / (32767.0 * Float32(channels))
    for f in range(frames):
        var total: Float32 = 0.0
        for c in range(channels):
            total += Float32(samples[first + f * channels + c])
        feed[].ring.write(total * scale)
