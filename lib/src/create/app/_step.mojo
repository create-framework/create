from std.sys import stderr

from create.drawing._surface import MemorySurface
from create.drawing.canvas import Canvas, _PersistentCanvasState
from ._driver import _Driver
from create.time._time_state import _time
from create.input._input_state import _input
from create.app.window import _window
from create.time.time import Time
from ._run_state import _count_frame, _apply_builtin_actions


def first_step(
    mut driver: _Driver,
    mut state: _PersistentCanvasState,
) raises:
    """Build the program with `__init__`, then run frame 1's `update` on the
    same canvas, and hand the frame's recorded state back through `state`.

    Frame 1 is a frame like any other, with `__init__` run at its start: what
    `__init__` draws lands under what `update` draws, and the caller presents
    the two together, once. The style `__init__` leaves is kept as the one
    every frame starts from, and its transforms are reset before `update`,
    which starts from that style and no transform as in every later frame.
    The clock is not ticked: frame 1 runs at time
    zero, with a `delta` of 0, and the loop starts the clock once this frame
    is presented, so a slow `__init__` (loading fonts, decoding audio) does not
    land in the next frame's delta.
    """
    _count_frame()
    # The clock a recording is timed by: a canvas never reads `Time`. Real
    # time, so a GIF plays at the speed the frames were shown.
    state._backend[].captures.clock = Time.real_elapsed()
    var canvas = Canvas(_state=state^)
    try:
        driver.build(canvas)
        # `update` starts from the style `__init__` left, as every later
        # frame does, and from no transform.
        canvas._keep_style_and_reset_transform()
        var drew = _frame(driver, canvas)
        state = canvas^._release()
        state.drew = drew
    except e:
        # `state` was moved into the canvas; a raising `__init__` or `update`
        # must still hand it back, as the caller's `state` outlives this call.
        state = canvas^._release()
        raise e^


def step(
    mut program: _Driver,
    var state: _PersistentCanvasState,
) raises -> _PersistentCanvasState:
    """Advance `program` by one frame and hand its recorded state back.

    The windowed and headless loops differ in how they get a frame started
    (one pumps SDL events and reads a clock, the other counts), but from here
    on they must not differ at all, so this and `_frame`, which `first_step`
    shares, are the one copy of what a frame *is*. They live in their own
    module rather than in `run.mojo` because the headless path must not pull
    in the window.

    `state` travels in and out because a `Canvas` is a per-frame view: it is
    built for this frame and dropped before the frame is presented.

    **The caller presents.** A frame ends with the recording complete and the
    state handed back; `state._backend[].present(surface, scale)` is the caller's
    call, not this one's. That keeps the frame body target-agnostic (a GPU
    backend has no `Surface` to name), and it is why `step` grows no second
    target parameter. The
    windowed and headless loops both present through a `Surface` they alone
    know how to build; in the windowed case that is only valid after events
    have been pumped.
    """
    state._backend[].captures.clock = Time.real_elapsed()
    var canvas = Canvas(_state=state^)
    var drew = _frame(program, canvas)
    var released = canvas^._release()
    released.drew = drew
    return released^


def _frame(mut program: _Driver, mut canvas: Canvas) raises -> Bool:
    """A frame's body, on a canvas already built: read the actions, call
    `update`, act on the built-in actions, record the letterbox, and write the
    screenshots asked for. Return whether `update` drew anything, which `FrameMode.ON_DEMAND` reads.
    """
    _input()[]._read_actions()
    var bars = _window()[].letterbox_color()
    program.update(canvas)
    _apply_builtin_actions()
    # Read before the letterbox, which the loop records, not the program. A
    # new letterbox colour is a change the frame has to show, as a draw is.
    var drew = canvas._drew() or _window()[].letterbox_color() != bars
    if (
        canvas._state.still
        and _time()[]._frame_count > 1
        and not _time()[]._still
    ):
        # A reload took the program's `update` away: there is no picture to
        # show, and the loop starts the program again.
        return False
    if canvas._state.still:
        drew = _still_frame(canvas)
    # Recorded last, so it doubles as the clip for anything rendered out of
    # bounds: the replay honours the buffer's order.
    canvas._render_letterbox(_window()[].letterbox_color())
    _save_screenshots(canvas, drew)
    return drew


def _save_screenshots(mut canvas: Canvas, drew: Bool) raises:
    """Write the screenshots asked for this frame, now that it is complete. A
    file that can't be written is noted on the window, for the next
    `save_screenshot` to raise."""
    if not _window()[]._screenshots:
        return
    var paths = List[String]()
    swap(paths, _window()[]._screenshots)
    var shown = _shown_image(canvas, drew)
    for path in paths:
        try:
            shown.save(path, subject="Window.save_screenshot")
        except e:
            if not _window()[]._screenshot_failure:
                _window()[]._screenshot_failure = String(e)


def _shown_image(mut canvas: Canvas, drew: Bool) raises -> MemorySurface:
    """What the window shows once this frame is presented, bars included: the
    frame's commands replayed, or, where the loop keeps the last image
    because the frame drew nothing, that image."""
    ref backend = canvas._state._backend[]
    if _time()[]._keeps_last_image(drew, Bool(backend.captures.recording)):
        var last = backend._window_frame()
        if last:
            return last.take()
    return backend.capture_window(
        canvas._view.pixel_w, canvas._view.pixel_h, canvas._view.scale
    )


def finish_captures(mut state: _PersistentCanvasState) raises:
    """End a run's captures: give a recording still running its last frame and
    its trailer, so the file is complete, then raise what failed to write
    while the run went on, and that no call reported since, rather than lose
    it."""
    state._backend[].captures.finish_recording()
    state._backend[].captures.raise_failure()
    _window()[]._raise_screenshot_failure()


def _still_frame(mut canvas: Canvas) -> Bool:
    """The frame of a program without an `update`; return whether it changed
    the picture, for `_frame` to report.

    Frame 1 keeps what `__init__` drew, with a warning if that is nothing,
    and makes the loop wait for events. A later frame records the
    picture again when it is to be presented, such as after the window is
    resized, and is otherwise dropped, leaving the last image up.
    """
    ref backend = canvas._state._backend[]
    if not backend.picture:
        if canvas._is_empty() and not _window()[]._closing:
            print(_NOTHING_DRAWN, file=stderr)
        canvas._keep_picture()
        _time()[]._still = True
        # A design size, autoscale, or density `__init__` set applies from
        # frame 2, which would otherwise wait for an event.
        Time.request_frame()
        return True
    if not _time()[]._keeps_last_image(False, Bool(backend.captures.recording)):
        canvas._record_picture()
    return False


comptime _NOTHING_DRAWN = (
    "create: warning: the program has no update, and its __init__ draws"
    " nothing, so it shows an empty window. If it has an update, declare it as"
    " `def update(mut self, mut canvas: Canvas) raises:`"
)
"""What a program that shows nothing prints: the likely sign of an `update`
misspelt or declared with other parameters, which the default hides."""
