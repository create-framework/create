# The windowed loops send the window dials only when the program changes
# them, and pace frames under `max_frame_rate`. Driven through a stand-in
# window, so no display is needed.

from std.os import remove
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create.app._platform import NativeWindow
from create.app._platform.event import Event
from create.app._reload import _reload
from create.app._window_loop import (
    _AppliedWindow,
    _FramePacer,
    _apply_window_dials,
    _frame_rate_cap,
    _has_size,
    _reset_window,
    _apply_window_mode,
    _apply_window_size,
    _read_window_state,
    _ShownFrame,
    _wait_if_idle,
)
from create.drawing._viewport import Viewport
from create.app._platform import SYSTEM_CURSOR_ARROW, SYSTEM_CURSOR_CROSSHAIR


struct CountingWindow(NativeWindow):
    """Counts what it is told, and remembers the last of it."""

    var titles: Int
    var resizes: Int
    var title: String
    var resizable: Bool
    var modes: Int
    """How many times `set_mode` was called; each call takes 50 ms."""
    var fullscreen: Bool
    var settles: Int
    """How many times `settle` waited; each wait takes 200 ms."""
    var sizes: Int
    """How many times `set_size` was called."""
    var size: Tuple[Int, Int]
    var size_fixed: Bool
    var focused: Bool
    var minimized: Bool
    var cursors: Int
    var cursor: Int
    var visibility_changes: Int
    var cursor_visible: Bool
    var locks: Int
    var mouse_locked: Bool
    var text_input_changes: Int
    var text_input: Bool
    var clipboard_writes: Int
    var clipboard_text: String
    var now: Int
    """What `ticks` reads, in nanoseconds; a wait moves it on."""
    var starts: Int
    """How many times `start_over` was called."""
    var waits: List[Int]
    """The timeout of each `wait_events`, in milliseconds."""

    def __init__(out self):
        self.titles = 0
        self.resizes = 0
        self.title = ""
        self.resizable = True
        self.modes = 0
        self.fullscreen = False
        self.settles = 0
        self.sizes = 0
        self.size = (640, 360)
        self.size_fixed = False
        self.focused = True
        self.minimized = False
        self.cursors = 0
        self.cursor = SYSTEM_CURSOR_ARROW
        self.visibility_changes = 0
        self.cursor_visible = True
        self.locks = 0
        self.mouse_locked = False
        self.text_input_changes = 0
        self.text_input = False
        self.clipboard_writes = 0
        self.clipboard_text = ""
        self.now = 0
        self.starts = 0
        self.waits = []

    def is_open(self) -> Bool:
        return True

    def close(mut self):
        pass

    def ticks(self) raises -> Int:
        return self.now

    def rumble_gamepad(
        self,
        id: Int,
        low_frequency: Float64,
        high_frequency: Float64,
        seconds: Float64,
    ) raises:
        pass

    def start_over(mut self) raises:
        self.starts += 1

    def events(mut self) raises -> List[Event]:
        return []

    def wait_events(mut self, timeout_ms: Int) raises -> Bool:
        self.waits.append(timeout_ms)
        # an event arrives after 5 ms when there is no timeout
        self.now += (5 if timeout_ms < 0 else timeout_ms) * 1_000_000
        return timeout_ms < 0

    def refresh_rate(self) raises -> Int:
        return 60

    def is_focused(self) -> Bool:
        return self.focused

    def is_minimized(self) -> Bool:
        return self.minimized

    def logical_size(self) raises -> Tuple[Float64, Float64]:
        return (Float64(self.size[0]), Float64(self.size[1]))

    def is_size_fixed(self) -> Bool:
        return self.size_fixed

    def set_size(mut self, width: Int, height: Int) raises:
        self.sizes += 1
        self.size = (width, height)

    def set_title(mut self, title: String) raises:
        self.titles += 1
        self.title = title

    def set_resizable(mut self, enabled: Bool) raises:
        self.resizes += 1
        self.resizable = enabled

    def set_mode(
        mut self, fullscreen: Bool, borderless: Bool, maximized: Bool
    ) raises:
        self.modes += 1
        self.now += 50_000_000
        self.fullscreen = fullscreen

    def settle(mut self) raises:
        self.settles += 1
        self.now += 200_000_000

    def set_system_cursor(mut self, id: Int) raises:
        self.cursors += 1
        self.cursor = id

    def show_cursor(mut self, visible: Bool) raises:
        self.visibility_changes += 1
        self.cursor_visible = visible

    def lock_mouse(mut self, enabled: Bool) raises:
        self.locks += 1
        self.mouse_locked = enabled

    def set_text_input(mut self, enabled: Bool) raises:
        self.text_input_changes += 1
        self.text_input = enabled

    def clipboard(self) raises -> String:
        return self.clipboard_text

    def set_clipboard(mut self, text: String) raises:
        self.clipboard_writes += 1
        self.clipboard_text = text


