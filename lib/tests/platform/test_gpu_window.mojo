"""`GPUWindow` under SDL's dummy driver, which `main` pins: it opens and reports on
itself with no display, but can't show frames. A frame shown in one is
`drawing/test_gpu_renderer.mojo`'s. What it shares with the other windows is
covered in `test_window_lifecycle.mojo` and `test_translate_event.mojo`."""

from std.os import setenv
from std.testing import TestSuite, assert_equal, assert_false, assert_true
from create.app._platform import GPUWindow, HeadlessVideo
from create.app._platform._sdl import SDL


def _video_runs() raises -> Bool:
    return SDL().video_driver() != ""


def test_a_window_opens_and_closes() raises -> None:
    var window = GPUWindow("t", 64, 48)
    assert_true(window.handle() != 0)
    assert_true(window.is_open())
    assert_equal(window.width(), 64)
    assert_equal(window.height(), 48)
    assert_equal(window.drawable_size()[0], 64)
    assert_equal(window.drawable_size()[1], 48)
    _ = window.events()
    window.set_mode(fullscreen=True, borderless=False, maximized=False)
    window.close()
    assert_false(window.is_open())
    _ = window^
    assert_false(_video_runs(), "the window left SDL's video running")


def test_video_runs_with_no_window() raises -> None:
    assert_false(_video_runs())
    var video = HeadlessVideo()
    assert_true(_video_runs())
    _ = video^
    assert_false(_video_runs())


def main() raises:
    # `pixi run test` picks the driver per display, so pin it before the first
    # SDL call reads it.
    _ = setenv("SDL_VIDEODRIVER", "dummy", True)
    TestSuite.discover_tests[__functions_in_module()]().run()
