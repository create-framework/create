"""Planned frames drawn through SDL's GPU API, against the CPU's.

Each program's frame is recorded as the loops record it, and drawn by a
`GPURenderer` and by the CPU backend. The frames are compared as
`test_gl_parity.mojo` compares them: by what a real difference breaks, the box,
the size, and the colours of what is drawn, and not by the pixels of an edge,
which two rasterisers may place differently. Antialiasing is off in both.

One device draws every frame, so each case also starts from what the earlier
ones left in the atlas and the buffers. The file skips without a device.
"""
from create import *
from create._native import Slot
from create.app._driver import _Driver, _Host
from create.app._platform._sdl import SDL
from create.app._step import first_step, step
from create.app.headless import run_headless
from create.drawing._gpu_renderer import GPURenderer, _largest_texture
from create.drawing.canvas import _PersistentCanvasState
from std.testing import TestSuite, assert_equal, assert_raises, assert_true

comptime _SIZE = 120
comptime _BACKGROUND = Color(0x20, 0x30, 0x40)
comptime _INK = 8
"""How far a channel has to be from the background's to count as drawn on."""
comptime _BOX_TOLERANCE = 2
comptime _COUNT_TOLERANCE = 0.10
comptime _FLAT_MARGIN = 3
comptime _FLAT = 24
comptime _MEAN_ERROR = 2.0
"""The tolerances of `test_gl_parity.mojo`."""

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
    def color(self, pixel: Pixel) -> Color:
        return Color.RED if pixel.position.x > pixel.position.y else Color.GREEN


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
    mut renderer: GPURenderer, frames: Int = 1, size: Int = _SIZE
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
        )
        backend.buffer.commands.clear()
        backend.buffer.clips.clear()
    # The next program's images have ids of their own, counted from the same
    # start.
    var ids = List[Int]()
    for id in renderer.planner.textures:
        ids.append(id)
    renderer.planner.forget_images(ids)
    _ = state^
    _ = program^
    _ = host^
    return _Frame(renderer.read_frame(), size)


def _cpu_frame[P: Program](frames: Int = 1) raises -> _Frame:
    var image = run_headless[P](
        _SIZE, _SIZE, frames=frames, antialiasing=Antialiasing.OFF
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


def _textures_are_released(mut renderer: GPURenderer) raises:
    # The two there always are, whatever the frames before used.
    _ = _gpu_frame[Nothing](renderer)
    assert_equal(len(renderer.textures), 2)
    _ = _gpu_frame[Mode[_SHADER_FILL]](renderer)
    assert_equal(len(renderer.textures), 2, "a shader's, for one frame")


def test_the_largest_texture_is_the_cards() raises -> None:
    assert_equal(_largest_texture("NVIDIA GeForce RTX 2070"), 16384)
    assert_equal(_largest_texture("V3D 7.1.7.0"), 4096)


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
        _every_mode_matches_the_cpu(renderer)
        _every_blend_mode_matches_the_cpu(renderer)
        _a_texture_that_starts_over_keeps_what_was_drawn(renderer)
        _more_images_than_slots_are_each_drawn(renderer)
        _the_buffers_grow(renderer)
        _a_clear_covers_what_came_before_it(renderer)
        _a_frame_starts_from_the_last(renderer)
        _textures_are_released(renderer)
        _ = renderer^
    except e:
        sdl.quit_subsystems()
        if "no graphics card" not in String(e):
            raise e^
        print("SKIP — no GPU device:", e)
        return
    sdl.quit_subsystems()


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
