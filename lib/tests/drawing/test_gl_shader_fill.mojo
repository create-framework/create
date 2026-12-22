# Shader fills on the GL backend: each scene drawn through both backends
# gives the same pixels, within one level, away from the shapes' edges. The
# GL backend draws a shader fill with the CPU's colours, uploaded as a
# texture, so the two differ only where their rasterisers claim different
# edge pixels.
from std.testing import TestSuite, assert_true

from create import *
from create.app.headless import run_headless


@fieldwise_init
struct Flat(Shader):
    var fill: Color

    def color(self, pixel: Pixel) -> Color:
        return self.fill


@fieldwise_init
struct Across(Shader):
    """`local` as red and green, never black, so a test can tell the fill
    from the background."""

    def color(self, pixel: Pixel) -> Color:
        return Color(
            UInt8(pixel.local.x * 200.0 + 30.0),
            UInt8(pixel.local.y * 200.0 + 30.0),
            90,
        )


@fieldwise_init
struct Checks(Shader):
    """Squares of 3 units by `position`, so a texel out of place shows."""

    def color(self, pixel: Pixel) -> Color:
        var a = Int(floor(pixel.position.x / 3.0))
        var b = Int(floor(pixel.position.y / 3.0))
        return Color.WHITE if (a + b) % 2 == 0 else Color(200, 30, 30)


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


struct Scene[n: Int](Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Across())
        comptime if Self.n == FLAT:
            canvas.fill(Flat(Color.RED))
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == ACROSS:
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == TURNED:
            with canvas.transform(Transform(rotation=0.6)):
                canvas.rectangle((0, 0), 60, 50)
        elif Self.n == TWO_SETTINGS:
            canvas.fill(Flat(Color.RED))
            canvas.rectangle((-25, 0), 40, 40)
            canvas.fill(Flat(Color.BLUE))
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
                canvas.fill(Flat(Color(UInt8(i * 10), 200, 90)))
                canvas.rectangle(
                    (Float64(i % 5) * 18 - 36, Float64(i // 5) * 18 - 36),
                    12,
                    12,
                )


def _gpu_matches_cpu[
    n: Int
](pixel_w: Int = 100, pixel_h: Int = 100) raises -> Bool:
    """Whether the GL backend paints scene `n` as the CPU does, pixel for
    pixel within one level, away from the shapes' edges. False if there is
    no GL context to try it with."""
    var name = String("scene ", n)
    var gpu: Image
    try:
        gpu = run_headless[Scene[n]](
            100,
            100,
            1,
            window_size=(pixel_w, pixel_h),
            backend=RenderBackend.GPU,
        )
    except:
        return False
    var cpu = run_headless[Scene[n]](
        100, 100, 1, window_size=(pixel_w, pixel_h)
    )
    var compared = 0
    for y in range(2, pixel_h - 2):
        for x in range(2, pixel_w - 2):
            # Only where the CPU's whole 5x5 neighbourhood is the fill or
            # the background: no edge within two pixels.
            var steady = True
            var ink = cpu.pixel(x, y) != Color.BLACK
            for dy in range(-2, 3):
                for dx in range(-2, 3):
                    if (cpu.pixel(x + dx, y + dy) != Color.BLACK) != ink:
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
        print("SKIP — no GL context")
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


def test_more_shader_fills_than_image_slots() raises -> None:
    if not _gpu_matches_cpu[MANY]():
        print("SKIP — no GL context")


def test_the_texture_lands_on_the_pixels_at_any_density() raises -> None:
    # Two pixels a unit: the shaded box and the fill must still line up
    # texel for pixel.
    if not _gpu_matches_cpu[CHECKS](200, 200):
        print("SKIP — no GL context")
        return
    _ = _gpu_matches_cpu[TURNED](200, 200)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
