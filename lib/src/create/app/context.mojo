from create.math import Number, OptionalNumber
from create._stop import _stop
from std.reflection import SourceLocation, call_location
from create.drawing.autoscale import Autoscale
from create.drawing.canvas import Canvas, _PersistentCanvasState

from create.time._run_clock import _set_run_clock
from create.time.time import Time
from .window_mode import WindowMode
from .frame_mode import FrameMode
from .cursor import Cursor
from create.input.keyboard import Keyboard
from create.input.mouse import Mouse
from create.input.gamepad import Gamepad, _Gamepads
from create.input.action_map import ActionMap
from create.input.action import Action


comptime _FRAME_RATE_SAMPLE_SECONDS = 0.5


@fieldwise_init
struct _Rumble(ImplicitlyCopyable, Movable):
    """One `rumble` call, addressed to the pad by SDL's id rather than its
    slot, so the slot it named when called is the one that rumbles."""

    var id: Int
    var low_frequency: Float64
    var high_frequency: Float64
    var seconds: Float64


struct Context(Copyable, Movable):
    """The run's state: everything that outlives a frame.

    Before each `update`, the loop fills in `time`, `keyboard`, `mouse`
    and the gamepads, and reads every player's actions from them. The
    program sets the run's settings with `set_`
    methods such as `context.set_autoscale(Autoscale.EXTEND)`. Read them
    with methods such as `context.autoscale()` or, for Boolean settings,
    `context.is_resizable()`.

    The dials are the run's, not the drawing's: the autoscale mode and design
    size the next frame's mapping is derived from, the time scale and pause
    the next frame's clock tick reads, and the ones the run loop
    reads after a frame has been released, `max_frame_rate`, `quit` and
    `rumble`. Drawing settings that outlive a frame, such as the font, the
    letterbox colour and the autoclear, are on the `Canvas`.

    Handed alongside the `Canvas` to `Program.create`, which draws frame 1,
    and to every `Program.update` after it.

    **Read at frame construction.** The loop re-derives the viewport from
    `autoscale` and the design size at the top of each frame. So a dial turned
    part-way through `update` applies to the *next* frame: one frame cannot
    record under two mappings. Set them in `create` to have them hold from
    frame two, or pass them to `run` to have them hold from frame one.
    `max_frame_rate`, `quit` and `rumble` are the exception, and only because
    the loop reads them after the frame body returns. A dial read back after such a change
    reports the new value, not the one the frame in hand was built with.
    """

    var time: Time
    """The frame clock. The run loop ticks it before each `update`; read
    `delta` and `elapsed` here, and don't write it: the loop derives the
    next delta from it."""
    var keyboard: Keyboard
    """The keyboard: keys and typed text. The run loop folds each frame's
    events into it before `update`, so it is settled for the whole frame.
    Read it, don't write it: the loop carries it into the next frame."""
    var mouse: Mouse
    """The mouse: position, buttons and wheel, in screen space. Settled
    before `update` and carried between frames, like `keyboard`."""
    var _gamepads: _Gamepads
    var _actions: List[ActionMap]
    """Each player's actions, by player; grown by `actions`."""
    var _mode_before_fullscreen: WindowMode
    """The window mode before the last switch to `FULLSCREEN`, however it
    was made, which `Action.FULLSCREEN` returns to."""
    var _keys_used_frame: Int
    """The frame a widget last acted on a key, such as Escape leaving a
    text field, so the built-in actions leave that key alone."""
    var _autoscale: Autoscale
    var _title: String
    var _resizable: Bool
    var _cursor: Cursor
    var _cursor_request: Cursor
    """The cursor a `UI` asked for over its widgets, for the frame
    `_cursor_request_frame` only; see `_shown_cursor`."""
    var _cursor_request_frame: Int
    var _lock_mouse: Bool
    var _text_input: Bool
    var _text_input_request_frame: Int
    """The frame a widget with focus last asked for text input in; see
    `_takes_text_input`."""
    var _clipboard: String
    # Counts `clipboard(text)` calls, so the windowed loops send each one
    # once, without the dial-sending code needing to write to the context.
    var _clipboard_writes: Int
    var _window_mode: WindowMode
    var _design_w: Int
    var _design_h: Int
    var _pixel_density: Float64
    """The density the program asked for, `Float64.MAX` for the display's:
    read back and drawn at no higher than the display's."""
    var _display_density: Float64
    """The window's pixels per logical pixel, measured by the windowed loops
    at the top of each frame; 1 headless."""
    var _frame_count: Int
    var _frame_rate: Float64
    var _frame_rate_sample_frames: Int
    var _frame_rate_sample_seconds: Float64
    var _max_frame_rate: Int
    var _time_scale: Float64
    var _time_paused: Bool
    var _quit: Bool
    # This frame's `rumble` calls, sent by the windowed loops after `update`
    # and dropped at the next frame's start either way.
    var _rumbles: List[_Rumble]
    # How many claimant numbers have been handed out: each reader that
    # shares the devices, such as a `UI`, takes one.
    var _claimants: Int
    # Whether the window was exposed this frame: uncovered, or its contents
    # otherwise lost, so the last frame has to be shown again.
    var _exposed: Bool
    var _frame_mode: FrameMode
    # This frame's requests for the next: `request_frame` and the earliest
    # `_request_frame_at`, cleared as each frame starts.
    var _frame_requested: Bool
    var _frame_wanted_at: Optional[Float64]
    # Whether the window's size or the design's mapping changed since the
    # last frame shown, which the loop sets before `update`.
    var _redraw_needed: Bool

    def __init__(out self):
        self.time = Time()
        self.keyboard = Keyboard()
        self.mouse = Mouse()
        self._gamepads = _Gamepads()
        self._actions = [ActionMap._for_player(0)]
        self._mode_before_fullscreen = WindowMode.WINDOWED
        self._keys_used_frame = -1
        self._autoscale = Autoscale.FIT
        self._title = ""
        self._resizable = True
        self._cursor = Cursor.ARROW
        self._cursor_request = Cursor.ARROW
        self._cursor_request_frame = -1
        self._lock_mouse = False
        self._text_input = False
        self._text_input_request_frame = -1
        self._clipboard = ""
        self._clipboard_writes = 0
        self._window_mode = WindowMode.WINDOWED
        self._design_w = 0
        self._design_h = 0
        self._pixel_density = Float64.MAX
        self._display_density = 1.0
        self._frame_count = 0
        self._frame_rate = 0.0
        self._frame_rate_sample_frames = 0
        self._frame_rate_sample_seconds = 0.0
        self._max_frame_rate = 0
        self._time_scale = 1.0
        self._time_paused = False
        self._quit = False
        self._rumbles = []
        self._claimants = 0
        self._exposed = False
        self._frame_mode = FrameMode.CONTINUOUS
        self._frame_requested = False
        self._frame_wanted_at = None
        self._redraw_needed = False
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
        self._cursor_request_frame = self._frame_count

    def _shown_cursor(self) -> Cursor:
        """The cursor the window shows this frame: what a `UI` asked for this
        frame, unless the program hid the cursor or locked the mouse, and
        otherwise the program's own."""
        if (
            self._cursor_request_frame == self._frame_count
            and self._cursor != Cursor.HIDDEN
            and not self._lock_mouse
        ):
            return self._cursor_request
        return self._cursor

    def is_mouse_locked(self) -> Bool:
        """Whether the program has asked to lock the mouse pointer. Starts
        off and reads back as soon as `set_mouse_locked` returns. The loop
        applies the request to the window with the frame it was made in."""
        return self._lock_mouse

    def set_mouse_locked(mut self, enabled: Bool):
        """Lock the pointer to the window, for a first-person camera or an
        endless drag: it is hidden and held in place, and the mouse reports
        only `context.mouse.movement`, which keeps counting where a free
        pointer would stop at the screen's edge. `False` lets it go.

        Applied with the frame it is set in, like `title`. Unlock it for a
        pause menu, where the pointer is needed again. A headless run, and a
        video driver without a pointer, ignore it. For a fixed choice,
        `lock_mouse()` and `unlock_mouse()` read better.
        """
        self._lock_mouse = enabled

    def lock_mouse(mut self):
        """Lock the pointer to the window: it is hidden and held in place,
        and the mouse reports only `context.mouse.movement`. Applied with the
        frame it is set in, like `title`. See `set_mouse_locked`."""
        self.set_mouse_locked(True)

    def unlock_mouse(mut self):
        """Let the pointer go again, as it is by default: shown, and free to
        leave the window. Applied with the frame it is set in."""
        self.set_mouse_locked(False)

    def is_text_input_enabled(self) -> Bool:
        """Whether the window is asked to take typed text. Starts off."""
        return self._text_input

    def set_text_input_enabled(mut self, enabled: Bool):
        """Take typed text, or stop.

        Off by default. Switch it on to read `context.keyboard.text` in a
        windowed run. A `TextField` with focus takes typed text whatever
        this says, and leaves it as the program set it when focus moves
        away. While text input is on, the system may show an input
        method's composition window or an on-screen keyboard.

        Applied with the frame it is set in, like `title`. A headless run
        ignores it: there, text is whatever the program feeds in. For a fixed
        choice, `enable_text_input()` and `disable_text_input()` read better.
        """
        self._text_input = enabled

    def enable_text_input(mut self):
        """Take typed text, to read `context.keyboard.text` in a windowed
        run. Applied with the frame it is set in, like `title`. See
        `set_text_input_enabled`."""
        self.set_text_input_enabled(True)

    def disable_text_input(mut self):
        """Stop taking typed text, as by default. A `TextField` with focus
        still takes it. Applied with the frame it is set in."""
        self.set_text_input_enabled(False)

    def _request_text_input(mut self):
        """Take typed text for this frame only, over the program's own
        setting: a `TextField` with focus asks every frame. It lapses when
        the frame ends, so text input goes back to the program's setting by
        itself, and `is_text_input_enabled()` keeps reading the program's."""
        self._text_input_request_frame = self._frame_count

    def _takes_text_input(self) -> Bool:
        """Whether the window takes typed text this frame: the program
        switched it on, or a widget with focus asked for it."""
        return (
            self._text_input
            or self._text_input_request_frame == self._frame_count
        )

    def clipboard(self) -> String:
        """The system clipboard's text, empty when it holds none.

        Read as it changes, so this costs nothing and is the same all frame:
        another program's copy shows from the next frame. A headless run has
        a clipboard of its own, empty to start.
        """
        return self._clipboard

    def set_clipboard(mut self, text: String):
        """Put `text` on the system clipboard, for pasting anywhere.

        Reads back at once; the windowed loops hand it to the system with
        the frame it is set in, like `title`.
        """
        self._clipboard = text
        self._clipboard_writes += 1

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

    def frame_count(self) -> Int:
        """Frames rendered so far: 1 in `create`, which draws the first, and
        2 during the first `update`."""
        return self._frame_count

    def frame_mode(self) -> FrameMode:
        """When the loop runs a frame. `FrameMode.CONTINUOUS` unless set."""
        return self._frame_mode

    def set_frame_mode(mut self, mode: FrameMode):
        """Run a frame every frame (`FrameMode.CONTINUOUS`, the default), or
        only when something happens (`FrameMode.ON_DEMAND`).

        In `ON_DEMAND`, the loop waits once `update` returns, using no CPU or
        GPU, until there is an event (a key, the mouse, a gamepad, the
        window) or a frame was asked for with `request_frame()`. A frame
        whose `update` draws nothing keeps the last image on screen, unless
        `is_redraw_needed()`. The time spent waiting is left out of
        `context.time.delta` and `elapsed`, as a pause is, so no animation
        jumps ahead after a wait; `real_elapsed` counts it.

        A running recording runs every frame, whatever the mode, and so does
        a run limited to a number of frames (`RunSettings.frames`).
        `set_max_frame_rate` still caps the frames that run, and
        `run_headless` ignores the mode. Applies once the frame returns.
        """
        self._frame_mode = mode

    def request_frame(mut self):
        """Ask for another frame after this one, without waiting for an
        event: call it every frame while something moves, such as while a
        `Tween` plays. Works in `create` too. No effect in
        `FrameMode.CONTINUOUS`, which runs every frame anyway."""
        self._frame_requested = True

    def is_redraw_needed(self) -> Bool:
        """Whether this frame has to be drawn in full in
        `FrameMode.ON_DEMAND`: the window's size, the pixel density, the
        design size or the autoscale changed since the last frame shown, as
        a change of window mode usually does, so the last image no longer
        fits. A frame that draws nothing is then cleared rather than kept.
        Always `False` in `FrameMode.CONTINUOUS`, where every frame is
        drawn."""
        return self._frame_mode == FrameMode.ON_DEMAND and self._redraw_needed

    def _request_frame_at(mut self, seconds: Float64):
        """Ask for a frame at `seconds` on the `time.real_elapsed` clock, such
        as when a caret next blinks; the loop waits until the earliest time
        asked for this frame. A time already past asks for the next frame."""
        if not self._frame_wanted_at or seconds < self._frame_wanted_at.value():
            self._frame_wanted_at = seconds

    def _wake_time(self, every_frame: Bool) -> Optional[Float64]:
        """When the loop should run the next frame, on the
        `time.real_elapsed` clock: `None` to run it at once, infinity to wait
        for an event. Read once the frame is presented, from what the frame
        asked for. `every_frame` is the loop's own reason to run every
        frame: a recording runs, or the run is limited to a number of
        frames. Any mode but `ON_DEMAND` runs every frame, as `CONTINUOUS`
        does."""
        if (
            self._frame_mode != FrameMode.ON_DEMAND
            or self._frame_requested
            or every_frame
            or self._quit
        ):
            return None
        if self._frame_wanted_at:
            return self._frame_wanted_at.value()
        return Float64.MAX

    def _keeps_last_image(self, drew: Bool, recording: Bool) -> Bool:
        """Whether the loop keeps the last image rather than presenting this
        frame: in `ON_DEMAND`, when `update` drew nothing, no redraw is
        needed and no recording runs."""
        return (
            self._frame_mode == FrameMode.ON_DEMAND
            and not drew
            and not self._redraw_needed
            and not recording
        )

    def frame_rate(self) -> Float64:
        """Average frames per second, refreshed about every half second of
        real time. The time scale and pause do not affect it.

        Starts at `0.0` and uses the first measurable rate until the first
        sample is complete. For one frame's duration, read `time.real_delta`.
        """
        return self._frame_rate

    def max_frame_rate(self) -> Int:
        """The frame-rate cap. `0` unless set, meaning uncapped."""
        return self._max_frame_rate

    @always_inline
    def set_max_frame_rate(mut self, fps: Int):
        """Limit the loop to at most `fps` frames per second, or lift the
        cap with `0`.

        A cap tighter than the display's own pacing (vsync, or the CPU
        backend's always-on vsync) slows the loop by sleeping at the end of
        each frame; a cap looser than it does nothing, since presentation is
        already waiting on the display. Not enforced by `run_headless`,
        which has no wall clock to cap against. A negative `fps` stops the
        program.
        """
        if fps < 0:
            _stop(
                "Context.set_max_frame_rate",
                String("fps must be 0 or more, got ", fps),
                call_location(),
            )
        self._max_frame_rate = fps

    def time_scale(self) -> Float64:
        """How fast the run's scaled time runs against real time. `1.0`
        unless set."""
        return self._time_scale

    @always_inline
    def set_time_scale(mut self, scale: Number):
        """Run the program's time at `scale` times real time: `0.5` is slow
        motion, `2.0` double speed.

        Scales `context.time.delta` and `elapsed`, and so every `Animator`
        and `Tween`, which keep time by them; `real_delta` and
        `real_elapsed` are untouched, as are audio and recordings. Applies
        from the next frame's tick: the frame being drawn keeps the delta it
        was given. A negative scale stops the program, since time does not
        run backwards. A scale of `0.0` stops time. Use `set_time_paused`
        to pause and keep the scale to resume at.
        """
        if not Float64(scale) >= 0.0:  # NaN included
            _stop(
                "Context.set_time_scale",
                String("scale must be 0 or more, got ", Float64(scale)),
                call_location(),
            )
        self._time_scale = Float64(scale)

    def is_time_paused(self) -> Bool:
        """Whether the run's scaled time is paused. `False` unless set."""
        return self._time_paused

    def set_time_paused(mut self, paused: Bool):
        """Pause the program's time, or let it run on.

        While paused, `context.time.delta` is zero and `elapsed` holds, so
        every `Animator` and `Tween` freezes, and so does anything the
        program moves by `delta`. Real time runs on, for a pause menu to
        animate by. Separate from `time_scale`, so unpausing returns to the
        scale that was set, slow motion included. Applies from the next
        frame's tick, like `time_scale`. For a fixed choice, `pause_time()`
        and `resume_time()` read better.
        """
        self._time_paused = paused

    def pause_time(mut self):
        """Pause the program's time: from the next frame, `context.time.delta`
        is zero and `elapsed` holds, so every `Animator` and `Tween` freezes.
        Real time runs on. See `set_time_paused`."""
        self.set_time_paused(True)

    def resume_time(mut self):
        """Let the program's time run on after `pause_time()`, at the time
        scale that was set. Applies from the next frame's tick."""
        self.set_time_paused(False)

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

    def _new_claimant(mut self) -> Int:
        """A number no other reader of these devices has, to claim the
        keyboard and mouse with."""
        self._claimants += 1
        return self._claimants

    def _new_input_frame(mut self):
        """Clear every device's edges, keeping what is held, and the window's
        exposure, before a frame's events are folded in."""
        self._exposed = False
        self.keyboard._new_frame()
        self.mouse._new_frame()
        self._gamepads._new_frame()

    def _release_held(mut self, time: Float64 = 0.0):
        """Let go of every key and button on every device, each with its
        released edge and a release event at `time`: the window lost focus,
        and what is released while it is away is never reported to it."""
        self.keyboard._release_all(time)
        self.mouse._release_all(time)
        self._gamepads._release_all(time)

    def _advance_frame(mut self, now: Int, waited: Int = 0):
        """Tick the clock and count the frame, before each `update`.
        `waited` is the nanoseconds since the last frame that the loop spent
        waiting for something to happen, which scaled time leaves out."""
        self._count_frame()
        self.time._tick(
            now, 0.0 if self._time_paused else self._time_scale, waited
        )
        self._frame_rate_sample_frames += 1
        self._frame_rate_sample_seconds += self.time.real_delta
        var sample_complete = (
            self._frame_rate_sample_seconds >= _FRAME_RATE_SAMPLE_SECONDS
        )
        if sample_complete or (
            self._frame_rate == 0.0 and self._frame_rate_sample_seconds > 0.0
        ):
            self._frame_rate = (
                Float64(self._frame_rate_sample_frames)
                / self._frame_rate_sample_seconds
            )
        if sample_complete:
            self._frame_rate_sample_frames = 0
            self._frame_rate_sample_seconds = 0.0
        self._publish_clock()

    def _publish_clock(self):
        """Hand the clock to the playheads, which read it rather than being
        ticked."""
        _set_run_clock(self.time.elapsed, self.time.real_elapsed)

    def _count_frame(mut self):
        """Count a frame without ticking the clock: on its own, the first
        frame's, which `create` draws before the clock has started.

        Also drops last frame's rumbles, since the windowed loops sent them
        already and the headless one has nowhere to send them, and its
        requests for a frame, which the loop read before waiting.
        """
        self._rumbles.clear()
        self._frame_requested = False
        self._frame_wanted_at = None
        self._frame_count += 1

    def quit(mut self):
        """Ask the run loop to stop after the current frame.

        Unwinds normally, so the window tears down cleanly and program
        destructors run, unlike `std.sys.exit`, which aborts the process.
        """
        self._quit = True

    @always_inline
    def gamepad(self, player: Int = 0) -> Gamepad:
        """Player `player`'s gamepad, a copy of its state this frame:
        player one is 0, the default, so a one-player program needs no
        argument.

        Each pad takes the lowest free slot as it connects and keeps it until
        it disconnects. A slot no pad holds reads as a disconnected
        `Gamepad()`, all zero and nothing down, so a program needs no check
        first. A negative `player` stops the program.
        """
        if player < 0:
            _stop(
                "Context.gamepad",
                String("player must be 0 or more, got ", player),
                call_location(),
            )
        return self._gamepads.get(player)

    @always_inline
    def actions[
        mut: Bool, origin: Origin[mut=mut], //
    ](ref[origin] self, player: Int = 0) -> ref[self._actions[0]] ActionMap:
        """Player `player`'s actions, to bind keys and buttons to and to
        read: player one is 0, the default, so a one-player program needs
        no argument.

        ```mojo
        # In `create`:
        context.actions().bind("jump", Key.SPACE, GamepadButton.SOUTH)

        # In `update`:
        if context.actions().just_pressed("jump"):
            self.jump()
        ```

        A gamepad binding reads this player's pad, `context.gamepad(player)`;
        a key or mouse button reads the keyboard or the mouse. Every
        player starts with the built-in actions (see `Action`): player 0's
        with their keys, and every player's with their gamepad buttons.

        It reads through any `Context`, so a function that takes the
        context without `mut` can read actions too; binding needs `mut`.
        A `mut` context makes a player's actions the first time they are
        asked for. One without `mut` can't, so asking it for a player's
        actions that nothing has made yet stops the program, as a
        negative `player` does.
        """
        if player < 0:
            _stop(
                "Context.actions",
                String("player must be 0 or more, got ", player),
                call_location(),
            )
        comptime if mut:
            # Only when `self` is mutable: the cast restores what `ref`
            # hides from a method shared by both kinds of caller.
            Pointer(to=self).unsafe_mut_cast[True]()[]._grow_actions(player + 1)
        if player >= len(self._actions):
            _stop(
                "Context.actions",
                String(
                    "player ",
                    player,
                    " has no actions yet; bind them first with ActionMap.bind",
                ),
                call_location(),
            )
        return self._actions[player]

    def _grow_actions(mut self, players: Int):
        """Make sure the first `players` players have their actions, with
        the built-ins' gamepad buttons, so a `UI` that every pad moves is
        moved by a pad whose player the program never named."""
        while len(self._actions) < players:
            self._actions.append(ActionMap._for_player(len(self._actions)))

    def _read_actions(mut self):
        """Read every player's actions from the devices, once they hold this
        frame's events, before `update`. The pads are read in place: a copy
        of a pad copies its list of events."""
        var no_pad = Gamepad()
        ref slots = self._gamepads._slots
        for player in range(len(self._actions)):
            if player < len(slots):
                self._actions[player]._read(
                    self.keyboard, self.mouse, slots[player]
                )
            else:
                self._actions[player]._read(self.keyboard, self.mouse, no_pad)

    def _use_keys(mut self):
        """Say a widget acted on this frame's keys, such as Escape leaving a
        text field, so the built-in actions don't act on them too."""
        self._keys_used_frame = self._frame_count

    def _apply_builtin_actions(mut self):
        """Act on the built-in actions pressed this frame, after `update`
        returns: `Action.FULLSCREEN` switches the window mode, `Action.QUIT`
        quits, from any player's map. Neither acts while text is being
        typed, into the program's own text input or a widget's, or in a
        frame a widget acted on a key (`_use_keys`), so Escape leaving a
        text field doesn't also quit."""
        if (
            self._takes_text_input()
            or self._keys_used_frame == self._frame_count
        ):
            return
        var fullscreen = False
        var quit = False
        for ref actions in self._actions:
            fullscreen = fullscreen or actions._started(Action.FULLSCREEN)
            quit = quit or actions._started(Action.QUIT)
        if fullscreen:
            var mode = WindowMode.FULLSCREEN
            if self._window_mode == WindowMode.FULLSCREEN:
                mode = self._mode_before_fullscreen
            self.set_window_mode(mode)
        if quit:
            self.quit()

    def rumble(
        mut self,
        seconds: Number,
        low_frequency: Number = 1.0,
        high_frequency: Number = 1.0,
        player: Int = 0,
    ):
        """Shake player `player`'s gamepad for `seconds`.

        Most pads have two motors: `low_frequency` is the heavy one, a thud
        or an engine, and `high_frequency` the light buzz; each is 0 (off) to
        1 (full). Both at full by default, so `context.rumble(0.2)` is a
        short jolt. A new rumble replaces the one running, so
        `context.rumble(0, 0, 0)` stops it early. Sent after `update`
        returns, like `quit`; a pad without motors, an empty slot and a
        headless run ignore it.
        """
        var pad = self.gamepad(player)
        if pad.connected:
            self._rumbles.append(
                _Rumble(
                    pad._id,
                    Float64(low_frequency),
                    Float64(high_frequency),
                    Float64(seconds),
                )
            )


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
