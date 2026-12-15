from std.math import clamp

from create.math.easing import Easing, ease
from create.math.number import Number
from create.math.util import lerp, wrap
from create.time.clock import Clock
from create._stop import _stop
from std.reflection import SourceLocation, call_location


struct Tween(Copyable, ImplicitlyCopyable, Movable, Writable):
    """A value moving from one number to another over a fixed duration.

    A tween is a playhead, in the same sense as `Animator`: the program
    owns one per thing being animated. Nothing ticks it: a tween remembers
    when it was started and works out its value from the run's clock
    whenever it is asked. The clock is the run's scaled time,
    `context.time.elapsed`, so slowing or pausing the run's time slows or
    stops every tween with it; a tween built with `clock=Clock.REAL` runs on
    real time instead, as a pause menu's own animation must.

    ```mojo
    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Self:
        return Self(Tween(0.0, 1.0, 0.4, Easing.OUT_CUBIC))

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        if context.input.keyboard.just_pressed(Key.SPACE):
            self.fade.play()
        canvas.fill(Color(255, 255, 255, Int(255 * self.fade.value())))
    ```

    Unlike an animation, a tween carries no shared artwork (its whole
    definition is four numbers), so there is no asset to hold by `ArcPointer`
    and every entity owns its own.

    **Tweening something that is not a number.** `Tween(duration)` runs 0 to 1,
    which is exactly what `Vector.lerp` and `Color.lerp` take, so one scalar
    tween drives a position or a colour without a second type:

    ```mojo
    self.slide = Tween(0.3, Easing.OUT_CUBIC)      # in create
    ...
    self.position = self.from_position.lerp(self.to_position, self.slide.value())
    ```

    Constructed stopped at `start`: nothing moves until `play`, `loop` or
    `ping_pong`. The verbs mean what they mean on `Animator`: `play`
    always restarts from the beginning, `pause` freezes where it is and
    `resume` continues from there.
    """

    var start: Float64
    """The value at `progress` 0."""

    var end: Float64
    """The value at `progress` 1."""

    var _duration: Float64
    """Seconds for a full run, start to end; see `duration`."""

    var curve: Easing
    """The easing curve applied to `progress` to get `value`."""

    var clock: Clock
    """The run's clock the tween keeps time by: `Clock.SCALED`, which the
    time scale and pause apply to, unless built with `Clock.REAL`. Change it
    while stopped: the run under way was timed by the other clock."""

    var _started: Bool
    var _paused: Bool
    var _looping: Bool
    var _ping_pong: Bool
    var _began: Float64
    """The clock's time at the start of the current run, while it runs."""
    var _held: Float64
    """Seconds into the run where `pause` froze it."""

    @always_inline
    def __init__(
        out self,
        start: Number,
        end: Number,
        duration: Number,
        curve: Easing = Easing.LINEAR,
        clock: Clock = Clock.SCALED,
    ):
        """A tween from `start` to `end` over `duration` seconds, timed by
        `clock`. A `duration` that isn't more than 0 stops the program."""
        _check_duration("Tween", Float64(duration), call_location())
        self = Self(
            _start=Float64(start),
            _end=Float64(end),
            _duration=Float64(duration),
            _curve=curve,
            _clock=clock,
        )

    @always_inline
    def __init__(
        out self,
        duration: Number,
        curve: Easing = Easing.LINEAR,
        clock: Clock = Clock.SCALED,
    ):
        """A tween from 0 to 1: the fraction `Vector.lerp` and `Color.lerp`
        take, and the form to reach for when animating anything that is not a
        plain number. A `duration` that isn't more than 0 stops the program."""
        _check_duration("Tween", Float64(duration), call_location())
        self = Self(
            _start=0.0,
            _end=1.0,
            _duration=Float64(duration),
            _curve=curve,
            _clock=clock,
        )

    def __init__(
        out self,
        *,
        _start: Float64,
        _end: Float64,
        _duration: Float64,
        _curve: Easing,
        _clock: Clock,
    ):
        """A stopped tween, for the library: `_duration` is already checked."""
        self.start = _start
        self.end = _end
        self._duration = _duration
        self.curve = _curve
        self.clock = _clock
        self._started = False
        self._paused = False
        self._looping = False
        self._ping_pong = False
        self._began = 0.0
        self._held = 0.0

    def duration(self) -> Float64:
        """Seconds for a full run, start to end."""
        return self._duration

    @always_inline
    def set_duration(mut self, seconds: Number):
        """Take `seconds` for a full run from now on. A run under way keeps
        the seconds it has already run, so its `progress` jumps to match: half
        a second into a one-second run is halfway, and becomes a quarter of
        the way at two seconds. `seconds` must be more than 0, or the program
        stops."""
        _check_duration("Tween.set_duration", Float64(seconds), call_location())
        self._duration = Float64(seconds)

    def value(self) -> Float64:
        """The eased value, between `start` and `end`."""
        return lerp(self.start, self.end, ease(self.curve, self.progress()))

    def progress(self) -> Float64:
        """How far through the duration, 0 to 1, *before* easing.

        The raw time fraction, so it is what a progress bar wants to render,
        and what `value` is derived from. While ping-ponging it runs back down
        to 0.
        """
        var runs = self._seconds() / self._duration
        if self._ping_pong:
            # Out and back is one cycle of two runs.
            var cycle = wrap(runs, 2.0)
            return cycle if cycle <= 1.0 else 2.0 - cycle
        if self._looping:
            return wrap(runs, 1.0)
        return clamp(runs, 0.0, 1.0)

    def play(mut self):
        """Run once from the start, holding `end` at the finish."""
        self._began = self.clock._now()
        self._started = True
        self._paused = False
        self._looping = False
        self._ping_pong = False

    def loop(mut self):
        """Run from the start, snapping back and repeating forever.

        The snap is visible whenever `start` and `end` differ, which is what
        `ping_pong` exists to avoid: reach for this only when the value wraps
        naturally, like a rotation through a full turn.
        """
        self.play()
        self._looping = True

    def ping_pong(mut self):
        """Run to `end`, back to `start`, forever: the usual way to loop a
        tween, since it never snaps.

        `progress` runs back down on the return leg, so the easing curve is
        travelled backwards too and a `Easing.OUT_CUBIC` pulse decelerates into
        both ends rather than into one.
        """
        self.play()
        self._looping = True
        self._ping_pong = True

    def pause(mut self):
        """Freeze at the current value. `resume` continues from here."""
        if self.is_playing():
            self._held = self._seconds()
            self._paused = True

    def resume(mut self):
        """Continue a paused tween without rewinding. A stopped one starts
        from the beginning; a finished `play` stays finished."""
        if self._paused:
            self._began = self.clock._now() - self._held
            self._paused = False
        elif not self._started:
            self._began = self.clock._now()
            self._started = True

    def stop(mut self):
        """Halt and rewind, putting `value` back to `start`."""
        self._started = False
        self._paused = False

    def is_playing(self) -> Bool:
        """True while the playhead is advancing: false when stopped, paused
        or finished."""
        return self._started and not self._paused and not self.is_finished()

    def is_finished(self) -> Bool:
        """True once a `play` reached `end`. Never true for `loop` or
        `ping_pong`, which have no end to reach."""
        return (
            self._started
            and not self._looping
            and self._seconds() >= self._duration
        )

    def write_to[W: Writer](self, mut writer: W):
        # The public state only: the loop and direction flags have no reader.
        writer.write(
            "Tween(value=",
            self.value(),
            ", progress=",
            self.progress(),
            ", start=",
            self.start,
            ", end=",
            self.end,
            ", duration=",
            self._duration,
            ", curve=",
            self.curve,
            ", clock=",
            self.clock,
            ", playing=",
            self.is_playing(),
            ", finished=",
            self.is_finished(),
            ")",
        )

    def _seconds(self) -> Float64:
        """Seconds into the run: frozen while paused, zero while stopped.
        Never below 0, as a clock restarted by a new run is behind a tween
        started in the last one."""
        if not self._started:
            return 0.0
        if self._paused:
            return self._held
        return max(self.clock._now() - self._began, 0.0)


@always_inline
def _check_duration(
    subject: StaticString, duration: Float64, at: SourceLocation
):
    """Stop the program unless `duration` is more than 0."""
    if not duration > 0.0:  # NaN included
        _stop(
            subject, String("duration must be more than 0, got ", duration), at
        )
