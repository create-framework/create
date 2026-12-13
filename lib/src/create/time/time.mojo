struct Time(Copyable, ImplicitlyCopyable, Movable, Writable):
    """Per-frame timing, ticked once per frame by the run loop.

    Two clocks run side by side. **Scaled time**, `delta` and `elapsed`, is
    the program's: the time scale slows or speeds it and pausing the run's
    time stops it (`context.set_time_scale`, `context.set_time_paused`), and every
    `Animator` and `Tween` keeps time by it. Move things by `delta` and they
    slow and pause along with the animations. **Real time**, `real_delta`
    and `real_elapsed`, is the wall clock's and ignores both, for what must
    keep going while the program's time is paused, like a pause menu.

    Owns the previous tick stamp so the frame delta is derived in one place.
    `_start` must seed that stamp before the first `_tick`: the window clock
    counts from process start, not from zero, so an unseeded first frame would
    report the whole uptime as its delta and spike anything integrating it.
    """

    var delta: Float64
    """Seconds of scaled time since the previous frame: multiply motion by
    this. Zero while the run's time is paused."""

    var elapsed: Float64
    """Seconds of scaled time accumulated since the first frame."""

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

    def __init__(out self):
        self.delta = 0.0
        self.elapsed = 0.0
        self.real_delta = 0.0
        self.real_elapsed = 0.0
        self._last = 0
        self._origin = 0
        self._real_nanoseconds = 0

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "Time(delta=",
            self.delta,
            ", elapsed=",
            self.elapsed,
            ", real_delta=",
            self.real_delta,
            ", real_elapsed=",
            self.real_elapsed,
            ")",
        )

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
        """
        var nanoseconds = now - self._last
        self._real_nanoseconds += nanoseconds
        self.real_delta = Float64(nanoseconds) / 1e9
        self.real_elapsed = Float64(self._real_nanoseconds) / 1e9
        var running = max(nanoseconds - waited, 0)
        self.delta = Float64(running) / 1e9 * scale
        self.elapsed += self.delta
        self._last = now
