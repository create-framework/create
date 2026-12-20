"""What feeds a playback's stream, on SDL's audio thread.

Every playback is fed by a stream callback, `_feed`, from a `_Feed` on the
heap: the callback queues what the device asks for, as it asks, so a playback
is fed whatever the program's frame rate, or with no frames at all.
"""

from ._sdl_audio import FlushAudioStream, PutAudioStreamData
from .sound import Sound


struct _Feed(Movable):
    """What a playback's stream callback reads and writes, on SDL's audio
    thread. It lives on the heap, so its address holds while `_Slot`s move in
    their list. The callback runs with the stream locked, so the main thread
    reads or writes it only between `SDLAudio.lock` and `unlock`."""

    var sound: Sound
    """The sound playing: a copy, sharing its samples, that keeps them alive
    while the callback reads them."""
    var looping: Bool
    """Whether the sound starts again at its end, rather than ending."""
    var put: PutAudioStreamData
    var flush: FlushAudioStream
    var offset: Int
    """The byte of the sound's samples to queue next."""
    var fed: Int
    """Bytes queued so far, all told."""
    var done: Bool
    """Whether a one-shot has queued its last sample. A looping feed is never
    done."""

    def __init__(
        out self,
        sound: Sound,
        looping: Bool,
        put: PutAudioStreamData,
        flush: FlushAudioStream,
    ):
        self.sound = sound
        self.looping = looping
        self.put = put
        self.flush = flush
        self.offset = 0
        self.fed = 0
        self.done = False


def _feed(userdata: Int, stream: Int, additional: Int32, total: Int32) abi("C"):
    """The stream callback of every playback: queue what the device asked for,
    `additional` bytes in the sound's format, from where the last call left
    off. A looping feed goes round again at the end; a one-shot queues its
    last sample, flushes the stream so the resampler gives up what it holds
    back, and is done. Runs on SDL's audio thread, so it must not raise or
    allocate."""
    var feed = Pointer[_Feed, MutUntrackedOrigin](unsafe_from_address=userdata)
    if feed[].done:
        return
    var samples = Int(feed[].sound._samples[].unsafe_ptr())
    var length = len(feed[].sound._samples[]) * 2
    if length == 0:
        feed[].done = not feed[].looping
        return
    # Whole frames only, so every put starts on one.
    var frame = feed[].sound._channels * 2
    var needed = (Int(additional) + frame - 1) // frame * frame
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
