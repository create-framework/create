"""Encoding and writing a recording's frames while the program goes on.

A `GifRecorder` starts a thread for the length of a recording. The thread
that runs the program copies each captured frame into a queue and carries
on, and the recorder's encodes them in order and writes them to the file. A
frame's bytes depend only on its pixels and those of the frame before, so the
file is the same whichever thread makes it.

The queue is short, and `add` waits while it is full. So frames that come
faster than they can be encoded slow the program down rather than being
dropped or filling the memory.
"""

from std.ffi import external_call
from std.memory import OwnedPointer, unsafe_memcpy

from ._gif import DISPOSE_BACKGROUND, DISPOSE_KEEP, GifWriter
from ._gif_encoder import EncodedFrame, GifEncoder
from ._pool import _lock, _start_thread, _SYNC_BYTES, _unlock, thread_count

comptime _MOST_WAITING = 3
"""The frames that may wait for the thread: enough that one slow to encode
doesn't hold the program up, at the cost of memory for each."""


def _centiseconds(slot: Int, fps: Float64) -> Int:
    """When `slot` starts, in a GIF's hundredths of a second from the first.
    Delays are differences of these, so rounding never accumulates."""
    return Int(Float64(slot) * 100.0 / fps + 0.5)


struct _Stream(Movable):
    """The GIF being recorded: its file, and what its next frame depends on."""

    var writer: GifWriter
    var encoder: GifEncoder
    var fps: Float64
    var dither: Bool
    var transparent: Bool
    var pending: Optional[EncodedFrame]
    """The latest frame that changed anything. Its delay is written ahead of
    its pixels, so it waits until the next one says how long it was shown."""
    var previous: Optional[List[UInt8]]
    """The last frame added, in an opaque recording: what the next is
    compared with, so it need hold only what changed."""
    var written: Int
    """Centiseconds already given to the frames written."""

    def __init__(
        out self,
        var writer: GifWriter,
        fps: Float64,
        dither: Bool,
        transparent: Bool,
    ):
        self.writer = writer^
        self.encoder = GifEncoder()
        self.fps = fps
        self.dither = dither
        self.transparent = transparent
        self.pending = None
        self.previous = None
        self.written = 0

    def add(
        mut self, var pixels: List[UInt8], slot: Int
    ) raises -> Optional[List[UInt8]]:
        """Encode `pixels` as the frame of `slot`, and write the one before
        it, now that its length is known. Return a buffer that is no longer
        needed, if there is one.

        An opaque recording's frame after the first holds only the rectangle
        that changed, drawn over the one before it, with the pixels in it
        that didn't change transparent; a frame where nothing changed isn't
        written at all, and the one before it is shown for longer. A
        transparent recording's frames replace each other, so each is whole.
        """
        var frame: Optional[EncodedFrame]
        if case .some(previous) = self.previous:
            frame = self.encoder.encode_changes(
                previous,
                pixels,
                self.writer.width,
                self.writer.height,
                dither=self.dither,
            )
        else:
            frame = self.encoder.encode(
                pixels,
                self.writer.width,
                self.writer.height,
                dither=self.dither,
                transparent=self.transparent,
            )
        if frame:
            self._write_pending(slot)
            self.pending = frame^
        if self.transparent:
            return pixels^
        var unneeded = self.previous^
        self.previous = pixels^
        return unneeded^

    def _write_pending(mut self, until_slot: Int) raises:
        """Write the waiting frame, shown until `until_slot` begins."""
        if not self.pending:
            return
        var end = _centiseconds(until_slot, self.fps)
        var frame = self.pending.take()
        self.writer.write_frame(
            frame,
            end - self.written,
            DISPOSE_BACKGROUND if self.transparent else DISPOSE_KEEP,
        )
        self.written = end

    def finish(mut self, until_slot: Int) raises:
        """Write the waiting frame, shown until `until_slot` begins, and the
        trailer, and move the file into place."""
        self._write_pending(until_slot)
        self.writer.finish()


struct _Waiting(Movable):
    """A captured frame waiting to be encoded."""

    var pixels: List[UInt8]
    var slot: Int

    def __init__(out self, var pixels: List[UInt8], slot: Int):
        self.pixels = pixels^
        self.slot = slot


struct _Shared(Movable):
    """What both threads use: on the heap, at an address that doesn't move.
    `mutex` guards every field but `stream`, which is the recorder's
    thread's until that thread is joined."""

    var mutex: List[UInt8]
    var changed: List[UInt8]
    """Signalled when a field the other thread waits on changes."""
    var waiting: List[_Waiting]
    var spare: List[List[UInt8]]
    """Frames' buffers done with, for the next ones."""
    var stop: Bool
    """Set when no more frames are coming."""
    var drop: Bool
    """Set with `stop` when the frames still waiting aren't wanted."""
    var error: Optional[String]
    """Why a frame couldn't be written, which ends the thread."""
    var stream: _Stream

    def __init__(out self, var stream: _Stream):
        self.mutex = List[UInt8](length=_SYNC_BYTES, fill=0)
        self.changed = List[UInt8](length=_SYNC_BYTES, fill=0)
        self.waiting = List[_Waiting]()
        self.spare = List[List[UInt8]]()
        self.stop = False
        self.drop = False
        self.error = None
        self.stream = stream^

    def wait(mut self):
        """Wait for `changed`, with `mutex` held before and after."""
        _ = external_call["pthread_cond_wait", Int32](
            self.changed.unsafe_ptr(), self.mutex.unsafe_ptr()
        )

    def signal(mut self):
        """Signal `changed`, with `mutex` held. Only one thread ever waits:
        the recorder's when there are no frames, or the program's when there
        are too many."""
        _ = external_call["pthread_cond_signal", Int32](
            self.changed.unsafe_ptr()
        )

    def encode_next(mut self) raises:
        """Encode the first frame waiting, with `mutex` held before and
        after but not while encoding."""
        var frame = self.waiting.pop(0)
        self.signal()
        _unlock(self.mutex)
        var pixels = List[UInt8]()
        swap(pixels, frame.pixels)
        var unneeded: Optional[List[UInt8]]
        try:
            unneeded = self.stream.add(pixels^, frame.slot)
        finally:
            _lock(self.mutex)
        if unneeded:
            self.spare.append(unneeded.take())


