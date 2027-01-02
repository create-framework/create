from std.collections import Optional
from std.math import max, min, ceil, floor
from std.memory import unsafe_memcpy

from create.image._resample import _placed_spans, _sample_spans
from create.image.image_scaling import ImageScaling
from create.math.transform import Transform
from create.math.vector import Vector

from ._clip import _Clip
from ._command import RenderCommand
from ._gpu_renderer import GPURenderer
from ._surface import MemorySurface, Surface, _force_opaque
from ._resources import Resources
from ._captures import Captures
from ._command_buffer import CommandBuffer
from ._cpu_replay import CpuReplay
from ._shape_command import flatten_again, keeps_outline
from ._still_picture import _StillPicture
from .antialiasing import Antialiasing


def _design_pixels(width: Int, height: Int) -> Transform:
    """Screen space to the pixels of a `width` x `height` design-size
    image: origin centred and y up to origin top-left and y down."""
    return Transform(
        translation=Vector(Float64(width) / 2.0, Float64(height) / 2.0)
    ) @ Transform(scale_x=1.0, scale_y=-1.0)


def _clear_off_screen(
    mut mem: MemorySurface,
    to_target: Transform,
    width: Float64,
    height: Float64,
):
    """Make every pixel of `mem` whose centre is off the `width` x
    `height` screen transparent. A clear paints the whole target, and a
    read's target may reach past the screen, where the frame has nothing."""
    var a = to_target._apply_xy(-width / 2.0, height / 2.0)
    var b = to_target._apply_xy(width / 2.0, -height / 2.0)
    # Pixels whose centre `i + 0.5` lies in `[lo, hi)`.
    var x0 = max(Int(ceil(min(a[0], b[0]) - 0.5)), 0)
    var x1 = min(Int(ceil(max(a[0], b[0]) - 0.5)), mem.width)
    var y0 = max(Int(ceil(min(a[1], b[1]) - 0.5)), 0)
    var y1 = min(Int(ceil(max(a[1], b[1]) - 0.5)), mem.height)
    if x0 == 0 and y0 == 0 and x1 == mem.width and y1 == mem.height:
        return
    for y in range(mem.height):
        for x in range(mem.width):
            if y >= y0 and y < y1 and x >= x0 and x < x1:
                continue
            var off = (y * mem.width + x) * 4
            for k in range(4):
                mem.data[off + k] = 0


def _seed(
    mut mem: MemorySurface,
    last: MemorySurface,
    last_from_screen: Transform,
    to_target: Transform,
    scaling: ImageScaling,
    content: Optional[Tuple[Int, Int, Int, Int]] = None,
):
    """Fill `mem` from the pixels `last`, placed by `last_from_screen`
    (screen space to `last`'s pixels), sampled as `Image.resize` samples: so a
    read with the autoclear off starts from what the frame itself started
    from, and an offscreen canvas is read at any scale. At `last`'s own scale
    each pixel is copied, at a smaller one it averages those it covers, and at
    a larger one it follows `scaling`. A pixel of `mem` whose centre is off
    `last` is left as it was.

    `content` is the part of `last` inside the letterbox bars, as
    `Viewport.content` gives it: a pixel that lands on a bar takes the
    nearest one inside instead."""
    var (x0, y0, x1, y1) = content.or_else((0, 0, last.width, last.height))
    if x1 <= x0 or y1 <= y0:
        return
    # Both mappings only scale and move, so the axes are sampled apart.
    var to_last = last_from_screen @ to_target.inverse()
    var start = to_last._apply_xy(0.0, 0.0)
    var next = to_last._apply_xy(1.0, 1.0)
    _sample_spans(
        last.data.unsafe_ptr(),
        last.width,
        _placed_spans(
            mem.width, start[0], next[0] - start[0], last.width, x0, x1, scaling
        ),
        _placed_spans(
            mem.height,
            start[1],
            next[1] - start[1],
            last.height,
            y0,
            y1,
            scaling,
        ),
        mem.data.unsafe_ptr(),
    )


def _rescales(pre: Transform) -> Bool:
    """Whether `pre`, the mapping from a frame's pixels to a capture's,
    changes their size. A capture at the frame's own scale composes two
    inverse mappings, so it is off 1 by a rounding error."""
    return abs(abs(pre._xx) - 1.0) > 1e-9 or abs(abs(pre._yy) - 1.0) > 1e-9


