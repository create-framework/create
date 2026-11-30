"""The captures a canvas files while it records, serviced when the frame
is presented: `save_image`, `save_screenshot` and `start_recording`.

Present is the only place holding both the finished frame and its unconsumed
commands, so a capture is a request until then. `Captures` keeps the
requests and the recording's state (its GIF writer and its timing, the
run's clock cut into `1 / fps` slots), and `Backend` does the part that
needs a replay: it replays the commands for a `save_image` or a recording's
frame on the CPU, then hands the pixels back here.
"""

from std.math import floor

from create.math.transform import Transform

from ._gif import (
    DISPOSE_BACKGROUND,
    DISPOSE_KEEP,
    EncodedFrame,
    GifWriter,
    encode_frame,
)
from ._gl_backend import GLRenderer
from ._png import write_png
from ._surface import MemorySurface, Surface, _force_opaque
from std.memory import unsafe_memcpy


@fieldwise_init
struct _ImageRequest(Copyable, Movable):
    """A `canvas.save_image` that has not been serviced yet.

    Filed while recording and flushed at present, because present is the only
    place holding both the finished command buffer and a target to replay it
    onto. Deferring also makes the contract honest: the file gets the *whole*
    frame no matter where in `update` the call was made.
    """

    var path: String
    var width: Int
    var height: Int
    var scale: Float64
    """The capture's pixel scale: the fallback for commands whose transform
    is not uniform, exactly as the live frame's autoscale factor is."""
    var rebase: Transform
    """`capture_base @ window_base_inv`: see `replay`'s `pre`."""
    var transparent: Bool


def _centiseconds(slot: Int, fps: Float64) -> Int:
    """When `slot` starts, in a GIF's hundredths of a second from the first.
    Delays are differences of these, so rounding never accumulates."""
    return Int(Float64(slot) * 100.0 / fps + 0.5)


def _changed_rect(
    previous: List[UInt8], current: List[UInt8], width: Int, height: Int
) -> Optional[Tuple[Int, Int, Int, Int]]:
    """The smallest rectangle, as left, top, width and height, holding
    every pixel whose colour differs between the two `width` x `height`
    RGBA frames, or `None` if none does. Alpha is not compared: an opaque
    GIF shows none."""
    var a = previous.unsafe_ptr()
    var b = current.unsafe_ptr()
    var left = width
    var right = -1
    var top = height
    var bottom = -1
    for y in range(height):
        var first = -1
        var last = -1
        for x in range(width):
            var o = (y * width + x) * 4
            if (
                a[unsafe_offset=o] != b[unsafe_offset=o]
                or a[unsafe_offset=o + 1] != b[unsafe_offset=o + 1]
                or a[unsafe_offset=o + 2] != b[unsafe_offset=o + 2]
            ):
                if first < 0:
                    first = x
                last = x
        if first >= 0:
            left = min(left, first)
            right = max(right, last)
            top = min(top, y)
            bottom = y
    if right < 0:
        return None
    return (left, top, right - left + 1, bottom - top + 1)


def _delta(
    previous: List[UInt8],
    current: List[UInt8],
    width: Int,
    rect: Tuple[Int, Int, Int, Int],
) -> Tuple[List[UInt8], Bool]:
    """`rect` of `current` (a frame `width` wide), with the pixels whose
    colour `previous` already has at alpha 0 and the rest at 255, and
    whether there were any of the first: the frame to draw over `previous`
    so the image becomes `current`."""
    var w = rect[2]
    var h = rect[3]
    var out = List[UInt8](length=w * h * 4, fill=0)
    var holes = False
    var a = previous.unsafe_ptr()
    var b = current.unsafe_ptr()
    var d = out.unsafe_ptr()
    for y in range(h):
        for x in range(w):
            var o = ((rect[1] + y) * width + rect[0] + x) * 4
            var p = (y * w + x) * 4
            if (
                a[unsafe_offset=o] == b[unsafe_offset=o]
                and a[unsafe_offset=o + 1] == b[unsafe_offset=o + 1]
                and a[unsafe_offset=o + 2] == b[unsafe_offset=o + 2]
            ):
                holes = True
                continue
            for k in range(3):
                d[unsafe_offset=p + k] = b[unsafe_offset=o + k]
            d[unsafe_offset=p + 3] = 255
    return (out^, holes)


struct _Recording(Movable):
    """A `canvas.start_recording` in progress, captured at each present it is due.

    The run's clock is cut into slots `1 / fps` long from the frame the
    recording starts in; a frame is captured in each slot the clock enters,
    and a slot no frame entered (a slow frame) extends the frame before it.
    A frame's delay is written ahead of its pixels, so the latest capture
    waits in `pending` until the next one says how many slots it covered.
    """

    var writer: GifWriter
    var width: Int
    var height: Int
    var scale: Float64
    """The capture's pixel scale, as `_ImageRequest.scale`."""
    var capture_base: Transform
    """Design space to the capture's pixels; composed with each frame's own
    `screen_inv` at present, so a resized window records the same."""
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
        fps: Float64,
        dither: Bool,
        transparent: Bool,
        max_slots: Optional[Int],
        max_frames: Optional[Int],
    ):
        self.width = writer.width
        self.height = writer.height
        self.writer = writer^
        self.scale = scale
        self.capture_base = capture_base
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


