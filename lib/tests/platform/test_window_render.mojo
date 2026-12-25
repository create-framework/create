"""Headless tests for `CPUWindow`'s pixel-buffer rendering surface. Requires
`SDL_VIDEODRIVER=dummy` (no real display) -- forced by this file's `main`.
"""

from std.os import setenv
from std.testing import TestSuite, assert_equal, assert_true
from create.app._platform import CPUWindow, Resized
from create.app._platform._sdl import (
    SDL_EVENT_WINDOW_RESIZED,
    _OFF_WINDOW_DATA1,
    _OFF_WINDOW_DATA2,
)
from create.app._platform._sdl import SDL
from _raw_event import new_event_buffer, write_i32, events_without_focus


def test_pixels_sized_to_dimensions() raises -> None:
    var w = CPUWindow("t", 8, 4)
    var buf = w.pixels()
    # No direct len() on the raw buffer -- indexing the last byte proves
    # at least width * height * 4 bytes are addressable.
    buf[unsafe_offset=8 * 4 * 4 - 1] = 0
    assert_equal(w.width(), 8)
    assert_equal(w.height(), 4)


def test_present_after_writing_pixels_does_not_raise() raises -> None:
    var w = CPUWindow("t", 4, 4)
    # Under SDL_VIDEODRIVER=dummy, a second-or-later CPUWindow's vsync'd
    # present() inside one TestSuite process stalls for several seconds
    # (a dummy-driver/testsuite-reflection interaction, not present()
    # itself -- a real app only ever constructs one CPUWindow). Disable
    # vsync here so the headless suite stays fast; production default
    # (vsync on) is unaffected.
    w.set_vsync(False)
    var buf = w.pixels()
    for i in range(4 * 4 * 4):
        buf[unsafe_offset=i] = 255
    w.present()


def test_a_resize_event_leaves_the_buffer_alone() raises -> None:
    var w = CPUWindow("t", 4, 4)
    w.set_vsync(
        False
    )  # see note in test_present_after_writing_pixels_does_not_raise
    var event_buf = new_event_buffer(SDL_EVENT_WINDOW_RESIZED)
    write_i32(event_buf, _OFF_WINDOW_DATA1, 16)
    write_i32(event_buf, _OFF_WINDOW_DATA2, 12)
    var sdl = SDL()
    assert_true(sdl.push_event(event_buf.unsafe_ptr()))

    var events = events_without_focus(w)
    assert_equal(len(events), 1)
    assert_true(events[0].isa[Resized]())
    assert_equal(w.width(), 4)
    assert_equal(w.height(), 4)


def test_resize_reallocates_the_pixel_buffer() raises -> None:
    var w = CPUWindow("t", 4, 4)
    w.set_vsync(
        False
    )  # see note in test_present_after_writing_pixels_does_not_raise
    w.resize(16, 12)
    assert_equal(w.width(), 16)
    assert_equal(w.height(), 12)
    assert_equal(w.window_size(), (4, 4))
    var buf = w.pixels()
    buf[unsafe_offset=16 * 12 * 4 - 1] = 0
    # The smaller buffer is stretched over the larger window.
    w.present()


def main() raises:
    # Every `CPUWindow` here expects SDL's dummy driver: no real window opens on
    # the desktop, and `GLWindow` is refused a context. `pixi run test` picks
    # the driver per display, so pin it before the first SDL call reads it.
    _ = setenv("SDL_VIDEODRIVER", "dummy", True)
    TestSuite.discover_tests[__functions_in_module()]().run()
