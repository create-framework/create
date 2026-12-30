"""The recording a canvas starts with `start_recording`, captured each time
a frame is presented.

A recording lasts across frames, so its frames are taken at present, the
only place holding each finished frame's commands. `Captures` keeps the
recording's state (its GIF writer and its timing, the run's clock cut into
`1 / fps` slots), and `Backend` does the part that needs a replay: it
replays the commands for a recording's frame on the CPU, then hands the
pixels back here. `save_image` and `save_screenshot` need none of this:
each is written when it is called, by `Backend.capture`.
"""

from std.math import floor

from create.math.transform import Transform

from ._gif import DISPOSE_BACKGROUND, DISPOSE_KEEP, GifWriter
from ._gif_encoder import EncodedFrame, GifEncoder
from ._surface import MemorySurface


def _centiseconds(slot: Int, fps: Float64) -> Int:
    """When `slot` starts, in a GIF's hundredths of a second from the first.
    Delays are differences of these, so rounding never accumulates."""
    return Int(Float64(slot) * 100.0 / fps + 0.5)


struct _Recording(Movable):
    """A `canvas.start_recording` in progress, captured at each present it is due.

    The run's clock is cut into slots `1 / fps` long from the frame the
    recording starts in; a frame is captured in each slot the clock enters,
    and a slot no frame entered (a slow frame) extends the frame before it.
    A frame's delay is written ahead of its pixels, so the latest capture
    waits in `pending` until the next one says how many slots it covered.
    """

    var writer: GifWriter
    var encoder: GifEncoder
    var width: Int
    var height: Int
    var scale: Float64
    """The capture's pixel scale: the fallback for commands whose transform
    flattens them, exactly as the live frame's autoscale factor is."""
    var capture_base: Transform
    """Design space to the capture's pixels; composed with each frame's own
    `screen_inv` at present, so a resized window records the same."""
    var cropped: Bool
    """Whether this records a region rather than the whole screen: a
    region can reach past the screen, where each frame is cleared."""
    var fps: Float64
    var dither: Bool
    var transparent: Bool
    """Whether the background is left out: frames replayed without their
    clears, encoded with a transparent index and disposed of to the
    background, so each replaces the last."""
    var max_slots: Optional[Int]
    """From `seconds`: the slots the recording may fill."""
    var max_frames: Optional[Int]
    var started: Bool
    var start: Float64
    """The clock at the first present: slot 0 begins there."""
    var next_slot: Int
    var frames: Int
    """Frames captured so far, the pending one included."""
    var pending: Optional[EncodedFrame]
    var previous: Optional[List[UInt8]]
    """The last frame added, as captured, in an opaque recording: what the
    next is compared with, so it need hold only what changed."""
    var pending_slot: Int
    var written: Int
    """Centiseconds already given to the frames written."""
    var canvas: Optional[MemorySurface]
    """The recording's own pixels, at its size, kept for the whole
    recording: what each frame is replayed onto. With the autoclear off,
    every presented frame is replayed onto it, captured or not, so it holds
    what the screen holds. An `Optional` only so the backend can take it
    out while it replays onto it."""
    var window: Optional[Tuple[Int, Int, Int]]
    """The window's pixel size and GPU sample count at the last present.
    A change starts the screen's picture over from transparent with the
    autoclear off, so it starts `canvas` over too."""
    var seeded: Bool
    """Whether `canvas` has had its first frame. With the autoclear off,
    that one is the window's finished frame, the picture earlier frames
    left included, which no command can replay."""

    def __init__(
        out self,
        var writer: GifWriter,
        scale: Float64,
        capture_base: Transform,
        cropped: Bool,
        fps: Float64,
        dither: Bool,
        transparent: Bool,
        max_slots: Optional[Int],
        max_frames: Optional[Int],
    ):
        self.width = writer.width
        self.height = writer.height
        self.writer = writer^
        self.encoder = GifEncoder()
        self.scale = scale
        self.capture_base = capture_base
        self.cropped = cropped
        self.fps = fps
        self.dither = dither
        self.transparent = transparent
        self.max_slots = max_slots
        self.max_frames = max_frames
        self.started = False
        self.start = 0.0
        self.next_slot = 0
        self.frames = 0
        self.pending = None
        self.previous = None
        self.pending_slot = 0
        self.written = 0
        self.canvas = MemorySurface(self.width, self.height)
        self.window = None
        self.seeded = False

    def write_pending(mut self, until_slot: Int) raises:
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


