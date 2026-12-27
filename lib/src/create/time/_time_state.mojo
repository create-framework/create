"""Internal: the run's time, process-wide.

`Time` reads and sets it, the run loop ticks it once a frame, and `Animator`
and `Tween` work out where they are from it rather than being ticked. So the
clock holds still for the whole of a frame, and every read in it agrees.
Outside a run nothing ticks it, so it reads zero and a playhead stays on its
first frame.
"""

from std.ffi import _Global
from std.os import abort

from .frame_mode import FrameMode


comptime _FRAME_RATE_SAMPLE_SECONDS = 0.5

comptime _LONGEST_STEP = 100_000_000
"""The most nanoseconds a frame moves scaled time by, before the scale:
0.1 s, unless `max_frame_rate` asks for frames about as long (see
`_TimeState._longest_step`)."""


struct _TimeState(Movable):
    """What `Time` reads and sets.

    Owns the previous tick stamp so the frame delta is derived in one place.
    `_start` must seed that stamp before the first `_tick`: the window clock
    counts from process start, not from zero, so an unseeded first frame would
    report the whole uptime as its delta and spike anything integrating it.
    """

    var delta: Float64
    """Seconds of scaled time since the previous frame: multiply motion by
    this. Zero while the run's time is paused. A frame longer than 0.1 s
    counts as 0.1 s, before the time scale, so a slow frame is never one
    huge step. A `set_max_frame_rate` below 20 raises that limit to the
    length of two of its frames, so they count in full."""
    var elapsed: Float64
    """Seconds of scaled time accumulated since the first frame: every
    `delta` added up, so it falls behind `real_elapsed` after a slow
    frame."""
    var real_delta: Float64
    """Seconds of real time since the previous frame, whatever the time
    scale."""
    var real_elapsed: Float64
    """Seconds of real time accumulated since the first frame."""
    var _last: Int
    var _origin: Int
    """The window clock's reading when `_start` seeded it: where
    `real_elapsed` counts from."""
    var _real_nanoseconds: Int
    """`real_elapsed` in whole nanoseconds, summed as integers so it never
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
    # Whether the window's size or the design's mapping changed since the
    # last frame shown, which the loop sets before `update`.
    var _redraw_needed: Bool
    # Whether the program has no `update` of its own, so the loop waits as in
    # `ON_DEMAND`, whatever the frame mode.
    var _still: Bool
    # Whether the loop presents every frame it runs, as the headless ones do.
    var _presents_every_frame: Bool

    def __init__(out self):
        self.delta = 0.0
        self.elapsed = 0.0
        self.real_delta = 0.0
        self.real_elapsed = 0.0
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
        self._redraw_needed = False
        self._still = False
        self._presents_every_frame = False

    def _request_frame_at(mut self, seconds: Float64):
        """Ask for a frame at `seconds` on the `real_elapsed` clock, such as
        when a caret next blinks; the loop waits until the earliest time
        asked for this frame. A time already past asks for the next frame."""
        if not self._frame_wanted_at or seconds < self._frame_wanted_at.value():
            self._frame_wanted_at = seconds

    def _waits(self) -> Bool:
        """Whether a frame runs only when something happens: in `ON_DEMAND`,
        and in a program without an `update`."""
        return self._frame_mode == FrameMode.ON_DEMAND or self._still

    def _wake_time(self, every_frame: Bool) -> Optional[Float64]:
        """When the loop should run the next frame, on the `real_elapsed`
        clock: `None` to run it at once, infinity to wait for an event. Read
        once the frame is presented, from what the frame asked for.
        `every_frame` is the loop's own reason to run every frame: a
        recording runs, the run is limited to a number of frames, or the
        program asked to stop. Any mode but `ON_DEMAND` runs every frame, as
        `CONTINUOUS` does, unless the program has no `update`."""
        if not self._waits() or self._frame_requested or every_frame:
            return None
        if self._frame_wanted_at:
            return self._frame_wanted_at.value()
        return Float64.MAX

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
        self._frame_rate_sample_seconds += self.real_delta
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
        window clock's whole history. `now` is also where `real_elapsed`
        counts from, which `_seconds_at` measures an event's time against."""
        self._last = now
        self._origin = now

    def _seconds_at(self, timestamp: Int) -> Float64:
        """The window clock's `timestamp`, in nanoseconds, as seconds on the
        `real_elapsed` clock: negative before `_start`. A timestamp of 0, an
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
        ordinary `delta` and no animation jumps ahead.

        What is left is limited to `_longest_step` before it is scaled, so a
        slow frame is no huge step, and fast motion isn't mistaken for one.
        """
        var nanoseconds = now - self._last
        self._real_nanoseconds += nanoseconds
        self.real_delta = Float64(nanoseconds) / 1e9
        self.real_elapsed = Float64(self._real_nanoseconds) / 1e9
        var running = min(max(nanoseconds - waited, 0), self._longest_step())
        self.delta = Float64(running) / 1e9 * scale
        self.elapsed += self.delta
        self._last = now


def _new_time_state() -> _TimeState:
    return _TimeState()


comptime _TIME = _Global["create_run_time", _new_time_state]


def _time() -> Pointer[_TimeState, MutUntrackedOrigin]:
    """The run's time state, process-wide: what `Time`'s methods read
    and write, and what the run loops fill."""
    try:
        return _TIME.get_or_create_ptr()
    except e:
        # Only fails if the runtime cannot allocate the global at all.
        abort(String("create: cannot allocate the run's time (", e, ")"))


def _scaled_now() -> Float64:
    """The run's scaled time now, in seconds."""
    return _time()[].elapsed


def _real_now() -> Float64:
    """The run's real time now, in seconds."""
    return _time()[].real_elapsed


def _set_run_clock(scaled: Float64, real: Float64):
    """Set the run's time by hand, as only a test does: the run loop ticks
    it."""
    _time()[].elapsed = scaled
    _time()[].real_elapsed = real