def _any_outline(cmds: List[RenderCommand], clips: List[_Clip]) -> Bool:
    """Whether any command or clip is a curved shape flattened when it was
    recorded, which another scale flattens again."""
    for ref c in cmds:
        if keeps_outline(c):
            return True
    for ref clip in clips:
        if keeps_outline(clip.region):
            return True
    return False


struct _WindowFrame(Copyable, Movable):
    """The window's last presented frame, lent to the backend by the loop
    while a frame's `update` runs: what a read or a capture made with the
    autoclear off starts from, as the frame itself does.

    On the CPU, the window's own pixels, which still hold the last frame
    until it is presented over; on the GPU, the renderer, whose frame target
    holds it. Untracked, so the loop takes the lend back before presenting,
    and nothing reads it once the frame is over.
    """

    var pixels: Optional[Pointer[UInt8, MutUntrackedOrigin]]
    var renderer: Optional[Pointer[GPURenderer, MutUntrackedOrigin]]
    var read_back: Optional[List[UInt8]]
    """The renderer's frame, as RGBA bytes, once something has asked for it:
    reading it back waits for the graphics card, so a frame does it at most
    once."""
    var width: Int
    var height: Int

    def __init__(out self):
        """No frame lent: outside `update`, or on an offscreen canvas."""
        self.pixels = None
        self.renderer = None
        self.read_back = None
        self.width = 0
        self.height = 0


