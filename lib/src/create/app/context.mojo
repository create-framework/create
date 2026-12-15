from create.math import OptionalNumber
from create._stop import _stop
from std.reflection import SourceLocation, call_location
from create.drawing.autoscale import Autoscale
from create.drawing.canvas import Canvas, _PersistentCanvasState

from create.time._run_clock import _set_run_clock
from create.time.time import Time
from .window_mode import WindowMode
from .cursor import Cursor
from create.input.input import Input
from create.input.action import Action


struct Context(Copyable, Movable):
    """The run's state: everything that outlives a frame.

    Before each `update`, the loop ticks `time` and folds the frame's
    events into `input`. The program sets the window's settings with `set_`
    methods such as `context.set_autoscale(Autoscale.EXTEND)`. Read them
    with methods such as `context.autoscale()` or, for Boolean settings,
    `context.is_resizable()`.

    The dials are the run's, not the drawing's: the autoscale mode and design
    size the next frame's mapping is derived from, and the ones the run loop
    reads after a frame has been released, such as `quit`. The time
    settings and frame pacing are on `time`, and the input settings on
    `input`. Drawing settings that outlive a frame, such as the font, the
    letterbox colour and the autoclear, are on the `Canvas`.

    Handed alongside the `Canvas` to `Program.create`, at the start of
    frame 1, and to every `Program.update`, frame 1's included.

    **Read at frame construction.** The loop re-derives the viewport from
    `autoscale` and the design size at the top of each frame. So a dial turned
    part-way through `update` applies to the *next* frame: one frame cannot
    record under two mappings. Set them in `create` to have them hold from
    frame 2, or pass them to `run` to have them hold from frame 1.
    `quit` is the exception, and only because the loop reads it after the
    frame body returns. A dial read back after such a change
    reports the new value, not the one the frame in hand was built with.
    """

    var time: Time
    """The run's time: the frame clock, which the run loop ticks before each
    `update`, its scale and pause, the frame count and rate, and the frame
    pacing. Read `delta` and `elapsed` here, and set the time's settings
    through it, such as `context.time.pause()`."""
    var input: Input
    """The run's input: the keyboard, the mouse, every player's gamepad and
    actions, and the input settings, such as `context.input.lock_mouse()`.
    The run loop folds each frame's events into it before `update`."""
    var _mode_before_fullscreen: WindowMode
    """The window mode before the last switch to `FULLSCREEN`, however it
    was made, which `Action.FULLSCREEN` returns to."""
    var _autoscale: Autoscale
    var _title: String
    var _resizable: Bool
    var _cursor: Cursor
    var _cursor_request: Cursor
    """The cursor a `UI` asked for over its widgets, for the frame
    `_cursor_request_frame` only; see `_shown_cursor`."""
    var _cursor_request_frame: Int
    var _window_mode: WindowMode
    var _design_w: Int
    var _design_h: Int
    var _pixel_density: Float64
    """The density the program asked for, `Float64.MAX` for the display's:
    read back and drawn at no higher than the display's."""
    var _display_density: Float64
    """The window's pixels per logical pixel, measured by the windowed loops
    at the top of each frame; 1 headless."""
    var _quit: Bool
    # Whether the window was exposed this frame: uncovered, or its contents
    # otherwise lost, so the last frame has to be shown again.
    var _exposed: Bool

    def __init__(out self):
        self.time = Time()
        self.input = Input()
        self._mode_before_fullscreen = WindowMode.WINDOWED
        self._autoscale = Autoscale.FIT
        self._title = ""
        self._resizable = True
        self._cursor = Cursor.ARROW
        self._cursor_request = Cursor.ARROW
        self._cursor_request_frame = -1
        self._window_mode = WindowMode.WINDOWED
        self._design_w = 0
        self._design_h = 0
        self._pixel_density = Float64.MAX
        self._display_density = 1.0
        self._quit = False
        self._exposed = False
        # A new run starts the playheads' clock at zero.
        self._publish_clock()

    def design_size(self) -> Tuple[Int, Int]:
        """The width and height the program is authored in: the size passed
        to `run` unless set."""
        return (self._design_w, self._design_h)

    @always_inline
    def set_design_size(mut self, width: Int, height: Int):
        """Author this program in a fixed world size, scaled to any window.

        Overrides the size passed to `run`, so a program can pin its own
        coordinate space no matter how it is launched, including fullscreen,
        where the window size is the display's rather than the caller's.

        Takes effect on the next frame. The frame being rendered keeps the
        mapping it was built with. `run`'s `width` and `height` are the
        size frame 1 is drawn at.

        A `width` or `height` that isn't more than 0 stops the program.
        """
        _check_size("Context.set_design_size", width, height, call_location())
        self._design_w = width
        self._design_h = height

    def autoscale(self) -> Autoscale:
        """How the design size maps onto the window. `FIT` unless set."""
        return self._autoscale

    def set_autoscale(mut self, mode: Autoscale):
        """Choose how the design size maps onto the window: see
        `Autoscale`."""
        self._autoscale = mode

    def pixel_density(self) -> Float64:
        """The density asked for with `set_pixel_density`, capped at the
        display's: the display's density unless set lower. The frame's size
        is rounded to whole pixels, so its own density can differ slightly;
        a headless run draws at 1 whatever this reads."""
        return min(self._pixel_density, self._display_density)

    @always_inline
    def set_pixel_density(mut self, density: OptionalNumber):
        """Draw the frame at `density` pixels to each of the window's logical
        pixels, and stretch it over the window; `None` draws at the
        display's density again.

        Every frame is drawn at the display's density unless this lowers it,
        so it is sharp on a display the system scales above 100%. A lower
        density draws fewer pixels, which is faster on the CPU backend, at
        the cost of sharpness: `set_pixel_density(1)` on a display at 200%
        draws a quarter of the pixels. A density above the display's is
        drawn at the display's, and read back as it. `None` follows the
        display, as the default does, so a window moved to a denser display
        draws at its density. Applies from the next frame, which starts
        cleared, as after a resize. A density that isn't more than 0 stops
        the program.
        """
        if not density:
            self._pixel_density = Float64.MAX
            return
        if not density.value() > 0.0:  # NaN included
            _stop(
                "Context.set_pixel_density",
                String("density must be more than 0, got ", density.value()),
                call_location(),
            )
        self._pixel_density = density.value()

    def display_density(self) -> Float64:
        """How many of the display's pixels there are to each of the
        window's logical pixels: 2.0 on a display the system scales to
        200%, 1.25 at 125%, and 1.0 unscaled or headless."""
        return self._display_density

    def _measure_display(mut self, window_width: Int, drawable_width: Int):
        """Record the display's density from the window's logical width and
        its width in pixels, at the top of a frame."""
        if window_width > 0 and drawable_width > 0:
            self._display_density = Float64(drawable_width) / Float64(
                window_width
            )

    def _frame_size(self, drawable: Tuple[Int, Int]) -> Tuple[Int, Int]:
        """The size in pixels to draw the frame at, for a window whose
        drawable is `drawable`: the drawable at the display's density, and
        scaled down by the density below it, at least 1 pixel."""
        var density = self.pixel_density()
        if density >= self._display_density:
            return (max(drawable[0], 1), max(drawable[1], 1))
        var ratio = density / self._display_density
        return (
            max(Int(round(Float64(drawable[0]) * ratio)), 1),
            max(Int(round(Float64(drawable[1]) * ratio)), 1),
        )

    def title(self) -> String:
        """The window's title: `run`'s `title` unless set."""
        return self._title

    def set_title(mut self, title: String):
        """Retitle the window: a score, a level name, an unsaved mark.

        Shows with the frame it is set in: the loop applies it before
        presenting, and only when it changed, so setting it every frame
        costs nothing. A headless run has no window and ignores it.
        """
        self._title = title

    def is_resizable(self) -> Bool:
        """Whether the user can resize the window: `run`'s `resizable`
        unless set."""
        return self._resizable

    def set_resizable(mut self, enabled: Bool):
        """Let the user drag the window's edges to resize it, or stop them.

        Applied with the frame it is set in, like `title`. A headless run
        ignores it. For a fixed choice, `enable_resizing()` and
        `disable_resizing()` read better.
        """
        self._resizable = enabled

    def enable_resizing(mut self):
        """Let the user drag the window's edges to resize it, as they can by
        default. Applied with the frame it is set in, like `title`."""
        self.set_resizable(True)

    def disable_resizing(mut self):
        """Stop the user from resizing the window by dragging its edges.
        Applied with the frame it is set in, like `title`. A headless run
        ignores it."""
        self.set_resizable(False)

    def cursor(self) -> Cursor:
        """The mouse cursor over the window: `ARROW` unless set."""
        return self._cursor

    def set_cursor(mut self, cursor: Cursor):
        """Change the mouse cursor over the window (`Cursor.CROSSHAIR` for
        aiming, `HAND` over something clickable), or hide it with
        `Cursor.HIDDEN`, like Processing's `cursor()` and `noCursor()`.

        Shows with the frame it is set in, like `title`, and only when it
        changed, so setting it every frame from a hover test costs nothing.
        A `UI` shows the hand or the I-beam over its widgets in its place,
        frame by frame, unless it is `HIDDEN` or the mouse is locked; this
        still reads back the program's own.
        Set it in `create` to have it from the first frame. A headless run
        ignores it, and so does a video driver without cursors.
        """
        self._cursor = cursor

    def _request_cursor(mut self, cursor: Cursor):
        """Ask for `cursor` for this frame only, over the program's own: a
        `UI` asks for the hand or the I-beam over the widget under the
        pointer. It lapses when the frame ends, so the program's cursor
        comes back by itself, and `cursor()` keeps reading the program's."""
        self._cursor_request = cursor
        self._cursor_request_frame = self.time._frame_count

    def _shown_cursor(self) -> Cursor:
        """The cursor the window shows this frame: what a `UI` asked for this
        frame, unless the program hid the cursor or locked the mouse, and
        otherwise the program's own."""
        if (
            self._cursor_request_frame == self.time._frame_count
            and self._cursor != Cursor.HIDDEN
            and not self.input._lock_mouse
        ):
            return self._cursor_request
        return self._cursor

    def window_mode(self) -> WindowMode:
        """How the window presents itself: `run`'s `mode` unless set."""
        return self._window_mode

    def set_window_mode(mut self, mode: WindowMode):
        """Switch between windowed, fullscreen, borderless and maximized.

        Applies from the next frame, like `autoscale`: the frame being drawn
        was laid out for the window as it is, so the loop switches after
        presenting it and waits a short time for the window to take its new
        size, so the next frame is usually drawn at that size. A slow window
        manager can take a frame or two longer ("The window's size" in
        docs/guide/basics/programs.md). A window manager may refuse to
        maximize; a headless run ignores it.
        """
        if (
            mode == WindowMode.FULLSCREEN
            and self._window_mode != WindowMode.FULLSCREEN
        ):
            self._mode_before_fullscreen = self._window_mode
        self._window_mode = mode

    def _set_viewport(
        self,
        mut state: _PersistentCanvasState,
        pixel_w: Int,
        pixel_h: Int,
        logical: Optional[Tuple[Int, Int]] = None,
    ):
        """Remap `state` onto a framebuffer of this size under the design
        size and autoscale dials, at the top of a frame.

        `logical` is the window's logical size, which the framebuffer is
        stretched over: the windowed loops pass it, so `Autoscale.OFF`
        measures in logical pixels whatever density the frame is drawn at,
        and headless runs, which draw at 1, leave it out."""
        state._set_viewport(
            self._autoscale,
            Float64(self._design_w),
            Float64(self._design_h),
            pixel_w,
            pixel_h,
            logical,
        )

    def _new_canvas(self, var state: _PersistentCanvasState) -> Canvas:
        """Build this frame's `Canvas` from the carried-over state."""
        return Canvas(_state=state^)

    def _new_input_frame(mut self):
        """Clear every device's edges, keeping what is held, and the window's
        exposure, before a frame's events are folded in."""
        self._exposed = False
        self.input._new_frame()

    def _advance_frame(mut self, now: Int, waited: Int = 0):
        """Count the frame and tick the clock, before each `update` but
        frame 1's, and drop last frame's input requests. `waited` is the
        nanoseconds since the last frame that the loop spent waiting for
        something to happen, which scaled time leaves out."""
        self.input._start_frame()
        self.time._advance(now, waited)
        self._publish_clock()

    def _publish_clock(self):
        """Hand the clock to the playheads, which read it rather than being
        ticked."""
        _set_run_clock(self.time.elapsed, self.time.real_elapsed)

    def _count_frame(mut self):
        """Count a frame without ticking the clock: on its own, frame 1's,
        which runs before the clock has started.

        Also drops last frame's input requests, such as its rumbles, and its
        requests for a frame, which the loop read before waiting.
        """
        self.input._start_frame()
        self.time._count_frame()

    def quit(mut self):
        """Ask the run loop to stop after the current frame.

        Unwinds normally, so the window tears down cleanly and program
        destructors run, unlike `std.sys.exit`, which aborts the process.
        """
        self._quit = True

    def _apply_builtin_actions(mut self):
        """Act on the built-in actions pressed this frame, after `update`
        returns: `Action.FULLSCREEN` switches the window mode, `Action.QUIT`
        quits, from any player's map. Neither acts while text is being
        typed, into the program's own text input or a widget's, or in a
        frame a widget acted on a key (`_use_keys`), so Escape leaving a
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
            if self._window_mode == WindowMode.FULLSCREEN:
                mode = self._mode_before_fullscreen
            self.set_window_mode(mode)
        if quit:
            self.quit()


@always_inline
def _check_size(
    subject: StaticString, width: Int, height: Int, at: SourceLocation
):
    """Stop the program unless `width` and `height` are a design size: both
    more than 0."""
    if width <= 0 or height <= 0:
        _stop(
            subject,
            String(
                "width and height must be more than 0, got width=",
                width,
                ", height=",
                height,
            ),
            at,
        )