def test_capped_frames_average_the_cap() raises -> None:
    # At 100 frames a second a frame lasts 10 ms. The first capped frame
    # starts the count; each later one sleeps until 10 ms after the last
    # deadline, however long its work took.
    var pacer = _FramePacer()
    assert_equal(pacer.wait(1_000_000_000, 100), 0)
    assert_equal(pacer.wait(1_003_000_000, 100), 7_000_000)
    # The sleep woke 1 ms late, at 1.011 s: the next frame sleeps 1 ms less,
    # so its deadline stays at 1.020 s.
    assert_equal(pacer.wait(1_015_000_000, 100), 5_000_000)


def test_a_late_frame_does_not_sleep() raises -> None:
    var pacer = _FramePacer()
    _ = pacer.wait(1_000_000_000, 100)
    # 4 ms past its deadline: no sleep, and the next frame's deadline is
    # still one frame after the missed one, so it catches up.
    assert_equal(pacer.wait(1_014_000_000, 100), 0)
    assert_equal(pacer.wait(1_016_000_000, 100), 4_000_000)


def test_a_frame_far_behind_restarts_the_count() raises -> None:
    # A frame more than a frame's length late, such as one held up by a
    # dragged window, starts the count again rather than letting the next
    # frames run uncapped until they catch up.
    var pacer = _FramePacer()
    _ = pacer.wait(1_000_000_000, 100)
    assert_equal(pacer.wait(1_500_000_000, 100), 0)
    assert_equal(pacer.wait(1_502_000_000, 100), 8_000_000)


def test_no_cap_never_sleeps() raises -> None:
    var pacer = _FramePacer()
    assert_equal(pacer.wait(1_000_000_000, 0), 0)
    assert_equal(pacer.wait(1_001_000_000, 0), 0)
    # A cap set later starts its own count.
    assert_equal(pacer.wait(1_002_000_000, 100), 0)
    assert_equal(pacer.wait(1_004_000_000, 100), 8_000_000)


def test_a_presented_frame_is_capped_only_by_the_program() raises -> None:
    # Presenting waits for the display, which paces the frame itself.
    assert_equal(_frame_rate_cap(0, unpaced=False, refresh_rate=60), 0)
    assert_equal(_frame_rate_cap(30, unpaced=False, refresh_rate=60), 30)


def test_an_unpaced_frame_is_held_to_the_display() raises -> None:
    # A kept frame presents nothing, and some drivers present without
    # waiting, so nothing else stops frames from running flat out.
    assert_equal(_frame_rate_cap(0, unpaced=True, refresh_rate=60), 60)
    assert_equal(_frame_rate_cap(144, unpaced=True, refresh_rate=60), 60)
    # A tighter cap of the program's own still holds.
    assert_equal(_frame_rate_cap(30, unpaced=True, refresh_rate=60), 30)


def test_an_unchanged_dial_is_not_sent() raises -> None:
    var app = App()
    app.window.set_title("Game")
    var applied = _AppliedWindow(app)
    var win = CountingWindow()
    for _ in range(3):
        app.window.set_title("Game")
        _apply_window_dials(win, applied, app)
    assert_equal(win.titles, 0)
    assert_equal(win.resizes, 0)
    assert_equal(win.cursors, 0)
    assert_equal(win.visibility_changes, 0)


def test_a_changed_cursor_is_sent_once() raises -> None:
    var app = App()
    var applied = _AppliedWindow(app)
    var win = CountingWindow()
    for _ in range(3):
        app.window.set_cursor(Cursor.CROSSHAIR)
        _apply_window_dials(win, applied, app)
    assert_equal(win.cursors, 1)
    assert_equal(win.cursor, SYSTEM_CURSOR_CROSSHAIR)
    assert_equal(win.visibility_changes, 0, "it was never hidden")


def test_a_hidden_cursor_is_hidden_and_shown_again_with_its_shape() raises -> (
    None
):
    var app = App()
    var applied = _AppliedWindow(app)
    var win = CountingWindow()
    app.window.set_cursor(Cursor.HIDDEN)
    _apply_window_dials(win, applied, app)
    _apply_window_dials(win, applied, app)
    assert_equal(win.visibility_changes, 1)
    assert_equal(win.cursor_visible, False)
    assert_equal(win.cursors, 0, "hiding sets no shape")
    app.window.set_cursor(Cursor.CROSSHAIR)
    _apply_window_dials(win, applied, app)
    assert_equal(win.visibility_changes, 2)
    assert_equal(win.cursor_visible, True)
    assert_equal(win.cursors, 1)
    assert_equal(win.cursor, SYSTEM_CURSOR_CROSSHAIR)


