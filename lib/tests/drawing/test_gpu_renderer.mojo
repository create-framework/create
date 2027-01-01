"""Planned frames drawn through SDL's GPU API, against the CPU's.

Each program's frame is recorded as the loops record it, and drawn by a
`GPURenderer` and by the CPU backend. The frames are compared as
`test_gpu_parity.mojo` compares them: by what a real difference breaks, the box,
the size, and the colours of what is drawn, and not by the pixels of an edge,
which two rasterisers may place differently.

One device draws every frame, so each case also starts from what the earlier
ones left in the atlas and the buffers. The file skips without a device.
"""
from _gpu_programs import forget_program
from create import *
from create._native import Slot
from create.app._driver import _Driver, _Host
from create.app._platform import GPUWindow, HeadlessVideo
from create.app._platform._sdl import SDL
from create.app._step import first_step, step
from create.app.headless import run_headless
from create._library import load_library
from create.drawing._gpu import TextureCreateInfo, _Address
from create.drawing._gpu_renderer import (
    GPURenderer,
    _nearest_count,
    _next_fewer,
)
from create.drawing._vulkan import largest_texture
from create.drawing.canvas import _PersistentCanvasState
from std.sys import CompilationTarget
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)

comptime _SIZE = 120
comptime _BACKGROUND = Color(0x20, 0x30, 0x40)
comptime _INK = 8
"""How far a channel has to be from the background's to count as drawn on."""
comptime _BOX_TOLERANCE = 2
comptime _COUNT_TOLERANCE = 0.10
comptime _FLAT_MARGIN = 3
comptime _FLAT = 24
comptime _MEAN_ERROR = 2.0
"""The tolerances of `test_gpu_parity.mojo`."""

comptime _SOLID = 0
comptime _TEXT = 1
comptime _TURNED_TEXT = 2
comptime _IMAGE = 3
comptime _IMAGE_SHADOW = 4
comptime _BLURRED_RECT = 5
comptime _BLURRED_TRIANGLE = 6
comptime _INSET_RECT = 7
comptime _GRADIENT = 8
comptime _BLURRED_LINE = 9
comptime _IMAGE_FILL = 10
comptime _SHADER_FILL = 11
comptime _BLURRED_CURVE = 12
comptime _MODES: List[String] = [
    "solid",
    "text",
    "turned text",
    "image",
    "image shadow",
    "blurred rectangle",
    "blurred triangle",
    "inset rectangle",
    "gradient",
    "blurred line",
    "image fill",
    "shader fill",
    "blurred curve",
]
"""A name for each program of `Mode`, by its number."""


@fieldwise_init
struct Diagonal(Shader):
    def color(self, pixel: Pixel) -> Color32:
        return (
            Color32.RED if pixel.position.x
            > pixel.position.y else Color32.GREEN
        )


