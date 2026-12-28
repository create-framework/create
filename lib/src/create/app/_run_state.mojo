"""Internal: what the run loops do to the run's state as a whole.

The state is process-wide, in three parts, each beside the public type that
reads it: `_time()`, `_input()`, and `_window()`. A program reaches it
through `Time`, `Input`, and `Window.main()`, so nothing has to be passed to it.
"""

from create._running import _running
from create.drawing.canvas import Canvas, _PersistentCanvasState
from create.input._input_state import _InputState, _input
from create.input.action import Action
from create.time._time_state import _TimeState, _time
from .cursor import Cursor
from .window import Window, _window
from .window_mode import WindowMode


struct _RunScope(Movable):
    """One run's hold on the state: a new run starts from the defaults, and
    what was there before comes back when the scope is dropped. So a second
    run in a process starts afresh, and `run_headless` called by a program
    that is running leaves that program's clock and settings alone. While a
    scope lives, a program counts as running (`_running`), which `Window.main()`
    and the calls that change the time or the input check.

    A loop keeps it alive to its end by hand, `_ = scope^`: Mojo drops a
    value after its last use."""

    var _time: _TimeState
    var _input: _InputState
    var _window: Window
    var _was_running: Bool

    def __init__(out self):
        self._time = _TimeState()
        self._input = _InputState()
        self._window = Window(_title="")
        self._was_running = _running()[]
        _running()[] = True
        swap(self._time, _time()[])
        swap(self._input, _input()[])
        swap(self._window, _window()[])

    def __deinit__(deinit self):
        swap(self._time, _time()[])
        swap(self._input, _input()[])
        swap(self._window, _window()[])
        _running()[] = self._was_running


def _reset_run():
    """Put the state back to its defaults, as at the start of a run: how a
    test starts, since the state outlives it. A program counts as running from
    here on, so the test can change the settings."""
    _time()[] = _TimeState()
    _input()[] = _InputState()
    _window()[] = Window(_title="")
    _running()[] = True


def _shown_cursor() -> Cursor:
    """The cursor the window shows this frame: what a `UI` asked for this
    frame, unless the program hid the cursor or locked the mouse, and
    otherwise the program's own."""
    ref window = _window()[]
    if (
        window._cursor_requested
        and window._cursor != Cursor.HIDDEN
        and not _input()[]._lock_mouse
    ):
        return window._cursor_request
    return window._cursor


def _new_canvas(var state: _PersistentCanvasState) -> Canvas:
    """Build this frame's `Canvas` from the carried-over state, with the
    window's letterbox colour for its screenshots."""
    state.letterbox_color = _window()[].letterbox_color()
    return Canvas(_state=state^)


def _new_input_frame():
    """Clear every device's edges, keeping what is held, and the window's
    exposure, before a frame's events are folded in."""
    _window()[]._exposed = False
    _input()[]._new_frame()


def _advance_frame(now: Int, waited: Int = 0):
    """Count the frame and tick the clock, before each `update` but
    frame 1's, and drop last frame's requests. `waited` is the
    nanoseconds since the last frame that the loop spent waiting for
    something to happen, which scaled time leaves out."""
    _input()[]._start_frame()
    _window()[]._start_frame()
    _time()[]._advance(now, waited)


def _count_frame():
    """Count a frame without ticking the clock: on its own, frame 1's,
    which runs before the clock has started.

    Also drops last frame's requests, such as its rumbles and its cursor
    request, and its requests for a frame, which the loop read before
    waiting.
    """
    _input()[]._start_frame()
    _window()[]._start_frame()
    _time()[]._count_frame()


def _apply_builtin_actions():
    """Act on the built-in actions pressed this frame, after `update`
    returns: `Action.FULLSCREEN` switches the window mode, `Action.QUIT`
    closes the window, from any player's map. Neither acts while text is
    being typed, into the program's own text input or a widget's, or in
    a frame a widget acted on a key (`_use_keys`), so Escape leaving a
    text field doesn't also quit."""
    ref input = _input()[]
    if input._takes_text_input() or input._keys_used:
        return
    var fullscreen = False
    var quit = False
    for ref actions in input._actions:
        fullscreen = fullscreen or actions._started(Action.FULLSCREEN)
        quit = quit or actions._started(Action.QUIT)
    if fullscreen:
        var mode = WindowMode.FULLSCREEN
        if _window()[].mode() == WindowMode.FULLSCREEN:
            mode = _window()[]._mode_before_fullscreen
        _window()[].set_mode(mode)
    if quit:
        _window()[].close()
