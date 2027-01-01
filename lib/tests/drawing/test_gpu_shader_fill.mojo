# Shader fills on the GPU backend: each scene drawn through both backends
# gives the same pixels, within one level, away from the shapes' edges. The
# GPU backend draws a shader fill as a texture of its colours. The graphics
# card shades all but the tiniest where it runs Mojo, and the CPU the rest, so
# the two differ only by rounding and where their rasterisers claim different
# edge pixels.
from std.testing import TestSuite, assert_true

from create import *
from create.app.headless import run_headless
from create.drawing._gpu_shading import has_device


@fieldwise_init
struct Flat(Shader):
    var fill: Color32

    def color(self, pixel: Pixel) -> Color32:
        return self.fill


@fieldwise_init
struct Across(Shader):
    """`local` as red and green, never black, so a test can tell the fill
    from the background."""

    def color(self, pixel: Pixel) -> Color32:
        return Color32(
            UInt8(pixel.local.x * 200.0 + 30.0),
            UInt8(pixel.local.y * 200.0 + 30.0),
            90,
        )


@fieldwise_init
struct Checks(Shader):
    """Squares of 3 units by `position`, so a texel out of place shows."""

    def color(self, pixel: Pixel) -> Color32:
        var a = Int(floor(pixel.position.x / 3.0))
        var b = Int(floor(pixel.position.y / 3.0))
        return Color32.WHITE if (a + b) % 2 == 0 else Color32(200, 30, 30)


comptime FLAT = 0
comptime ACROSS = 1
comptime TURNED = 2
comptime TWO_SETTINGS = 3
comptime HALF_OPACITY = 4
comptime STROKED = 5
comptime SHADOWED = 6
comptime CIRCLE = 7
comptime TRIANGLE = 8
comptime POLYGON = 9
comptime BACKGROUND = 10
comptime CHECKS = 11
comptime MANY = 12
comptime SOFT_STROKE_RECT = 13
comptime SOFT_STROKE_ROUNDED = 14
comptime SOFT_STROKE_CIRCLE = 15
comptime SOFT_STROKE_TRIANGLE = 16
comptime SOFT_STROKE_POLYGON = 17
comptime SOFT_STROKE_DASHED = 18
comptime WIDE_STROKE_RECT = 19
comptime WIDE_STROKE_ROUNDED = 20
comptime WIDE_STROKE_CIRCLE = 21
comptime IMAGE = 22
comptime TEXT = 23