def test_an_unnamed_cursor_falls_back_to_the_arrow() raises -> None:
    var app = App()
    var applied = _AppliedWindow(app)
    var win = CountingWindow()
    win.cursor = -1
    app.window.set_cursor(Cursor(99))
    _apply_window_dials(win, applied, app)
    assert_equal(win.cursor, SYSTEM_CURSOR_ARROW)


def test_a_changed_dial_is_sent_once() raises -> None:
    var app = App()
    app.window.set_title("Game")
    var applied = _AppliedWindow(app)
    var win = CountingWindow()
    app.window.set_title("Game — level 2")
    app.window.disable_resizing()
    _apply_window_dials(win, applied, app)
    _apply_window_dials(win, applied, app)
    assert_equal(win.titles, 1)
    assert_equal(win.title, "Game — level 2")
    assert_equal(win.resizes, 1)
    assert_equal(win.resizable, False)


def test_a_mode_change_is_sent_once_and_only_by_the_mode_step() raises -> None:
    var app = App()
    var applied = _AppliedWindow(app)
    var win = CountingWindow()
    app.window.set_mode(WindowMode.FULLSCREEN)
    _apply_window_dials(win, applied, app)
    assert_equal(win.modes, 0, "not before presenting")
    assert_equal(win.settles, 0, "nor settled")
    assert_equal(
        _apply_window_mode(win, applied, app),
        250_000_000,
        "the switch and the wait for the window, which the clock leaves out",
    )
    assert_equal(_apply_window_mode(win, applied, app), 0)
    assert_equal(win.modes, 1)
    assert_equal(win.settles, 1, "settled once, after the change")
    assert_equal(win.fullscreen, True)


def test_a_size_is_sent_once() raises -> None:
    var app = App()
    var applied = _AppliedWindow(app)
    var win = CountingWindow()
    assert_equal(_apply_window_size(win, applied, app), 0)
    assert_equal(win.sizes, 0, "the window opens at its size")
    app.window.set_size(800, 450)
    assert_equal(app.window.size(), (800, 450))
    assert_equal(
        _apply_window_size(win, applied, app),
        200_000_000,
        "the wait for the window, which the clock leaves out",
    )
    assert_equal(win.size, (800, 450))
    # The user drags it to another size, which stands.
    win.size = (700, 400)
    _read_window_state(win, app)
    assert_equal(app.window.size(), (700, 400))
    assert_equal(_apply_window_size(win, applied, app), 0)
    assert_equal(win.sizes, 1)
    # Asked for again, the same size is sent again.
    app.window.set_size(800, 450)
    _ = _apply_window_size(win, applied, app)
    assert_equal(win.size, (800, 450))


def test_a_size_waits_until_the_window_can_take_it() raises -> None:
    var app = App()
    var applied = _AppliedWindow(app)
    var win = CountingWindow()
    win.size_fixed = True
    app.window.set_size(800, 450)
    _ = _apply_window_size(win, applied, app)
    assert_equal(win.sizes, 0)
    win.size_fixed = False
    _ = _apply_window_size(win, applied, app)
    assert_equal(win.size, (800, 450))


def test_the_window_s_focus_and_minimising_are_read() raises -> None:
    var app = App()
    var win = CountingWindow()
    assert_true(app.window.is_focused())
    assert_false(app.window.is_minimized())
    win.focused = False
    win.minimized = True
    win.size = (0, 0)
    _read_window_state(win, app)
    assert_false(app.window.is_focused())
    assert_true(app.window.is_minimized())
    win.focused = True
    win.minimized = False
    win.size = (640, 360)
    _read_window_state(win, app)
    assert_true(app.window.is_focused())
    assert_false(app.window.is_minimized())
    # A minimised window can have no size: the last one is kept.
    win.size = (0, 0)
    _read_window_state(win, app)
    assert_equal(app.window.size(), (640, 360))


def test_a_mouse_lock_is_sent_once_and_released() raises -> None:
    var app = App()
    var applied = _AppliedWindow(app)
    var win = CountingWindow()
    assert_equal(app.input.is_mouse_locked(), False)
    _apply_window_dials(win, applied, app)
    assert_equal(win.locks, 0, "a new window's pointer is already free")
    for _ in range(3):
        app.input.lock_mouse()
        assert_equal(app.input.is_mouse_locked(), True)
        _apply_window_dials(win, applied, app)
    assert_equal(win.locks, 1)
    assert_equal(win.mouse_locked, True)
    app.input.unlock_mouse()
    assert_equal(app.input.is_mouse_locked(), False)
    _apply_window_dials(win, applied, app)
    assert_equal(win.locks, 2)
    assert_equal(win.mouse_locked, False)


