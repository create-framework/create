"""A size that overshoots below zero draws the same pixels as zero."""

from std.testing import TestSuite, assert_equal

from create import *


struct Sizes[extent: Int](Program):
    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        var size = Self.extent
        canvas.background(Color.BLACK)
        canvas.fill(Color.WHITE)
        canvas.stroke(Color.RED, 2)

        # Everything above the centre has zero area or no visible stroke.
        canvas.rectangle((-48, 28), size, 18)
        canvas.draw(Rectangle((-24, 28), 18, size, rotation=0.3))
        canvas.ellipse((0, 28), size, 18)
        canvas.ellipse((24, 28), 18, size)
        canvas.circle((48.5, 28.5), size)
        canvas.capsule((-54, 10), (-42, 10), size)
        canvas.draw(Sector((-24, 10), size, 0, PI, corner_radius=3))
        canvas.arc((0, 10), size, 0, PI)
        var image = Image.solid(2, 2, Color.GREEN)
        canvas.image(image, (24, 10), size, 12)
        canvas.image(image, (48, 10), 12, size)
        canvas.image(Image(PixelBuffer(0, 0)), (48, 10), 12, 12)
        with canvas.clip(Rectangle((0, 24), size, 24)):
            canvas.rectangle((0, 24), 128, 48)

        # A zero corner radius still draws the whole sharp shape.
        canvas.corner_radius(size)
        canvas.rectangle((-48, -20), 16, 16)
        canvas.triangle((-32, -28), (-24, -12), (-16, -28))
        canvas.polygon((-8, -28), (0, -12), (8, -28), corner_radius=size)
        canvas.sector((24, -20), 10, 0, PI, corner_radius=size)

        # A zero thickness leaves the fill and removes the stroke.
        canvas.draw(Circle((48, -20), 8), style=Style(stroke_thickness=size))
        canvas.stroke(thickness=size)
        canvas.line((-60, 4), (60, 4))


def _check_pixels(backend: RenderBackend, zero: Image) raises:
    var negative = run_headless[Sizes[-12]](
        width=128, height=96, backend=backend, antialiasing=Antialiasing.OFF
    )
    for y in range(96):
        for x in range(128):
            var want = zero.pixel(x, y)
            if y < 48:
                assert_equal(want, Color.BLACK)
            assert_equal(negative.pixel(x, y), want)
    assert_equal(negative.pixel(16, 68), Color.WHITE)
    assert_equal(negative.pixel(112, 68), Color.WHITE)


def test_negative_sizes_on_the_cpu() raises:
    var zero = run_headless[Sizes[0]](
        width=128, height=96, antialiasing=Antialiasing.OFF
    )
    _check_pixels(RenderBackend.CPU, zero)


def test_negative_sizes_on_the_gpu() raises:
    var zero: Image
    try:
        zero = run_headless[Sizes[0]](
            width=128,
            height=96,
            backend=RenderBackend.GPU,
            antialiasing=Antialiasing.OFF,
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    _check_pixels(RenderBackend.GPU, zero)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
