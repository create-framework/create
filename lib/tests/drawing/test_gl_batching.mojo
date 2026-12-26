# GPU-only coverage the CPU-vs-GPU parity test cannot reach, because it renders
# one shape kind per frame by design: a batch breaks on a change of blending or
# clip, on more images than there are slots, and at the end of the frame, and
# none of those are exercised by a single shape. Every case runs through the
# GL backend into an offscreen target and skips with no GL context, same as
# the parity test — and shares its one `GLWindow`, built once per file
# rather than once per case.


from create.app._platform import GLWindow

from create import *
from create.drawing._surface import MemorySurface
from create._native import Slot
from create.app._driver import _Driver, _Host
from create.app._step import first_step, step
from create.drawing._gl import GL, GL_FRAMEBUFFER, _bind, _sdl
from create.drawing._gl_target import _GLTarget
from create.drawing.autoscale import Autoscale
from create.drawing._gl_backend import GLRenderer
from create.drawing.canvas import _PersistentCanvasState
from create.image.image import Image
from create.app.headless import run_headless
from std.testing import TestSuite, assert_equal, assert_true

comptime _GRID = 20
comptime _CELL: Float64 = 10.0


def _has_ink(
    m: MemorySurface, bg: Color, x0: Int, y0: Int, x1: Int, y1: Int
) -> Bool:
    """Whether any pixel in `[x0, x1] x [y0, y1]` differs from `bg`."""
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if m.pixel(x, y) != bg:
                return True
    return False


struct ClearMidFrame(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.BLUE)
        canvas.rectangle((0.0, 0.0), 40.0, 40.0)
        # An opaque clear after something is drawn must cover the blue rect,
        # not wipe the framebuffer before the rect is drawn into it.
        canvas.background(Color.RED)
        canvas.fill(Color.GREEN)
        canvas.rectangle((10.0, 10.0), 16.0, 16.0)


