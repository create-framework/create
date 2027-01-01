"""Reading pixels back: `canvas.color_at`, `canvas.snapshot`, and the `Image`
pixels they hand back, edits included.

A 200 x 100 design: screen x in -100..100, y in -50..50, y up. Most tests
drive a `Canvas` directly so they can read in the middle of a frame and
present it after.
"""

from std.os import remove
from std.testing import TestSuite, assert_equal, assert_false

from create import *
from create.drawing._surface import MemorySurface
from create.app.headless import run_headless
from create.drawing.canvas import _PersistentCanvasState
from create.drawing.render_backend import RenderBackend

comptime _CLEARED = ColorScheme.light().background


def _canvas(
    mut app: App, pixel_w: Int = 200, pixel_h: Int = 100
) raises -> Canvas:
    var state = _PersistentCanvasState()
    app.window.set_design_size(200, 100)
    app.window._set_viewport(state, pixel_w, pixel_h)
    return app._new_canvas(state^)


def _present(
    mut app: App, var canvas: Canvas, mut mem: MemorySurface
) raises -> Canvas:
    """Finish the frame onto `mem` and start the next one, with `mem` lent to
    it as the run loops lend the window's pixels. A read with the autoclear off
    uses them, so `mem` has to outlive the canvas."""
    var state = canvas^._release()
    state._backend[].present(mem.surface(), state._view.scale)
    app.window._set_viewport(state, mem.width, mem.height)
    state._backend[].lend_window(mem.data.unsafe_ptr(), mem.width, mem.height)
    return app._new_canvas(state^)


def _square(mut canvas: Canvas, position: Point, color: Color):
    with canvas.style(fill=color, stroke_enabled=False):
        canvas.rectangle(position, 20, 20)


def test_pixel_reads_what_is_drawn_so_far() raises -> None:
    var app = App()
    var canvas = _canvas(app)
    assert_equal(canvas.color_at((0, 0)), _CLEARED, "the autoclear")
    canvas.background(Color.RED)
    assert_equal(canvas.color_at((0, 0)), Color.RED)
    _square(canvas, (0, 0), Color.BLUE)
    assert_equal(
        canvas.color_at((0, 0)), Color.BLUE, "read again after drawing"
    )
    assert_equal(canvas.color_at((50, 0)), Color.RED)


