"""An image's edges: on the GPU, a transparent texel's colour doesn't bleed into
the opaque ones beside it."""

from std.testing import TestSuite, assert_true

from create import *
from create.app.headless import run_headless
from create.drawing.render_backend import RenderBackend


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
        frame = run_headless[RedOnRed](200, 100, backend=RenderBackend.GPU)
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
