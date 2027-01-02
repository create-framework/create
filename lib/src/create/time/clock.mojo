"""Which of the run's two clocks a playhead keeps time by.

An `Animator` or `Tween` keeps time by the run's scaled time unless built
with `clock=Clock.REAL`, the way to keep a pause menu's own animations going
while the program's time is paused.
"""

from std.reflection import call_location

from create._stop import _stop
from ._run_clock import _real_now, _scaled_now


struct Clock(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """The run's scaled time or its real time, for a playhead to keep time
    by.

    - `SCALED`, the default: `app.time.elapsed`, which
      `app.time.set_scale` slows and `app.time.pause()` pauses. What the
      program's own motion moves by, so animation and motion stay in step.
    - `REAL`: `app.time.real_elapsed`, which ignores both. For what must
      keep moving while the program's time stands still, like a pause menu.
    """

    var _value: Int

    comptime SCALED = Clock(0)
    comptime REAL = Clock(1)

    @always_inline
    def __init__(out self, value: Int):
        """The clock numbered `value`, from 0 to 1 in the order of the
        constants, such as to step through them all. Any other number stops
        the program."""
        if not (0 <= value <= 1):
            _stop(
                "Clock",
                String("value must be from 0 to 1, got ", value),
                call_location(),
            )
        self._value = value

    def value(self) -> Int:
        """The clock's number, which `Clock(value)` turns back into it."""
        return self._value

    def __eq__(self, other: Clock) -> Bool:
        return self._value == other._value

    def __ne__(self, other: Clock) -> Bool:
        return self._value != other._value

    def write_to[W: Writer](self, mut writer: W):
        if self == Clock.SCALED:
            writer.write("Clock.SCALED")
        else:
            writer.write("Clock.REAL")

    def _now(self) -> Float64:
        """This clock's time now, in seconds."""
        if self == Clock.REAL:
            return _real_now()
        return _scaled_now()
