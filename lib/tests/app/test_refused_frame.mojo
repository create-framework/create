"""A frame the window refuses is shown once the window takes it, though the
program draws nothing more.

SDL shows no frames in a hidden window on Linux, so one that is hidden and then
shown stands for any that refuses for a while. It runs on SDL's offscreen
driver, so nothing reaches a display. macOS has no such driver, and an NVIDIA
card can't show frames there: the test skips."""

from std.sys import CompilationTarget
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create._library import load_library
from create.app._platform import GPUWindow, HeadlessVideo
from create.app._window_loop import _AppliedWindow
from create.app._run_gpu import _RETRY_MS, _show, _wait_until_shown
from create.drawing._gpu_renderer import GPURenderer
from create.time._time_state import _time
from create.app._run_state import _reset_run, _advance_frame


def test_a_refused_frame_is_shown_while_the_program_waits() raises -> None:
    comptime if CompilationTarget.is_macos():
        return
    var video = HeadlessVideo()
    var window: GPUWindow
    var renderer: GPURenderer
    try:
        window = GPUWindow("refused", 64, 64, offscreen=True)
        renderer = GPURenderer()
        renderer.show_in(window.handle())
    except e:
        print("SKIP — no GPU device or window:", e)
        return
    assert_false(window.waits_for_display(), "only Wayland's does")
    renderer.prepare(64, 64, Antialiasing.OFF)
    _reset_run()
    var applied = _AppliedWindow()
    Time.set_frame_mode(FrameMode.ON_DEMAND)
    _time()[]._start(window.ticks())
    var refused = not _show(window, renderer)
    assert_true(refused, "a hidden window took a frame")
    _ = window.events()

    # A frame that has to run at once doesn't wait for the window.
    assert_equal(
        _wait_until_shown(window, renderer, applied, True, refused)
        // 1_000_000,
        0,
    )
    assert_true(refused)

    # The wait for a frame asked for ends when it is due, refused or not.
    _time()[]._request_frame_at(
        _time()[]._seconds_at(window.ticks()) + 2.5 * _RETRY_MS / 1000
    )
    var waited = _wait_until_shown(window, renderer, applied, False, refused)
    assert_true(waited >= 2 * _RETRY_MS * 1_000_000, "it ended early")
    assert_true(refused, "a hidden window took a frame")

    # The window takes frames again. The events of its showing each end a wait,
    # as they start a frame in the loop, and then nothing else happens.
    _ = load_library("libSDL3", 0).call["SDL_ShowWindow", Bool](window.handle())
    for _ in range(10):
        _ = window.events()
        _advance_frame(window.ticks())
        _time()[]._request_frame_at(
            _time()[]._seconds_at(window.ticks()) + 2.5 * _RETRY_MS / 1000
        )
        _ = _wait_until_shown(window, renderer, applied, False, refused)
        if not refused:
            break
    assert_false(refused, "the frame was never shown")
    _ = renderer^
    _ = window^
    _ = video^


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
