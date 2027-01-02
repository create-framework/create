"""Headless lifecycle tests for `CPUWindow`. Requires `SDL_VIDEODRIVER=dummy`
(no real display) -- forced by this file's `main`.
"""

from std.os import setenv
from std.time import sleep
from std.testing import TestSuite, assert_true, assert_false, assert_equal
from create._native import Slot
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
from create.app._platform import GamepadAdded, KeyDown, MouseMoved
from create.app._platform._sdl import (
    SDL,
    SDL_EVENT_KEY_DOWN,
    _rumble_milliseconds,
)
from create.input.key import Key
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


def test_a_window_starts_over_as_a_new_one() raises -> None:
    """For a run that takes over the window of the run before: no event or
    pixel of that run's is left, and the gamepads are announced again."""
    var w = CPUWindow("t", 8, 8)
    var id = _attach_gamepad(w)
    var connected = 0
    for event in w.events():
        if event.isa[GamepadAdded]():
            connected += Int(event[GamepadAdded].id == id)
    assert_equal(connected, 1)
    w.pixels()[] = 255
    var key = new_event_buffer(SDL_EVENT_KEY_DOWN)
    _ = w._native.sdl.lib.call["SDL_PushEvent", Bool](key.unsafe_ptr())

    w.start_over()

    assert_equal(w.pixels()[], 0)
    connected = 0
    for event in w.events():
        assert_false(event.isa[KeyDown]())
        if event.isa[GamepadAdded]():
            connected += Int(event[GamepadAdded].id == id)
    assert_equal(connected, 1)
    # Once, not every frame.
    for event in w.events():
        assert_false(event.isa[GamepadAdded]())
    _ = w._native.sdl.lib.call["SDL_DetachVirtualJoystick", Bool](UInt32(id))


def test_starting_over_announces_a_pointer_at_rest() raises -> None:
    var w = CPUWindow("t", 64, 64)
    ref native = w._native
    native.sdl.lib.call["SDL_WarpMouseInWindow"](
        native.handle, Float32(12.5), Float32(34)
    )
    w.start_over()

    var moves = 0
    for event in w.events():
        if event.isa[MouseMoved]():
            moves += 1
            assert_equal(event[MouseMoved].x, 12.5)
            assert_equal(event[MouseMoved].y, 34)
            assert_equal(event[MouseMoved].x_motion, 0)
            assert_equal(event[MouseMoved].y_motion, 0)
    assert_equal(moves, 1)
    # Once, not every frame.
    for event in w.events():
        assert_false(event.isa[MouseMoved]())

    # The dummy driver puts the pointer over the newest window.
    var other = CPUWindow("other", 64, 64)
    w.start_over()
    for event in w.events():
        assert_false(event.isa[MouseMoved]())
    _ = other^


comptime _RumbleCallback = def(Int, UInt16, UInt16) thin abi("C") -> Bool


def _note_rumble(
    strengths: Int, low_frequency: UInt16, high_frequency: UInt16
) abi("C") -> Bool:
    """SDL's call to run a pad's motors: note both strengths at the address
    the pad was attached with."""
    Pointer[Tuple[Int, Int], MutUntrackedOrigin](
        unsafe_from_address=strengths
    )[] = (Int(low_frequency), Int(high_frequency))
    return True


def test_starting_over_stops_a_rumble() raises -> None:
    var strengths = Slot((-1, -1))
    var running = Pointer[Tuple[Int, Int], MutUntrackedOrigin](
        unsafe_from_address=strengths.address()
    )
    var w = CPUWindow("t", 8, 8)
    var id = _attach_gamepad(w, strengths.address())
    _ = w.events()
    w.rumble_gamepad(id, 1, 1, 60)
    assert_equal(running[][0], 65535)
    assert_equal(running[][1], 65535)

    w.start_over()

    assert_equal(running[][0], 0)
    assert_equal(running[][1], 0)
    _ = w._native.sdl.lib.call["SDL_DetachVirtualJoystick", Bool](UInt32(id))
    _ = strengths^


