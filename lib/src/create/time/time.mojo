from std.memory import ArcPointer
from std.reflection import call_location

from create.math import Number, floor, is_finite
from create._stop import _stop
from .frame_mode import FrameMode
from .run_clock import RunClock


comptime _FRAME_RATE_SAMPLE_SECONDS = 0.5

comptime _LONGEST_STEP = 100_000_000
"""The most nanoseconds a frame moves scaled time by, before the scale:
0.1 s, unless `max_frame_rate` asks for frames about as long (see
`Time._longest_step`)."""


struct Time(Copyable, Movable, Writable):
    """The run's time: the frame clock, ticked once per frame by the run
    loop, its scale and pause, the frame count and rate, and when the loop
    runs a frame.

    Two clocks run side by side. **Scaled time**, `delta()` and `elapsed()`,
    is the program's: the time scale slows or speeds it and pausing stops it
    (`app.time.set_scale`, `app.time.pause()`), and every `Animator` and
    `Tween` keeps time by it. Move things by `delta()` and they slow and
    pause along with the animations. After a slow frame, such as
    one that loads a file, scaled time moves on by at most 0.1 s, so nothing
    leaps ahead. **Real time**, `real_delta()` and `real_elapsed()`, is the wall
    clock's and ignores all of that, for what must keep going while the
    program's time is paused, like a pause menu.

    A run has one `Time`, `app.time`, and a program reads and sets that one.
    Assigning it to a variable doesn't compile, since a pause or a scale set
    on a copy would be lost: write `ref time = app.time` for a shorter name.
    """

    # Owns the previous tick stamp, `_last`, so the frame delta is derived in
    # one place. `_start` must seed it before the first `_tick`: the window
    # clock counts from process start, not from zero, so an unseeded first
    # frame would report the whole uptime as its delta and spike anything
    # integrating it.

    var _delta: Float64
    var _elapsed: Float64
    var _real_delta: Float64
    var _real_elapsed: Float64
    # Both clocks as the frame before read them, for `every`: kept rather
    # than worked out as `_elapsed - _delta`, which can round to another
    # number and count an interval twice or not at all.
    var _previous_elapsed: Float64
    var _previous_real_elapsed: Float64

    var _last: Int
    var _origin: Int
    """The window clock's reading when `_start` seeded it: where
    `real_elapsed()` counts from."""
    var _real_nanoseconds: Int
    """`real_elapsed()` in whole nanoseconds, summed as integers so it never
    drifts from the window clock."""
    var _scale: Float64
    var _paused: Bool
    var _frame_count: Int
    var _frame_rate: Float64
    var _frame_rate_sample_frames: Int
    var _frame_rate_sample_seconds: Float64
    var _max_frame_rate: Int
    var _frame_mode: FrameMode
    # This frame's requests for the next: `request_frame` and the earliest
    # `_request_frame_at`, cleared as each frame starts.
    var _frame_requested: Bool
    var _frame_wanted_at: Optional[Float64]
    var _drawing_request: ArcPointer[Int]
    """The last frame in which something drawn asked for another, such as a
    `UI` with a widget it hasn't laid out yet. Shared with what draws, since
    `draw` isn't given the `App`, whichever canvas it draws onto."""
    # Whether the window's size or the design's mapping changed since the
    # last frame shown, which the loop sets before `update`.
    var _redraw_needed: Bool
    # Whether the program has no `update` of its own, so the loop waits as in
    # `ON_DEMAND`, whatever the frame mode.
    var _still: Bool
    # Whether the loop presents every frame it runs, as the headless ones do.
    var _presents_every_frame: Bool

    def __init__(out self):
        self._delta = 0.0
        self._elapsed = 0.0
        self._real_delta = 0.0
        self._real_elapsed = 0.0
        self._previous_elapsed = 0.0
        self._previous_real_elapsed = 0.0
        self._last = 0
        self._origin = 0
        self._real_nanoseconds = 0
        self._scale = 1.0
        self._paused = False
        self._frame_count = 0
        self._frame_rate = 0.0
        self._frame_rate_sample_frames = 0
        self._frame_rate_sample_seconds = 0.0
        self._max_frame_rate = 0
        self._frame_mode = FrameMode.CONTINUOUS
        self._frame_requested = False
        self._frame_wanted_at = None
        self._drawing_request = ArcPointer(-1)
        self._redraw_needed = False
        self._still = False
        self._presents_every_frame = False

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "Time(delta=",
            self._delta,
            ", elapsed=",
            self._elapsed,
            ", real_delta=",
            self._real_delta,
            ", real_elapsed=",
            self._real_elapsed,
            ")",
        )

    def delta(self) -> Float64:
        """Seconds of scaled time since the previous frame: multiply motion
        by this.

        Zero while the run's time is paused. A frame longer than 0.1 s counts
        as 0.1 s, before the time scale, so a slow frame is never one huge
        step. A `set_max_frame_rate` below 20 raises that limit to the length
        of two of its frames, so they count in full.
        """
        return self._delta

    def elapsed(self) -> Float64:
        """Seconds of scaled time accumulated since the first frame: every
        `delta()` added up, so it falls behind `real_elapsed()` after a slow
        frame."""
        return self._elapsed

    def real_delta(self) -> Float64:
        """Seconds of real time since the previous frame, whatever the time
        scale."""
        return self._real_delta

    def real_elapsed(self) -> Float64:
        """Seconds of real time accumulated since the first frame."""
        return self._real_elapsed

    @always_inline
    def every(
        self,
        seconds: Number,
        *,
        since: Number = 0,
        clock: RunClock = RunClock.SCALED,
    ) -> Bool:
        """Whether another `seconds` have passed: `True` in one frame out of
        each `seconds`, and `False` in the frames between.

        ```mojo
        # In `update`:
        if app.time.every(2):
            self.add_enemy()
        ```

        It counts from `since`, a time on the clock it uses, which is the
        start of the run unless given. The first `True` comes `seconds` after
        it, and the rest keep to multiples of `seconds`, so they never
        drift. Pass the time something appeared, such as
        `since=self.appeared_at`, to give it a beat of its own.

        It keeps time by `elapsed()`, so it slows and pauses with the
        program's time, unless `clock` is `RunClock.REAL`. It is `True` at
        most once a frame, however many times `seconds` passed in it. It
        doesn't ask for frames in `FrameMode.ON_DEMAND`: use
        `request_frame(delay=...)` there. `seconds` that aren't more than 0,
        or a `since` that isn't finite, stop the program.
        """
        if not Float64(seconds) > 0.0:  # NaN included
            _stop(
                "Time.every",
                String("seconds must be more than 0, got ", Float64(seconds)),
                call_location(),
            )
        if not is_finite(Float64(since)):
            _stop(
                "Time.every",
                String("since must be a finite number, got ", Float64(since)),
                call_location(),
            )
        return self._every(Float64(seconds), Float64(since), clock)

    def _every(self, seconds: Float64, since: Float64, clock: RunClock) -> Bool:
        """`every()`, for numbers already checked."""
        var now = self._elapsed
        var before = self._previous_elapsed
        if clock == RunClock.REAL:
            now = self._real_elapsed
            before = self._previous_real_elapsed
        # `since` itself is no interval, and neither is any time before it.
        return floor(max(now - since, 0.0) / seconds) > floor(
            max(before - since, 0.0) / seconds
        )

    def scale(self) -> Float64:
        """How fast scaled time runs against real time. `1.0` unless set."""
        return self._scale

    @always_inline
    def set_scale(mut self, scale: Number):
        """Run the program's time at `scale` times real time: `0.5` is slow
        motion, `2.0` double speed.

        Scales `delta()` and `elapsed()`, and so every `Animator` and `Tween`,
        which keep time by them; `real_delta()` and `real_elapsed()` are
        untouched, as are audio and recordings. Applies from the next
        frame's tick: the frame being drawn keeps the delta it was given. A
        negative scale stops the program, since time does not run
        backwards, and so does one that isn't finite. A scale of `0.0` stops
        time. Use `pause()` to stop it and keep the scale to resume at.
        """
        if not is_finite(Float64(scale)) or Float64(scale) < 0.0:
            _stop(
                "Time.set_scale",
                String(
                    "scale must be finite and 0 or more, got ", Float64(scale)
                ),
                call_location(),
            )
        self._scale = Float64(scale)

    def is_paused(self) -> Bool:
        """Whether scaled time is paused. `False` unless set."""
        return self._paused

    def set_paused(mut self, paused: Bool):
        """Pause the program's time, or let it run on.

        While paused, `delta()` is zero and `elapsed()` holds, so every
        `Animator` and `Tween` freezes, and so does anything the program
        moves by `delta()`. Real time runs on, for a pause menu to animate
        by. Separate from the scale, so resuming returns to the scale that
        was set, slow motion included. Applies from the next frame's tick,
        like `set_scale`. For a fixed choice, `pause()` and `resume()` read
        better.
        """
        self._paused = paused

    def pause(mut self):
        """Pause the program's time: from the next frame, `delta()` is zero
        and `elapsed()` holds, so every `Animator` and `Tween` freezes. Real
        time runs on. See `set_paused`."""
        self._paused = True

    def resume(mut self):
        """Let the program's time run on after `pause()`, at the scale that
        was set. Applies from the next frame's tick."""
        self._paused = False

    def frame_count(self) -> Int:
        """Frames rendered so far: 1 in `__init__` and in the first `update`,
        which share frame 1."""
        return self._frame_count

    def frame_rate(self) -> Float64:
        """Average frames per second, refreshed about every half second of
        real time. The scale and pause do not affect it.

        Starts at `0.0` and uses the first measurable rate until the first
        sample is complete. For one frame's duration, read `real_delta()`.
        """
        return self._frame_rate

    def frame_mode(self) -> FrameMode:
        """When the loop runs a frame. `FrameMode.CONTINUOUS` unless set."""
        return self._frame_mode

    def set_frame_mode(mut self, mode: FrameMode):
        """Run a frame every frame (`FrameMode.CONTINUOUS`, the default), or
        only when something happens (`FrameMode.ON_DEMAND`).

        In `ON_DEMAND`, the loop waits once `update` returns, using no CPU or
        GPU, until there is an event (a key, the mouse, a gamepad, the
        window) or a frame asked for with `request_frame()` is due. It doesn't
        wait after a change of the design size, autoscale, or pixel density,
        which applies from the next frame. A frame whose `update` draws
        nothing keeps the last image on screen, unless `is_redraw_needed()`.
        The time spent waiting is left out of `delta()` and `elapsed()`, as
        a pause is, so no animation jumps ahead after a wait;
        `real_elapsed()` counts it.

        A running recording runs every frame, whatever the mode, and so does
        a run limited to a number of frames (`RunSettings.frames`).
        `set_max_frame_rate` still caps the frames that run, and
        `run_headless` ignores the mode. Applies once the frame returns.
        """
        self._frame_mode = mode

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
                "Time.set_max_frame_rate",
                String("fps must be 0 or more, got ", fps),
                call_location(),
            )
        self._max_frame_rate = fps

    @always_inline
    def request_frame(mut self, *, delay: Number = 0):
        """Ask for another frame after this one, without waiting for an
        event: call it every frame while something moves, such as while a
        `Tween` plays or waits out its delay (`is_playing()` or
        `is_waiting()`).

        With a `delay`, the frame runs that many seconds of real time after
        this one started, and the program waits until then:
        `app.time.request_frame(delay=1)` in every `update` keeps a clock on
        screen up to date. An event can run a frame sooner. A request lasts
        only until the next frame, whatever started it, so ask again in each
        frame that still needs one. Of several requests in a frame, the
        earliest counts.

        Works in `__init__` too. No effect in `FrameMode.CONTINUOUS`, which
        runs every frame anyway. A `delay` below 0, or one that isn't
        finite, stops the program.
        """
        var seconds = Float64(delay)
        if not is_finite(seconds) or seconds < 0.0:
            _stop(
                "Time.request_frame",
                String("delay must be finite and 0 or more, got ", seconds),
                call_location(),
            )
        if seconds == 0.0:
            self._frame_requested = True
        else:
            self._request_frame_at(self._real_elapsed + seconds)

    def is_redraw_needed(self) -> Bool:
        """Whether this frame has to be drawn in full in
        `FrameMode.ON_DEMAND`: the window's size, the pixel density, the
        design size, or the autoscale changed since the last frame shown, as
        a change of window mode usually does, so the last image no longer
        fits. A frame that draws nothing is then cleared rather than kept.
        Always `False` in `FrameMode.CONTINUOUS`, where every frame is
        drawn."""
        return self._frame_mode == FrameMode.ON_DEMAND and self._redraw_needed

    def _request_frame_at(mut self, seconds: Float64):
        """Ask for a frame at `seconds` on the `real_elapsed()` clock, such as
        when a caret next blinks; the loop waits until the earliest time
        asked for this frame. A time already past asks for the next frame."""
        if not self._frame_wanted_at or seconds < self._frame_wanted_at.value():
            self._frame_wanted_at = seconds

    def _asks_for_frame(self) -> Bool:
        """Whether this frame asked for another to follow it at once, through
        `request_frame` or by what it drew."""
        return (
            self._frame_requested
            or self._drawing_request[] == self._frame_count
        )

    def _waits(self) -> Bool:
        """Whether a frame runs only when something happens: in `ON_DEMAND`,
        and in a program without an `update`."""
        return self._frame_mode == FrameMode.ON_DEMAND or self._still

    def _wake_time(self, every_frame: Bool) -> Optional[Float64]:
        """When the loop should run the next frame, on the `real_elapsed()`
        clock: `None` to run it at once, infinity to wait for an event. Read
        once the frame is presented, from what the frame asked for.
        `every_frame` is the loop's own reason to run every frame: a
        recording runs, the run is limited to a number of frames, the program
        changed the design size, autoscale, or pixel density, or it asked to
        stop. Any mode but `ON_DEMAND` runs every frame, as
        `CONTINUOUS` does, unless the program has no `update`."""
        if not self._waits() or self._asks_for_frame() or every_frame:
            return None
        if self._frame_wanted_at:
            return self._frame_wanted_at.value()
        return Float64.max

    def _keeps_last_image(self, drew: Bool, recording: Bool) -> Bool:
        """Whether the loop keeps the last image rather than presenting this
        frame: when it waits (`_waits`), `update` drew nothing, no redraw is
        needed and no recording runs."""
        return (
            self._waits()
            and not self._presents_every_frame
            and not drew
            and not self._redraw_needed
            and not recording
        )

    def _count_frame(mut self):
        """Count a frame without ticking the clock: on its own, frame 1's,
        which runs before the clock has started. Drops last frame's
        requests for a frame, which the loop read before waiting."""
        self._frame_requested = False
        self._frame_wanted_at = None
        self._frame_count += 1

    def _advance(mut self, now: Int, waited: Int = 0):
        """Count the frame, tick the clock at the scale set, and sample the
        frame rate, before each `update` but frame 1's. `waited` is the
        nanoseconds since the last frame that the loop spent waiting for
        something to happen, which scaled time leaves out."""
        self._count_frame()
        self._tick(now, 0.0 if self._paused else self._scale, waited)
        self._frame_rate_sample_frames += 1
        self._frame_rate_sample_seconds += self._real_delta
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

    def _start(mut self, now: Int):
        """Seed the tick stamp so the first frame's delta is a frame, not the
        window clock's whole history. `now` is also where `real_elapsed()`
        counts from, which `_seconds_at` measures an event's time against."""
        self._last = now
        self._origin = now

    def _seconds_at(self, timestamp: Int) -> Float64:
        """The window clock's `timestamp`, in nanoseconds, as seconds on the
        `real_elapsed()` clock: negative before `_start`. A timestamp of 0, an
        event nothing stamped, is 0."""
        if timestamp == 0:
            return 0.0
        return Float64(timestamp - self._origin) / 1e9

    def _longest_step(self) -> Int:
        """The most nanoseconds a frame moves scaled time by, before the
        scale. The loop sleeps between frames to keep to `max_frame_rate`, so
        a low cap makes every frame long on purpose: two of its frames
        always fit, which leaves room for one that wakes late."""
        if self._max_frame_rate == 0:
            return _LONGEST_STEP
        return max(_LONGEST_STEP, 2_000_000_000 // self._max_frame_rate)

    def _tick(mut self, now: Int, scale: Float64 = 1.0, waited: Int = 0):
        """Advance both clocks to the window clock's `now`, in nanoseconds,
        scaled time by `scale` times the real step.

        Scaled time is summed step by step rather than derived from real time,
        so changing the scale never makes it jump.

        `waited` is how many of the step's nanoseconds the loop spent waiting
        for something to happen. Real time counts them, so it stays the wall
        clock's, which event times are measured on. Scaled time leaves them
        out, as a pause does, so the first frame after a wait has an
        ordinary `delta()` and no animation jumps ahead.

        What is left is limited to `_longest_step` before it is scaled, so a
        slow frame is no huge step, and fast motion isn't mistaken for one.
        """
        self._previous_elapsed = self._elapsed
        self._previous_real_elapsed = self._real_elapsed
        var nanoseconds = now - self._last
        self._real_nanoseconds += nanoseconds
        self._real_delta = Float64(nanoseconds) / 1e9
        self._real_elapsed = Float64(self._real_nanoseconds) / 1e9
        var running = min(max(nanoseconds - waited, 0), self._longest_step())
        self._delta = Float64(running) / 1e9 * scale
        self._elapsed += self._delta
        self._last = now
