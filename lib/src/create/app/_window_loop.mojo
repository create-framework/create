"""What both windowed loops do once a frame is presented, whatever window
they present through. Separate from `_step.mojo`, which the headless loops
import and which must not pull in a window."""

from std.math import ceil
from std.time import perf_counter_ns, sleep

from create.app._platform import (
    NativeWindow,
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
from create.app.app import App
from ._reload import _CHECK_INTERVAL_MS, _reload
from create.app.cursor import Cursor
from create.app.window_mode import WindowMode
from create.drawing._viewport import Viewport


struct _AppliedWindow(Movable):
    """What the window was last told, so a dial is sent to it only when the
    program changes it, not every frame."""

    var title: String
    var resizable: Bool
    var cursor: Cursor
    var mouse_locked: Bool
    var text_input: Bool
    var clipboard_writes: Int
    var mode: WindowMode
    var size_requests: Int

    def __init__(out self, app: App):
        """Seeded from the dials as `run` set them, which the window was
        opened with."""
        self.title = app.window._title
        self.resizable = app.window._resizable
        # Seeded before `__init__` runs, from the default: the arrow a new
        # window shows.
        self.cursor = app.window._cursor
        # A new window leaves the pointer free.
        self.mouse_locked = False
        # A new window leaves text input off.
        self.text_input = False
        self.clipboard_writes = app.input._clipboard_writes
        self.mode = app.window._window_mode
        self.size_requests = app.window._size_requests


def _reset_window[W: NativeWindow](mut win: W) raises:
    """Make a window one run has used ready for another: as `_AppliedWindow`
    takes a new one to be, with nothing left of the first run's input or
    drawing. The title, resizability, and mode are the next run's to set."""
    win.show_cursor(True)
    win.set_system_cursor(SYSTEM_CURSOR_ARROW)
    win.lock_mouse(False)
    win.set_text_input(False)
    win.start_over()


struct _FramePacer(Movable):
    """When each frame may end under `max_frame_rate`. It keeps a deadline
    that steps on by exactly one frame's length, so the frames average the
    cap: the time spent before a frame's measured start, and a sleep that
    wakes late, are made up by a shorter sleep at the next frame."""

    var deadline: Int
    """When the last frame was let end, in the window's nanoseconds; 0
    before the first capped frame."""

    def __init__(out self):
        self.deadline = 0

    def wait(mut self, now: Int, max_frame_rate: Int) -> Int:
        """How many nanoseconds to sleep, at `now`, before the frame ends.
        The first capped frame ends at once and starts the count, and so
        does a frame more than a frame's length late, rather than the next
        frames rushing to catch up."""
        if max_frame_rate <= 0:
            self.deadline = 0
            return 0
        var period = 1_000_000_000 // max_frame_rate
        var next = self.deadline + period
        if self.deadline == 0 or now - next > period:
            self.deadline = now
            return 0
        self.deadline = next
        return max(next - now, 0)


struct _ShownFrame(Movable):
    """The mapping of the last frame the window showed, which a kept image
    was drawn for: when the next frame's differs, the image no longer fits
    and the frame has to be drawn (`app.time.is_redraw_needed()`)."""

    var view: Viewport

    def __init__(out self, view: Viewport):
        self.view = view

    def fits(self, view: Viewport) -> Bool:
        """Whether an image drawn for the shown frame fits a frame mapped by
        `view`: the same pixels, and the design in the same place on them."""
        var shown = self.view
        return (
            shown.pixel_w == view.pixel_w
            and shown.pixel_h == view.pixel_h
            and shown.scale == view.scale
            and shown.offset_x == view.offset_x
            and shown.offset_y == view.offset_y
            and shown.width == view.width
            and shown.height == view.height
        )


def _has_size(
    view: Viewport, window: Tuple[Int, Int], mode: WindowMode
) -> Bool:
    """Whether `view` was mapped from a size the window really has, so frame 1
    can be drawn. `window` is the window's own size, its `window_size()`.

    A window without an area leaves the view at 0 pixels, and a fullscreen one
    can report 1 by 1 before its real size. In any other mode that size is
    real: a design of 1 by 1 opens such a window. The window's own size is
    compared, since 1 by 1 is more pixels than that on a scaled display."""
    if view.pixel_w < 1 or view.pixel_h < 1:
        return False
    return mode != WindowMode.FULLSCREEN or window[0] > 1 or window[1] > 1


def _read_window_state[W: NativeWindow](win: W, mut app: App) raises:
    """Read into `app.window` what the system and the user did to the window:
    its focus, whether it is minimised, and its size. Called once the frame's
    events are in, which is when SDL has all three up to date."""
    app.window._focused = win.is_focused()
    app.window._minimized = win.is_minimized()
    var size = win.logical_size()
    # A minimised window has no size on some platforms: the last one stands.
    if size[0] >= 1 and size[1] >= 1:
        app.window._size = (Int(round(size[0])), Int(round(size[1])))


def _wait_if_idle[
    W: NativeWindow
](
    mut win: W, mut applied: _AppliedWindow, app: App, every_frame: Bool
) raises -> Int:
    """Wait for an event, or until the time a frame was asked for, if
    `app.time._wake_time` says to wait; return the nanoseconds waited, which
    the clock leaves out of scaled time. `every_frame` never waits: a
    recording runs, or the run is limited to a number of frames, which a
    wait for an event could hold up for ever.

    While a program can reload, the wait looks for newer code every
    `_CHECK_INTERVAL_MS`, and ends early when there is some. It keeps the
    title up to date with the build meanwhile, without running a frame."""
    var start = win.ticks()
    var timeout_ms = _idle_ms(win, app, every_frame)
    if timeout_ms == 0:
        return 0
    if not _reload()[].is_on():
        _ = win.wait_events(timeout_ms)
        return win.ticks() - start
    while not _reload()[].check():
        _apply_title(win, applied, app)
        var slice = _CHECK_INTERVAL_MS
        if timeout_ms >= 0:
            var waited_ms = (win.ticks() - start) // 1_000_000
            if waited_ms >= timeout_ms:
                break
            slice = min(slice, timeout_ms - waited_ms)
        if win.wait_events(slice):
            break
    return win.ticks() - start


def _idle_ms[
    W: NativeWindow
](win: W, app: App, every_frame: Bool) raises -> Int:
    """The milliseconds `_wait_if_idle` has to wait: 0 to run the next frame at
    once, and -1 to wait for an event, however long that takes."""
    var wake = app.time._wake_time(
        every_frame
        or app.window._closing
        or app.window._quitting
        or app.window._needs_remap()
    )
    if not wake:
        return 0
    if wake.value() == Float64.max:
        return -1
    var seconds = wake.value() - app.time._seconds_at(win.ticks())
    return max(Int(ceil(seconds * 1000)), 0)


def _apply_title[
    W: NativeWindow
](mut win: W, mut applied: _AppliedWindow, app: App) raises:
    """Send the window its title, if it changed: the program's, and while
    `create watch` runs it, how the build is going. `app.window.title()` is
    the program's alone."""
    ref reload = _reload()[]
    var title = app.window._title
    if reload.is_on():
        title += reload.title_mark(Int(perf_counter_ns()))
    if title != applied.title:
        win.set_title(title)
        applied.title = title


def _apply_window_dials[
    W: NativeWindow
](mut win: W, mut applied: _AppliedWindow, app: App) raises:
    """Send the window the title, resizability, cursor, pointer lock, text
    input, and clipboard the program set, if they changed. Called before
    presenting, so the change shows with the frame it was made in."""
    _apply_title(win, applied, app)
    if app.window._resizable != applied.resizable:
        win.set_resizable(app.window._resizable)
        applied.resizable = app.window._resizable
    # the program's cursor, or the one a `UI` asked for this frame
    var cursor = app._shown_cursor()
    if cursor != applied.cursor:
        if cursor == Cursor.HIDDEN:
            win.show_cursor(False)
        else:
            if applied.cursor == Cursor.HIDDEN:
                win.show_cursor(True)
            win.set_system_cursor(_system_cursor(cursor))
        applied.cursor = cursor
    if app.input._lock_mouse != applied.mouse_locked:
        win.lock_mouse(app.input._lock_mouse)
        applied.mouse_locked = app.input._lock_mouse
    # the program's setting, or a widget with focus asking this frame
    var text_input = app.input._takes_text_input()
    if text_input != applied.text_input:
        win.set_text_input(text_input)
        applied.text_input = text_input
    if app.input._clipboard_writes != applied.clipboard_writes:
        win.set_clipboard(app.input._clipboard)
        applied.clipboard_writes = app.input._clipboard_writes


def _system_cursor(cursor: Cursor) -> Int:
    """`cursor` as the window layer's system cursor id; an unnamed value
    falls back to the arrow. Not for `Cursor.HIDDEN`, which is no cursor."""
    if cursor == Cursor.CROSSHAIR:
        return SYSTEM_CURSOR_CROSSHAIR
    if cursor == Cursor.HAND:
        return SYSTEM_CURSOR_HAND
    if cursor == Cursor.TEXT:
        return SYSTEM_CURSOR_TEXT
    if cursor == Cursor.WAIT:
        return SYSTEM_CURSOR_WAIT
    if cursor == Cursor.PROGRESS:
        return SYSTEM_CURSOR_PROGRESS
    if cursor == Cursor.MOVE:
        return SYSTEM_CURSOR_MOVE
    if cursor == Cursor.NOT_ALLOWED:
        return SYSTEM_CURSOR_NOT_ALLOWED
    if cursor == Cursor.RESIZE_HORIZONTAL:
        return SYSTEM_CURSOR_RESIZE_HORIZONTAL
    if cursor == Cursor.RESIZE_VERTICAL:
        return SYSTEM_CURSOR_RESIZE_VERTICAL
    if cursor == Cursor.RESIZE_DIAGONAL_RISING:
        return SYSTEM_CURSOR_RESIZE_DIAGONAL_RISING
    if cursor == Cursor.RESIZE_DIAGONAL_FALLING:
        return SYSTEM_CURSOR_RESIZE_DIAGONAL_FALLING
    return SYSTEM_CURSOR_ARROW


def _apply_window_mode[
    W: NativeWindow
](mut win: W, mut applied: _AppliedWindow, app: App) raises -> Int:
    """Switch the window's mode if the program changed it, and wait for the
    window to take its new size; return the nanoseconds both took, which the
    loop hands the next frame's clock as waited, so the wait doesn't
    land in its `delta`. Called after presenting: the frame just shown was
    drawn for the old size, and the loop reads the new one at the top of
    the next."""
    var mode = app.window._window_mode
    if mode == applied.mode:
        return 0
    # Taken before `set_mode`, which can wait for the window's title bar.
    var start = win.ticks()
    win.set_mode(
        fullscreen=mode == WindowMode.FULLSCREEN,
        borderless=mode == WindowMode.BORDERLESS,
        maximized=mode == WindowMode.MAXIMIZED,
    )
    win.settle()
    applied.mode = mode
    return win.ticks() - start


def _apply_window_size[
    W: NativeWindow
](mut win: W, mut applied: _AppliedWindow, app: App) raises -> Int:
    """Resize the window if the program asked for a size with `set_size`, and
    wait for the window to take it; return the nanoseconds both took, as
    `_apply_window_mode` does, and called just after it. A fullscreen or
    maximized window can't be resized, so the request stands until the window
    has left that mode."""
    if (
        app.window._size_requests == applied.size_requests
        or win.is_size_fixed()
    ):
        return 0
    applied.size_requests = app.window._size_requests
    var start = win.ticks()
    win.set_size(app.window._asked_size[0], app.window._asked_size[1])
    win.settle()
    return win.ticks() - start


def _frame_rate_cap(
    max_frame_rate: Int, unpaced: Bool, refresh_rate: Int
) -> Int:
    """The rate `_FramePacer` holds a frame to, 0 for none. A presented
    frame waits for the display itself, so only `max_frame_rate` caps it. An
    `unpaced` one doesn't, and is held to the display's `refresh_rate` too:
    a frame that kept the last image, which presents nothing, so a stream of
    events, such as a fast mouse's, would run a frame for each; and one the
    window didn't take, such as while it is minimised."""
    if not unpaced or (max_frame_rate > 0 and max_frame_rate <= refresh_rate):
        return max_frame_rate
    return refresh_rate


def _finish_frame[
    W: NativeWindow
](mut win: W, app: App, mut pacer: _FramePacer, unpaced: Bool) raises:
    """Hand this frame's `app.input.rumble` calls to the pads, then sleep
    until the frame's deadline under `_frame_rate_cap`, if it has one.
    `unpaced` when the frame didn't wait for the display: it kept the last
    image rather than presenting, or the window didn't take it."""
    for rumble in app.input._rumbles:
        win.rumble_gamepad(
            rumble.id,
            rumble.low_frequency,
            rumble.high_frequency,
            rumble.seconds,
        )
    var refresh_rate = win.refresh_rate() if unpaced else 0
    var nanoseconds = pacer.wait(
        win.ticks(),
        _frame_rate_cap(app.time._max_frame_rate, unpaced, refresh_rate),
    )
    if nanoseconds > 0:
        sleep(Float64(nanoseconds) / 1e9)
