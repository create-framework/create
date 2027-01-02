# Regression coverage for post-render clipping and the sized image overload
# — kept out of test_canvas.mojo, already the package's slowest file, since
# both tests here use larger buffers.

from std.testing import TestSuite, assert_equal, assert_true

from create import *
from create.app.headless import run_headless
from create.drawing._surface import MemorySurface
from create.image.image import Image


struct OverflowingRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.GREEN)
        # Far larger than the 100x50 design — if the raster loop didn't
        # already clip to the framebuffer, this alone would prove nothing, so
        # the value is entirely in what happens after render.
        canvas.rectangle((0.0, 0.0), 1000.0, 1000.0)


def test_letterbox_clips_a_shape_rendered_past_the_design_edge() raises -> None:
    # 100x50 design in a 100x100 buffer: scale 1, 25-row bars top and bottom.
    # The rect covers every framebuffer pixel, so a bar pixel reading the
    # letterbox colour proves _render_letterbox clips rather than merely fills
    # an otherwise-empty margin.
    var m = run_headless[OverflowingRect](100, 50, 1, window_size=(100, 100))
    assert_equal(m.pixel(50, 5), Color.BLACK)
    assert_equal(m.pixel(50, 95), Color.BLACK)
    assert_equal(m.pixel(50, 50), Color.GREEN)


struct RedBarsFromInit(Program):
    """Sets red bars once in `__init__`; never touches them again."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        app.window.set_letterbox_color(Color.RED)
        canvas.background(Color.GREEN)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.GREEN)


def test_a_letterbox_colour_set_in_init_lasts() raises -> None:
    # 100x50 design in a 100x100 buffer: 25-row bars top and bottom.
    var first = run_headless[RedBarsFromInit](
        100, 50, 1, window_size=(100, 100)
    )
    assert_equal(first.pixel(50, 5), Color.RED)
    assert_equal(first.pixel(50, 50), Color.GREEN)
    var later = run_headless[RedBarsFromInit](
        100, 50, 3, window_size=(100, 100)
    )
    assert_equal(later.pixel(50, 5), Color.RED)
    assert_equal(later.pixel(50, 95), Color.RED)


struct BarsChangedLate(Program):
    """Turns the bars blue at the end of `update`, after drawing."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.GREEN)
        assert_equal(app.window.letterbox_color(), Color.BLACK)
        app.window.set_letterbox_color(Color.BLUE)


def test_a_letterbox_colour_set_mid_frame_paints_that_frame() raises -> None:
    var m = run_headless[BarsChangedLate](100, 50, 1, window_size=(100, 100))
    assert_equal(m.pixel(50, 5), Color.BLUE)


struct ScaledImage(Program):
    var image: Image

    def __init__(out self, var image: Image):
        self.image = image^

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.image = Image.load("../fixtures/test_2x2.bmp")

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.image(self.image, (0.0, 0.0), 8, 8, scaling=ImageScaling.SHARP)


def test_a_sharp_image_is_enlarged_in_blocks() raises -> None:
    # test_2x2.bmp: top-left red, top-right white, bottom-left blue, bottom-
    # right white (test_image_blits_unflipped's fixture, in test_canvas.mojo).
    # Blown up 4x to an 8x8 destination, each source pixel becomes a sharp 4x4
    # block — nearest-neighbour, so the boundary between blocks is exact
    # rather than blended.
    var m = run_headless[ScaledImage](100, 100)
    assert_equal(m.pixel(46, 46), Color.RED)
    assert_equal(m.pixel(49, 49), Color.RED)
    assert_equal(m.pixel(50, 49), Color.WHITE)
    assert_equal(m.pixel(53, 46), Color.WHITE)
    assert_equal(m.pixel(49, 50), Color.BLUE)
    assert_equal(m.pixel(46, 53), Color.BLUE)
    assert_equal(m.pixel(50, 50), Color.WHITE)
    assert_equal(m.pixel(53, 53), Color.WHITE)


struct ScalingByStyle(Program):
    """The same image enlarged smoothly, then sharply by the style, then
    smoothly by the call in spite of it."""

    var image: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.image = Image.load("../fixtures/test_2x2.bmp")

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.image(self.image, (-30, 0), 8, 8)
        with canvas.style(image_scaling=ImageScaling.SHARP):
            canvas.image(self.image, (0, 0), 8, 8)
            canvas.image(self.image, (30, 0), 8, 8, scaling=ImageScaling.SMOOTH)
        canvas.image_scaling(ImageScaling.SHARP)
        with canvas.transform(Transform(translation=Vector(0, 30), scale=4)):
            canvas.image(self.image, (0, 0))


def test_the_style_scales_an_image_unless_the_call_does() raises -> None:
    var m = run_headless[ScalingByStyle](100, 100)
    # Beside the middle, red blends with the white to its right.
    var blended = m.pixel(19, 46)
    assert_true(blended != Color.RED and blended != Color.WHITE)
    assert_equal(m.pixel(49, 46), Color.RED)
    assert_equal(m.pixel(79, 46), blended)
    # Its own size on the canvas, enlarged by the transform.
    assert_equal(m.pixel(49, 16), Color.RED)
    assert_equal(m.pixel(50, 16), Color.WHITE)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