struct Backend(Movable):
    """Where a frame's recorded commands become pixels.

    The same struct for both backends: the loop picks the replay, calling
    `present` on the CPU or `present_gpu` with the `GPURenderer` the GPU
    loop owns, so a `Backend` holds no GPU state and has no kind to get wrong.

    This is what survives the frame boundary: the command buffer, the glyph
    cache, and interned images every replay reads, the captures, and the
    last read. A canvas holds it through a `BackendHandle`.
    """

    var antialiasing: Antialiasing
    """How the CPU replay smooths shapes' edges, live or for a read; the GPU
    multisamples its own framebuffer, chosen with its window."""
    var cpu: CpuReplay
    """The CPU replay: the CPU backend's presents, and every capture and
    read on either backend."""
    var resources: Resources
    """The fonts' glyph cache and the interned images, which every replay
    reads: the CPU's here, the GPU's through `present_gpu`."""
    var captures: Captures
    """The recording in progress, captured at each present."""
    var window: _WindowFrame
    """The window's last presented frame, while the loop lends it for a
    frame's `update`: see `lend_window`."""
    var screen_inv: Transform
    """This frame's window-pixel-to-screen mapping, the inverse of the base
    every command's transform starts from; set by `begin_frame`. A read
    composes it in front of its own screen-to-target mapping, as a capture
    does."""
    var screen_w: Float64
    var screen_h: Float64
    """This frame's screen extent in design units, `canvas.width()` and
    `canvas.height()`."""
    var content: Tuple[Int, Int, Int, Int]
    """The window's pixels inside the letterbox bars this frame, as
    `Viewport.content` gives them."""
    var frame_w: Int
    var frame_h: Int
    """The screen extent rounded to whole units: the size of a read at
    design size, `frame_read`'s, centred on the screen."""
    var frame_read: Optional[MemorySurface]
    """The frame so far at design size, as `canvas.color_at` last read
    it; `frame_read_at` is the `recorded` it was read at, and
    `frame_read_scaling` what it was read by."""
    var frame_read_at: Int
    var frame_read_scaling: ImageScaling
    var target: Optional[MemorySurface]
    """The pixels of an offscreen canvas, present exactly when this backend
    records for one. Such a canvas has no frames to present, so `bake`
    replays onto this instead, and its reads come from it."""
    var buffer: CommandBuffer
    """The frame being recorded: its commands and clips."""
    var picture: Optional[_StillPicture]
    """What `__init__` drew, for a program without an `update`; kept at frame
    1 by `keep_picture`."""

    def __init__(out self) raises:
        self.antialiasing = Antialiasing.OFF
        self.cpu = CpuReplay()
        self.buffer = CommandBuffer()
        self.resources = Resources()
        self.captures = Captures()
        self.window = _WindowFrame()
        self.screen_inv = Transform()
        self.screen_w = 0.0
        self.screen_h = 0.0
        self.content = (0, 0, 0, 0)
        self.frame_w = 0
        self.frame_h = 0
        self.frame_read = None
        self.frame_read_at = -1
        self.frame_read_scaling = ImageScaling.SMOOTH
        self.target = None
        self.picture = None

    def lend_window[
        o: Origin[mut=True]
    ](mut self, pixels: Pointer[UInt8, o], width: Int, height: Int):
        """Lend the CPU window's `width` x `height` pixels, which hold the
        last presented frame, for the frame about to run; taken back when it
        is presented or dropped."""
        self.window = _WindowFrame()
        self.window.pixels = pixels.unsafe_origin_cast[MutUntrackedOrigin]()
        self.window.width = width
        self.window.height = height

    def lend_renderer(
        mut self, mut renderer: GPURenderer, width: Int, height: Int
    ):
        """Lend the GPU loop's renderer, whose frame target holds the last
        presented frame, for the `width` x `height` frame about to run."""
        self.window = _WindowFrame()
        self.window.renderer = Pointer(to=renderer).unsafe_origin_cast[
            MutUntrackedOrigin
        ]()
        self.window.width = width
        self.window.height = height

    def _window_frame(mut self) raises -> Optional[MemorySurface]:
        """The lent window frame's pixels, `None` when nothing is lent or
        the frame starts transparent. On the GPU the first call in a frame
        reads it back, a pipeline stall, so it is asked only when a read or a
        capture needs it."""
        if self.window.pixels:
            var mem = MemorySurface(self.window.width, self.window.height)
            unsafe_memcpy(
                dest=mem.data.unsafe_ptr(),
                src=self.window.pixels.value(),
                count=mem.width * mem.height * 4,
            )
            return mem^
        if self.window.renderer:
            ref renderer = self.window.renderer.value()[]
            # Asked every time: `update` can change the antialiasing between
            # two reads, and the frame then starts over.
            if not renderer.keeps_frame(
                self.window.width, self.window.height, self.antialiasing
            ):
                return None
            if not self.window.read_back:
                self.window.read_back = renderer.read_frame()
            var mem = MemorySurface(self.window.width, self.window.height)
            mem.data = self.window.read_back.value().copy()
            return mem^
        return None

    def _seed_from_window(
        self,
        mut mem: MemorySurface,
        last: MemorySurface,
        to_target: Transform,
        scaling: ImageScaling,
        bars: Bool = False,
    ):
        """Fill `mem`, placed by `to_target` (screen space to its pixels),
        from `last`, a frame of the window's, enlarged by `scaling`. The frame has the letterbox
        bars painted in, which only a screenshot wants: the rest leave `bars`
        off, and take no pixel from them."""
        var content = Optional[Tuple[Int, Int, Int, Int]]()
        if not bars:
            content = self.content
        _seed(
            mem,
            last,
            self.screen_inv.inverse(),
            to_target,
            scaling,
            content,
        )

    def capture(
        mut self,
        width: Int,
        height: Int,
        scale: Float64,
        to_target: Transform,
        transparent: Bool,
        scaling: ImageScaling,
        var letterbox: Optional[RenderCommand] = None,
    ) raises -> MemorySurface:
        """The frame so far, as `save_image` and `save_screenshot` write it:
        `width` x `height` pixels placed by `to_target` (screen space to
        them) at `scale` pixels per screen unit. Without the letterbox bars,
        unless `letterbox` gives them: they are only recorded once `update`
        returns, so a screenshot taken during it adds them here.

        Replayed on the CPU from the commands recorded up to now, under
        both backends, as a read is: the glyph cache and the images live
        here rather than on `GPURenderer`, and a capture can be at a
        resolution the window never had. `transparent` drops the frame's
        clears, leaving alpha 0 where nothing was drawn.

        With the autoclear off, the frame started from the last one's
        pixels, so an opaque capture starts from the window's, sampled
        through `_seed_from_window`, enlarged by `scaling`. Only such a capture asks the GPU for
        anything.
        """
        var mem = MemorySurface(width, height)
        if not self.buffer.autoclear and not transparent:
            var last = self._window_frame()
            if last:
                self._seed_from_window(
                    mem,
                    last.value(),
                    to_target,
                    scaling,
                    bars=Bool(letterbox),
                )
        var cmds = self.buffer.commands^
        self.buffer.commands = List[RenderCommand]()
        var bars = Bool(letterbox)
        if bars:
            cmds.append(letterbox.take())
        self.replay(
            mem.surface(),
            cmds,
            scale,
            pre=to_target @ self.screen_inv,
            skip_letterbox=not bars,
            skip_clear=transparent,
        )
        if bars:
            _ = cmds.pop()
        self.buffer.commands = cmds^
        return mem^

    def _needs_seed(self) -> Bool:
        """Whether the recording in progress wants the window's finished
        frame: at its first frame, with the autoclear off. Asked before
        `_record_frame`, so the GPU reads the frame back only then."""
        if not self.captures.recording or self.buffer.autoclear:
            return False
        ref recording = self.captures.recording.value()
        # A transparent recording leaves out the background the window has.
        return not recording.seeded and not recording.transparent

    def _record_frame(
        mut self,
        cmds: List[RenderCommand],
        window: Tuple[Int, Int, Int],
        var seed: Optional[MemorySurface] = None,
    ):
        """Capture the presented frame into the recording, if its slot is
        due, as `_capture_frame` does. A failure to write ends the recording
        and is kept on `captures` rather than raised: the run loop is the
        only caller here, and nothing of the program's could catch it."""
        try:
            self._capture_frame(cmds, window, seed^)
        except e:
            self.captures.fail(e)

    def _capture_frame(
        mut self,
        cmds: List[RenderCommand],
        window: Tuple[Int, Int, Int],
        var seed: Optional[MemorySurface] = None,
    ) raises:
        """Capture the presented frame into the recording, if its slot is due.

        Replayed on the CPU onto the recording's own pixels, as
        `capture` does, so both backends record the same pixels.
        With the autoclear on, a due frame is replayed onto them cleared.
        With it off, a frame starts from the last one's pixels, so every
        frame is replayed onto them, due or not, and they hold what the
        screen holds; a change of `window` (its pixel size and the GPU's
        sample count), which starts the screen over, starts them over too.

        `seed` is the window's finished frame, in window pixels, when
        `_needs_seed` asked for it: the first frame with the autoclear off
        is sampled from it, since the picture earlier frames left on screen
        has no commands left to replay.
        """
        var slot = self.captures.frame_due()
        if not self.captures.recording:
            return  # none, or its time ran out at this frame
        var accumulate = not self.buffer.autoclear
        if not slot and not accumulate:
            return
        ref recording = self.captures.recording.value()
        var mem = recording.canvas.take()
        var restarted = False
        if recording.window:
            ref last = recording.window.value()
            restarted = (
                last[0] != window[0]
                or last[1] != window[1]
                or last[2] != window[2]
            )
        recording.window = window
        var first = not recording.seeded
        recording.seeded = True
        var cropped = recording.cropped
        var capture_base = recording.capture_base
        if not accumulate or restarted:
            Span(mem.data).fill(0)
        if accumulate and first and seed:
            # The finished frame already holds this frame's drawing.
            self._seed_from_window(
                mem, seed.value(), capture_base, recording.scaling
            )
            _force_opaque(mem.data)
        else:
            var scale = recording.scale
            var pre = recording.capture_base @ self.screen_inv
            var transparent = recording.transparent
            self.replay(
                mem.surface(),
                cmds,
                scale,
                pre=pre,
                skip_letterbox=True,
                skip_clear=transparent,
            )
        if cropped:
            _clear_off_screen(mem, capture_base, self.screen_w, self.screen_h)
        if slot:
            self.captures.add_frame(mem, slot.value())
        if self.captures.recording:
            self.captures.recording.value().canvas = mem^

    def begin_frame(
        mut self,
        screen: Transform,
        width: Float64,
        height: Float64,
        content: Tuple[Int, Int, Int, Int],
    ):
        """Note the frame's screen-to-window mapping, its extent, and the
        window's pixels inside the letterbox bars, for reads."""
        self.screen_inv = screen.inverse()
        self.screen_w = width
        self.screen_h = height
        self.content = content
        self.frame_w = Int(width + 0.5)
        self.frame_h = Int(height + 0.5)
        self.buffer.autoclear_head = False

    def read(
        mut self,
        width: Int,
        height: Int,
        scale: Float64,
        to_target: Transform,
        seeded: Bool,
        scaling: ImageScaling,
    ) raises -> MemorySurface:
        """The frame so far, `width` x `height` pixels, placed by
        `to_target` (screen space to the target's pixels) at `scale` pixels
        per screen unit.

        Replayed on the CPU from the commands recorded up to now, as
        `save_image` is, so both backends read the same pixels. `seeded`
        starts from the window's last frame rather than transparent: for a
        frame drawn with the autoclear off, which is how the frame itself
        started, enlarged by `scaling` where the read has more pixels than
        the window. Only such a read asks the GPU for anything.
        """
        var mem = MemorySurface(width, height)
        if seeded:
            var last = self._window_frame()
            if last:
                self._seed_from_window(mem, last.value(), to_target, scaling)
        var cmds = self.buffer.commands^
        self.buffer.commands = List[RenderCommand]()
        self.replay(
            mem.surface(),
            cmds,
            scale,
            pre=to_target @ self.screen_inv,
            skip_letterbox=True,
        )
        self.buffer.commands = cmds^
        _clear_off_screen(mem, to_target, self.screen_w, self.screen_h)
        return mem^

    def read_frame(mut self, seeded: Bool, scaling: ImageScaling) raises:
        """Bring `frame_read` up to the frame so far at design size,
        reading again only if something has been recorded since the last
        time, or if `scaling` has changed."""
        if (
            not self.frame_read
            or self.frame_read_at != self.buffer.recorded
            or self.frame_read_scaling != scaling
        ):
            self.frame_read = self.read(
                self.frame_w,
                self.frame_h,
                1.0,
                _design_pixels(self.frame_w, self.frame_h),
                seeded,
                scaling,
            )
            self.frame_read_at = self.buffer.recorded
            self.frame_read_scaling = scaling

    def present[
        o: Origin[mut=True]
    ](mut self, s: Surface[o], scale: Float64) raises:
        """Render the recorded frame onto `s` and start a new recording.

        The buffer is moved out and back rather than iterated in place: replay
        needs `self` mutably (the glyph cache and the image cache both fill in
        as it runs), which it cannot have while borrowing a field of `self`.
        Moving it back keeps its capacity for the next frame.
        """
        self.window = _WindowFrame()
        var cmds = self.buffer.commands^
        self.buffer.commands = List[RenderCommand]()
        self.replay(s, cmds, scale)
        var seed = Optional[MemorySurface]()
        if self._needs_seed():
            var copy = MemorySurface(s.width, s.height)
            unsafe_memcpy(
                dest=copy.data.unsafe_ptr(),
                src=s.px,
                count=s.width * s.height * 4,
            )
            seed = copy^
        # The CPU keeps the frame's pixels across an antialiasing change.
        self._record_frame(cmds, (s.width, s.height, 0), seed^)
        cmds.clear()
        self.buffer.commands = cmds^
        self.buffer.clips.clear()
        self.buffer.clip = 0
        self.frame_read = None
        _ = self._end_frame()

    def keep_picture(mut self):
        """Keep the frame recorded so far as the program's still picture."""
        self.picture = _StillPicture(self.buffer, self.screen_inv)

    def record_picture(mut self, base: Transform, scale: Float64):
        """Record the still picture as this frame, mapped to the window by
        `base`, at `scale` pixels per screen unit. `base` is handed in rather
        than worked out from `screen_inv`, whose inverse is off by a rounding
        error."""
        self.picture.value().record(
            self.buffer,
            base,
            self.screen_inv,
            self.screen_w,
            self.screen_h,
            scale,
        )

    def _end_frame(mut self) raises -> List[Int]:
        """`Resources.end_frame`, but for the still picture's images.
        They are kept at every present, not only when the picture is recorded:
        presenting the kept image again, as when the window is uncovered,
        advances the clock without drawing them."""
        if self.picture:
            self.picture.value().keep_images(self.resources)
        return self.resources.end_frame()

    def _keep_last_frame(mut self):
        """Drop the frame's commands without replaying them, so the pixels
        the last present left stay as they are: a frame that drew nothing
        keeps the last image. Presenting after this redraws nothing, which
        is how the loop shows the kept image again when the window is
        exposed. The images stay interned, since nothing drew this frame to
        say which are still in use."""
        self.window = _WindowFrame()
        self.buffer.commands.clear()
        self.buffer.clips.clear()
        self.buffer.clip = 0
        self.buffer.autoclear_head = False
        self.frame_read = None

    def discard(mut self):
        """Drop everything recorded so far, and an offscreen canvas's
        pixels with it. The clips stay while one is open, as in `bake`."""
        self.buffer.commands.clear()
        if self.buffer.clip == 0:
            self.buffer.clips.clear()
        self.buffer.autoclear_head = False
        self.buffer.recorded += 1
        if self.target:
            ref target = self.target.value()
            target.data = List[UInt8](
                length=target.width * target.height * 4, fill=0
            )

    def bake(mut self, scale: Float64) raises:
        """Replay what has been recorded onto `target` and drop it: an
        offscreen canvas's `present`, run by each read.

        Its pixels are where the next replay starts, so a canvas kept as a
        field and drawn into every frame holds its pixels, not every command
        it was ever given. The clips go with the commands only while none is
        open: a command recorded inside an open `canvas.clip` after this
        still names its level by index.
        """
        if len(self.buffer.commands) == 0:
            return
        var cmds = self.buffer.commands^
        self.buffer.commands = List[RenderCommand]()
        var mem = self.target.take()
        self.replay(mem.surface(), cmds, scale, skip_letterbox=True)
        self.target = mem^
        cmds.clear()
        self.buffer.commands = cmds^
        if self.buffer.clip == 0:
            self.buffer.clips.clear()
        self.buffer.recorded += 1
        _ = self._end_frame()

    def present_gpu(
        mut self,
        mut renderer: GPURenderer,
        width: Int,
        height: Int,
        scale: Float64,
    ) raises:
        """The GPU counterpart of `present`, drawn by `renderer`, which the
        GPU loop owns: it is built after the window and dies before it. The
        frame stays with it, and `GPURenderer.present` shows it.

        Same contract: the frame is consumed and the recording left empty with
        its capacity intact. There is no `Surface` because there is no host
        pixel buffer: `width` and `height` are the frame's, which is what
        the letterbox bars are sized from, and what a screenshot reads.
        """
        self.window = _WindowFrame()
        var cmds = self.buffer.commands^
        self.buffer.commands = List[RenderCommand]()
        renderer.render(
            cmds,
            self.buffer.clips,
            self.resources.images,
            self.resources.text[],
            width,
            height,
            scale,
            self.antialiasing,
        )
        var seed = Optional[MemorySurface]()
        if self._needs_seed():
            var copy = MemorySurface(width, height)
            copy.data = renderer.read_frame()
            seed = copy^
        self._record_frame(
            cmds, (width, height, self.antialiasing._gpu_samples()), seed^
        )
        cmds.clear()
        self.buffer.commands = cmds^
        self.buffer.clips.clear()
        self.buffer.clip = 0
        self.frame_read = None
        renderer.forget_images(self._end_frame())

    def replay[
        o: Origin[mut=True]
    ](
        mut self,
        s: Surface[o],
        cmds: List[RenderCommand],
        scale: Float64,
        pre: Transform = Transform(),
        skip_letterbox: Bool = False,
        skip_clear: Bool = False,
    ) raises:
        """Render `cmds` onto `s` on the CPU, against this backend's images,
        clips, and antialiasing level; see `CpuReplay.replay`.

        A curved shape was flattened when it was recorded, for the frame's
        own pixels. A `pre` that scales them, as a large `save_image`'s does,
        would show the polygon's corners, so such a replay flattens each
        shape afresh, on copies: the frame's commands stay as they are."""
        if _rescales(pre) and _any_outline(cmds, self.buffer.clips):
            var fresh = cmds.copy()
            for ref c in fresh:
                flatten_again(c, pre, scale)
            var clips = self.buffer.clips.copy()
            for ref clip in clips:
                flatten_again(clip.region, pre, scale)
            self.cpu.replay(
                self.resources,
                s,
                fresh,
                clips,
                self.antialiasing,
                scale,
                pre,
                skip_letterbox,
                skip_clear,
            )
            return
        self.cpu.replay(
            self.resources,
            s,
            cmds,
            self.buffer.clips,
            self.antialiasing,
            scale,
            pre,
            skip_letterbox,
            skip_clear,
        )
