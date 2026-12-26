"""Headless lifecycle tests for `CPUWindow`. Requires `SDL_VIDEODRIVER=dummy`
(no real display) -- forced by this file's `main`.
"""

from std.os import setenv
from std.time import sleep
from std.testing import TestSuite, assert_true, assert_false, assert_equal
from create.app._platform import (
    CPUWindow,
    SYSTEM_CURSOR_ARROW,
    SYSTEM_CURSOR_CROSSHAIR,
    SYSTEM_CURSOR_HAND,
    SYSTEM_CURSOR_MOVE,
    SYSTEM_CURSOR_NOT_ALLOWED,
    SYSTEM_CURSOR_PROGRESS,
    SYSTEM_CURSOR_RESIZE_DIAGONAL_FALLING,
    SYSTEM_CURSOR_RESIZE_DIAGONAL_RISING,
    SYSTEM_CURSOR_RESIZE_HORIZONTAL,
    SYSTEM_CURSOR_RESIZE_VERTICAL,
    SYSTEM_CURSOR_TEXT,
    SYSTEM_CURSOR_WAIT,
)
from create.app._platform import KeyDown
from create.app._platform._sdl import SDL, SDL_EVENT_KEY_DOWN
from _raw_event import events_without_focus, new_event_buffer


def test_open_then_close() raises -> None:
    var w = CPUWindow("t", 100, 100)
    assert_true(w.is_open())
    w.close()
    assert_false(w.is_open())


def test_sequential_create_destroy() raises -> None:
    for _ in range(3):
        var w = CPUWindow("t", 64, 64)
        assert_true(w.is_open())


def test_maximized_opens_and_reports_a_size() raises -> None:
    """The dummy driver has no work area to maximize into, so the size it
    reports back is not pinned to anything -- what matters is that the flag
    reaches `SDL_CreateWindow`, the window opens, and the queried size is
    used in place of the request without tripping the teardown path."""
    var w = CPUWindow("t", 64, 64, maximized=True)
    assert_true(w.is_open())
    assert_true(w.width() > 0)
    assert_true(w.height() > 0)


def test_title_resizability_and_mode_change_after_opening() raises -> None:
    var w = CPUWindow("t", 64, 64)
    w.set_title("renamed")
    w.set_resizable(False)
    w.set_resizable(True)
    # Every mode from every other, ending windowed.
    w.set_mode(True, False, False)
    w.set_mode(False, True, False)
    w.set_mode(False, False, True)
    w.set_mode(False, False, False)
    assert_true(w.is_open())


def test_a_built_title_reaches_the_window_whole() raises -> None:
    """A `String` built at run time has no NUL after its bytes, so SDL
    would read past its end without one added."""
    var w = CPUWindow("first " + String(1), 64, 64)
    assert_equal(_title(w), "first 1")
    for count in range(1, 40):
        var title = "Typing — phrase " + String(count) + " of 40"
        w.set_title(title)
        assert_equal(_title(w), title)


def _title(window: CPUWindow) raises -> String:
    ref native = window._native
    var address = native.sdl.lib.call["SDL_GetWindowTitle", Int](native.handle)
    return String(
        unsafe_from_utf8_ptr=Pointer[UInt8, MutUntrackedOrigin](
            unsafe_from_address=address
        )
    )


def test_text_input_starts_off_and_can_be_switched() raises -> None:
    var window = CPUWindow("t", 64, 64)
    assert_false(_text_input_active(window))
    window.set_text_input(True)
    assert_true(_text_input_active(window))
    window.set_text_input(False)
    assert_false(_text_input_active(window))


def _text_input_active(window: CPUWindow) raises -> Bool:
    ref native = window._native
    return native.sdl.lib.call["SDL_TextInputActive", Bool](native.handle)


def test_cursors_change_hide_and_free_with_the_window() raises -> None:
    """The dummy driver has no cursors, so each is refused: what matters is
    that nothing raises, and that a window whose cursors were asked for
    tears down cleanly, again and again."""
    var ids: List[Int] = [
        SYSTEM_CURSOR_ARROW,
        SYSTEM_CURSOR_CROSSHAIR,
        SYSTEM_CURSOR_HAND,
        SYSTEM_CURSOR_TEXT,
        SYSTEM_CURSOR_WAIT,
        SYSTEM_CURSOR_PROGRESS,
        SYSTEM_CURSOR_MOVE,
        SYSTEM_CURSOR_NOT_ALLOWED,
        SYSTEM_CURSOR_RESIZE_HORIZONTAL,
        SYSTEM_CURSOR_RESIZE_VERTICAL,
        SYSTEM_CURSOR_RESIZE_DIAGONAL_RISING,
        SYSTEM_CURSOR_RESIZE_DIAGONAL_FALLING,
    ]
    for _ in range(3):
        var w = CPUWindow("t", 64, 64)
        for id in ids:
            w.set_system_cursor(id)
            w.set_system_cursor(id)
        w.show_cursor(False)
        w.show_cursor(True)
        # The dummy driver has no pointer to lock: refused, never raised.
        w.lock_mouse(True)
        w.lock_mouse(False)
        assert_true(w.is_open())


