# A run leaves its window open for another run to use, as `create watch` does
# with the next build of a program, and nothing of the first run's shows in the
# second's. On SDL's dummy driver, which this file's `main` picks, so no window
# opens on the desktop. test_gpu_window_reuse.mojo tests the GPU loop.

from std.os import remove, setenv
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create._native import Slot
from create.app._driver import _Driver, _Host
from create.app._kept_window import _KeptWindow
from create.app._platform import CPUWindow
from create.app._window_loop import _reset_window
from create.app.run import _run_in

comptime _PICTURE = "/tmp/create_test_window_reuse.png"


def _run_in_window[
    P: Program
](mut kept: _KeptWindow[CPUWindow], title: String) raises:
    var host = Slot(_Host[P]())
    var driver = _Driver.of[P](host.address())
    _run_in(kept, driver, title, RunSettings(width=64, height=64))
    _ = host^


struct FillsTheWindow(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        app.window.set_cursor(Cursor.HIDDEN)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.RED)
        if app.time.frame_count() == 3:
            app.window.close()


struct DrawsOverTheLastFrame(Program):
    """Saves what it drew over, which is nothing at its first frame."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        assert_equal(app.time.frame_count(), 1)
        assert_equal(app.time.real_elapsed, 0.0)
        canvas.set_autoclear_enabled(False)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.fill(Color.BLUE)
        canvas.rectangle((0, 0), 20, 20)
        if app.time.frame_count() == 2:
            canvas.save_image(_PICTURE)
            app.window.close()


struct ChangesItsDesign(Program):
    """Waits for events, and changes its design size in frame 5, after the
    events of the window's opening. Closes in the frame that applies it."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        app.time.set_frame_mode(FrameMode.ON_DEMAND)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        var frame = app.time.frame_count()
        if frame < 5:
            app.time.request_frame()
        elif frame == 5:
            app.window.set_design_size(32, 32)
        else:
            assert_equal(frame, 6)
            assert_equal(canvas.width(), 32)
            assert_true(app.time.is_redraw_needed())
            app.window.close()


struct ResizesItsWindow(Program):
    """Asks for a window twice the size, whose design stays as it is, and
    reads whether the frame it closes in is the last."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        assert_equal(app.window.size(), (64, 64))
        app.window.set_size(128, 128)
        assert_equal(app.window.size(), (128, 128))

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        assert_equal(canvas.width(), 64)
        if app.time.frame_count() == 3:
            assert_equal(app.window.size(), (128, 128))
            assert_equal(canvas.pixel_scale(), 2)
            assert_false(app.window.is_closing())
            app.window.close()
            assert_true(app.window.is_closing())


def test_a_program_resizes_its_window() raises -> None:
    var settings = RunSettings(width=64, height=64)
    var kept = _KeptWindow(CPUWindow("resize", 64, 64), settings)
    _run_in_window[ResizesItsWindow](kept, "resize")
    assert_equal(kept.window.window_size(), (128, 128))


def test_a_new_design_size_is_shown_without_an_event() raises -> None:
    # It would wait for ever if the change didn't run a frame.
    var settings = RunSettings(width=64, height=64)
    var kept = _KeptWindow(CPUWindow("design", 64, 64), settings)
    _run_in_window[ChangesItsDesign](kept, "design")


def test_a_window_one_unit_wide_or_high_runs() raises -> None:
    # It would never reach its first frame if the loop took the size for one
    # the window doesn't have yet.
    for size in [(1, 64), (64, 1), (1, 1)]:
        run[FillsTheWindow](
            RunSettings(
                width=size[0], height=size[1], backend=RenderBackend.CPU
            ),
        )


def _picture() raises -> Image:
    var picture = Image.load(_PICTURE)
    remove(_PICTURE)
    return picture^


def test_a_second_run_uses_the_window_of_the_first() raises -> None:
    var settings = RunSettings(width=64, height=64)
    var new = _KeptWindow(CPUWindow("new", 64, 64), settings)
    _run_in_window[DrawsOverTheLastFrame](new, "new")
    var expected = _picture()

    var kept = _KeptWindow(CPUWindow("first", 64, 64), settings)
    var handle = kept.window._native.handle
    _run_in_window[FillsTheWindow](kept, "first")
    assert_true(kept.window.is_open())
    _reset_window(kept.window)
    _run_in_window[DrawsOverTheLastFrame](kept, "second")
    assert_true(kept.window.is_open())
    assert_equal(kept.window._native.handle, handle)

    var picture = _picture()
    for y in range(64):
        for x in range(64):
            assert_equal(picture.pixel(x, y), expected.pixel(x, y))


def main() raises:
    _ = setenv("SDL_VIDEODRIVER", "dummy", True)
    TestSuite.discover_tests[__functions_in_module()]().run()