struct TwoImages(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        var a = Image.solid(2, 2, Color(255, 0, 255))
        var b = Image.solid(2, 2, Color(0, 255, 255))
        canvas.image(a, (-20, 0), 16, 16)
        canvas.image(b, (20, 0), 16, 16)


struct PatternBackgroundAfterBlend(Program):
    """A pattern background just after a rectangle in another blend mode,
    with another image drawn over it."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        with canvas.style(blend_mode=BlendMode.ADD):
            canvas.rectangle((0, 0), 16, 16)
        canvas.background(Pattern(Image.solid(2, 2, Color(255, 0, 255))))
        canvas.image(Image.solid(2, 2, Color(0, 255, 255)), (20, 0), 16, 16)


def _many_images_color(i: Int) -> Color:
    """The colour of `ManyImages`'s image `i`, a different one for each."""
    return Color(UInt8(i * 19), UInt8(255 - i * 19), 128)


struct ManyImages[count: Int](Program):
    """`count` different images in a row, 10 units apart, the first centred
    at x = -65."""

    var images: List[Image]

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.images = List[Image]()
        for i in range(Self.count):
            self.images.append(Image.solid(2, 2, _many_images_color(i)))

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        for i in range(Self.count):
            canvas.image(self.images[i], (-65 + 10 * i, 0), 8, 8)


struct CrossingStrokes[before: Int, clipped_first: Bool](Program):
    """Two translucent strokes, each doubling back over itself along an
    axis, crossing at the centre of a 200 x 100 frame. First come `before`
    other translucent strokes in the bottom-left corner, and, when
    `clipped_first`, a rectangle drawn under a clip."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        canvas.disable_fill()
        canvas.stroke(Color(255, 0, 0, 128), thickness=10)
        canvas.stroke_cap(StrokeCap.BUTT)
        for _ in range(Self.before):
            canvas.bezier((-95, -45), (-75, -45), (-95, -45), (-85, -45))
        comptime if Self.clipped_first:
            with canvas.clip(Rectangle((80, 40), 20, 20)):
                canvas.fill(Color.BLUE)
                canvas.rectangle((80, 40), 30, 30)
            canvas.disable_fill()
        # Each control point overshoots the far end, so the curve runs past
        # it and back over itself.
        canvas.bezier((-40, 0), (60, 0), (-60, 0), (40, 0))
        canvas.bezier((0, -40), (0, 60), (0, -60), (0, 40))


struct ClipsOneAfterAnother(Program):
    """A band across the top of a 100 x 100 frame clipped and drawn into,
    then one across the bottom clipped and the whole frame filled red under
    it."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        canvas.fill(Color.WHITE)
        with canvas.clip(Rectangle((0, 35), 100, 20)):
            canvas.rectangle((0, 35), 100, 20)
        canvas.fill(Color.RED)
        with canvas.clip(Rectangle((0, -35), 100, 20)):
            canvas.rectangle((0, 0), 100, 100)


struct ClearUnderClip(Program):
    """A blue square, then an opaque red clear under a clip of the right half
    of a 100 x 100 frame, then a green square across the clip's edge."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        canvas.disable_stroke()
        canvas.fill(Color.BLUE)
        canvas.rectangle((0, 25), 80, 20)
        with canvas.clip(Rectangle((25, 0), 50, 100)):
            canvas.background(Color.RED)
            canvas.fill(Color.GREEN)
            canvas.rectangle((0, -25), 80, 20)


struct ClipAfterStroke[clipped: Bool](Program):
    """A translucent stroke that doubles back over itself along the x axis of
    a 100 x 100 frame, under a clip of the top three quarters when `clipped`,
    then a clip of the bottom half filled blue all over."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def _stroke(self, mut canvas: Canvas) raises:
        canvas.disable_fill()
        canvas.stroke(Color(255, 0, 0, 128), thickness=20)
        canvas.stroke_cap(StrokeCap.BUTT)
        canvas.bezier((-40, 0), (60, 0), (-60, 0), (40, 0))

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        comptime if Self.clipped:
            with canvas.clip(Rectangle((0, 12.5), 100, 75)):
                self._stroke(canvas)
        else:
            self._stroke(canvas)
        canvas.disable_stroke()
        canvas.fill(Color.BLUE)
        with canvas.clip(Rectangle((0, -25), 100, 50)):
            canvas.rectangle((0, 0), 100, 100)


struct ImageFillWithDashes[clipped: Bool](Program):
    """An image at the left of a 100 x 100 frame, then a square at the right
    filled with another, with a translucent dashed stroke round it, under a
    clip of the whole frame when `clipped`."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.image(Image.solid(2, 2, Color(255, 0, 255)), (-40, 0), 16, 16)
        canvas.fill(Pattern(Image.solid(2, 2, Color(0, 255, 255))))
        canvas.stroke(Color(255, 0, 0, 128), thickness=4)
        canvas.stroke_dash(StrokeDash(6, 4))
        comptime if Self.clipped:
            with canvas.clip(Rectangle((0, 0), 100, 100)):
                canvas.rectangle((20, 0), 40, 40)
        else:
            canvas.rectangle((20, 0), 40, 40)


struct ImageAndBlurredBezier(Program):
    """An image, and a curve with a blurred shadow."""

    var image: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.image = Image.solid(2, 2, Color.RED)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        canvas.image(self.image, (-30, 0), 16, 16)
        canvas.shadow(blur=6)
        canvas.bezier((-30, -30), (-10, 30), (10, -30), (30, 30))


struct TextAndImage(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        var img = Image.solid(2, 2, Color(255, 0, 0))
        canvas.image(img, (-30, 0), 16, 16)
        canvas.text_color(Color.WHITE)
        canvas.font_size(24)
        canvas.text_alignment(Align.TOP_LEFT)
        canvas.text("Hi", (0.0, 20.0))


struct ManyShapes(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        for gy in range(_GRID):
            for gx in range(_GRID):
                var idx = gy * _GRID + gx
                canvas.fill(Color.RED if idx % 2 == 0 else Color.BLUE)
                var wx = (
                    Float64(gx) - Float64(_GRID) / 2.0
                ) * _CELL + _CELL / 2.0
                var wy = (
                    Float64(gy) - Float64(_GRID) / 2.0
                ) * _CELL + _CELL / 2.0
                canvas.rectangle((wx, wy), _CELL - 2.0, _CELL - 2.0)


struct RectsAround[bezier: Bool](Program):
    """Two rects, with a Bézier between them when `bezier` is set."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.fill(Color.RED)
        canvas.rectangle((-30.0, 0.0), 20.0, 20.0)
        comptime if Self.bezier:
            canvas.bezier((-30, -30), (-10, 30), (10, -30), (30, 30))
        canvas.rectangle((30.0, 0.0), 20.0, 20.0)


struct GradientsAmongSolids[gradients: Bool](Program):
    """A row of rects, every other one with its own gradient fill when
    `gradients` is set and solid otherwise."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        for i in range(8):
            comptime if Self.gradients:
                if i % 2 == 1:
                    canvas.fill(
                        Gradient.linear(Color(UInt8(i * 30), 0, 0), Color.BLUE)
                    )
                else:
                    canvas.fill(Color.RED)
            else:
                canvas.fill(Color.RED)
            canvas.rectangle((Float64(i) * 12.0 - 42.0, 0.0), 10.0, 40.0)


comptime _RAMP_CELLS_X = 20
comptime _RAMP_CELLS_Y = 15


def _ramp_cell_color(index: Int) -> Color:
    return Color(UInt8(index % 256), UInt8(index // 256 * 200), 50)


struct ManyGradients(Program):
    """More distinct gradients than the ramp texture has rows, each one a
    single colour so its pixels are known exactly."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        for gy in range(_RAMP_CELLS_Y):
            for gx in range(_RAMP_CELLS_X):
                var c = _ramp_cell_color(gy * _RAMP_CELLS_X + gx)
                canvas.fill(Gradient.linear(c, c))
                canvas.rectangle(
                    (Float64(gx) * 10.0 - 95.0, 70.0 - Float64(gy) * 10.0),
                    8.0,
                    8.0,
                )


struct BlendModes(Program):
    """`test_blend_mode.mojo`'s program of the same name: one square per mode
    on one background, then a `NORMAL` one after the guard exits."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color(100, 150, 200))
        canvas.disable_stroke()
        canvas.fill(Color(200, 100, 50))
        var modes = [
            BlendMode.ADD,
            BlendMode.SUBTRACT,
            BlendMode.MULTIPLY,
            BlendMode.SCREEN,
        ]
        for i in range(4):
            with canvas.style(blend_mode=modes[i]):
                canvas.rectangle((Float64(i * 20 - 40), 0.0), 12.0, 12.0)
        canvas.rectangle((40.0, 0.0), 12.0, 12.0)


def _near(a: Color, b: Color) -> Bool:
    """Within one step per channel: GL rounds where the CPU truncates."""
    return (
        abs(Int(a.red) - Int(b.red)) <= 1
        and abs(Int(a.green) - Int(b.green)) <= 1
        and abs(Int(a.blue) - Int(b.blue)) <= 1
    )


struct BlurredShapes[shadows: Bool](Program):
    """One of each analytically blurred kind, with or without its shadow."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        var st = Style(fill=Color.RED, stroke=Color.WHITE, stroke_thickness=3)
        st = st.with(shadow_enabled=Self.shadows, shadow_blur=8.0)
        with canvas.style(st):
            canvas.rectangle((-20.0, 20.0), 20.0, 14.0)
            canvas.circle((20.0, 20.0), 8.0)
            canvas.triangle((-30.0, -30.0), (-10.0, -30.0), (-20.0, -10.0))
            canvas.line((10.0, -30.0), (30.0, -10.0))


struct BlurredText[shadows: Bool](Program):
    """A line of text, with or without a blurred shadow."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        var st = Style(text_color=Color.WHITE, font_size=20)
        st = st.with(shadow_enabled=Self.shadows, shadow_blur=8.0)
        with canvas.style(st):
            canvas.text("shadow", (0.0, 0.0))


struct BlurredImage[shadows: Bool](Program):
    """One image, with or without a blurred shadow."""

    var image: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.image = Image.solid(20, 20, Color(255, 0, 0))

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        var st = Style()
        st = st.with(shadow_enabled=Self.shadows, shadow_blur=8.0)
        with canvas.style(st):
            canvas.image(self.image, (0.0, 0.0), 20, 20)


struct BlurredBezier[shadows: Bool](Program):
    """A Bézier between two rects, with or without a blurred shadow."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.fill(Color.RED)
        canvas.rectangle((-30.0, 0.0), 20.0, 20.0)
        var st = Style(stroke=Color.GREEN, stroke_thickness=4)
        st = st.with(shadow_enabled=Self.shadows, shadow_blur=8.0)
        with canvas.style(st):
            canvas.bezier((-30, -30), (-10, 30), (10, -30), (30, 30))
        canvas.rectangle((30.0, 0.0), 20.0, 20.0)


def _live_textures(mut renderer: GLRenderer) raises -> Int:
    """How many of the first 4096 texture names are live textures."""
    ref gl = renderer.gl
    var live = 0
    for name in range(1, 4097):
        if gl.is_texture(UInt32(name)) != 0:
            live += 1
    return live


def _texture_growth[P: Program](mut win: GLWindow, frames: Int) raises -> Int:
    """How many more live textures there are after `frames` frames of `P`
    than after its first."""
    var target = _GLTarget(GL(), 100, 100)
    var gl = GLRenderer()
    var state = _PersistentCanvasState()
    var app = App()
    app.window.set_design_size(100, 100)
    app.window._set_viewport(state, 100, 100)
    var host = Slot(_Host[P]())
    var program = _Driver.of[P](host.address())
    first_step(program, app, state)
    state._backend[].present_gpu(gl, 100, 100, state._view.scale)
    var now = 0
    app.time._start(now)
    var first = 0
    for i in range(frames):
        now += 16_000_000
        app._advance_frame(now)
        state = step(program, app, state^)
        state._backend[].present_gpu(gl, 100, 100, state._view.scale)
        if i == 0:
            first = _live_textures(gl)
    var growth = _live_textures(gl) - first
    _ = state^
    _ = program^
    _ = host^
    _ = gl^
    _ = target^
    return growth


def _gpu_frame[
    P: Program
](
    mut win: GLWindow,
    width: Int,
    height: Int,
    frames: Int = 1,
    max_texture_size: Optional[Int] = None,
    antialiasing: Antialiasing = Antialiasing.OFF,
) raises -> MemorySurface:
    """One program's frames through the GL backend, into an offscreen
    target sized exactly `width` x `height`, read back top-down.

    Shares the caller's `GLWindow` rather than opening its own, so a whole
    file of GPU cases pays for one GL context — otherwise identical to
    `_run_headless_gl`. `max_texture_size` stands in for the graphics
    card's own limit.
    """
    var target = _GLTarget(GL(), width, height)

    var gl = GLRenderer()
    if max_texture_size:
        gl.vertices.max_texture_size = max_texture_size.value()
    var state = _PersistentCanvasState()
    state._backend[].antialiasing = antialiasing
    var app = App()
    app.window.set_design_size(width, height)
    app.window._set_viewport(state, width, height)
    var host = Slot(_Host[P]())
    var program = _Driver.of[P](host.address())
    first_step(program, app, state)
    state._backend[].present_gpu(gl, width, height, state._view.scale)
    var now = 0
    app.time._start(now)
    for _ in range(frames):
        now += 16_000_000
        app._advance_frame(now)
        state = step(program, app, state^)
        state._backend[].present_gpu(gl, width, height, state._view.scale)

    var pixels = gl.read_frame(width, height)
    var mem = MemorySurface(width, height)
    mem.data = pixels^

    # Rule 3 from `_gl.mojo`: the context owner (`win`, in the caller) must
    # outlive the last GL call, which tearing down `state` and `target` make.
    _ = state^
    _ = program^
    _ = host^
    _ = gl^
    _ = target^
    return mem^


def _gpu_draw_calls[P: Program](mut win: GLWindow) raises -> Int:
    """How many draw calls one frame of `P` takes through the GL backend."""
    var target = _GLTarget(GL(), 100, 100)
    var gl = GLRenderer()
    var state = _PersistentCanvasState()
    var app = App()
    app.window.set_design_size(100, 100)
    app.window._set_viewport(state, 100, 100)
    var host = Slot(_Host[P]())
    var program = _Driver.of[P](host.address())
    first_step(program, app, state)
    state._backend[].present_gpu(gl, 100, 100, state._view.scale)
    app.time._start(0)
    app.time._tick(16_000_000)
    state = step(program, app, state^)
    state._backend[].present_gpu(gl, 100, 100, state._view.scale)
    var calls = gl.draw_calls
    _ = state^
    _ = program^
    _ = host^
    _ = gl^
    _ = target^
    return calls


struct SweptTextBlur(Program):
    """Text with a drop shadow blurred one pixel more every frame, as a
    blur slider dragged across: every frame packs every glyph's mask at a
    new blur, until the glyph atlas fills and starts over."""

    var blur: Float64

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.blur = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        self.blur += 1.0
        canvas.background(Color.WHITE)
        with canvas.style(
            text_color=Color.BLACK,
            font_size=40,
            shadow=Color(0, 0, 0, 120),
            shadow_blur=self.blur,
        ):
            canvas.text("Text casts its letters", (0, 0))


struct LargeText[turned: Bool](Program):
    """Two glyphs, each too tall for the glyph atlas, with small text over
    them, upright or turned."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        with canvas.transform():
            comptime if Self.turned:
                canvas.rotate(0.3)
            with canvas.style(text_color=Color.BLACK, font_size=1500):
                canvas.text("18", (0, 0))
        with canvas.style(text_color=Color.RED, font_size=60):
            canvas.text("small", (0, 0))


def _striped(width: Int, height: Int) raises -> Image:
    """Four bands across, red, green, blue, and white."""
    var pixels = PixelBuffer(width, height)
    var colors: List[Color] = [Color.RED, Color.GREEN, Color.BLUE, Color.WHITE]
    for y in range(height):
        for x in range(width):
            pixels.set(x, y, colors[x * 4 // width])
    return Image(pixels^)


struct WideImages(Program):
    """An image wider than the texture limit the test sets, drawn whole on
    the top half and as a tiled fill, two tiles across, on the bottom."""

    var image: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.image = _striped(256, 8)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.image(self.image, (0, 25), width=160, height=50)
        canvas.fill(Pattern(self.image, width=80, height=50))
        canvas.rectangle((0, -25), 160, 50)


def _a_clear_mid_frame_covers_the_batch(mut win: GLWindow) raises:
    # An opaque clear mid-frame must cover the batch queued before it, not let
    # it survive alongside — or behind — what follows the clear.
    var clear_mid_frame = _gpu_frame[ClearMidFrame](win, 64, 64)
    assert_equal(
        clear_mid_frame.pixel(32, 32),
        Color.RED,
        "clear mid-frame: earlier render leaked through",
    )
    assert_equal(
        clear_mid_frame.pixel(42, 22),
        Color.GREEN,
        "clear mid-frame: later render missing",
    )


def _two_images_both_blit(mut win: GLWindow) raises:
    # Two images in one frame sample two image slots of one batch, and each
    # must blit its own pixels.
    var two_images = _gpu_frame[TwoImages](win, 64, 64)
    assert_equal(
        two_images.pixel(12, 32), Color(255, 0, 255), "two images: first"
    )
    assert_equal(
        two_images.pixel(52, 32), Color(0, 255, 255), "two images: second"
    )


def _a_pattern_background_keeps_its_image(mut win: GLWindow) raises:
    # The background sets the blend mode back to `NORMAL`, which flushes. Its
    # image's slot must belong to the batch after that flush, or the next
    # image takes the slot and the background shows it instead.
    var frame = _gpu_frame[PatternBackgroundAfterBlend](win, 64, 64)
    assert_equal(
        frame.pixel(12, 32),
        Color(255, 0, 255),
        "pattern background: shows another image",
    )
    assert_equal(
        frame.pixel(52, 32),
        Color(0, 255, 255),
        "pattern background: image over it",
    )


def _images_share_a_batch_until_the_slots_run_out(mut win: GLWindow) raises:
    # Each image takes an image slot of its own, so as many images as there
    # are slots ride in one batch, one more breaks it once, and every image
    # still blits its own pixels.
    assert_equal(
        _gpu_draw_calls[ManyImages[12]](win),
        _gpu_draw_calls[ManyImages[1]](win),
        "12 images: extra draw calls",
    )
    assert_equal(
        _gpu_draw_calls[ManyImages[13]](win),
        _gpu_draw_calls[ManyImages[1]](win) + 1,
        "13 images: expected one extra draw call",
    )
    var frame = _gpu_frame[ManyImages[13]](win, 140, 20)
    for i in range(13):
        assert_equal(
            frame.pixel(5 + 10 * i, 10),
            _many_images_color(i),
            String("13 images: image ", i),
        )


def _crossing_strokes_composite[
    before: Int, clipped_first: Bool
](mut win: GLWindow) raises:
    var frame = _gpu_frame[CrossingStrokes[before, clipped_first]](
        win, 200, 100
    )
    var label = String("crossing strokes after ", before, " strokes")
    comptime if clipped_first:
        label += " and a clip"
    # Half-transparent red over white once, then again.
    var once = Color(255, 127, 127)
    var twice = Color(255, 63, 63)
    for x in [110, 130, 70]:
        assert_true(
            _near(frame.pixel(x, 50), once),
            String(label, ": a stroke over itself at x=", x, ", got ")
            + String(frame.pixel(x, 50)),
        )
    assert_true(
        _near(frame.pixel(100, 30), once),
        String(label, ": the second stroke over itself, got ")
        + String(frame.pixel(100, 30)),
    )
    assert_true(
        _near(frame.pixel(100, 50), twice),
        String(label, ": the two strokes' crossing, got ")
        + String(frame.pixel(100, 50)),
    )


def _strokes_over_themselves_composite_once_each(mut win: GLWindow) raises:
    # A translucent stroke that overlaps itself paints each sample once, but
    # two such strokes still composite over each other where they cross:
    # before any other, after more than the stencil has values to tell
    # them apart by, and after a clip has used the stencil.
    _crossing_strokes_composite[0, False](win)
    _crossing_strokes_composite[300, False](win)
    _crossing_strokes_composite[0, True](win)


def _a_clip_change_clears_the_last_clip(mut win: GLWindow) raises:
    # The stencil is cleared only where the last clip drew into it, so a
    # clip elsewhere must not let anything through where that one was.
    var frame = _gpu_frame[ClipsOneAfterAnother](win, 100, 100)
    assert_true(
        _near(frame.pixel(50, 15), Color.WHITE),
        String("the first clip's band, got ") + String(frame.pixel(50, 15)),
    )
    assert_true(
        _near(frame.pixel(50, 50), Color.WHITE),
        String("between the bands, got ") + String(frame.pixel(50, 50)),
    )
    assert_true(
        _near(frame.pixel(50, 85), Color.RED),
        String("the second clip's band, got ") + String(frame.pixel(50, 85)),
    )


def _a_clear_under_a_clip_stays_inside_it(mut win: GLWindow) raises:
    # The clear covers what was drawn before it inside the clip only, and
    # what follows it is still clipped.
    var frame = _gpu_frame[ClearUnderClip](win, 100, 100)
    assert_equal(frame.pixel(25, 25), Color.BLUE, "left of the clip: blue")
    assert_equal(frame.pixel(75, 25), Color.RED, "in the clip: cleared")
    assert_equal(frame.pixel(25, 75), Color.WHITE, "left of the clip: kept")
    assert_equal(frame.pixel(75, 75), Color.GREEN, "in the clip: green")


def _a_clip_after_a_stroke_over_itself_clears_its_marks[
    clipped: Bool
](mut win: GLWindow) raises:
    # The stroke's marks in the stencil must be gone before the clip counts
    # its levels there, or the clip has a hole where the stroke was.
    var frame = _gpu_frame[ClipAfterStroke[clipped]](win, 100, 100)
    assert_equal(frame.pixel(50, 55), Color.BLUE, "over the stroke")
    assert_equal(frame.pixel(50, 90), Color.BLUE, "below the stroke")
    assert_true(
        _near(frame.pixel(50, 45), Color(255, 127, 127)),
        String("the stroke, got ") + String(frame.pixel(50, 45)),
    )
    assert_equal(frame.pixel(50, 10), Color.WHITE, "above the clip")


def _a_stroke_over_itself_keeps_its_fill_image(mut win: GLWindow) raises:
    # The stroke is drawn in a batch of its own, whose image slots start
    # empty: the fill's slot belongs to that batch, not to the one before it,
    # which samples another image.
    var clipped = _gpu_frame[ImageFillWithDashes[True]](win, 100, 100)
    var free = _gpu_frame[ImageFillWithDashes[False]](win, 100, 100)
    assert_equal(clipped.pixel(70, 50), Color(0, 255, 255), "under a clip")
    assert_equal(clipped.pixel(10, 50), Color(255, 0, 255), "the first image")
    assert_equal(free.pixel(70, 50), Color(0, 255, 255), "without a clip")
    assert_equal(free.pixel(10, 50), Color(255, 0, 255), "the first image")


def _textures_are_deleted_when_nothing_needs_them(mut win: GLWindow) raises:
    var target = _GLTarget(GL(), 100, 100)
    var gl = GLRenderer()
    var kept = len(gl.names)
    var state = _PersistentCanvasState()
    var app = App()
    app.window.set_design_size(100, 100)
    app.window._set_viewport(state, 100, 100)
    var host = Slot(_Host[ImageAndBlurredBezier]())
    var program = _Driver.of[ImageAndBlurredBezier](host.address())
    first_step(program, app, state)
    state._backend[].present_gpu(gl, 100, 100, state._view.scale)
    # The curve's shadow mask is one frame's; the image's texture stays until
    # the image is dropped.
    assert_equal(len(gl.names), kept + 1, "after the frame")
    var ids = List[Int]()
    for id in gl.textures:
        ids.append(id)
    assert_equal(len(ids), 1, "the image")
    gl.forget_images(ids)
    assert_equal(len(gl.names), kept, "after dropping the image")
    gl.gl.check("deleting textures")
    _ = state^
    _ = program^
    _ = host^
    _ = gl^
    _ = target^


def _text_and_an_image_keep_their_units(mut win: GLWindow) raises:
    # Text (glyph atlas, unit 0) and an image (an image slot's unit) in one
    # frame must not displace each other.
    var text_and_image = _gpu_frame[TextAndImage](win, 100, 100)
    assert_equal(
        text_and_image.pixel(20, 50),
        Color.RED,
        "text and image: image missing or wrong colour",
    )
    assert_true(
        _has_ink(text_and_image, Color.BLACK, 50, 30, 80, 50),
        "text and image: text missing",
    )


def _a_full_vertex_buffer_is_reused(mut win: GLWindow) raises:
    # Several hundred shapes over two frames — the vertex buffer reaches its
    # capacity in frame 1 and must not corrupt anything when it's reused, not
    # reallocated, in frame 2.
    var many_shapes = _gpu_frame[ManyShapes](win, 200, 200, frames=2)
    assert_equal(many_shapes.pixel(5, 195), Color.RED, "many shapes: (0, 0)")
    assert_equal(many_shapes.pixel(15, 195), Color.BLUE, "many shapes: (1, 0)")
    assert_equal(many_shapes.pixel(195, 5), Color.BLUE, "many shapes: (19, 19)")


def _blend_modes_match_the_cpu(mut win: GLWindow) raises:
    # Each blend mode change breaks the batch and sets blend state matching the
    # CPU formulas, and the last square is back to `NORMAL`.
    var blend_modes = _gpu_frame[BlendModes](win, 100, 40)
    var expected = [
        Color(255, 250, 250),
        Color(0, 50, 150),
        Color(78, 58, 39),
        Color(222, 192, 211),
        Color(200, 100, 50),
    ]
    for i in range(5):
        var got = blend_modes.pixel(10 + i * 20, 20)
        assert_true(
            _near(got, expected[i]),
            String("blend modes: square ", i, " is ", got),
        )


def _blurred_shapes_add_no_draw_calls(mut win: GLWindow) raises:
    # Blurred shape shadows ride in the shapes' own batch — one quad each, same
    # texture units, same blend mode — so they add no draw calls.
    assert_equal(
        _gpu_draw_calls[BlurredShapes[True]](win),
        _gpu_draw_calls[BlurredShapes[False]](win),
        "blurred shadows: extra draw calls",
    )


def _blurred_text_adds_no_draw_calls(mut win: GLWindow) raises:
    # Blurred glyphs are packed into the atlas beside the sharp ones, so a
    # blurred text shadow adds no draw call either.
    assert_equal(
        _gpu_draw_calls[BlurredText[True]](win),
        _gpu_draw_calls[BlurredText[False]](win),
        "blurred text shadow: extra draw calls",
    )


def _a_blurred_image_rides_in_the_batch(mut win: GLWindow) raises:
    # A blurred image shadow samples a mask texture of its own, on an image
    # slot beside the image's, so it adds no draw call.
    assert_equal(
        _gpu_draw_calls[BlurredImage[True]](win),
        _gpu_draw_calls[BlurredImage[False]](win),
        "blurred image shadow: extra draw calls",
    )


def _a_bezier_rides_in_the_batch(mut win: GLWindow) raises:
    # A Bézier stroke is solid quads like any shape's, so it rides in the batch
    # it lands in.
    assert_equal(
        _gpu_draw_calls[RectsAround[True]](win),
        _gpu_draw_calls[RectsAround[False]](win),
        "bezier between rects: extra draw calls",
    )


def _a_blurred_bezier_rides_in_the_batch(mut win: GLWindow) raises:
    # A blurred Bézier shadow samples a mask texture made for the frame, on
    # an image slot, so it adds no draw call — and that texture is freed with
    # the frame, not left behind by each one.
    assert_equal(
        _gpu_draw_calls[BlurredBezier[True]](win),
        _gpu_draw_calls[BlurredBezier[False]](win),
        "blurred bezier shadow: extra draw calls",
    )
    assert_equal(
        _texture_growth[BlurredBezier[True]](win, 100),
        0,
        "blurred bezier shadow: textures leak across frames",
    )


def _gradients_ride_in_the_batch(mut win: GLWindow) raises:
    # Gradient fills sample a ramp texture that stays bound on its own unit, so
    # they ride in the batch with solid fills.
    assert_equal(
        _gpu_draw_calls[GradientsAmongSolids[True]](win),
        _gpu_draw_calls[GradientsAmongSolids[False]](win),
        "gradient fills: extra draw calls",
    )


def _a_full_ramp_texture_starts_over(mut win: GLWindow) raises:
    # More distinct gradients than the ramp texture has rows. The texture starts
    # over once full, after drawing what still reads the old rows, so every rect
    # keeps its own colour.
    var many_gradients = _gpu_frame[ManyGradients](win, 200, 150)
    for index in [0, 1, 255, 256, 299]:
        var gx = index % _RAMP_CELLS_X
        var gy = index // _RAMP_CELLS_X
        assert_equal(
            many_gradients.pixel(gx * 10 + 5, gy * 10 + 5),
            _ramp_cell_color(index),
            String("many gradients: rect ", index),
        )


def _a_full_glyph_atlas_starts_over(mut win: GLWindow) raises:
    # Blurred text shadows at more blurs than the glyph atlas holds. The atlas
    # starts over once full, after drawing what still reads it, so the last
    # frame is the CPU's.
    var swept = _gpu_frame[SweptTextBlur](win, 600, 200, frames=80)
    var cpu = run_headless[SweptTextBlur](600, 200, frames=80)
    var error = 0
    for y in range(200):
        for x in range(600):
            error += abs(Int(swept.pixel(x, y).red) - Int(cpu.pixel(x, y).red))
    assert_true(
        Float64(error) / (600.0 * 200.0) < 2.0,
        "swept text blur: the last frame strays from the CPU's",
    )
    assert_true(
        _has_ink(swept, Color.WHITE, 280, 90, 320, 110),
        "swept text blur: no text drawn",
    )


def _glyphs_too_large_for_the_atlas_are_drawn(mut win: GLWindow) raises:
    # From a texture each, upright and turned, as the CPU draws them.
    _assert_large_text_matches[False](win)
    _assert_large_text_matches[True](win)


def _assert_large_text_matches[turned: Bool](mut win: GLWindow) raises:
    var gpu = _gpu_frame[LargeText[turned]](win, 1600, 1200)
    var cpu = run_headless[LargeText[turned]](
        1600, 1200, antialiasing=Antialiasing.OFF
    )
    var error = 0
    var ink = 0
    for y in range(1200):
        for x in range(1600):
            error += abs(
                Int(gpu.pixel(x, y).green) - Int(cpu.pixel(x, y).green)
            )
            ink += 255 - Int(cpu.pixel(x, y).green)
    assert_true(ink > 255 * 100_000, "large text: the CPU drew too little")
    assert_true(
        Float64(error) < 0.005 * Float64(ink),
        String("large text, turned ", turned, ": ", error, " of ", ink),
    )


comptime _GL_SAMPLE_SHADING: UInt32 = 0x8C36
comptime _MinSampleShading = def(Float32) thin abi("C") -> None


def _a_large_glyph_stays_sharp_shaded_at_each_sample(
    mut win: GLWindow,
) raises:
    # macOS's driver shades a multisampled pixel at each sample. OpenGL 4 can
    # ask any driver to, and one without it ignores the request. A pixel the
    # CPU leaves blank then has to stay blank.
    var gl = GL()
    var min_sample_shading = _bind[_MinSampleShading](
        _sdl(), "glMinSampleShading"
    )
    gl.enable(_GL_SAMPLE_SHADING)
    min_sample_shading(1.0)
    _ = gl.get_error()
    var gpu = _gpu_frame[LargeText[False]](
        win, 1600, 1200, antialiasing=Antialiasing.MEDIUM
    )
    gl.disable(_GL_SAMPLE_SHADING)
    _ = gl.get_error()
    var cpu = run_headless[LargeText[False]](1600, 1200)
    var stray = 0
    for y in range(1200):
        for x in range(1600):
            if cpu.pixel(x, y) == Color.WHITE:
                stray += Int(gpu.pixel(x, y) != Color.WHITE)
    assert_equal(stray, 0, "large text: blank pixels with ink")


def _an_image_too_large_for_a_texture_is_shrunk(mut win: GLWindow) raises:
    var frame = _gpu_frame[WideImages](win, 160, 100, max_texture_size=64)
    var colors: List[Color] = [Color.RED, Color.GREEN, Color.BLUE, Color.WHITE]
    for band in range(4):
        assert_equal(
            frame.pixel(20 + band * 40, 25),
            colors[band],
            String("the image's band ", band),
        )
    # A tile's corner is at the origin, the middle of the frame.
    for band in range(8):
        assert_equal(
            frame.pixel(10 + band * 20, 75),
            colors[band % 4],
            String("the pattern's band ", band),
        )


def _a_frame_the_card_cannot_hold_is_found_early(mut win: GLWindow) raises:
    var gl = GLRenderer()
    gl.prepare(64, 64, Antialiasing.MEDIUM)
    # The first frame draws into the one made ahead.
    var made = gl.frame.value().fbo
    gl.prepare(64, 64, Antialiasing.MEDIUM)
    assert_equal(gl.frame.value().fbo, made)
    var raised = False
    try:
        gl.prepare(1 << 24, 1 << 24, Antialiasing.MEDIUM)
    except:
        raised = True
    assert_true(raised, "a frame of 16 million pixels a side was made")
    _ = gl^


def _at_most_two_samples(
    target: UInt32, samples: Int32, format: UInt32, width: Int32, height: Int32
) abi("C") -> None:
    """`glRenderbufferStorageMultisample` on a graphics card with no room for
    more than two samples a pixel: it makes no storage for them."""
    if samples > 2:
        return
    try:
        GL().renderbuffer_storage_multisample(
            target, samples, format, width, height
        )
    except:
        pass


def _a_frame_short_of_memory_gets_fewer_samples(mut win: GLWindow) raises:
    var gl = GLRenderer()
    if gl.max_samples < 4:
        return
    gl.gl.renderbuffer_storage_multisample = _at_most_two_samples
    var raised = False
    try:
        gl.prepare(64, 64, Antialiasing.MEDIUM)
    except:
        raised = True
    assert_true(raised, "a run without room for its antialiasing was started")
    # Once the program runs, a frame is drawn with the samples there is room
    # for, and into the same framebuffer every time, which keeps its pixels.
    gl._fit_frame(80, 64, Antialiasing.MEDIUM)
    ref target = gl.frame.value()
    assert_equal(target.samples, 2)
    var made = target.fbo
    gl._fit_frame(80, 64, Antialiasing.MEDIUM)
    assert_equal(gl.frame.value().fbo, made)
    gl.gl.check("making a frame with fewer samples")
    gl.gl.bind_framebuffer(GL_FRAMEBUFFER, 0)
    _ = gl^


def _check[
    behaviour: def(mut GLWindow) raises thin -> None
](mut win: GLWindow, mut failures: List[String]):
    """Run one case, keeping its failure rather than raising it, so a run
    reports every case that fails."""
    try:
        behaviour(win)
    except e:
        failures.append(String(e))


def test_gl_batching_behaviours() raises -> None:
    var win: GLWindow
    try:
        # Tiny and never rendered into: every frame lands in an FBO, and this
        # exists only because a GL context needs a window to belong to.
        win = GLWindow("gl_batching", 64, 64, offscreen=True)
    except e:
        print("SKIP — no GL context:", e)
        return

    var failures = List[String]()
    _check[_a_clear_mid_frame_covers_the_batch](win, failures)
    _check[_a_clear_under_a_clip_stays_inside_it](win, failures)
    _check[_two_images_both_blit](win, failures)
    _check[_a_pattern_background_keeps_its_image](win, failures)
    _check[_images_share_a_batch_until_the_slots_run_out](win, failures)
    _check[_strokes_over_themselves_composite_once_each](win, failures)
    _check[_a_clip_change_clears_the_last_clip](win, failures)
    _check[_a_clip_after_a_stroke_over_itself_clears_its_marks[False]](
        win, failures
    )
    _check[_a_clip_after_a_stroke_over_itself_clears_its_marks[True]](
        win, failures
    )
    _check[_a_stroke_over_itself_keeps_its_fill_image](win, failures)
    _check[_textures_are_deleted_when_nothing_needs_them](win, failures)
    _check[_text_and_an_image_keep_their_units](win, failures)
    _check[_a_full_vertex_buffer_is_reused](win, failures)
    _check[_blend_modes_match_the_cpu](win, failures)
    _check[_blurred_shapes_add_no_draw_calls](win, failures)
    _check[_blurred_text_adds_no_draw_calls](win, failures)
    _check[_a_blurred_image_rides_in_the_batch](win, failures)
    _check[_a_bezier_rides_in_the_batch](win, failures)
    _check[_a_blurred_bezier_rides_in_the_batch](win, failures)
    _check[_gradients_ride_in_the_batch](win, failures)
    _check[_a_full_ramp_texture_starts_over](win, failures)
    _check[_a_full_glyph_atlas_starts_over](win, failures)
    _check[_glyphs_too_large_for_the_atlas_are_drawn](win, failures)
    _check[_a_large_glyph_stays_sharp_shaded_at_each_sample](win, failures)
    _check[_an_image_too_large_for_a_texture_is_shrunk](win, failures)
    _check[_a_frame_the_card_cannot_hold_is_found_early](win, failures)
    _check[_a_frame_short_of_memory_gets_fewer_samples](win, failures)
    _ = win^
    if failures:
        raise Error(len(failures), " cases failed:\n", "\n".join(failures))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
