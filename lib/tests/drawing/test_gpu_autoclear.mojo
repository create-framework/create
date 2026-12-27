# The autoclear off on the GPU backend: a frame starts from the last one's
# pixels, as on the CPU, and a read with the autoclear off starts from the
# last frame too. Skips with no GPU device, same as the parity test.

from std.testing import TestSuite, assert_equal

from create import *
from create.app.headless import run_headless
from create.drawing.render_backend import RenderBackend


struct InkOnce(Program):
    """A red square in `__init__`, the autoclear off, and nothing after."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        with canvas.style(fill=Color.RED, stroke_enabled=False):
            canvas.rectangle((0, 0), 20, 20)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        pass


def test_a_frame_with_the_autoclear_off_keeps_the_last() raises -> None:
    for level in [Antialiasing.OFF, Antialiasing.MEDIUM]:
        var m: Image
        try:
            m = run_headless[InkOnce](
                64,
                64,
                frames=4,
                backend=RenderBackend.GPU,
                antialiasing=level,
            )
        except e:
            print("SKIP — no GPU device:", e)
            return
        assert_equal(m.pixel(32, 32), Color.RED, String(level))
        assert_equal(m.pixel(4, 4), Color.TRANSPARENT, String(level))


struct ReadsOnTop(Program):
    """Red in `__init__`, read once to keep frames; nothing more in frame 1; a
    blue square in frame 2; frame 3 reads both back."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_autoclear()
        canvas.background(Color.RED)
        _ = canvas.color_at((0, 0))
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() == 1:
            return
        if app.time.frame_count() == 2:
            assert_equal(canvas.color_at((0, 0)), Color.RED, "frame 2")
            with canvas.style(fill=Color.BLUE, stroke_enabled=False):
                canvas.rectangle((0, 0), 10, 10)
        else:
            assert_equal(canvas.color_at((0, 0)), Color.BLUE, "frame 3")
            assert_equal(canvas.color_at((20, 0)), Color.RED, "frame 3")


def test_a_read_with_the_autoclear_off_starts_from_the_last_frame() raises -> (
    None
):
    try:
        _ = run_headless[InkOnce](8, 8, backend=RenderBackend.GPU)
    except e:
        print("SKIP — no GPU device:", e)
        return
    # Outside the `try`: the program's own assertions must fail the test.
    var m = run_headless[ReadsOnTop](64, 32, 3, backend=RenderBackend.GPU)
    assert_equal(m.pixel(32, 16), Color.BLUE)
    assert_equal(m.pixel(4, 4), Color.RED)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