def _finish(var recording: _Recording, until_slot: Int) raises:
    """Write `recording`'s waiting frame, shown until `until_slot` begins,
    and its trailer, and move the file into place. A failure removes the
    unfinished file before it is raised, so a recording that can't be
    finished leaves nothing behind."""
    try:
        recording.write_pending(until_slot)
        recording.writer.finish()
    except e:
        recording.writer.discard()
        raise e^


struct Captures(Movable):
    """The recording in progress, the clock it is timed by, and why the
    last one stopped, if it failed to write."""

    var recording: Optional[_Recording]
    """A `canvas.start_recording` in progress; see `_record_frame`."""
    var clock: Float64
    """The run's elapsed time at the frame being recorded, handed in by the
    loops (render never imports core): what a recording is timed by."""
    var failure: Optional[String]
    """Why a recording stopped while a frame was presented: it failed to
    write. Kept for the next recording call to raise, or the loop once the
    run ends, since nothing of the program's is on the stack at present."""

    def __init__(out self):
        self.recording = None
        self.clock = 0.0
        self.failure = None

    def start_recording(mut self, var recording: _Recording) raises:
        """Make `recording` the one in progress, finishing any before it. A
        failure to finish that one raises, and removes `recording`'s file."""
        try:
            self.finish_recording()
        except e:
            recording.writer.discard()
            raise e^
        self.recording = Optional(recording^)

    def finish_recording(mut self) raises:
        """Write the last frame and the trailer, and close the file. Nothing
        happens without a recording in progress."""
        if not self.recording:
            return
        var recording = self.recording.take()
        var until = recording.pending_slot + 1
        _finish(recording^, until)

    def fail(mut self, error: Error):
        """End the recording in progress, if there still is one, without a
        file, and keep `error`, the failure to write that ended it, for
        `raise_failure`. Called by the backend when capturing a frame at
        present raises."""
        if self.recording:
            var recording = self.recording.take()
            recording.writer.discard()
        self.failure = String(error)

    def raise_failure(mut self) raises:
        """Raise the failure that stopped the last recording at present,
        once. Nothing happens when there is none."""
        if self.failure:
            raise Error(self.failure.take())

    def cancel_recording(mut self) raises:
        """End the recording in progress without saving it. Nothing happens
        without one."""
        if not self.recording:
            return
        var recording = self.recording.take()
        recording.writer.cancel()

    def frame_due(mut self) raises -> Optional[Int]:
        """The slot the presented frame should be captured in, or `None`
        when there is no recording or its next slot has not begun. Starts
        the recording's clock at its first present, and finishes it once
        its `seconds` are up instead of asking for a frame."""
        if not self.recording:
            return None
        ref recording = self.recording.value()
        if not recording.started:
            recording.started = True
            recording.start = self.clock
        # A hair of slack, so a clock landing exactly on a slot's start
        # counts as inside it despite rounding.
        var slot = Int(
            floor((self.clock - recording.start) * recording.fps + 1e-6)
        )
        if slot < recording.next_slot:
            return None
        if recording.max_slots and slot >= recording.max_slots.value():
            var done = self.recording.take()
            var until = done.max_slots.value()
            _finish(done^, until)
            return None
        return slot

    def add_frame(mut self, mem: MemorySurface, slot: Int) raises:
        """Encode `mem`, the frame `frame_due` asked for, as the frame of
        `slot`: the one before it is written now that its length is known,
        and the recording finishes once it has its `frames`.

        An opaque recording's frame after the first holds only the rectangle
        that changed, drawn over the one before it, with the pixels in it
        that didn't change transparent; a frame where nothing changed isn't
        written at all, and the one before it is shown for longer. A
        transparent recording's frames replace each other, so each is whole.
        """
        ref recording = self.recording.value()
        var frame: Optional[EncodedFrame]
        if case .some(previous) = recording.previous:
            frame = recording.encoder.encode_changes(
                previous,
                mem.data,
                recording.width,
                recording.height,
                dither=recording.dither,
            )
        else:
            frame = recording.encoder.encode(
                mem.data,
                recording.width,
                recording.height,
                dither=recording.dither,
                transparent=recording.transparent,
            )
        if not recording.transparent:
            recording.previous = mem.data.copy()
        if frame:
            recording.write_pending(slot)
            recording.pending = frame^
        # The waiting frame is shown until the slot after this one, whether
        # this one replaced it or added nothing.
        recording.pending_slot = slot
        recording.next_slot = slot + 1
        recording.frames += 1
        if (
            recording.max_frames
            and recording.frames >= recording.max_frames.value()
        ):
            self.finish_recording()