struct Captures(Movable):
    """The capture requests filed this frame and the recording in progress."""

    var recording: Optional[_Recording]
    """A `canvas.start_recording` in progress; see `_record_frame`."""
    var clock: Float64
    """The run's elapsed time at the frame being recorded, handed in by the
    loops (render never imports core): what a recording is timed by."""
    var pending_screenshots: List[String]
    """The `save_screenshot`s filed by this frame, serviced at present, in
    the order they were called.

    Just paths: a screenshot has no geometry to decide, which is the whole
    difference from `_ImageRequest`: it is whatever the framebuffer holds
    once the frame has been rendered, so every one is the same pixels.
    """
    var pending_images: List[_ImageRequest]
    """The `save_image`s filed by this frame, serviced at present, in the
    order they were called. Each is kept, since two saves of one frame are a
    real use, such as a preview and a print at another `pixel_scale`, and a
    numbered save has already taken its number."""

    def __init__(out self):
        self.recording = None
        self.clock = 0.0
        self.pending_screenshots = List[String]()
        self.pending_images = List[_ImageRequest]()

    def request_image(mut self, var request: _ImageRequest):
        """File a design-size capture of the frame being recorded."""
        self.pending_images.append(request^)

    def request_screenshot(mut self, path: String):
        """File a framebuffer-resolution capture of the frame being recorded."""
        self.pending_screenshots.append(path)

    def take_screenshots(mut self) -> List[String]:
        """The screenshots filed this frame, leaving none pending."""
        var paths = self.pending_screenshots.copy()
        self.pending_screenshots.clear()
        return paths^

    def take_images(mut self) -> List[_ImageRequest]:
        """The image captures filed this frame, leaving none pending."""
        var requests = self.pending_images.copy()
        self.pending_images.clear()
        return requests^

    def flush_screenshot[o: Origin[mut=True]](mut self, s: Surface[o]) raises:
        """Service the pending `save_screenshot`s by copying the finished
        buffer, once for them all.

        After the replay, so the bars are in it: a screenshot is what the user
        saw, and at this point `s` already is that. Near-free: a copy of the
        frame, with no second rasterisation.
        """
        var paths = self.take_screenshots()
        if not paths:
            return
        var mem = MemorySurface(s.width, s.height)
        unsafe_memcpy(
            dest=mem.data.unsafe_ptr(),
            src=s.px,
            count=s.width * s.height * 4,
        )
        for path in paths:
            mem.save(path, subject="Canvas.save_screenshot")

    def flush_screenshot_gpu(
        mut self, mut gl: GLRenderer, width: Int, height: Int
    ) raises:
        """The GPU counterpart: read the real framebuffer back off the driver.

        There is no host buffer to copy from here, so this is the one capture
        that costs a pipeline stall: see `GLRenderer.read_frame`. It runs
        after `render` and before the run loop's buffer swap, which is the only
        window in which the finished frame is still the one being read.
        """
        var paths = self.take_screenshots()
        if not paths:
            return
        var frame = gl.read_frame(width, height)
        _force_opaque(frame)
        for path in paths:
            write_png(frame, width, height, path, "Canvas.save_screenshot")

    def start_recording(mut self, var recording: _Recording) raises:
        """Make `recording` the one in progress, finishing any before it."""
        self.finish_recording()
        self.recording = Optional(recording^)

    def finish_recording(mut self) raises:
        """Write the last frame and the trailer, and close the file. Nothing
        happens without a recording in progress."""
        if not self.recording:
            return
        var recording = self.recording.take()
        recording.write_pending(recording.pending_slot + 1)
        recording.writer.finish()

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
            done.write_pending(done.max_slots.value())
            done.writer.finish()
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
        var frame = Optional[EncodedFrame]()
        if recording.transparent or not recording.previous:
            frame = encode_frame(
                mem.data,
                recording.width,
                recording.height,
                recording.dither,
                transparent=recording.transparent,
            )
        else:
            var rect = _changed_rect(
                recording.previous.value(),
                mem.data,
                recording.width,
                recording.height,
            )
            if rect:
                var r = rect.value()
                var delta = _delta(
                    recording.previous.value(), mem.data, recording.width, r
                )
                frame = encode_frame(
                    delta[0],
                    r[2],
                    r[3],
                    recording.dither,
                    transparent=delta[1],
                    left=r[0],
                    top=r[1],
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
