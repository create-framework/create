"""The recording a canvas starts with `start_recording`, captured each time
a frame is presented.

A recording lasts across frames, so its frames are taken at present, the
only place holding each finished frame's commands. `Captures` keeps the
recording's state (its `GifRecorder` and its timing, the run's clock cut into
`1 / fps` slots), and `Backend` does the part that needs a replay: it
replays the commands for a recording's frame on the CPU, then hands the
pixels back here. `save_image` and `save_screenshot` need none of this:
each is written when it is called, by `Backend.capture`.
"""

from std.math import floor

from create.image.image_scaling import ImageScaling
from create.math.transform import Transform

from ._gif import GifWriter
from ._gif_recorder import GifRecorder
from ._surface import MemorySurface


struct _Recording(Movable):
    """A `canvas.start_recording` in progress, captured at each present it is due.

    The run's clock is cut into slots `1 / fps` long from the frame the
    recording starts in; a frame is captured in each slot the clock enters,
    and a slot no frame entered (a slow frame) extends the frame before it.
    `recorder` encodes and writes them while the program goes on.
    """

    var recorder: GifRecorder
    var width: Int
    var height: Int
    var scale: Float64
    """The capture's pixel scale: the fallback for commands whose transform
    flattens them, exactly as the live frame's autoscale factor is."""
    var capture_base: Transform
    """Design space to the capture's pixels; composed with each frame's own
    `screen_inv` at present, so a resized window records the same."""
    var scaling: ImageScaling
    """How the window's picture is enlarged onto a recording with more
    pixels, when `canvas` starts from it: the style's at the start."""
    var cropped: Bool
    """Whether this records a region rather than the whole screen: a
    region can reach past the screen, where each frame is cleared."""
    var fps: Float64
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
    """Frames captured so far."""
    var last_slot: Int
    """The slot of the last frame captured."""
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
        scaling: ImageScaling,
        cropped: Bool,
        fps: Float64,
        dither: Bool,
        transparent: Bool,
        max_slots: Optional[Int],
        max_frames: Optional[Int],
    ):
        self.width = writer.width
        self.height = writer.height
        self.recorder = GifRecorder(
            writer^, fps=fps, dither=dither, transparent=transparent
        )
        self.scale = scale
        self.capture_base = capture_base
        self.scaling = scaling
        self.cropped = cropped
        self.fps = fps
        self.transparent = transparent
        self.max_slots = max_slots
        self.max_frames = max_frames
        self.started = False
        self.start = 0.0
        self.next_slot = 0
        self.frames = 0
        self.last_slot = 0
        self.canvas = MemorySurface(self.width, self.height)
        self.window = None
        self.seeded = False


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
            recording.recorder.discard()
            raise e^
        self.recording = Optional(recording^)

    def finish_recording(mut self) raises:
        """Write the last frame and the trailer, and close the file. Nothing
        happens without a recording in progress."""
        if not self.recording:
            return
        var recording = self.recording.take()
        var until = recording.last_slot + 1
        recording.recorder.finish(until)

    def fail(mut self, error: Error):
        """End the recording in progress, if there still is one, without a
        file, and keep `error`, the failure to write that ended it, for
        `raise_failure`. Called by the backend when capturing a frame at
        present raises."""
        if self.recording:
            var recording = self.recording.take()
            recording.recorder.discard()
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
        recording.recorder.cancel()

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
            done.recorder.finish(until)
            return None
        return slot

    def add_frame(mut self, mem: MemorySurface, slot: Int) raises:
        """Record `mem`, the frame `frame_due` asked for, as the frame of
        `slot`. The recording finishes once it has its `frames`."""
        ref recording = self.recording.value()
        recording.recorder.add(mem.data, slot)
        recording.last_slot = slot
        recording.next_slot = slot + 1
        recording.frames += 1
        if (
            recording.max_frames
            and recording.frames >= recording.max_frames.value()
        ):
            self.finish_recording()
