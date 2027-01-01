# Filters on the GPU backend: each scene drawn through both backends gives
# the same pixels, within one level. The scenes are rectangles on whole
# pixels, which both rasterisers cover alike, so every pixel can be
# compared, multisampled or not. The graphics card shades the filters where it
# runs Mojo, which each scene checks, and the CPU elsewhere.
from std.testing import TestSuite, assert_true

from create import *
from create.app.headless import run_headless


@fieldwise_init
struct Invert(Shader):
    def color(self, pixel: Pixel) -> Color32:
        var c = pixel.color
        return Color32(255 - c.red, 255 - c.green, 255 - c.blue, c.alpha)


@fieldwise_init
struct Shift(Shader):
    var offset: Vector32

    def color(self, pixel: Pixel) -> Color32:
        return pixel.sample(pixel.position + self.offset)


@fieldwise_init
struct Flat(Shader):
    var fill: Color32

    def color(self, pixel: Pixel) -> Color32:
        return self.fill


comptime INVERTED = 0
comptime SHIFTED = 1
comptime CLIPPED = 2
comptime DRAWN_AFTER = 3
comptime TWICE = 4
comptime FELL_BACK = "the graphics card couldn't shade the filter"


def _scene(mut canvas: Canvas):
    canvas.background(Color(20, 40, 60))
    canvas.disable_stroke()
    canvas.fill(Color.ORANGE)
    canvas.rectangle((-20, 10), 40, 30)
    canvas.fill(Color(40, 200, 90))
    canvas.rectangle((20, -15), 30, 40)


struct Scene[n: Int](Program):
    var at_start: RenderBackend

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.at_start = app.window.shader_backend()

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        # It changes after a frame whose shader the card couldn't run.
        if app.window.shader_backend() != self.at_start:
            raise Error(FELL_BACK)
        _scene(canvas)
        comptime if Self.n == INVERTED:
            canvas.filter(Invert())
        elif Self.n == SHIFTED:
            canvas.filter(Shift(Vector32(3, -2)))
        elif Self.n == CLIPPED:
            with canvas.clip(Rectangle((0, 0), 40, 40)):
                canvas.filter(Flat(Color32.BLUE))
        elif Self.n == DRAWN_AFTER:
            canvas.filter(Flat(Color32.BLUE))
            canvas.fill(Color.RED)
            canvas.rectangle((0, 0), 20, 20)
        elif Self.n == TWICE:
            canvas.filter(Shift(Vector32(5, 0)))
            canvas.filter(Invert())


def _gpu_matches_cpu[
    n: Int
](antialiasing: Antialiasing = Antialiasing.OFF) raises -> Bool:
    var name = String("scene ", n, " at ", antialiasing)
    var gpu: Image
    try:
        gpu = run_headless[Scene[n]](
            width=100,
            height=100,
            frames=2,  # the second checks where the first was shaded
            backend=RenderBackend.GPU,
            antialiasing=antialiasing,
        )
    except e:
        if FELL_BACK in String(e):
            raise Error(name, ": ", e)
        return False
    var cpu = run_headless[Scene[n]](
        width=100, height=100, antialiasing=antialiasing
    )
    for y in range(100):
        for x in range(100):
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
    return True


def test_the_gpu_applies_the_same_filters() raises -> None:
    if not _gpu_matches_cpu[INVERTED]():
        print("SKIP — no GPU device")
        return
    _ = _gpu_matches_cpu[SHIFTED]()
    _ = _gpu_matches_cpu[CLIPPED]()
    _ = _gpu_matches_cpu[DRAWN_AFTER]()
    _ = _gpu_matches_cpu[TWICE]()


def test_a_multisampled_frame_is_resolved_before_it_is_read() raises -> None:
    if not _gpu_matches_cpu[SHIFTED](Antialiasing.MEDIUM):
        print("SKIP — no GPU device")
        return
    _ = _gpu_matches_cpu[TWICE](Antialiasing.HIGH)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
