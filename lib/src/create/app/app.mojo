from create.drawing.canvas import Canvas, _PersistentCanvasState

from create.time._run_clock import _set_run_clock
from create.time.time import Time
from .window import Window
from .window_mode import WindowMode
from .cursor import Cursor
from create.input.input import Input
from create.input.action import Action


struct App(Copyable, Movable):
    """The run's state: everything that outlives a frame, in three groups.

    `window` holds the window's settings, such as the design size, the
    title, and the cursor, and `close()`, which ends the run. `time` holds
    the frame clock, which the loop ticks before each `update`, and the
    time's settings. `input` holds every device and action, which the loop
    folds the frame's events into before each `update`, and the input
    settings. So `app.window.set_title("Level 2")`,
    `app.time.pause()`, and `app.input.just_pressed(Key.SPACE)`.

    Handed alongside the `Canvas` to the program's `__init__`, at the
    start of frame 1, and to every `Program.update`, frame 1's included. The
    drawing's own settings that outlive a frame, such as the autoclear and
    the colour scheme, are on the `Canvas`.
    """

    var window: Window
    """The run's window: its settings, such as
    `app.window.set_autoscale(Autoscale.EXTEND)`, and `close()`."""
    var time: Time
    """The run's time: the frame clock, which the run loop ticks before each
    `update`, its scale and pause, the frame count and rate, and the frame
    pacing. Read `delta()` and `elapsed()` here, and set the time's settings
    through it, such as `app.time.pause()`."""
    var input: Input
    """The run's input: the keyboard, the mouse, every player's gamepad and
    actions, and the input settings, such as `app.input.lock_mouse()`.
    The run loop folds each frame's events into it before `update`."""

    def __init__(out self):
        self.window = Window()
        self.time = Time()
        self.input = Input()
        # A new run starts the playheads' clock at zero.
        self._publish_clock()

    def _shown_cursor(self) -> Cursor:
        """The cursor the window shows this frame: what a `UI` asked for this
        frame, unless the program hid the cursor or locked the mouse, and
        otherwise the program's own."""
        if (
            self.window._cursor_requested
            and self.window._cursor != Cursor.HIDDEN
            and not self.input._lock_mouse
        ):
            return self.window._cursor_request
        return self.window._cursor

    def _new_canvas(self, var state: _PersistentCanvasState) -> Canvas:
        """Build this frame's `Canvas` from the carried-over state, with the
        window's letterbox colour for its screenshots."""
        state.letterbox_color = self.window.letterbox_color()
        return Canvas(_state=state^)

    def _new_input_frame(mut self):
        """Clear every device's edges, keeping what is held, and the window's
        exposure, before a frame's events are folded in."""
        self.window._exposed = False
        self.input._new_frame()

    def _advance_frame(mut self, now: Int, waited: Int = 0):
        """Count the frame and tick the clock, before each `update` but
        frame 1's, and drop last frame's requests. `waited` is the
        nanoseconds since the last frame that the loop spent waiting for
        something to happen, which scaled time leaves out."""
        self.input._start_frame()
        self.window._start_frame()
        self.time._advance(now, waited)
        self._publish_clock()

    def _publish_clock(self):
        """Hand the clock to the playheads, which read it rather than being
        ticked."""
        _set_run_clock(self.time.elapsed(), self.time.real_elapsed())

    def _count_frame(mut self):
        """Count a frame without ticking the clock: on its own, frame 1's,
        which runs before the clock has started.

        Also drops last frame's requests, such as its rumbles and its cursor
        request, and its requests for a frame, which the loop read before
        waiting.
        """
        self.input._start_frame()
        self.window._start_frame()
        self.time._count_frame()

    def _apply_builtin_actions(mut self):
        """Act on the built-in actions pressed this frame, after `update`
        returns: `Action.FULLSCREEN` switches the window mode, `Action.QUIT`
        closes the window, from any player's map. Neither acts while text is
        being typed, into the program's own text input or a widget's, or in
        a frame a widget acted on a key (`_use_keys`), so Escape leaving a
        text field doesn't also quit."""
        if self.input._takes_text_input() or self.input._keys_used:
            return
        var fullscreen = False
        var quit = False
        for ref actions in self.input._actions:
            fullscreen = fullscreen or actions._started(Action.FULLSCREEN)
            quit = quit or actions._started(Action.QUIT)
        if fullscreen:
            var mode = WindowMode.FULLSCREEN
            if self.window._window_mode == WindowMode.FULLSCREEN:
                mode = self.window._mode_before_fullscreen
            self.window.set_mode(mode)
        if quit:
            self.window.close()
