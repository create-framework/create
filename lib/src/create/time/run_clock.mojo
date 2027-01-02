"""One of the run's two clocks, for a playhead to keep time by, or to read.

An `Animator` or `Tween` keeps time by the run's scaled time unless built
with `clock=RunClock.REAL`, the way to keep a pause menu's own animations
going while the program's time is paused.
"""

from ._run_clock import _real_now, _scaled_now


struct RunClock(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """One of the run's two clocks: its scaled time or its real time.

    An `Animator` or `Tween` is given one to keep time by, and `now()` reads
    it.

    - `SCALED`, the default: `app.time.elapsed()`, which
      `app.time.set_scale` slows and `app.time.pause()` pauses. What the
      program's own motion moves by, so animation and motion stay in step.
    - `REAL`: `app.time.real_elapsed()`, which ignores both. For what must
      keep moving while the program's time stands still, like a pause menu.

    It is the run's own clock, counted from the start of the run. For the
    date and the time of day, use `DateTime.now()`.
    """

    var value: Int

    comptime SCALED = RunClock(0)
    comptime REAL = RunClock(1)

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: RunClock) -> Bool:
        return self.value == other.value

    def __ne__(self, other: RunClock) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        if self == RunClock.SCALED:
            writer.write("RunClock.SCALED")
        elif self == RunClock.REAL:
            writer.write("RunClock.REAL")
        else:
            writer.write("RunClock(", self.value, ")")

    def now(self) -> Float64:
        """This clock's time in the current frame, in seconds since the run
        started.

        `RunClock.SCALED.now()` is `app.time.elapsed()`, and
        `RunClock.REAL.now()` is `app.time.real_elapsed()`. Neither needs the
        `App`, so a part of a program that isn't handed one can tell how long
        ago something happened. It reads the same for the whole of a frame,
        and 0 before a run starts.
        """
        if self == RunClock.REAL:
            return _real_now()
        return _scaled_now()