def test_text_input_is_switched_only_when_changed() raises -> None:
    var app = App()
    var applied = _AppliedWindow(app)
    var win = CountingWindow()
    _apply_window_dials(win, applied, app)
    assert_equal(win.text_input_changes, 0, "a new window leaves text off")
    assert_equal(app.input.is_text_input_enabled(), False)
    assert_equal(win.text_input, False)
    for _ in range(3):
        app.input.enable_text_input()
        _apply_window_dials(win, applied, app)
    assert_equal(win.text_input_changes, 1)
    assert_equal(win.text_input, True)
    app.input.disable_text_input()
    _apply_window_dials(win, applied, app)
    assert_equal(win.text_input_changes, 2)
    assert_equal(win.text_input, False)


def test_a_widgets_text_input_request_lasts_its_frame() raises -> None:
    var app = App()
    var applied = _AppliedWindow(app)
    var win = CountingWindow()
    app._count_frame()
    app.input._request_text_input()  # a text field with focus
    _apply_window_dials(win, applied, app)
    assert_equal(win.text_input, True)
    assert_equal(
        app.input.is_text_input_enabled(), False
    )  # still the program's
    app._count_frame()  # the field lost focus, so asks no more
    _apply_window_dials(win, applied, app)
    assert_equal(win.text_input, False)
    assert_equal(win.text_input_changes, 2)


def test_a_reset_window_is_as_a_new_one() raises -> None:
    var win = CountingWindow()
    var app = App()
    var applied = _AppliedWindow(app)
    app.window.set_cursor(Cursor.CROSSHAIR)
    _apply_window_dials(win, applied, app)
    app.window.set_cursor(Cursor.HIDDEN)
    app.input.lock_mouse()
    app.input.enable_text_input()
    _apply_window_dials(win, applied, app)
    _reset_window(win)
    assert_true(win.cursor_visible)
    assert_equal(win.cursor, SYSTEM_CURSOR_ARROW)
    assert_false(win.mouse_locked)
    assert_false(win.text_input)
    assert_equal(win.starts, 1)


def test_each_clipboard_write_is_sent_once() raises -> None:
    var app = App()
    var applied = _AppliedWindow(app)
    var win = CountingWindow()
    _apply_window_dials(win, applied, app)
    assert_equal(win.clipboard_writes, 0)
    app.input.set_clipboard("copied")
    _apply_window_dials(win, applied, app)
    _apply_window_dials(win, applied, app)
    assert_equal(win.clipboard_writes, 1)
    assert_equal(win.clipboard_text, "copied")


def _on_demand() -> App:
    var app = App()
    app.time._start(1_000_000_000)
    app.time.set_frame_mode(FrameMode.ON_DEMAND)
    return app^


def test_a_continuous_loop_never_waits() raises -> None:
    var win = CountingWindow()
    var app = App()
    var applied = _AppliedWindow(app)
    assert_equal(_wait_if_idle(win, applied, app, False), 0)
    assert_equal(len(win.waits), 0)


def test_an_idle_loop_waits_for_an_event() raises -> None:
    var win = CountingWindow()
    win.now = 1_000_000_000
    var app = _on_demand()
    var applied = _AppliedWindow(app)
    assert_equal(_wait_if_idle(win, applied, app, False), 5_000_000)
    assert_equal(win.waits, [-1])


def test_an_idle_loop_applies_a_new_mapping_at_once() raises -> None:
    var win = CountingWindow()
    win.now = 1_000_000_000
    var app = _on_demand()
    app.window.set_design_size(1280, 720)
    app.window._measure_display(100, 200)
    var applied = _AppliedWindow(app)
    app._count_frame()
    # The settings the frame already has are no change, however often set.
    app.window.set_design_size(640, 360)
    app.window.set_design_size(1280, 720)
    app.window.set_autoscale(Autoscale.FIT)
    app.window.set_pixel_density(3)  # drawn at the display's, 2
    _ = _wait_if_idle(win, applied, app, False)
    assert_equal(win.waits, [-1])

    app.window.set_design_size(640, 360)
    assert_equal(_wait_if_idle(win, applied, app, False), 0)
    app._count_frame()
    app.window.set_autoscale(Autoscale.EXTEND)
    assert_equal(_wait_if_idle(win, applied, app, False), 0)
    app._count_frame()
    app.window.set_pixel_density(1)
    assert_equal(_wait_if_idle(win, applied, app, False), 0)
    assert_equal(len(win.waits), 1)

    # The next frame has the new mapping, and the loop waits again.
    app._count_frame()
    _ = _wait_if_idle(win, applied, app, False)
    assert_equal(win.waits, [-1, -1])


