from .animation import Animation
from create.image.image import Image
from create.math.util import wrap
from create.time.clock import Clock

comptime _FRAME_SLACK = 1e-6
"""A hair of a frame, so a clock landing exactly on a frame's start, give or
take floating-point rounding, counts as being on it."""


struct Animator(Copyable, ImplicitlyCopyable, Movable, Writable):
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
    `ping_pong`, or `set_animation`. Two kinds of call drive it:

    - **Commands**, for something that just happened (a key, a hit): `play`
      runs the animation once and holds the last frame, `loop` wraps forever,
      `ping_pong` runs forwards and backwards forever, and all three always
      start from frame 0, with or without a new animation, as `Tween.play`
      and `Audio.play` always start. `pause` freezes where it is and `resume`
      continues from there; `stop` rewinds.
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
    var _ping_pong: Bool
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
        self._ping_pong = False
        self._start = 0.0
        self._held = 0.0

    def animation(self) -> Animation:
        """The animation being played, sharing its frames. Switch it with
        `set_animation`, `play`, `loop`, or `ping_pong`."""
        return self._animation

    def clock(self) -> Clock:
        """The run's clock the animator keeps time by, chosen when it is
        built: `Clock.SCALED`, which the time scale and pause apply to,
        unless built with `Clock.REAL`."""
        return self._clock

    def frame_index(self) -> Int:
        """The frame showing, counted from 0."""
        var count = self._animation.frame_count()
        var passed = Int(self._frames_passed())
        if self._ping_pong:
            # Out and back is one cycle, showing each end once.
            var last = count - 1
            var step = passed % max(2 * last, 1)
            return step if step <= last else 2 * last - step
        if self._looping:
            return passed % count
        return min(passed, count - 1)

    def frame(self) -> Image:
        """The frame showing, as an image: `animation().frame(frame_index())`.
        Cheap: an `Image` copy shares its pixels."""
        return self._animation._frames[][self.frame_index()]

    def progress(self) -> Float64:
        """How far through the animation, from 0 to 1, moving smoothly
        between frames.

        A `play` reaches 1 as it finishes, and a `loop` starts again from 0
        each time round. While ping-ponging it reaches 1 as the last frame
        appears, then runs back down to 0 as the first one does.
        """
        var count = Float64(self._animation.frame_count())
        var passed = self._frames_passed()
        if self._ping_pong:
            if count == 1:
                return 0.0
            var cycle = wrap(passed / (count - 1), 2.0)
            return cycle if cycle <= 1.0 else 2.0 - cycle
        if self._looping:
            return wrap(passed / count, 1.0)
        return min(passed / count, 1.0)

    def write_to[W: Writer](self, mut writer: W):
        # The animation is a shared asset, not printable, so only the
        # playhead shows, and of it the public state only: the loop and
        # direction flags have no reader.
        writer.write(
            "Animator(frame_index=",
            self.frame_index(),
            ", progress=",
            self.progress(),
            ", clock=",
            self._clock,
            ", playing=",
            self.is_playing(),
            ", paused=",
            self._paused,
            ", finished=",
            self.is_finished(),
            ")",
        )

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
        self._ping_pong = False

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

    def ping_pong(mut self):
        """Play from frame 0 to the last frame, back to frame 0, and so on
        forever, showing each end once every time it gets there."""
        self.loop()
        self._ping_pong = True

    def ping_pong(mut self, var animation: Animation):
        """Switch to `animation` and run it forwards and backwards from
        frame 0: restarting it if it is the one already held."""
        self._animation = animation^
        self.ping_pong()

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

    def is_paused(self) -> Bool:
        """True while `pause` holds the animator, until `resume`, `stop`, or
        another start."""
        return self._paused

    def is_finished(self) -> Bool:
        """True once a `play` has shown its last frame for a frame's length.
        Never true for `loop` or `ping_pong`."""
        return (
            self._started
            and not self._looping
            and self._frames_passed() >= Float64(self._animation.frame_count())
        )

    def just_finished(self) -> Bool:
        """True in the frame a `play` finished in, and false after it: the
        time to do something once, such as start the next animation. Never
        true for `loop` or `ping_pong`."""
        if not self.is_finished():
            return False
        # A finished animator is never paused, so it runs on the clock.
        var before = self._clock._previous() - self._start
        return self._frames_in(before) < Float64(self._animation.frame_count())

    def _seconds(self) -> Float64:
        """Seconds into the animation: frozen while paused, zero while
        stopped."""
        if not self._started:
            return 0.0
        if self._paused:
            return self._held
        return self._clock._now() - self._start

    def _frames_passed(self) -> Float64:
        """Frame durations since frame 0, without wrapping."""
        return self._frames_in(self._seconds())

    def _frames_in(self, seconds: Float64) -> Float64:
        """Frame durations in `seconds`: a whole number within `_FRAME_SLACK`
        of a frame's start."""
        var passed = seconds * self._animation._fps
        var nearest = round(passed)
        if abs(passed - nearest) <= _FRAME_SLACK:
            passed = nearest
        # Never below 0: a clock restarted by a new run is behind an
        # animator started in the last one.
        return max(passed, 0.0)