def _quarters() raises -> Image:
    """An 8 x 8 image of four colours, a quarter each."""
    var pixels = PixelBuffer(8, 8)
    var colors: List[Color] = [
        Color(0xE0, 0x40, 0x40),
        Color(0x40, 0xE0, 0x40),
        Color(0xE0, 0xE0, 0x40),
        Color(0xE0, 0x40, 0xE0),
    ]
    for y in range(8):
        for x in range(8):
            pixels.set(x, y, colors[y // 4 * 2 + x // 4])
    return Image(pixels^)


struct Mode[mode: Int](Program):
    """Something drawn by one of the fragment shader's modes."""

    var image: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.image = _quarters()

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(_BACKGROUND)
        canvas.disable_stroke()
        canvas.fill(Color(0x40, 0xC0, 0xE0))
        var blurred = Style(
            fill=Color(0xF0, 0xE0, 0xC0),
            stroke_enabled=False,
            shadow_enabled=True,
            shadow=Color(0xE0, 0x40, 0x10),
            shadow_offset=Vector(8, -8),
            shadow_blur=8.0,
        )
        comptime if Self.mode == _SOLID:
            canvas.rectangle((-25, 30), 50, 30)
            canvas.circle((25, 20), 20)
            canvas.triangle((-40, -45), (40, -40), (0, -10))
        elif Self.mode == _TEXT:
            canvas.text_color(Color.WHITE)
            canvas.font_size(30)
            canvas.text("frame", (0, 0))
        elif Self.mode == _TURNED_TEXT:
            canvas.text_color(Color.WHITE)
            canvas.font_size(30)
            with canvas.transform(Transform(rotation=0.5)):
                canvas.text("frame", (0, 0))
        elif Self.mode == _IMAGE:
            canvas.image(self.image, (5, 10), 8, 8)
        elif Self.mode == _IMAGE_SHADOW:
            with canvas.style(blurred.with(shadow_blur=0.0)):
                canvas.image(Image.solid(40, 40, Color.WHITE), (0, 0), 40, 40)
        elif Self.mode == _BLURRED_RECT:
            with canvas.style(blurred):
                canvas.rectangle((0, 0), 50, 30, corner_radius=6)
        elif Self.mode == _BLURRED_TRIANGLE:
            with canvas.style(blurred):
                canvas.triangle((-30, -30), (30, -30), (0, 30))
        elif Self.mode == _INSET_RECT:
            with canvas.style(blurred.with(shadow_inset=True)):
                canvas.rectangle((0, 0), 80, 60)
        elif Self.mode == _GRADIENT:
            canvas.fill(Gradient.linear(Color.RED, Color.BLUE))
            canvas.rectangle((-25, 0), 40, 80)
            canvas.fill(Gradient.radial(Color.WHITE, Color.GREEN))
            canvas.circle((30, 0), 25)
        elif Self.mode == _BLURRED_LINE:
            with canvas.style(
                blurred.with(
                    stroke_enabled=True,
                    stroke=Color.WHITE,
                    stroke_thickness=10.0,
                    stroke_cap=StrokeCap.ROUND,
                )
            ):
                canvas.line((-30, -20), (30, 20))
        elif Self.mode == _IMAGE_FILL:
            canvas.fill(Pattern(self.image, width=32, height=32))
            canvas.rectangle((0, 0), 90, 70)
        elif Self.mode == _SHADER_FILL:
            canvas.fill(Diagonal())
            canvas.circle((0, 0), 40)
        else:
            with canvas.style(
                blurred.with(
                    stroke_enabled=True,
                    stroke=Color.WHITE,
                    stroke_thickness=10.0,
                )
            ):
                canvas.bezier((-40, -20), (-10, 40), (10, -40), (40, 20))


struct Blended[mode: BlendMode](Program):
    """A translucent square blended by `mode` over two bands."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(_BACKGROUND)
        canvas.disable_stroke()
        canvas.fill(Color(0xC0, 0x80, 0x40))
        canvas.rectangle((0, 20), 100, 30)
        with canvas.style(
            blend_mode=Self.mode, fill=Color(0x90, 0x60, 0xE0, 0xA0)
        ):
            canvas.rectangle((0, 0), 60, 80)


struct FullAtlas(Program):
    """More glyphs than the atlas holds: a text in the frame, many above it,
    out of sight, and another in the frame."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(_BACKGROUND)
        canvas.text_color(Color.WHITE)
        canvas.font_size(24)
        canvas.text("first", (0, 40))
        for i in range(60):
            canvas.font_size(60 + 2 * i)
            canvas.text("many", (0, 300))
        canvas.font_size(24)
        canvas.text("last", (0, -45))


struct FullRamps(Program):
    """More gradients than the ramp texture has rows, each on a square of its
    own."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(_BACKGROUND)
        canvas.disable_stroke()
        for i in range(324):
            var near = Color(UInt8(i % 18 * 14), UInt8(i // 18 * 14), 200)
            canvas.fill(Gradient.linear(near, near))
            canvas.rectangle((i % 18 * 6 - 51, i // 18 * 6 - 51), 6, 6)


def _image_color(i: Int) -> Color:
    return Color(UInt8(i * 19), UInt8(255 - i * 19), 128)


struct ManyImages(Program):
    """13 images in a row, one more than there are image slots."""

    var images: List[Image]

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.images = List[Image]()
        for i in range(13):
            self.images.append(Image.solid(2, 2, _image_color(i)))

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(_BACKGROUND)
        for i in range(13):
            canvas.image(self.images[i], (-54 + 9 * i, 0), 8, 8)


struct ManyShapes(Program):
    """More shapes than the buffers start with room for, in a grid."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(_BACKGROUND)
        canvas.disable_stroke()
        for i in range(3600):
            var x = i % 60
            var y = i // 60
            canvas.fill(Color(UInt8(x * 4), UInt8(y * 4), 0xFF))
            canvas.rectangle((x * 2 - 59, y * 2 - 59), 2, 2)


struct ClearMidFrame(Program):
    """An opaque clear over a square, then another square."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.BLUE)
        canvas.rectangle((0, 0), 60, 60)
        canvas.background(Color.RED)
        canvas.fill(Color.GREEN)
        canvas.rectangle((30, 30), 20, 20)


struct Trail(Program):
    """A square further right each frame, and nothing cleared."""

    var image: Image
    var frame: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.set_autoclear_enabled(False)
        self.image = Image.solid(4, 4, Color.RED)
        self.frame = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.image(self.image, (self.frame * 30 - 30, 0), 20, 20)
        self.frame += 1


struct Nothing(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.set_autoclear_enabled(False)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        pass


struct NestedClips(Program):
    """A circle's clip inside a rectangle's, with a hole in it, drawn over from
    edge to edge, then a square across the edge of a clip of its own."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(_BACKGROUND)
        canvas.disable_stroke()
        canvas.fill(Color(0xE0, 0x90, 0x40))
        with canvas.clip(Rectangle((-10, 10), 90, 70)):
            with canvas.clip(Circle((0, 0), 45)):
                with canvas.clip(Rectangle((-5, 5), 30, 30), invert=True):
                    canvas.rectangle((0, 0), 120, 120)
                canvas.fill(Color(0x40, 0xC0, 0xE0))
                canvas.rectangle((-30, 5), 12, 12)
        with canvas.clip(Rectangle((40, -45), 20, 20)):
            canvas.rectangle((30, -45), 20, 40)


struct DoubledStroke[clipped: Bool](Program):
    """Two translucent strokes that each double back over themselves, crossing
    in the centre, under a clip of the left three quarters when `clipped`."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def _strokes(self, mut canvas: Canvas) raises:
        canvas.disable_fill()
        canvas.stroke(Color(0xFF, 0x40, 0x40, 0x80), thickness=16)
        canvas.stroke_cap(StrokeCap.FLAT)
        canvas.bezier((-40, 0), (60, 0), (-60, 0), (40, 0))
        canvas.bezier((0, -40), (0, 60), (0, -60), (0, 40))

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(_BACKGROUND)
        comptime if Self.clipped:
            with canvas.clip(Rectangle((-15, 0), 90, 120)):
                self._strokes(canvas)
        else:
            self._strokes(canvas)


@fieldwise_init
struct Invert(Shader):
    def color(self, pixel: Pixel) -> Color32:
        var c = pixel.color
        return Color32(255 - c.red, 255 - c.green, 255 - c.blue, c.alpha)


struct Filtered(Program):
    """A circle, the frame inverted twice over, the second time inside a clip,
    and a square over that."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(_BACKGROUND)
        canvas.disable_stroke()
        canvas.fill(Color(0xE0, 0x90, 0x40))
        canvas.circle((-20, 0), 30)
        canvas.filter(Invert())
        with canvas.clip(Rectangle((0, 0), 80, 80)):
            canvas.filter(Invert())
            canvas.fill(Color(0x40, 0xC0, 0xE0))
            canvas.rectangle((35, 0), 30, 30)


struct FilteredFirst(Program):
    """A frame whose first command is a filter, of what the last frame left."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.set_autoclear_enabled(False)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.filter(Invert())


struct HalfPixel(Program):
    """A white rectangle on black whose left edge is halfway across a pixel."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.WHITE)
        canvas.rectangle((0.5, 0), 40, 40)


struct _Frame(Movable):
    """A frame's pixels, top-down RGBA."""

    var pixels: List[UInt8]
    var width: Int

    def __init__(out self, var pixels: List[UInt8], width: Int):
        self.pixels = pixels^
        self.width = width

    def at(self, x: Int, y: Int) -> Color:
        var i = (y * self.width + x) * 4
        return Color(
            self.pixels[i],
            self.pixels[i + 1],
            self.pixels[i + 2],
            self.pixels[i + 3],
        )


def _gpu_frame[
    P: Program
](
    mut renderer: GPURenderer,
    frames: Int = 1,
    size: Int = _SIZE,
    antialiasing: Antialiasing = Antialiasing.OFF,
) raises -> _Frame:
    """Frame `frames` of `P`, each drawn by `renderer`."""
    var state = _PersistentCanvasState()
    var app = App()
    app.window.set_design_size(size, size)
    app.window._set_viewport(state, size, size)
    var host = Slot(_Host[P]())
    var program = _Driver.of[P](host.address())
    first_step(program, app, state)
    app.time._start(0)
    for i in range(frames):
        if i > 0:
            app.time._tick(16_000_000)
            state = step(program, app, state^)
        ref backend = state._backend[]
        renderer.render(
            backend.buffer.commands,
            backend.buffer.clips,
            backend.resources.images,
            backend.resources.text[],
            size,
            size,
            state._view.scale,
            antialiasing,
        )
        backend.buffer.commands.clear()
        backend.buffer.clips.clear()
    forget_program(renderer)
    _ = state^
    _ = program^
    _ = host^
    return _Frame(renderer.read_frame(), size)


def _cpu_frame[
    P: Program
](antialiasing: Antialiasing = Antialiasing.OFF) raises -> _Frame:
    var image = run_headless[P](
        width=_SIZE, height=_SIZE, antialiasing=antialiasing
    )
    var pixels = List[UInt8](capacity=_SIZE * _SIZE * 4)
    for y in range(_SIZE):
        for x in range(_SIZE):
            var c = image.pixel(x, y)
            pixels.append(c.red)
            pixels.append(c.green)
            pixels.append(c.blue)
            pixels.append(c.alpha)
    return _Frame(pixels^, _SIZE)


def _apart(a: Color, b: Color) -> Int:
    """The most a channel of `a` differs from `b`'s, alpha left out."""
    return max(
        abs(Int(a.red) - Int(b.red)),
        abs(Int(a.green) - Int(b.green)),
        abs(Int(a.blue) - Int(b.blue)),
    )


def _drawn(frame: _Frame) -> Tuple[Int, Int, Int, Int, Int]:
    """The box of what isn't the background, as `(x0, y0, x1, y1)`, and how many
    pixels it is."""
    var x0 = _SIZE
    var y0 = _SIZE
    var x1 = -1
    var y1 = -1
    var count = 0
    for y in range(_SIZE):
        for x in range(_SIZE):
            if _apart(frame.at(x, y), _BACKGROUND) > _INK:
                x0 = min(x0, x)
                y0 = min(y0, y)
                x1 = max(x1, x)
                y1 = max(y1, y)
                count += 1
    return (x0, y0, x1, y1, count)


def _is_flat(frame: _Frame, x: Int, y: Int) -> Bool:
    """Whether `(x, y)` is near no edge."""
    var here = frame.at(x, y)
    for dy in range(-_FLAT_MARGIN, _FLAT_MARGIN + 1):
        for dx in range(-_FLAT_MARGIN, _FLAT_MARGIN + 1):
            if _apart(here, frame.at(x + dx, y + dy)) > _FLAT:
                return False
    return True


def _assert_match(name: String, cpu: _Frame, gpu: _Frame) raises:
    """Assert `gpu` shows what `cpu` does."""
    var a = _drawn(cpu)
    var b = _drawn(gpu)
    assert_true(a[4] > 0, name + ": the CPU drew nothing")
    var boxes = String(
        name, ": the box, cpu ", a[0], ", ", a[1], ", ", a[2], ", ", a[3]
    )
    boxes += String(" gpu ", b[0], ", ", b[1], ", ", b[2], ", ", b[3])
    assert_true(
        abs(a[0] - b[0]) <= _BOX_TOLERANCE
        and abs(a[1] - b[1]) <= _BOX_TOLERANCE
        and abs(a[2] - b[2]) <= _BOX_TOLERANCE
        and abs(a[3] - b[3]) <= _BOX_TOLERANCE,
        boxes,
    )
    assert_true(
        Float64(abs(a[4] - b[4])) <= _COUNT_TOLERANCE * Float64(a[4]),
        String(name, ": pixels drawn on, cpu ", a[4], " gpu ", b[4]),
    )
    var total = 0
    var count = 0
    for y in range(_FLAT_MARGIN, _SIZE - _FLAT_MARGIN):
        for x in range(_FLAT_MARGIN, _SIZE - _FLAT_MARGIN):
            var c = cpu.at(x, y)
            if _apart(c, _BACKGROUND) <= _INK or not _is_flat(cpu, x, y):
                continue
            total += _apart(c, gpu.at(x, y))
            count += 1
    if count > 0:
        var mean = Float64(total) / Float64(count)
        assert_true(
            mean < _MEAN_ERROR,
            String(name, ": the colours are ", mean, " apart on average"),
        )


def _every_mode_matches_the_cpu(mut renderer: GPURenderer) raises:
    comptime for mode in range(len(_MODES)):
        _assert_match(
            materialize[_MODES]()[mode],
            _cpu_frame[Mode[mode]](),
            _gpu_frame[Mode[mode]](renderer),
        )


def _blends_match[mode: BlendMode](mut renderer: GPURenderer) raises:
    var cpu = _cpu_frame[Blended[mode]]()
    var gpu = _gpu_frame[Blended[mode]](renderer)
    # Over the background, and over the band.
    for y in [80, 40]:
        var expected = cpu.at(60, y)
        var got = gpu.at(60, y)
        assert_true(
            _apart(expected, got) <= 1 and got.alpha == 255,
            String(mode, ": cpu ", expected, " gpu ", got),
        )


def _every_blend_mode_matches_the_cpu(mut renderer: GPURenderer) raises:
    _blends_match[BlendMode.NORMAL](renderer)
    _blends_match[BlendMode.ADD](renderer)
    _blends_match[BlendMode.SUBTRACT](renderer)
    _blends_match[BlendMode.MULTIPLY](renderer)
    _blends_match[BlendMode.SCREEN](renderer)


def _a_texture_that_starts_over_keeps_what_was_drawn(
    mut renderer: GPURenderer,
) raises:
    # What is drawn before the atlas or the ramps start over samples the texels
    # that are then replaced.
    _assert_match(
        "a full atlas", _cpu_frame[FullAtlas](), _gpu_frame[FullAtlas](renderer)
    )
    # Four letters at 60 sizes, and seven more at another.
    assert_true(
        len(renderer.planner.glyphs) < 240, "the atlas held every glyph"
    )
    var cpu = _cpu_frame[FullRamps]()
    var gpu = _gpu_frame[FullRamps](renderer)
    for i in range(324):
        var x = i % 18 * 6 + 9
        var y = 110 - i // 18 * 6
        assert_true(
            _apart(cpu.at(x, y), gpu.at(x, y)) <= 1,
            String("gradient ", i, ": cpu ", cpu.at(x, y), " gpu ")
            + String(gpu.at(x, y)),
        )


def _more_images_than_slots_are_each_drawn(mut renderer: GPURenderer) raises:
    var frame = _gpu_frame[ManyImages](renderer)
    for i in range(13):
        assert_equal(
            frame.at(6 + 9 * i, 60), _image_color(i), String("image ", i)
        )


def _the_buffers_grow(mut renderer: GPURenderer) raises:
    var before = renderer.vertices.size
    var frame = _gpu_frame[ManyShapes](renderer)
    assert_true(renderer.vertices.size > before, "the vertices fitted already")
    for i in range(60):
        assert_equal(
            frame.at(i * 2, 119 - i * 2),
            Color(UInt8(i * 4), UInt8(i * 4), 0xFF),
            String("shape ", i),
        )


def _a_clear_covers_what_came_before_it(mut renderer: GPURenderer) raises:
    var frame = _gpu_frame[ClearMidFrame](renderer)
    assert_equal(frame.at(60, 60), Color.RED, "the cleared square")
    assert_equal(frame.at(90, 30), Color.GREEN, "the square after the clear")
    assert_equal(frame.at(2, 2), Color.RED, "the corner")


def _a_frame_starts_from_the_last(mut renderer: GPURenderer) raises:
    # At a size of its own, so the first frame starts from a new target.
    var frame = _gpu_frame[Trail](renderer, frames=3, size=100)
    for x in [20, 50, 80]:
        assert_equal(frame.at(x, 50), Color.RED, String("the square at ", x))
    assert_equal(frame.at(50, 5), Color.TRANSPARENT, "where nothing drew")
    frame = _gpu_frame[Nothing](renderer, size=100)
    assert_equal(frame.at(50, 50), Color.RED, "a frame that draws nothing")
    frame = _gpu_frame[Nothing](renderer, size=64)
    assert_equal(len(frame.pixels), 64 * 64 * 4)
    assert_equal(frame.at(32, 32), Color.TRANSPARENT, "a frame of a new size")


comptime _LEVELS: List[Antialiasing] = [
    Antialiasing.OFF,
    Antialiasing.LOW,
    Antialiasing.MEDIUM,
    Antialiasing.HIGH,
]


def _clips_strokes_and_filters_match_the_cpu(
    mut renderer: GPURenderer,
) raises:
    for level in [Antialiasing.OFF, Antialiasing.MEDIUM]:
        var at = String(" at ", level)
        _assert_match(
            "nested clips" + at,
            _cpu_frame[NestedClips](level),
            _gpu_frame[NestedClips](renderer, antialiasing=level),
        )
        _assert_match(
            "doubled strokes" + at,
            _cpu_frame[DoubledStroke[False]](level),
            _gpu_frame[DoubledStroke[False]](renderer, antialiasing=level),
        )
        _assert_match(
            "clipped doubled strokes" + at,
            _cpu_frame[DoubledStroke[True]](level),
            _gpu_frame[DoubledStroke[True]](renderer, antialiasing=level),
        )
        _assert_match(
            "filters" + at,
            _cpu_frame[Filtered](level),
            _gpu_frame[Filtered](renderer, antialiasing=level),
        )


def _a_doubled_stroke_is_painted_once(mut renderer: GPURenderer) raises:
    # Half-transparent red over the background once, and twice where the two
    # strokes cross.
    for level in [Antialiasing.OFF, Antialiasing.MEDIUM]:
        for frame_is_clipped in [False, True]:
            var frame = _gpu_frame[DoubledStroke[False]](
                renderer, antialiasing=level
            )
            if frame_is_clipped:
                frame = _gpu_frame[DoubledStroke[True]](
                    renderer, antialiasing=level
                )
            var once = frame.at(40, 60)
            assert_true(
                _apart(once, Color(0x90, 0x38, 0x40)) <= 1,
                String("one stroke at ", level, ": ", once),
            )
            var twice = frame.at(60, 60)
            assert_true(
                _apart(twice, Color(0xC7, 0x3C, 0x40)) <= 2,
                String("both strokes at ", level, ": ", twice),
            )


def _each_level_smooths_an_edge(mut renderer: GPURenderer) raises:
    # The pixels from x = 40 to 80, the first of them half covered.
    for level in materialize[_LEVELS]():
        var frame = _gpu_frame[HalfPixel](renderer, antialiasing=level)
        var edge = Int(frame.at(40, 60).red)
        assert_equal(frame.at(39, 60), Color.BLACK, "left of the edge")
        assert_equal(frame.at(41, 60), Color.WHITE, "right of the edge")
        ref target = renderer.target.value()
        if target.samples == 1:
            assert_true(edge == 0 or edge == 255, "a hard edge")
        else:
            assert_true(
                60 <= edge <= 195, String("the edge at ", level, ": ", edge)
            )
        assert_equal(
            target.samples,
            _nearest_count(
                renderer.sample_counts, max(level._gpu_samples(), 1)
            ),
            String("samples at ", level),
        )


def _an_antialiased_frame_starts_from_the_last(
    mut renderer: GPURenderer,
) raises:
    var frame = _gpu_frame[Trail](
        renderer, frames=3, size=100, antialiasing=Antialiasing.MEDIUM
    )
    for x in [20, 50, 80]:
        assert_equal(frame.at(x, 50), Color.RED, String("the square at ", x))
    assert_equal(frame.at(50, 5), Color.TRANSPARENT, "where nothing drew")
    frame = _gpu_frame[FilteredFirst](
        renderer, size=100, antialiasing=Antialiasing.MEDIUM
    )
    assert_equal(frame.at(50, 50), Color(0, 255, 255), "the last, inverted")


def _a_kept_frame_is_read_at_its_own_size(mut renderer: GPURenderer) raises:
    var frame = _gpu_frame[ManyImages](renderer)
    var level = Antialiasing.OFF
    assert_true(renderer.keeps_frame(_SIZE, _SIZE, level), "nothing was kept")
    assert_true(renderer.read_frame() == frame.pixels, "another frame was kept")
    assert_true(
        not renderer.keeps_frame(_SIZE, _SIZE + 1, level), "another size"
    )
    assert_true(
        not renderer.keeps_frame(_SIZE, _SIZE, Antialiasing.MEDIUM),
        "another antialiasing",
    )


def _a_prepared_target_is_the_one_drawn_into(mut renderer: GPURenderer) raises:
    renderer.prepare(90, 90, Antialiasing.MEDIUM)
    var prepared = renderer.target.value().color
    _ = _gpu_frame[Nothing](renderer, size=90, antialiasing=Antialiasing.MEDIUM)
    assert_equal(renderer.target.value().color, prepared)


def _at_most_two_samples(device: _Address, info: _Address) abi("C") -> _Address:
    """`SDL_CreateGPUTexture` on a graphics card with no room for more than two
    samples a pixel."""
    ref asked = Pointer[TextureCreateInfo, MutUntrackedOrigin](
        unsafe_from_address=info
    )[]
    # SDL's number for a count is its power of two.
    if asked.sample_count > 1:
        return 0
    try:
        return load_library("libSDL3", 0).call[
            "SDL_CreateGPUTexture", _Address
        ](device, info)
    except:
        return 0


def _a_frame_short_of_memory_gets_fewer_samples(
    mut renderer: GPURenderer,
) raises:
    if len(renderer.sample_counts) == 1:
        return
    var create_texture = renderer.gpu._create_texture
    renderer.gpu._create_texture = _at_most_two_samples
    # `HIGH` asks for 8, and no card draws with 2 at most.
    with assert_raises(contains="no room for the antialiasing"):
        renderer.prepare(70, 70, Antialiasing.HIGH)
    # Once the program runs, a frame is drawn with the samples there is room
    # for, and into the same target every time, which keeps its pixels.
    _ = _gpu_frame[Trail](renderer, size=72, antialiasing=Antialiasing.HIGH)
    ref target = renderer.target.value()
    var made = target.color
    assert_equal(target.samples, 2 if 2 in renderer.sample_counts else 1)
    _ = _gpu_frame[Nothing](renderer, size=72, antialiasing=Antialiasing.HIGH)
    assert_equal(renderer.target.value().color, made)
    renderer.gpu._create_texture = create_texture


def _textures_are_released(mut renderer: GPURenderer) raises:
    # The two there always are, whatever the frames before used.
    _ = _gpu_frame[Nothing](renderer)
    assert_equal(len(renderer.textures), 2)
    _ = _gpu_frame[Mode[_SHADER_FILL]](renderer)
    assert_equal(len(renderer.textures), 2, "a shader's, for one frame")
    # The next frame that needs one of the same shape takes it, and one that
    # needs none lets it go.
    var spare = _spare_textures(renderer)
    assert_equal(len(spare), 1, "set aside")
    _ = _gpu_frame[Mode[_SHADER_FILL]](renderer)
    assert_true(_spare_textures(renderer) == spare, "another was made")
    _ = _gpu_frame[Nothing](renderer)
    assert_equal(len(_spare_textures(renderer)), 0, "still there")


def _pixels_go_up_in_parts(mut renderer: GPURenderer) raises:
    # Less than two rows of the atlas at once, so every texture takes several.
    var most = renderer.most_staging
    renderer.most_staging = 1500
    _every_mode_matches_the_cpu(renderer)
    _a_texture_that_starts_over_keeps_what_was_drawn(renderer)
    _more_images_than_slots_are_each_drawn(renderer)
    _clips_strokes_and_filters_match_the_cpu(renderer)
    renderer.most_staging = most


def _a_frame_over_the_limit_raises(mut renderer: GPURenderer) raises:
    var limit = renderer.largest_texture
    assert_true(limit >= 4096, String("a limit of ", limit))
    with assert_raises(contains=String("at most ", limit, " a side")):
        renderer.prepare(limit + 1, 8, Antialiasing.OFF)
    with assert_raises(contains=String("at most ", limit, " a side")):
        renderer.prepare(8, limit + 1, Antialiasing.OFF)
    # The longest there is.
    renderer.prepare(limit, 8, Antialiasing.OFF)
    # The next frame is drawn as if nothing had failed.
    _ = _gpu_frame[Mode[_SOLID]](renderer)


def _spare_textures(renderer: GPURenderer) -> List[_Address]:
    var out = List[_Address]()
    for ref entry in renderer.spare.items():
        out.extend(entry.value.copy())
    return out^


def test_the_largest_texture_is_the_cards() raises -> None:
    # Vulkan's least for a card it doesn't have, and a Mac's for any.
    var unknown = 16384 if CompilationTarget.is_macos() else 4096
    assert_equal(largest_texture("no such card"), unknown)


def test_a_count_the_card_lacks_is_the_next_one_up() raises -> None:
    assert_equal(_nearest_count([1, 4, 8], 1), 1)
    assert_equal(_nearest_count([1, 4, 8], 2), 4)
    assert_equal(_nearest_count([1, 2, 4], 4), 4)
    assert_equal(_nearest_count([1, 2, 4], 8), 4)
    assert_equal(_nearest_count([1], 4), 1)


def test_a_card_short_of_memory_gets_the_next_count_down() raises -> None:
    assert_equal(_next_fewer([1, 4, 8], 8), 4)
    assert_equal(_next_fewer([1, 4, 8], 4), 1)
    assert_equal(_next_fewer([1, 2, 4], 4), 2)


def test_frames_drawn_through_sdl() raises -> None:
    var sdl = SDL()
    try:
        sdl.init_subsystems(offscreen=True)
    except e:
        print("SKIP — no video:", e)
        return
    try:
        var renderer = GPURenderer()
        with assert_raises(contains="no frame to read"):
            _ = renderer.read_frame()
        assert_true(
            not renderer.keeps_frame(_SIZE, _SIZE, Antialiasing.OFF),
            "kept a frame",
        )
        _every_mode_matches_the_cpu(renderer)
        _every_blend_mode_matches_the_cpu(renderer)
        _a_texture_that_starts_over_keeps_what_was_drawn(renderer)
        _more_images_than_slots_are_each_drawn(renderer)
        _the_buffers_grow(renderer)
        _a_clear_covers_what_came_before_it(renderer)
        _a_frame_starts_from_the_last(renderer)
        _clips_strokes_and_filters_match_the_cpu(renderer)
        _a_doubled_stroke_is_painted_once(renderer)
        _each_level_smooths_an_edge(renderer)
        _an_antialiased_frame_starts_from_the_last(renderer)
        _a_kept_frame_is_read_at_its_own_size(renderer)
        _a_prepared_target_is_the_one_drawn_into(renderer)
        _a_frame_short_of_memory_gets_fewer_samples(renderer)
        _textures_are_released(renderer)
        _pixels_go_up_in_parts(renderer)
        _a_frame_over_the_limit_raises(renderer)
        _ = renderer^
    except e:
        sdl.quit_subsystems()
        if "no graphics card" not in String(e):
            raise e^
        print("SKIP — no GPU device:", e)
        return
    sdl.quit_subsystems()


def test_a_frame_is_shown_in_a_window() raises -> None:
    # Holding SDL's offscreen driver first keeps the window off any display on
    # Linux, though it isn't hidden: SDL shows no frames in a hidden window
    # there. A Mac has no such driver, so its window is hidden.
    comptime hidden = CompilationTarget.is_macos()
    var video = HeadlessVideo()
    var window: GPUWindow
    var renderer: GPURenderer
    try:
        window = GPUWindow("frame", 100, 100, offscreen=hidden)
        renderer = GPURenderer()
        with assert_raises(contains="no window"):
            _ = renderer.present()
        renderer.show_in(window.handle())
    except e:
        # An NVIDIA card can't show frames in a window of SDL's offscreen
        # driver. Mesa's CPU driver can, and so can a Mac.
        if "no graphics card" in String(e) or "can't show frames" in String(e):
            print("SKIP — no GPU device or window:", e)
            return
        raise e^
    with assert_raises(contains="no frame to show"):
        _ = renderer.present()
    assert_true(renderer.set_vsync(True), "every device can wait")
    # At the window's size, and stretched over it.
    for size in [100, 60]:
        for _ in range(3):
            _ = _gpu_frame[Mode[_SOLID]](renderer, size=size)
            var shown = renderer.present()
            comptime if not hidden:
                assert_true(shown, "the window took no frame")
    _ = renderer.set_vsync(False)
    _ = renderer.present()
    # Showing a frame leaves it as it was.
    assert_equal(renderer.read_frame()[3], 255)
    _ = renderer^
    # A window whose frames the caller waits for. Metal has no mailbox, so on a
    # Mac this one shows its frames at once.
    renderer = GPURenderer()
    renderer.show_in(window.handle(), waits=False)
    _ = _gpu_frame[Mode[_SOLID]](renderer, size=100)
    var taken = renderer.present()
    comptime if not hidden:
        assert_true(taken, "the window took no frame")
    _ = renderer^
    _ = window^
    comptime if not hidden:
        _a_hidden_window_takes_no_frame()
    _ = video^


def _a_hidden_window_takes_no_frame() raises:
    var window = GPUWindow("hidden", 100, 100, offscreen=True)
    var renderer = GPURenderer()
    renderer.show_in(window.handle())
    _ = _gpu_frame[Mode[_SOLID]](renderer, size=100)
    assert_false(renderer.present(), "a hidden window took a frame")
    _ = renderer^
    _ = window^


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
