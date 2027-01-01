"""An image's edges: images laid edge to edge as tiles meet with no gap and no
overlap, and on the GPU a transparent texel's colour doesn't bleed into the
opaque ones beside it."""

from std.testing import TestSuite, assert_equal, assert_true

from create import *
from create.app.headless import run_headless
from create.drawing.render_backend import RenderBackend


def _assert_tiles_meet(size: Float64, offset: Float64) raises:
    """A 5 x 5 block of tiles `size` units wide, its centre `offset` units
    from the origin each way, drawn half-transparent: a gap would show the
    black behind it, and an overlap a deeper red."""
    var canvas = Canvas(100, 100)
    canvas.background(Color.BLACK)
    canvas.opacity(0.5)
    var tile = Image.solid(4, 4, Color(255, 0, 0))
    for row in range(-2, 3):
        for column in range(-2, 3):
            canvas.image(
                tile,
                (offset + Float64(column) * size, offset + Float64(row) * size),
                size,
                size,
            )
    var frame = canvas.snapshot()
    # A pixel in from the block's edges, which may lie within a pixel.
    var low = Int(50 - 2.5 * size) + 2
    var high = Int(50 + 2.5 * size) - 2
    for y in range(low, high):
        for x in range(low, high):
            assert_equal(
                frame.pixel(x, y),
                Color(127, 0, 0),
                String("tiles ", size, " wide at ", offset, ": ", x, ", ", y),
            )


def test_tiles_of_a_fractional_size_meet() raises -> None:
    # Sizes whose edges fall between pixels, on the half included, and sums
    # that round differently from either side of an edge.
    for size in [7.3, 10.1, 6.5, 3.0 + 1.0 / 3.0, 12.7]:
        for offset in [0.0, 0.5, 0.25, -0.1]:
            _assert_tiles_meet(size, offset)


def _ringed() raises -> Image:
    """A 3 x 3 image, transparent black all round an opaque red pixel."""
    var pixels = PixelBuffer(3, 3)
    pixels.set(1, 1, Color(255, 0, 0))
    return Image(pixels^)


struct RedOnRed(Program):
    """The ringed image, enlarged over the red it is made of, upright on the
    left and turned on the right."""

    var image: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.image = _ringed()

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color(255, 0, 0))
        canvas.image(self.image, (-50, 0), 60, 60)
        with canvas.transform(
            Transform(translation=Vector(50, 0), rotation=0.5)
        ):
            canvas.image(self.image, (0, 0), 60, 60)


def test_a_transparent_texel_leaves_no_dark_fringe_on_the_gpu() raises -> None:
    var frame: Image
    try:
        frame = run_headless[RedOnRed](
            width=200, height=100, backend=RenderBackend.GPU
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    var darkest = 255
    for y in range(100):
        for x in range(200):
            darkest = min(darkest, Int(frame.pixel(x, y).red))
    assert_true(
        darkest >= 253, String("red over red came out as dark as ", darkest)
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