def test_the_logical_size_leaves_out_the_content_scale() raises -> None:
    # The dummy driver has no scale, so it is set by hand to X11's at 150%,
    # where SDL's size and the drawable are both in pixels.
    var w = CPUWindow("t", 90, 60)
    assert_equal(w.logical_size()[0], 90.0)
    w._native.content_scale = 1.5
    assert_equal(w.logical_size()[0], 60.0)
    assert_equal(w.logical_size()[1], 40.0)
    assert_equal(w.window_size()[0], 90)
    assert_equal(w.drawable_size()[0], 90)


def test_a_changed_content_scale_keeps_the_logical_size() raises -> None:
    var w = CPUWindow("t", 90, 60)
    w._native.set_content_scale(1.5)
    assert_equal(w.window_size()[0], 135)
    assert_equal(w.window_size()[1], 90)
    assert_equal(w.logical_size()[0], 90.0)
    assert_equal(w.logical_size()[1], 60.0)


def test_a_scale_changed_in_fullscreen_applies_on_leaving_it() raises -> None:
    var w = CPUWindow("t", 90, 60)
    w.set_mode(True, False, False)
    _ = w.events()
    var fullscreen = w.window_size()
    w._native.set_content_scale(1.5)
    w._native.set_content_scale(2.0)
    _ = w.events()
    assert_equal(w.window_size()[0], fullscreen[0])
    assert_equal(w.window_size()[1], fullscreen[1])
    w.set_mode(False, False, False)
    _ = w.events()
    assert_equal(w.window_size()[0], 180)
    assert_equal(w.window_size()[1], 120)
    assert_equal(w.logical_size()[0], 90.0)
    assert_equal(w.logical_size()[1], 60.0)
    # Applied once: later events leave the size alone.
    _ = w.events()
    assert_equal(w.window_size()[0], 180)


def test_ticks_monotonic() raises -> None:
    var w = CPUWindow("t", 64, 64)
    var a = w.ticks()
    var b = w.ticks()
    assert_true(b >= a)


def test_ticks_count_nanoseconds() raises -> None:
    # 50 ms apart reads as at least 5e7: a clock in milliseconds would read
    # 50, and every delta would come out a million times too small.
    var w = CPUWindow("t", 64, 64)
    var a = w.ticks()
    sleep(0.05)
    var b = w.ticks()
    assert_true(b - a >= 50_000_000)
    assert_true(b - a < 5_000_000_000)


def test_events_empty_when_none_pending() raises -> None:
    var w = CPUWindow("t", 64, 64)
    var events = events_without_focus(w)
    assert_equal(len(events), 0)


def test_waiting_with_nothing_queued_lasts_the_timeout() raises -> None:
    var w = CPUWindow("t", 64, 64)
    _ = w.events()  # what opening the window queued
    var before = w.ticks()
    w.wait_events(50)
    var waited = w.ticks() - before
    assert_true(waited >= 40_000_000)
    assert_true(waited < 5_000_000_000)


def test_waiting_returns_when_an_event_is_queued() raises -> None:
    var w = CPUWindow("t", 64, 64)
    _ = w.events()
    var buf = new_event_buffer(SDL_EVENT_KEY_DOWN)
    assert_true(SDL().push_event(buf.unsafe_ptr()))
    var before = w.ticks()
    w.wait_events(5_000)
    assert_true(w.ticks() - before < 1_000_000_000)
    # The wait leaves the event for `events()` to drain.
    var events = events_without_focus(w)
    assert_equal(len(events), 1)
    assert_true(events[0].isa[KeyDown]())


def main() raises:
    # Every `CPUWindow` here expects SDL's dummy driver: no real window opens on
    # the desktop, and `GLWindow` is refused a context. `pixi run test` picks
    # the driver per display, so pin it before the first SDL call reads it.
    _ = setenv("SDL_VIDEODRIVER", "dummy", True)
    TestSuite.discover_tests[__functions_in_module()]().run()