def _view(pixel_w: Int, pixel_h: Int) -> Viewport:
    var view = Viewport()
    view.set_size(pixel_w, pixel_h)
    return view


def test_a_window_one_pixel_wide_or_high_has_a_size() raises -> None:
    for mode in [WindowMode.WINDOWED, WindowMode.FULLSCREEN]:
        assert_false(_has_size(Viewport(), (80, 80), mode))
        assert_true(_has_size(_view(1, 80), (1, 80), mode))
        assert_true(_has_size(_view(80, 1), (80, 1), mode))
    # What a fullscreen window reports before its real size, on a display at
    # 100% and on one at 200%.
    for pixels in [1, 2]:
        var view = _view(pixels, pixels)
        assert_true(_has_size(view, (1, 1), WindowMode.WINDOWED))
        assert_false(_has_size(view, (1, 1), WindowMode.FULLSCREEN))


def test_an_idle_loop_waits_until_the_time_asked_for() raises -> None:
    var win = CountingWindow()
    win.now = 1_200_000_000  # 0.2 s on the real clock
    var app = _on_demand()
    var applied = _AppliedWindow(app)
    app.time._request_frame_at(0.5)
    assert_equal(_wait_if_idle(win, applied, app, False), 300_000_000)
    assert_equal(win.waits, [300])


def test_an_idle_loop_shows_how_the_build_goes() raises -> None:
    var announcement = String("/tmp/create_test_window_loop_announcement")
    var progress = announcement + ".progress"
    var win = CountingWindow()
    var app = _on_demand()
    app.window.set_title("Game")
    var applied = _AppliedWindow(app)
    ref reload = _reload()[]
    reload.begin(announcement, "old.so")
    with open(progress, "w") as file:
        file.write("building\n")
    app.time._request_frame_at(0.3)
    # Until the time asked for: the title alone doesn't run a frame.
    win.now = 1_000_000_000
    assert_equal(_wait_if_idle(win, applied, app, False), 300_000_000)
    assert_equal(win.title, "Game (building.)")
    assert_equal(app.window.title(), "Game")
    with open(progress, "w") as file:
        file.write("failed\n")
    reload.checked = 0
    win.now = 1_000_000_000
    _ = _wait_if_idle(win, applied, app, False)
    assert_equal(win.title, "Game (build failed)")
    # As for the other tests, whose programs can't reload.
    remove(progress)
    reload.begin("", "")
    _apply_window_dials(win, applied, app)
    assert_equal(win.title, "Game")


def test_a_time_already_past_does_not_wait() raises -> None:
    var win = CountingWindow()
    win.now = 2_000_000_000
    var app = _on_demand()
    var applied = _AppliedWindow(app)
    app.time._request_frame_at(0.5)
    assert_equal(_wait_if_idle(win, applied, app, False), 0)
    assert_equal(len(win.waits), 0)


def test_a_request_or_every_frame_does_not_wait() raises -> None:
    # Every frame runs while a recording runs or a frame limit is set.
    var win = CountingWindow()
    var app = _on_demand()
    var applied = _AppliedWindow(app)
    assert_equal(_wait_if_idle(win, applied, app, True), 0)
    app.time.request_frame()
    assert_equal(_wait_if_idle(win, applied, app, False), 0)
    assert_equal(len(win.waits), 0)


def test_a_quitting_loop_does_not_wait() raises -> None:
    var win = CountingWindow()
    var app = _on_demand()
    var applied = _AppliedWindow(app)
    app.window.close()
    assert_equal(_wait_if_idle(win, applied, app, False), 0)
    assert_equal(len(win.waits), 0)


def _view(pixel_w: Int, scale: Float64) -> Viewport:
    var view = Viewport()
    view.pixel_w = pixel_w
    view.pixel_h = 100
    view.scale = scale
    return view


def test_an_image_fits_a_frame_mapped_the_same() raises -> None:
    var shown = _ShownFrame(_view(200, 1.0))
    assert_true(shown.fits(_view(200, 1.0)))


def test_an_image_does_not_fit_a_resized_or_rescaled_frame() raises -> None:
    var shown = _ShownFrame(_view(200, 1.0))
    assert_false(shown.fits(_view(300, 1.0)))
    assert_false(shown.fits(_view(200, 2.0)))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
