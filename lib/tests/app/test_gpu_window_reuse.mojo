# As test_window_reuse.mojo, for the GPU loop: a second run draws in the first
# one's window as it would in a new one. The window is hidden, on SDL's offscreen
# driver, so nothing reaches a display. Skips where no graphics device can show
# frames in it, as an NVIDIA card can't.

from std.os import remove
from std.testing import TestSuite, assert_equal, assert_true

from create import *
from create._native import Slot
from create.app._driver import _Driver, _Host
from create.app._platform import GPUWindow
from create.app._run_gpu import _run_in
from create.app._window_loop import _reset_window
from create.drawing._gpu_renderer import GPURenderer

comptime _PICTURE = "/tmp/create_test_gpu_window_reuse.png"


def _renderer(win: GPUWindow) raises -> GPURenderer:
    var renderer = GPURenderer()
    renderer.show_in(win.handle())
    return renderer^


def _run_in_window[P: Program](mut win: GPUWindow) raises:
    var host = Slot(_Host[P]())
    var driver = _Driver.of[P](host.address())
    _ = _run_in(
        win,
        _renderer(win),
        driver,
        "reuse",
        RunSettings(width=64, height=64),
        vsync=False,
    )
    _ = host^


struct LeavesStateBehind(Program):
    """Ends its frames in a clip, and in another blend mode."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.RED)
        with canvas.clip(Circle((0, 0), 10)):
            with canvas.style(Style(blend_mode=BlendMode.SUBTRACT)):
                canvas.fill(Color.GREEN)
                canvas.rectangle((0, 0), 30, 30)
        if app.time.frame_count() == 3:
            app.window.close()


struct SavesTheFrame(Program):
    """Saves its second frame, which starts from the pixels of its first, as
    the graphics card drew it."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        canvas.set_autoclear_enabled(False)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.time.frame_count() == 1:
            canvas.fill(Color.WHITE)
            canvas.rectangle((0, 0), 40, 40)
            canvas.fill(Color(0, 0, 255, 128))
            canvas.rectangle((0, 0), 20, 20)
        else:
            canvas.save_image(_PICTURE)
            app.window.close()


def _picture() raises -> Image:
    var picture = Image.load(_PICTURE)
    remove(_PICTURE)
    return picture^


def test_a_second_run_draws_as_in_a_new_window() raises -> None:
    var win: GPUWindow
    try:
        win = GPUWindow("reuse", 64, 64, offscreen=True)
        _ = _renderer(win)
    except e:
        print("SKIP — no GPU device or window:", e)
        return
    _run_in_window[SavesTheFrame](win)
    var expected = _picture()
    assert_true(win.is_open())
    _reset_window(win)
    _run_in_window[LeavesStateBehind](win)
    _reset_window(win)
    _run_in_window[SavesTheFrame](win)
    var picture = _picture()
    for y in range(64):
        for x in range(64):
            assert_equal(picture.pixel(x, y), expected.pixel(x, y))
    _ = win^


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
