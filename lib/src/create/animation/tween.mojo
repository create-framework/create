from std.math import clamp

from create.math.easing import Easing, ease
from create.math.number import Number
from create.math.util import lerp, wrap
from create.time.clock import Clock
from create.time._run_clock import _clock_frame
from create._stop import _stop
from std.reflection import SourceLocation, call_location


struct Tween(Copyable, ImplicitlyCopyable, Movable, Writable):
    """A value moving from one number to another over a fixed duration.

    A tween is a playhead, in the same sense as `Animator`: the program
    owns one per thing being animated. Nothing ticks it: a tween remembers
    when it was started and works out its value from the run's clock
    whenever it is asked. The clock is the run's scaled time,
    `app.time.elapsed`, so slowing or pausing the run's time slows or
    stops every tween with it; a tween built with `clock=Clock.REAL` runs on
    real time instead, as a pause menu's own animation must.

    ```mojo
    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.fade = Tween(0.0, 1.0, 0.4, Easing.OUT_CUBIC)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.input.just_pressed(Key.SPACE):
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

    Constructed stopped at `start`: nothing moves until `play`, `play_to`,
    `loop`, or `ping_pong`. The verbs mean what they mean on `Animator`:
    `play` always restarts from the beginning, `pause` freezes where it is,
    and `resume` continues from there. `play_to` heads for a new `end` from
    the current value.

    **Waiting before it starts.** Built with `delay=`, a tween waits that
    many seconds after each `play`, `loop`, or `ping_pong` before it moves,
    holding `start` meanwhile. Delays staggered across several tweens, all
    played at once, start them one after another:

    ```mojo
    var drops = List[Tween]()
    for i in range(5):
        drops.append(Tween(0.6, Easing.OUT_BACK, delay=0.25 * Float64(i)))
    ...
    for ref drop in drops:  # all at once, each waiting its own delay
        drop.play()
    ```

    `is_waiting` is true meanwhile, and `has_started` once it is under way.
    """

    var start: Float64
    """The value at `progress` 0."""

    var end: Float64
    """The value at `progress` 1."""

    var _duration: Float64
    """Seconds for a full run, start to end; see `duration`."""

    var _delay: Float64
    """Seconds each run waits before it moves; see `delay`."""

    var curve: Easing
    """The easing curve applied to `progress` to get `value`."""

    var _clock: Clock
    """The run's clock the tween keeps time by; see `clock`."""

    var _started: Bool
    var _paused: Bool
    var _looping: Bool
    var _ping_pong: Bool
    var _began: Float64
    """The clock's time when the current run moves off `start`, its delay
    after the call that started it."""
    var _held: Float64
    """Seconds into the run where `pause` froze it: below 0 when paused
    while waiting, by the seconds of delay still to wait."""
    var _cut_short: Int
    """The run clock's frame in which `set_duration` last found or left the
    run just finished, or -1: it moves the run's start, which
    `just_finished` otherwise reads."""

    @always_inline
    def __init__(
        out self,
        start: Number,
        end: Number,
        duration: Number,
        curve: Easing = Easing.LINEAR,
        clock: Clock = Clock.SCALED,
        *,
        delay: Number = 0,
    ):
        """A tween from `start` to `end` over `duration` seconds, timed by
        `clock`, waiting `delay` seconds after each start before it moves. A
        `duration` that isn't more than 0, or a `delay` below 0, stops the
        program."""
        _check_duration("Tween", Float64(duration), call_location())
        _check_delay("Tween", Float64(delay), call_location())
        self = Self(
            _start=Float64(start),
            _end=Float64(end),
            _duration=Float64(duration),
            _curve=curve,
            _clock=clock,
            _delay=Float64(delay),
        )

    @always_inline
    def __init__(
        out self,
        duration: Number,
        curve: Easing = Easing.LINEAR,
        clock: Clock = Clock.SCALED,
        *,
        delay: Number = 0,
    ):
        """A tween from 0 to 1: the fraction `Vector.lerp` and `Color.lerp`
        take, and the form to reach for when animating anything that is not a
        plain number. It waits `delay` seconds after each start before it
        moves. A `duration` that isn't more than 0, or a `delay` below 0,
        stops the program."""
        _check_duration("Tween", Float64(duration), call_location())
        _check_delay("Tween", Float64(delay), call_location())
        self = Self(
            _start=0.0,
            _end=1.0,
            _duration=Float64(duration),
            _curve=curve,
            _clock=clock,
            _delay=Float64(delay),
        )

    def __init__(
        out self,
        *,
        _start: Float64,
        _end: Float64,
        _duration: Float64,
        _curve: Easing,
        _clock: Clock,
        _delay: Float64 = 0.0,
    ):
        """A stopped tween, for the library: `_duration` and `_delay` are
        already checked."""
        self.start = _start
        self.end = _end
        self._duration = _duration
        self.curve = _curve
        self._clock = _clock
        self._delay = _delay
        self._started = False
        self._paused = False
        self._looping = False
        self._ping_pong = False
        self._began = 0.0
        self._held = 0.0
        self._cut_short = -1

    def duration(self) -> Float64:
        """Seconds for a full run, start to end."""
        return self._duration

    @always_inline
    def set_duration(mut self, seconds: Number):
        """Take `seconds` for a full run from now on. A run under way keeps
        the seconds it has already run, so its `progress` jumps to match: half
        a second into a one-second run is halfway, and becomes a quarter of
        the way at two seconds. A run already longer than `seconds` finishes
        at once, and a finished run stays finished, however long `seconds`
        is. `seconds` must be more than 0, or the program stops."""
        _check_duration("Tween.set_duration", Float64(seconds), call_location())
        self._set_duration(Float64(seconds))

    def _set_duration(mut self, seconds: Float64):
        """`set_duration`, with its argument checked."""
        var was_finished = self.is_finished()
        var just_finished = self.just_finished()
        self._duration = seconds
        if was_finished or self.is_finished():
            # Put the start too far back for any duration to reach past now.
            # A paused run reads `_held` instead.
            self._began = -Float64.max_finite
            self._held = Float64.max_finite
            if just_finished or not was_finished:
                self._cut_short = _clock_frame()

    def delay(self) -> Float64:
        """Seconds each run waits, holding `start`, before it moves."""
        return self._delay

    @always_inline
    def set_delay(mut self, seconds: Number):
        """Wait `seconds` before moving, from the next `play`, `loop`, or
        `ping_pong` on: a run already started keeps the delay it started
        with. `seconds` below 0 stops the program."""
        _check_delay("Tween.set_delay", Float64(seconds), call_location())
        self._delay = Float64(seconds)

    def clock(self) -> Clock:
        """The run's clock the tween keeps time by, chosen when it is built:
        `Clock.SCALED`, which the time scale and pause apply to, unless built
        with `Clock.REAL`."""
        return self._clock

    def value(self) -> Float64:
        """The eased value, between `start` and `end`."""
        return lerp(self.start, self.end, ease(self.curve, self.progress()))

    def progress(self) -> Float64:
        """How far through the duration, 0 to 1, *before* easing.

        The raw time fraction, so it is what a progress bar wants to render,
        and what `value` is derived from. While ping-ponging it runs back down
        to 0.
        """
        var runs = max(self._seconds(), 0.0) / self._duration
        if self._ping_pong:
            # Out and back is one cycle of two runs.
            var cycle = wrap(runs, 2.0)
            return cycle if cycle <= 1.0 else 2.0 - cycle
        if self._looping:
            return wrap(runs, 1.0)
        return clamp(runs, 0.0, 1.0)

    def play(mut self):
        """Run once from the start, holding `end` at the finish. A tween with
        a `delay` waits it out first."""
        self._began = self._clock._now() + self._delay
        self._started = True
        self._paused = False
        self._looping = False
        self._ping_pong = False

    def play_to(mut self, end: Number):
        """Run once from the current value to `end`, over the whole
        `duration`: the way to change where a tween is heading without a
        jump, even part of the way through a run.

        ```mojo
        # In `update`, with `grow: Tween` built as `Tween(1, 1, 0.2)`:
        if hovered != self.hovered:
            self.hovered = hovered
            self.grow.play_to(1.2 if hovered else 1)
        ```

        `start` becomes the current value, and `end` the one given. Like
        `play`, it starts a new run each time, and waits out a `delay` first,
        so call it when the target changes rather than every frame.
        """
        self.start = self.value()
        self.end = Float64(end)
        self.play()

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
        """Freeze at the current value. `resume` continues from here. Paused
        while waiting out its delay, it waits the rest after `resume`."""
        if self._started and not self._paused and not self.is_finished():
            self._held = self._seconds()
            self._paused = True

    def resume(mut self):
        """Continue a paused tween without rewinding. Does nothing to one
        that isn't paused: a stopped tween stays stopped, and a finished
        `play` stays finished."""
        if self._paused:
            self._began = self._clock._now() - self._held
            self._paused = False

    def stop(mut self):
        """Halt and rewind, putting `value` back to `start`."""
        self._started = False
        self._paused = False

    def is_playing(self) -> Bool:
        """True while the playhead is advancing: false when stopped, waiting
        out its delay, paused, or finished."""
        return (
            self.has_started() and not self._paused and not self.is_finished()
        )

    def is_waiting(self) -> Bool:
        """True while a run waits out its delay: false when stopped, paused,
        or under way.

        In `FrameMode.ON_DEMAND`, ask for frames while this is true as well
        as while `is_playing()` is. Without them, a delay on `Clock.SCALED`
        stands still while the loop waits. One on `Clock.REAL` passes, but no
        frame runs to show the tween moving.

        Also true, with or without a delay, for a tween started in one run
        and kept for the next, whose clock starts again from 0: the tween
        holds `start` until the clock reaches the time it was started at.
        `play` starts it afresh."""
        return self._started and not self._paused and not self.has_started()

    def has_started(self) -> Bool:
        """True once a run has waited out its delay and left `start`, and
        still true while it is paused or finished. False while stopped and
        while waiting: the time to leave something with a delay undrawn."""
        return self._started and self._seconds() >= 0.0

    def is_paused(self) -> Bool:
        """True while `pause` holds the tween, until `resume`, `stop`, or
        another start."""
        return self._paused

    def is_finished(self) -> Bool:
        """True once a `play` reached `end`. Never true for `loop` or
        `ping_pong`, which have no end to reach."""
        return (
            self._started
            and not self._looping
            and self._seconds() >= self._duration
        )

    def just_finished(self) -> Bool:
        """True in the frame a `play` reached `end` in, and false after it:
        the time to do something once, such as start the next tween. Never
        true for `loop` or `ping_pong`."""
        if not self.is_finished():
            return False
        if self._cut_short == _clock_frame():
            return True
        if self._paused:
            return False  # finished by `set_duration` in an earlier frame
        return self._clock._previous() - self._began < self._duration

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
            ", delay=",
            self._delay,
            ", curve=",
            self.curve,
            ", clock=",
            self._clock,
            ", started=",
            self.has_started(),
            ", waiting=",
            self.is_waiting(),
            ", playing=",
            self.is_playing(),
            ", paused=",
            self._paused,
            ", finished=",
            self.is_finished(),
            ")",
        )

    def _seconds(self) -> Float64:
        """Seconds into the run: frozen while paused, zero while stopped.
        Below 0 while the run waits out its delay, and when a clock restarted
        by a new run is behind a tween started in the last one; `progress`
        reads both as `start`."""
        if not self._started:
            return 0.0
        if self._paused:
            return self._held
        return self._clock._now() - self._began


@always_inline
def _check_duration(
    subject: StaticString, duration: Float64, at: SourceLocation
):
    """Stop the program unless `duration` is more than 0."""
    if not duration > 0.0:  # NaN included
        _stop(
            subject, String("duration must be more than 0, got ", duration), at
        )


@always_inline
def _check_delay(subject: StaticString, delay: Float64, at: SourceLocation):
    """Stop the program unless `delay` is 0 or more."""
    if not delay >= 0.0:  # NaN included
        _stop(subject, String("delay must be 0 or more, got ", delay), at)
