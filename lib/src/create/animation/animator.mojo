from .animation import Animation
from create.time.clock import Clock

comptime _FRAME_SLACK = 1e-6
"""A hair of a frame, so a clock landing exactly on a frame's start, give or
take floating-point rounding, counts as being on it."""


struct Animator(Copyable, Movable, Writable):
    """The playhead over one `Animation`.

    An animation is the artwork and never moves; an animator is the frame a
    particular entity is on right now, so an entity owns one and several can
    share the same animation.

    Nothing ticks it: an animator remembers when it was started and works out
    its frame from the run's clock whenever it is asked, so it keeps time
    with no call each frame. The clock is the run's scaled time,
    `app.time.elapsed`, so slowing or pausing the run's time slows or
    stops every animator with it; an animator built with `clock=Clock.REAL`
    runs on real time instead, as a pause menu's own animation must.

    Constructed stopped on frame 0: nothing advances until `play`, `loop`,
    or `set_animation`. Two kinds of call drive it:

    - **Commands**, for something that just happened (a key, a hit): `play`
      runs the animation once and holds the last frame, `loop` wraps forever,
      and both always start from frame 0, with or without a new animation, as
      `Tween.play` and `Audio.play` always start. `pause` freezes where it is
      and `resume` continues from there; `stop` rewinds.
    - **`set_animation`** selects the animation for the current state.
      Call it every frame. Setting the same animation keeps its place, at
      another rate too, and a `play` under way or a `pause` is left alone.

    ```mojo
    if app.input.just_pressed(Key.SPACE):
        self.animator.play(self.spin)  # runs to its end, then run or idle
    self.animator.set_animation(self.run if moving else self.idle)
    ```

    A copy keeps the original's timing: both show the same frame until a
    command is given to one of them.
    """

    var _animation: Animation
    var _clock: Clock
    var _started: Bool
    """Whether the playhead has started since construction or the last
    `stop`. This lets `set_animation` start a stopped animation and keep
    the place of one that is paused or finished."""
    var _paused: Bool
    var _looping: Bool
    var _start: Float64
    """The clock's time at frame 0 of the current run, while it runs."""
    var _held: Float64
    """Seconds into the animation where `pause` froze it."""

    def __init__(
        out self, var animation: Animation, clock: Clock = Clock.SCALED
    ):
        """Hold `animation`, stopped on frame 0, to play it timed by
        `clock`.

        An animator always has an animation, so there is no empty state to
        guard against when rendering.
        """
        self._animation = animation^
        self._clock = clock
        self._started = False
        self._paused = False
        self._looping = False
        self._start = 0.0
        self._held = 0.0

    def animation(self) -> Animation:
        """The animation being played, sharing its frames. Switch it with
        `set_animation`, `play`, or `loop`."""
        return self._animation

    def clock(self) -> Clock:
        """The run's clock the animator keeps time by, chosen when it is
        built: `Clock.SCALED`, which the time scale and pause apply to,
        unless built with `Clock.REAL`."""
        return self._clock

    def frame_index(self) -> Int:
        """The frame showing, counted from 0."""
        var count = self._animation.frame_count()
        var passed = self._frames_passed()
        if self._looping:
            return passed % count
        return min(passed, count - 1)

    def write_to[W: Writer](self, mut writer: W):
        # The animation is a shared asset, not printable, so only the
        # playhead shows.
        writer.write("Animator(frame_index=", self.frame_index(), ")")

    def set_animation(mut self, var animation: Animation):
        """Show `animation`, looping: the call to make every frame from the
        branch that decides which animation applies.

        ```mojo
        if self.velocity.x != 0.0:
            self.animator.set_animation(self.run)
        else:
            self.animator.set_animation(self.idle)
        ```

        It never interrupts: a `play` under way runs to its end first, and a
        `pause` holds until `resume`. Calling it every frame, `animation`
        then shows from the first frame that is free to show it. To cut a
        `play` short, call `loop(animation)` or `play(animation)`.

        Naming the animation already held keeps its place: a loop carries
        on, and a finished `play` stays on its last frame. So does the same
        animation at another rate, `run.with(fps=speed)`: a loop carries on
        from where it is, at the new rate. Otherwise (another animation, or
        a stopped animator) it starts `animation` looping from frame 0. Use
        `play` to start a one-shot animation when the event that triggers it
        happens.
        """
        if not self._started:
            self.loop(animation^)
        elif self._paused or self.is_playing() and not self._looping:
            return
        elif not self._animation._shares_frames(animation):
            self.loop(animation^)
        elif self._looping:
            # The same number of frames into the loop, at the new rate.
            var frames = self._seconds() * self._animation._fps
            self._start = self._clock._now() - frames / animation._fps
            self._animation = animation^

    def play(mut self):
        """Play once from frame 0, holding the last frame at the end."""
        self._start = self._clock._now()
        self._started = True
        self._paused = False
        self._looping = False

    def play(mut self, var animation: Animation):
        """Switch to `animation` and play it once from frame 0: restarting
        it if it is the one already held."""
        self._animation = animation^
        self.play()

    def loop(mut self):
        """Play from frame 0, wrapping to the start forever."""
        self.play()
        self._looping = True

    def loop(mut self, var animation: Animation):
        """Switch to `animation` and loop it from frame 0: restarting it if
        it is the one already held. Call `set_animation` to keep a running
        loop's place."""
        self._animation = animation^
        self.loop()

    def pause(mut self):
        """Freeze on the current frame. `resume` continues from here."""
        if self.is_playing():
            self._held = self._seconds()
            self._paused = True

    def resume(mut self):
        """Continue a paused animation without rewinding. Does nothing to
        one that isn't paused: a stopped animator stays stopped, and a
        finished `play` stays finished."""
        if self._paused:
            self._start = self._clock._now() - self._held
            self._paused = False

    def stop(mut self):
        """Halt and rewind to frame 0."""
        self._started = False
        self._paused = False

    def is_playing(self) -> Bool:
        """True while the playhead is advancing: false when stopped, paused,
        or finished."""
        return self._started and not self._paused and not self.is_finished()

    def is_finished(self) -> Bool:
        """True once a `play` has shown its last frame for a frame's length.
        Never true for `loop`."""
        return (
            self._started
            and not self._looping
            and self._frames_passed() >= self._animation.frame_count()
        )

    def _seconds(self) -> Float64:
        """Seconds into the animation: frozen while paused, zero while
        stopped."""
        if not self._started:
            return 0.0
        if self._paused:
            return self._held
        return self._clock._now() - self._start

    def _frames_passed(self) -> Int:
        """Whole frame durations since frame 0, without wrapping."""
        # Never below 0: a clock restarted by a new run is behind an
        # animator started in the last one.
        return max(
            Int(self._seconds() * self._animation._fps + _FRAME_SLACK), 0
        )