def test_pixel_is_in_screen_space_and_transparent_off_it() raises -> None:
    var app = App()
    var canvas = _canvas(app)
    with canvas.transform(Transform(translation=Vector(50.0, 20.0))):
        _square(canvas, (0, 0), Color.BLUE)
        # The transform moves what is drawn, not where a read looks.
        assert_equal(canvas.color_at((50, 20)), Color.BLUE)
        assert_equal(canvas.color_at((0, 0)), _CLEARED)
    assert_equal(canvas.color_at((150, 0)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((0, -60)), Color.TRANSPARENT)


def test_a_read_is_at_design_size_on_a_bigger_window() raises -> None:
    var app = App()
    var canvas = _canvas(app, 400, 200)
    canvas.background(Color.RED)
    _square(canvas, (0, 0), Color.BLUE)
    var shot = canvas.snapshot()
    assert_equal(shot.width(), 200)
    assert_equal(shot.height(), 100)
    assert_equal(shot.pixel(100, 50), Color.BLUE)
    assert_equal(shot.pixel(5, 5), Color.RED)
    var sharp = canvas.snapshot(pixel_scale=canvas.pixel_scale())
    assert_equal(sharp.width(), 400)
    assert_equal(sharp.pixel(200, 100), Color.BLUE)


def test_a_region_snapshot_is_upright_and_clear_off_screen() raises -> None:
    var app = App()
    var canvas = _canvas(app)
    canvas.background(Color.RED)
    _square(canvas, (50, 0), Color.BLUE)
    var tile = canvas.snapshot(Rectangle((50, 0), 40, 40))
    assert_equal(tile.width(), 40)
    assert_equal(tile.height(), 40)
    assert_equal(tile.pixel(20, 20), Color.BLUE)
    assert_equal(tile.pixel(2, 2), Color.RED)
    # Top-left in image coordinates is the region's top-left on screen.
    _square(canvas, (-70, 30), Color.GREEN)
    var corner = canvas.snapshot(Rectangle((-80, 40), 20, 20))
    assert_equal(corner.pixel(18, 18), Color.GREEN)
    assert_equal(corner.pixel(2, 2), Color.RED)
    var edge = canvas.snapshot(Rectangle((100, 0), 40, 40))
    assert_equal(edge.pixel(5, 20), Color.RED)
    assert_equal(edge.pixel(30, 20), Color.TRANSPARENT)


def test_a_snapshot_keeps_what_it_read() raises -> None:
    var app = App()
    var canvas = _canvas(app)
    canvas.background(Color.RED)
    var before = canvas.snapshot()
    canvas.background(Color.BLUE)
    assert_equal(before.pixel(100, 50), Color.RED)
    assert_equal(canvas.snapshot().pixel(100, 50), Color.BLUE)


def test_a_snapshot_drawn_back_lines_up_with_the_frame() raises -> None:
    var app = App()
    var canvas = _canvas(app, 400, 200)
    canvas.background(Color.RED)
    _square(canvas, (30, -10), Color.BLUE)
    var shot = canvas.snapshot()
    canvas.background(Color.GREEN)
    canvas.image(shot, (0, 0), canvas.width(), canvas.height())
    var mem = MemorySurface(400, 200)
    _ = _present(app, canvas^, mem)
    # Screen (30, -10) is window pixel (260, 120) at 2x.
    assert_equal(mem.pixel(260, 120), Color.BLUE)
    assert_equal(mem.pixel(10, 10), Color.RED)


def test_with_the_autoclear_off_reads_start_from_the_last_frame() raises -> (
    None
):
    var app = App()
    var mem = MemorySurface(200, 100)
    var canvas = _canvas(app)
    canvas.disable_autoclear()
    canvas.background(Color.RED)
    canvas = _present(app, canvas^, mem)
    # Nothing drawn yet, but the frame starts from the red one, and so does
    # the read.
    assert_equal(canvas.color_at((0, 0)), Color.RED)
    _square(canvas, (0, 0), Color.BLUE)
    assert_equal(canvas.color_at((0, 0)), Color.BLUE)
    assert_equal(canvas.color_at((50, 0)), Color.RED)
    canvas = _present(app, canvas^, mem)
    assert_equal(canvas.snapshot().pixel(100, 50), Color.BLUE)
    _ = mem^  # lent by address only: kept alive past the reads


struct ReadsToTheEdge(Program):
    """With the autoclear off, red in frame 1 under blue letterbox bars. Frame
    2 draws nothing and reads the screen, which is red to its edges."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        app.window.set_letterbox_color(Color.BLUE)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() == 1:
            canvas.background(Color.RED)
            return
        var path = "/tmp/mojo_create_test_pixels_edge.png"
        canvas.save_image(path)
        var saved = Image.load(path)
        remove(path)
        var shot = canvas.snapshot()
        for y in range(shot.height()):
            for x in range(shot.width()):
                assert_equal(shot.pixel(x, y), Color.RED, "a snapshot")
                assert_equal(saved.pixel(x, y), Color.RED, "a save")


def test_a_read_takes_nothing_from_the_letterbox() raises -> None:
    # The screen ends 0.28 of a pixel into a row, or a column, that the bar
    # covers, and the last row of a read at design size lands in it.
    _ = run_headless[ReadsToTheEdge](
        width=128, height=72, frames=2, window_size=(65, 48)
    )
    _ = run_headless[ReadsToTheEdge](
        width=72, height=128, frames=2, window_size=(48, 65)
    )


def test_with_the_autoclear_on_reads_start_clear() raises -> None:
    var app = App()
    var mem = MemorySurface(200, 100)
    var canvas = _canvas(app)
    canvas.background(Color.RED)
    _ = canvas.color_at((0, 0))
    canvas = _present(app, canvas^, mem)
    assert_equal(canvas.color_at((0, 0)), _CLEARED)


def test_clear_starts_the_frame_over() raises -> None:
    var app = App()
    var canvas = _canvas(app)
    canvas.background(Color.RED)
    _square(canvas, (0, 0), Color.BLUE)
    canvas.clear()
    assert_equal(canvas.color_at((0, 0)), _CLEARED, "the autoclear again")
    _square(canvas, (50, 0), Color.BLUE)
    assert_equal(canvas.color_at((50, 0)), Color.BLUE)


def test_with_the_autoclear_off_clear_returns_to_the_last_frame() raises -> (
    None
):
    var app = App()
    var mem = MemorySurface(200, 100)
    var canvas = _canvas(app)
    canvas.disable_autoclear()
    canvas.background(Color.RED)
    canvas = _present(app, canvas^, mem)
    _square(canvas, (0, 0), Color.BLUE)
    canvas.clear()
    _ = _present(app, canvas^, mem)
    assert_equal(mem.pixel(100, 50), Color.RED)


def test_image_pixels_read_in_image_coordinates() raises -> None:
    var buffer = PixelBuffer(3, 2)
    buffer.set(2, 1, Color.RED)
    var s = Image(buffer^)
    assert_equal(s.pixel(2, 1), Color.RED)
    assert_equal(s.pixel(0, 0), Color.TRANSPARENT)
    # Outside the image reads are transparent.
    assert_equal(s.pixel(3, 0), Color.TRANSPARENT)
    assert_equal(s.pixel(-1, 0), Color.TRANSPARENT)


def test_images_built_from_buffers_draw_their_own_pixels() raises -> None:
    var app = App()
    var canvas = _canvas(app)
    var red = PixelBuffer(10, 10)
    var blue = PixelBuffer(10, 10)
    for y in range(10):
        for x in range(10):
            red.set(x, y, Color.RED)
            blue.set(x, y, Color.BLUE)
    canvas.image(Image(red^), (-30, 0))
    canvas.image(Image(blue^), (30, 0))
    assert_equal(canvas.color_at((-30, 0)), Color.RED)
    assert_equal(canvas.color_at((30, 0)), Color.BLUE)


def test_an_image_drawn_every_frame_is_interned_once() raises -> None:
    var app = App()
    var mem = MemorySurface(200, 100)
    var canvas = _canvas(app)
    var image = Image.solid(10, 10, Color(255, 0, 0))
    for _ in range(3):
        canvas.image(image, (0, 0))
        canvas = _present(app, canvas^, mem)
    assert_equal(len(canvas._state._backend[].resources.images), 1)


struct DrawsASnapshotBack(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.RED)
        _square(canvas, (30, -10), Color.BLUE)
        var shot = canvas.snapshot()
        canvas.background(Color.GREEN)
        canvas.image(shot, (0, 0), canvas.width(), canvas.height())


def test_the_gpu_backend_reads_and_draws_back_the_same() raises -> None:
    var m: Image
    try:
        m = run_headless[DrawsASnapshotBack](
            width=200, height=100, frames=3, backend=RenderBackend.GPU
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    assert_equal(m.pixel(130, 60), Color.BLUE)
    assert_equal(m.pixel(5, 5), Color.RED)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
