"""What a `Microphone`'s recording stream feeds, on SDL's audio thread."""

from ._analyser import _Ring
from ._sdl_audio import GetAudioStreamData, PutAudioStreamData

comptime _CHUNK = 1024
"""How many samples the callback takes from the stream at a time."""


struct _Listener(Movable):
    """What a recording stream's callback writes: the latest samples, in a
    ring, and the whole of a recording while one is made. It lives on the heap, so its address holds for the callback, which
    runs with the stream locked; the main thread reads the ring, and starts
    and stops a recording, only between `SDLAudio.lock` and `unlock`."""

    var ring: _Ring
    var scratch: List[Float32]
    """Where the callback takes samples into: allocated here, since the
    callback can't allocate."""
    var get: GetAudioStreamData
    var put: PutAudioStreamData
    var recording: Int
    """The stream a recording is kept in, or 0 while none is made. It is
    bound to no device, so it only holds what it is given: SDL grows it, as
    the callback can't grow a list."""

    def __init__(out self, get: GetAudioStreamData, put: PutAudioStreamData):
        self.ring = _Ring()
        self.scratch = List[Float32](length=_CHUNK, fill=0.0)
        self.get = get
        self.put = put
        self.recording = 0


def _listen(
    userdata: Int, stream: Int, additional: Int32, total: Int32
) abi("C"):
    """A recording stream's callback: take what the device has recorded,
    `additional` bytes, and keep it in the ring, and in the recording if one
    is being made. Runs on SDL's audio thread,
    so it must not raise or allocate."""
    var listener = Pointer[_Listener, MutUntrackedOrigin](
        unsafe_from_address=userdata
    )
    var left = Int(additional)
    while left > 0:
        var asked = min(left, _CHUNK * 4)
        var taken = Int(
            listener[].get(
                stream, Int(listener[].scratch.unsafe_ptr()), Int32(asked)
            )
        )
        if taken <= 0:
            return
        for i in range(taken // 4):
            listener[].ring.write(listener[].scratch[i])
        if listener[].recording != 0:
            _ = listener[].put(
                listener[].recording,
                Int(listener[].scratch.unsafe_ptr()),
                Int32(taken),
            )
        left -= taken
