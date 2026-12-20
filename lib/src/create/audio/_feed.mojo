"""What feeds a playback's stream, on SDL's audio thread.

Every playback is fed by a stream callback, `_feed`, from a `_Feed` on the
heap: the callback queues what the device asks for, as it asks, so a playback
is fed whatever the program's frame rate, or with no frames at all. A
playback of a `Sound` queues the sound's own samples; a playback of a
`Synth` renders them with its `_Voice` as they are asked for.
"""

from ._sdl_audio import FlushAudioStream, PutAudioStreamData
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
    """Where a synth renders, before it is queued: allocated here, since the
    callback can't allocate."""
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

    def __init__(
        out self,
        sound: Sound,
        looping: Bool,
        put: PutAudioStreamData,
        flush: FlushAudioStream,
    ):
        self.sound = sound
        self.voice = None
        self.scratch = List[Float32]()
        self.looping = looping
        self.put = put
        self.flush = flush
        self.offset = 0
        self.fed = 0
        self.done = False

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


def _feed(userdata: Int, stream: Int, additional: Int32, total: Int32) abi("C"):
    """The stream callback of every playback: queue what the device asked for,
    `additional` bytes in the stream's format. Runs on SDL's audio thread, so
    it must not raise or allocate."""
    var feed = Pointer[_Feed, MutUntrackedOrigin](unsafe_from_address=userdata)
    if feed[].done:
        return
    if feed[].voice:
        _feed_voice(feed, stream, Int(additional))
    else:
        _feed_sound(feed, stream, Int(additional))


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
            feed[].scratch[i] = Float32(voice.next())
        _ = feed[].put(
            stream, Int(feed[].scratch.unsafe_ptr()), Int32(count * 4)
        )
        feed[].fed += count * 4
        needed -= count
        if voice.is_finished():
            _ = feed[].flush(stream)
            feed[].done = True
            return