struct Scene[n: Int](Program):
    var picture: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.picture = Image(PixelBuffer(60, 60)).filter(
            Flat(Color32(40, 200, 90))
        )

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Across())
        comptime if Self.n == FLAT:
            canvas.fill(Flat(Color32.RED))
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == ACROSS:
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == TURNED:
            with canvas.transform(Transform(rotation=0.6)):
                canvas.rectangle((0, 0), 60, 50)
        elif Self.n == TWO_SETTINGS:
            canvas.fill(Flat(Color32.RED))
            canvas.rectangle((-25, 0), 40, 40)
            canvas.fill(Flat(Color32.BLUE))
            canvas.rectangle((25, 0), 40, 40)
        elif Self.n == HALF_OPACITY:
            canvas.opacity(0.5)
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == STROKED:
            canvas.stroke(Color.GREEN, thickness=4)
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == SHADOWED:
            canvas.shadow(Color.GREEN, offset=Vector(10, -10), blur=0)
            canvas.rectangle((0, 0), 60, 60)
        elif Self.n == CIRCLE:
            canvas.circle((0, 0), 40)
        elif Self.n == TRIANGLE:
            canvas.triangle((-40, 40), (40, 40), (0, -40))
        elif Self.n == POLYGON:
            canvas.polygon((-40, -40), (40, -40), (40, 30), (0, 45), (-40, 30))
        elif Self.n == BACKGROUND:
            canvas.background(Across())
        elif Self.n == CHECKS:
            canvas.fill(Checks())
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == MANY:
            # More shader fills than the batch has image slots, so binding
            # one's texture must free a slot first.
            for i in range(25):
                canvas.fill(Flat(Color32(UInt8(i * 10), 200, 90)))
                canvas.rectangle(
                    (Float64(i % 5) * 18 - 36, Float64(i // 5) * 18 - 36),
                    12,
                    12,
                )
        elif Self.n == SOFT_STROKE_RECT:
            canvas.stroke(Color(255, 0, 0, 128), thickness=12)
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == SOFT_STROKE_ROUNDED:
            canvas.stroke(Color(255, 0, 0, 128), thickness=12)
            canvas.corner_radius(20)
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == SOFT_STROKE_CIRCLE:
            canvas.stroke(Color(255, 0, 0, 128), thickness=12)
            canvas.circle((0, 0), 40)
        elif Self.n == SOFT_STROKE_TRIANGLE:
            canvas.stroke(Color(255, 0, 0, 128), thickness=12)
            canvas.triangle((-40, 40), (40, 40), (0, -40))
        elif Self.n == SOFT_STROKE_POLYGON:
            canvas.stroke(Color(255, 0, 0, 128), thickness=12)
            canvas.polygon((-40, -40), (40, -40), (40, 30), (0, 45), (-40, 30))
        elif Self.n == SOFT_STROKE_DASHED:
            canvas.stroke(Color(255, 0, 0, 128), thickness=12)
            canvas.stroke_dash(StrokeDash.DASHED)
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == WIDE_STROKE_RECT:
            canvas.stroke(Color(255, 0, 0, 128), thickness=60)
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == WIDE_STROKE_ROUNDED:
            canvas.stroke(Color(255, 0, 0, 128), thickness=60)
            canvas.corner_radius(20)
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == WIDE_STROKE_CIRCLE:
            canvas.stroke(Color(255, 0, 0, 128), thickness=60)
            canvas.circle((0, 0), 40)
        elif Self.n == IMAGE:
            # The shader is the style's fill, which an image doesn't use.
            canvas.opacity(0.5)
            canvas.image(self.picture, (0, 0))
        elif Self.n == TEXT:
            canvas.font_size(90)
            canvas.text("I", (0, 0))


struct WhereItShades(Program):
    """Fills the frame with a shader, and marks its middle red when shaders ran
    on the graphics card in the frame before."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Flat(Color32.GREEN))
        if app.window.shader_backend() == RenderBackend.GPU:
            canvas.disable_stroke()
            canvas.fill(Color.RED)
            canvas.rectangle((0, 0), 10, 10)


def _part(color: Color) -> Int:
    """What a pixel belongs to: 0 for the background, 1 for a stroke, which
    has no blue in any scene, and 2 for the fill or an edge mixed with it."""
    if color == Color.BLACK:
        return 0
    return 1 if color.blue == 0 else 2


def _gpu_matches_cpu[
    n: Int
](pixel_w: Int = 100, pixel_h: Int = 100) raises -> Bool:
    """Whether the GPU backend paints scene `n` as the CPU does, pixel for
    pixel within one level, away from the shapes' edges. False if there is
    no GPU device to try it with."""
    var name = String("scene ", n)
    var gpu: Image
    try:
        gpu = run_headless[Scene[n]](
            width=100,
            height=100,
            frames=1,
            window_size=(pixel_w, pixel_h),
            backend=RenderBackend.GPU,
        )
    except:
        return False
    var cpu = run_headless[Scene[n]](
        width=100, height=100, frames=1, window_size=(pixel_w, pixel_h)
    )
    var compared = 0
    for y in range(2, pixel_h - 2):
        for x in range(2, pixel_w - 2):
            # Only where the CPU's whole 5x5 neighbourhood is the fill, the
            # stroke, or the background: no edge within two pixels.
            var steady = True
            var part = _part(cpu.pixel(x, y))
            for dy in range(-2, 3):
                for dx in range(-2, 3):
                    if _part(cpu.pixel(x + dx, y + dy)) != part:
                        steady = False
            if not steady:
                continue
            var a = cpu.pixel(x, y)
            var b = gpu.pixel(x, y)
            var ok = (
                abs(Int(a.red) - Int(b.red)) <= 1
                and abs(Int(a.green) - Int(b.green)) <= 1
                and abs(Int(a.blue) - Int(b.blue)) <= 1
            )
            assert_true(
                ok,
                String(name, " at (", x, ", ", y, "): CPU ", a, ", GPU ", b),
            )
            compared += 1
    assert_true(compared > 1000, String(name, ": too few pixels"))
    return True


def test_the_gpu_paints_the_same_shader_fills() raises -> None:
    if not _gpu_matches_cpu[FLAT]():
        print("SKIP — no GPU device")
        return
    _ = _gpu_matches_cpu[ACROSS]()
    _ = _gpu_matches_cpu[TURNED]()
    _ = _gpu_matches_cpu[TWO_SETTINGS]()
    _ = _gpu_matches_cpu[HALF_OPACITY]()
    _ = _gpu_matches_cpu[STROKED]()
    _ = _gpu_matches_cpu[SHADOWED]()
    _ = _gpu_matches_cpu[CIRCLE]()
    _ = _gpu_matches_cpu[TRIANGLE]()
    _ = _gpu_matches_cpu[POLYGON]()
    _ = _gpu_matches_cpu[BACKGROUND]()
    _ = _gpu_matches_cpu[CHECKS]()


def test_large_fills_are_shaded_on_the_card() raises -> None:
    # First that they are, so that a card that falls back can't pass unnoticed.
    var frame: Image
    try:
        frame = run_headless[WhereItShades](
            width=100, height=100, frames=2, backend=RenderBackend.GPU
        )
    except:
        print("SKIP — no GPU device")
        return
    assert_true((frame.pixel(50, 50) == Color(255, 0, 0)) == has_device())
    # Three pixels a unit: 80 x 80 units are 240 x 240 pixels.
    _ = _gpu_matches_cpu[ACROSS](300, 300)
    _ = _gpu_matches_cpu[TURNED](300, 300)
    _ = _gpu_matches_cpu[HALF_OPACITY](300, 300)
    _ = _gpu_matches_cpu[CIRCLE](300, 300)
    _ = _gpu_matches_cpu[BACKGROUND](300, 300)
    _ = _gpu_matches_cpu[CHECKS](300, 300)


def test_a_shader_fill_stops_where_its_stroke_starts() raises -> None:
    # Through a translucent stroke only the background shows, and a stroke
    # wider than the shape leaves no fill at all.
    if not _gpu_matches_cpu[SOFT_STROKE_RECT]():
        print("SKIP — no GPU device")
        return
    _ = _gpu_matches_cpu[SOFT_STROKE_ROUNDED]()
    _ = _gpu_matches_cpu[SOFT_STROKE_CIRCLE]()
    _ = _gpu_matches_cpu[SOFT_STROKE_TRIANGLE]()
    _ = _gpu_matches_cpu[SOFT_STROKE_POLYGON]()
    _ = _gpu_matches_cpu[SOFT_STROKE_DASHED]()
    _ = _gpu_matches_cpu[WIDE_STROKE_RECT]()
    _ = _gpu_matches_cpu[WIDE_STROKE_ROUNDED]()
    _ = _gpu_matches_cpu[WIDE_STROKE_CIRCLE]()


def test_images_and_text_ignore_a_shader_fill() raises -> None:
    if not _gpu_matches_cpu[IMAGE]():
        print("SKIP — no GPU device")
        return
    _ = _gpu_matches_cpu[TEXT]()


def test_more_shader_fills_than_image_slots() raises -> None:
    if not _gpu_matches_cpu[MANY]():
        print("SKIP — no GPU device")


def test_the_texture_lands_on_the_pixels_at_any_density() raises -> None:
    # Two pixels a unit: the shaded box and the fill must still line up
    # texel for pixel.
    if not _gpu_matches_cpu[CHECKS](200, 200):
        print("SKIP — no GPU device")
        return
    _ = _gpu_matches_cpu[TURNED](200, 200)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