comptime _SharedPointer = Pointer[_Shared, MutUntrackedOrigin]


def _encode_frames(address: Int) abi("C") -> Int:
    """The recorder's thread: encode the frames as they come, until there are
    no more or one can't be written."""
    ref shared = _SharedPointer(unsafe_from_address=address)[]
    _lock(shared.mutex)
    while not shared.drop:
        if len(shared.waiting) == 0:
            if shared.stop:
                break
            shared.wait()
            continue
        try:
            shared.encode_next()
        except e:
            shared.error = String(e)
            shared.signal()
            break
    _unlock(shared.mutex)
    return 0


struct GifRecorder(Movable):
    """Records frames to a `GifWriter` on a thread of its own, from its first
    frame until `finish`, `discard`, or `cancel`."""

    var _owner: OwnedPointer[_Shared]
    var _shared: _SharedPointer
    var _thread: Optional[UInt64]
    """The thread's `pthread_t`, until it is joined. `None` too when there is
    none: where the process has one thread to use (`CREATE_THREADS=1`, or a
    single core) or can't start another. `add` encodes the frames then."""

    def __init__(
        out self,
        var writer: GifWriter,
        *,
        fps: Float64,
        dither: Bool,
        transparent: Bool,
    ):
        self._owner = OwnedPointer(
            _Shared(_Stream(writer^, fps, dither, transparent))
        )
        self._shared = _SharedPointer(
            unsafe_from_address=Int(Pointer(to=self._owner[]))
        )
        _ = external_call["pthread_mutex_init", Int32](
            self._shared[].mutex.unsafe_ptr(), Int(0)
        )
        _ = external_call["pthread_cond_init", Int32](
            self._shared[].changed.unsafe_ptr(), Int(0)
        )
        self._thread = None
        if thread_count() > 1:
            self._thread = _start_thread(_encode_frames, Int(self._shared))

    def add(mut self, pixels: List[UInt8], slot: Int) raises:
        """Record a copy of `pixels` as the frame of `slot`, waiting first
        while too many frames do. Raises when an earlier frame couldn't be
        written."""
        ref shared = self._shared[]
        _lock(shared.mutex)
        while len(shared.waiting) >= _MOST_WAITING and not shared.error:
            shared.wait()
        var error = shared.error.copy()
        var copy = List[UInt8]()
        if len(shared.spare) > 0:
            copy = shared.spare.pop()
        _unlock(shared.mutex)
        if error:
            raise Error(error.take())
        # Copied while the thread carries on.
        copy.resize(unsafe_uninit_length=len(pixels))
        unsafe_memcpy(
            dest=copy.unsafe_ptr(), src=pixels.unsafe_ptr(), count=len(pixels)
        )
        _lock(shared.mutex)
        shared.waiting.append(_Waiting(copy^, slot))
        try:
            if self._thread:
                shared.signal()
            else:
                shared.encode_next()
        finally:
            _unlock(shared.mutex)

    def _join(mut self, *, drop: Bool):
        """End the thread and wait for it, once it has encoded the frames
        still waiting, or only the one it is on with `drop`."""
        if not self._thread:
            return
        ref shared = self._shared[]
        _lock(shared.mutex)
        shared.stop = True
        shared.drop = drop
        shared.signal()
        _unlock(shared.mutex)
        _ = external_call["pthread_join", Int32](self._thread.take(), Int(0))

    def finish(mut self, until_slot: Int) raises:
        """Write the frames still waiting, the last shown until `until_slot`
        begins, and move the file into place. A failure, of an earlier frame
        too, removes the unfinished file before it is raised, so a recording
        that can't be finished leaves nothing behind."""
        self._join(drop=False)
        ref shared = self._shared[]
        try:
            if shared.error:
                raise Error(shared.error.value())
            shared.stream.finish(until_slot)
        except e:
            shared.stream.writer.discard()
            raise e^

    def discard(mut self):
        """End the recording after a failure, removing its file. Never
        raises (see `GifWriter.discard`)."""
        self._join(drop=True)
        self._shared[].stream.writer.discard()

    def cancel(mut self) raises:
        """End the recording without saving it, removing its file. Raises when
        an earlier frame couldn't be written and `add` hasn't said so."""
        self._join(drop=True)
        ref shared = self._shared[]
        if shared.error:
            shared.stream.writer.discard()
            raise Error(shared.error.value())
        shared.stream.writer.cancel()

    def __deinit__(deinit self):
        """End the thread, if the program failed while it was recording. The
        unfinished file stays, as it does after a crash."""
        self._join(drop=True)
        _ = external_call["pthread_mutex_destroy", Int32](
            self._shared[].mutex.unsafe_ptr()
        )
        _ = external_call["pthread_cond_destroy", Int32](
            self._shared[].changed.unsafe_ptr()
        )
        # The shared state must outlive every use above: dropped any
        # earlier, the thread would use freed memory.
        _ = self._owner^