def test_a_rumble_of_no_time_stops_the_motors() raises -> None:
    var strengths = Slot((-1, -1))
    var running = Pointer[Tuple[Int, Int], MutUntrackedOrigin](
        unsafe_from_address=strengths.address()
    )
    var w = CPUWindow("t", 8, 8)
    var id = _attach_gamepad(w, strengths.address())
    _ = w.events()
    for seconds in [0.0, -1.0]:
        w.rumble_gamepad(id, 1, 1, 60)
        assert_equal(running[][0], 65535)
        w.rumble_gamepad(id, 1, 1, seconds)
        assert_equal(running[][0], 0)
        assert_equal(running[][1], 0)

    # Less than a millisecond is still a rumble that ends.
    w.rumble_gamepad(id, 1, 1, 0.0004)
    assert_equal(running[][0], 65535)
    sleep(0.02)
    _ = w.events()
    assert_equal(running[][0], 0)
    _ = w._native.sdl.lib.call["SDL_DetachVirtualJoystick", Bool](UInt32(id))
    _ = strengths^


def test_a_rumbles_length_is_in_whole_milliseconds() raises -> None:
    assert_equal(_rumble_milliseconds(0.25), 250)
    assert_equal(_rumble_milliseconds(0.0004), 1)
    assert_equal(_rumble_milliseconds(0), 0)
    assert_equal(_rumble_milliseconds(-1), 0)
    assert_equal(_rumble_milliseconds(1e300), UInt32.max)


def _attach_gamepad(window: CPUWindow, strengths: Int = 0) raises -> Int:
    """Connect a gamepad that exists only in SDL, and return its id. With
    `strengths`, the address of two `Int`s, it has motors, whose strengths
    are kept there."""
    # An `SDL_VirtualJoystickDesc`, which begins with its own size and says
    # what the pad is at byte 4, and how many axes and buttons it has at 12
    # and 14. What its callbacks are given is at 64, and the one that runs its
    # motors at 88. The rest may be 0.
    var description = Array[UInt64, 17](fill=0)
    var bytes = description.unsafe_ptr().unsafe_bitcast[UInt8]()
    bytes.unsafe_bitcast[UInt32]()[] = 136
    bytes.unsafe_offset(4).unsafe_bitcast[UInt16]()[] = 1
    bytes.unsafe_offset(12).unsafe_bitcast[UInt16]()[] = 6
    bytes.unsafe_offset(14).unsafe_bitcast[UInt16]()[] = 15
    if strengths:
        bytes.unsafe_offset(64).unsafe_bitcast[Int]()[] = strengths
        bytes.unsafe_offset(88).unsafe_bitcast[
            _RumbleCallback
        ]()[] = _note_rumble
    ref sdl = window._native.sdl
    var id = sdl.lib.call["SDL_AttachVirtualJoystick", UInt32](bytes)
    assert_true(id != 0, sdl.get_error())
    return Int(id)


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


def test_the_keyboard_layout_covers_the_keys_with_a_character() raises -> None:
    """The dummy driver's layout is SDL's default, a US one."""
    var window = CPUWindow("t", 64, 64)
    var keycodes = window.keyboard_layout()
    assert_equal(keycodes[Key.W.value], ord("w"))
    assert_equal(keycodes[Key.SLASH.value], ord("/"))
    assert_equal(len(keycodes), Key.NON_US_BACKSLASH.value + 1)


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
    assert_false(w.wait_events(50))
    var waited = w.ticks() - before
    assert_true(waited >= 40_000_000)
    assert_true(waited < 5_000_000_000)


def test_waiting_returns_when_an_event_is_queued() raises -> None:
    var w = CPUWindow("t", 64, 64)
    _ = w.events()
    var buf = new_event_buffer(SDL_EVENT_KEY_DOWN)
    assert_true(SDL().push_event(buf.unsafe_ptr()))
    var before = w.ticks()
    assert_true(w.wait_events(5_000))
    assert_true(w.ticks() - before < 1_000_000_000)
    # The wait leaves the event for `events()` to drain.
    var events = events_without_focus(w)
    assert_equal(len(events), 1)
    assert_true(events[0].isa[KeyDown]())


def main() raises:
    # Every `CPUWindow` here expects SDL's dummy driver: no real window opens on
    # the desktop. `pixi run test` picks the driver per display, so pin it
    # before the first SDL call reads it.
    _ = setenv("SDL_VIDEODRIVER", "dummy", True)
    TestSuite.discover_tests[__functions_in_module()]().run()
