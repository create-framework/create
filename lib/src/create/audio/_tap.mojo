"""What listens to the device's mix, on SDL's audio thread.

`_Tap` is called with each buffer the device mixes, after every playback is
mixed in. It counts the seconds mixed, which is the audio clock
`Audio.time()` reads and a scheduled playback starts by, and keeps the
latest frames, mixed down to mono, for `Audio.level()` and
`Audio.spectrum()`. It takes the device's sample rate from each buffer, so
the clock keeps time if SDL moves the device to one with another rate.
"""

from ._analyser import _Ring
from ._sdl_audio import MutexCall


struct _Tap(Movable):
    """The device's mix, as `_postmix` sees it. It lives on the heap, so its
    address holds for the callback. The callback and the main thread share
    it under `mutex`; a playback's stream callback, which runs on the same
    audio thread as `_postmix`, reads the clock without it."""

    var rate: Int
    """The sample rate of the latest buffer mixed."""
    var frames: Int
    """Frames mixed at `rate`, since the rate was last different."""
    var before: Float64
    """Seconds mixed before the rate was last different."""
    var ring: _Ring
    """The latest frames mixed, mono, at `rate`."""
    var mutex: Int
    var lock: MutexCall
    var unlock: MutexCall
    var destroy: MutexCall

    def __init__(
        out self,
        rate: Int,
        mutex: Int,
        lock: MutexCall,
        unlock: MutexCall,
        destroy: MutexCall,
    ):
        self.rate = rate
        self.frames = 0
        self.before = 0.0
        self.ring = _Ring()
        self.mutex = mutex
        self.lock = lock
        self.unlock = unlock
        self.destroy = destroy

    def __deinit__(deinit self):
        self.destroy(self.mutex)

    def seconds(self) -> Float64:
        """The seconds the device has mixed since it opened. The audio thread
        reads it as it is; the main thread, through `mixed`."""
        return self.before + Float64(self.frames) / Float64(self.rate)

    def mixed(self) -> Float64:
        """`seconds()`, read from the main thread."""
        self.lock(self.mutex)
        var seconds = self.seconds()
        self.unlock(self.mutex)
        return seconds


def _postmix(userdata: Int, spec: Int, buffer: Int, length: Int32) abi("C"):
    """The device's postmix callback. `spec` points to an `SDL_AudioSpec`,
    whose second `Int32` is the channel count and third the sample rate. Runs on SDL's audio thread, so
    it must not raise or allocate."""
    var tap = Pointer[_Tap, MutUntrackedOrigin](unsafe_from_address=userdata)
    var channels = Int(
        Pointer[Int32, MutUntrackedOrigin](unsafe_from_address=spec + 4)[]
    )
    channels = max(channels, 1)
    var rate = Int(
        Pointer[Int32, MutUntrackedOrigin](unsafe_from_address=spec + 8)[]
    )
    var frames = Int(length) // 4 // channels
    var samples = Pointer[Float32, MutUntrackedOrigin](
        unsafe_from_address=buffer
    )
    tap[].lock(tap[].mutex)
    if rate > 0 and rate != tap[].rate:
        tap[].before = tap[].seconds()
        tap[].frames = 0
        tap[].rate = rate
    tap[].frames += frames
    for frame in range(frames):
        var total: Float32 = 0.0
        for channel in range(channels):
            total += samples.unsafe_offset(
                frame * channels + channel
            ).unsafe_load()
        tap[].ring.write(total / Float32(channels))
    tap[].unlock(tap[].mutex)
