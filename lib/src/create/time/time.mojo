from std.reflection import call_location

from create.math import Number
from create._running import _check_running
from create._stop import _stop
from .frame_mode import FrameMode
from create.time._time_state import _time


struct Time:
    """The run's time: the frame clock, ticked once per frame by the run
    loop, its scale and pause, the frame count and rate, and when the loop
    runs a frame.

    Two clocks run side by side. **Scaled time**, `delta` and `elapsed`, is
    the program's: the time scale slows or speeds it and pausing stops it
    (`Time.set_scale`, `Time.pause()`), and every
    `Animator` and `Tween` keeps time by it. Move things by `delta` and they
    slow and pause along with the animations. After a slow frame, such as
    one that loads a file, scaled time moves on by at most 0.1 s, so nothing
    leaps ahead. **Real time**, `real_delta` and `real_elapsed`, is the wall
    clock's and ignores all of that, for what must keep going while the
    program's time is paused, like a pause menu.

    Its methods are called on the type, from anywhere: `Time.delta()`. There
    is one clock, the run's, and each run starts it afresh. Outside a run it
    reads zero, and a call that changes it, such as `Time.set_scale`,
    stops the program: call it in `__init__` or `update`.
    """

    @staticmethod
    def delta() -> Float64:
        """Seconds of scaled time since the previous frame: multiply motion by
        this. Zero while the run's time is paused. A frame longer than 0.1 s
        counts as 0.1 s, before the time scale, so a slow frame is never one
        huge step. A `set_max_frame_rate` below 20 raises that limit to the
        length of two of its frames, so they count in full."""
        return _time()[].delta

    @staticmethod
    def elapsed() -> Float64:
        """Seconds of scaled time accumulated since the first frame: every
        `delta` added up, so it falls behind `real_elapsed` after a slow
        frame."""
        return _time()[].elapsed

    @staticmethod
    def real_delta() -> Float64:
        """Seconds of real time since the previous frame, whatever the time
        scale."""
        return _time()[].real_delta

    @staticmethod
    def real_elapsed() -> Float64:
        """Seconds of real time accumulated since the first frame."""
        return _time()[].real_elapsed

    @staticmethod
    def scale() -> Float64:
        """How fast scaled time runs against real time. `1.0` unless set."""
        return _time()[]._scale

    @staticmethod
    @always_inline
    def set_scale(scale: Number):
        """Run the program's time at `scale` times real time: `0.5` is slow
        motion, `2.0` double speed.

        Scales `delta` and `elapsed`, and so every `Animator` and `Tween`,
        which keep time by them; `real_delta` and `real_elapsed` are
        untouched, as are audio and recordings. Applies from the next
        frame's tick: the frame being drawn keeps the delta it was given. A
        negative scale stops the program, since time does not run
        backwards. A scale of `0.0` stops time. Use `pause()` to stop it and
        keep the scale to resume at.
        """
        _check_running("Time.set_scale", call_location())
        if not Float64(scale) >= 0.0:  # NaN included
            _stop(
                "Time.set_scale",
                String("scale must be 0 or more, got ", Float64(scale)),
                call_location(),
            )
        _time()[]._scale = Float64(scale)

    @staticmethod
    def is_paused() -> Bool:
        """Whether scaled time is paused. `False` unless set."""
        return _time()[]._paused

    @staticmethod
    @always_inline
    def set_paused(paused: Bool):
        """Pause the program's time, or let it run on.

        While paused, `delta` is zero and `elapsed` holds, so every
        `Animator` and `Tween` freezes, and so does anything the program
        moves by `delta`. Real time runs on, for a pause menu to animate
        by. Separate from the scale, so resuming returns to the scale that
        was set, slow motion included. Applies from the next frame's tick,
        like `set_scale`. For a fixed choice, `pause()` and `resume()` read
        better.
        """
        _check_running("Time.set_paused", call_location())
        _time()[]._paused = paused

    @staticmethod
    @always_inline
    def pause():
        """Pause the program's time: from the next frame, `delta` is zero
        and `elapsed` holds, so every `Animator` and `Tween` freezes. Real
        time runs on. See `set_paused`."""
        _check_running("Time.pause", call_location())
        _time()[]._paused = True

    @staticmethod
    @always_inline
    def resume():
        """Let the program's time run on after `pause()`, at the scale that
        was set. Applies from the next frame's tick."""
        _check_running("Time.resume", call_location())
        _time()[]._paused = False

    @staticmethod
    def frame_count() -> Int:
        """Frames rendered so far: 1 in `__init__` and in the first `update`,
        which share frame 1."""
        return _time()[]._frame_count

    @staticmethod
    def frame_rate() -> Float64:
        """Average frames per second, refreshed about every half second of
        real time. The scale and pause do not affect it.

        Starts at `0.0` and uses the first measurable rate until the first
        sample is complete. For one frame's duration, read `real_delta`.
        """
        return _time()[]._frame_rate

    @staticmethod
    def frame_mode() -> FrameMode:
        """When the loop runs a frame. `FrameMode.CONTINUOUS` unless set."""
        return _time()[]._frame_mode

    @staticmethod
    @always_inline
    def set_frame_mode(mode: FrameMode):
        """Run a frame every frame (`FrameMode.CONTINUOUS`, the default), or
        only when something happens (`FrameMode.ON_DEMAND`).

        In `ON_DEMAND`, the loop waits once `update` returns, using no CPU or
        GPU, until there is an event (a key, the mouse, a gamepad, the
        window) or a frame was asked for with `request_frame()`. A frame
        whose `update` draws nothing keeps the last image on screen, unless
        `is_redraw_needed()`. The time spent waiting is left out of `delta`
        and `elapsed`, as a pause is, so no animation jumps ahead after a
        wait; `real_elapsed` counts it.

        A running recording runs every frame, whatever the mode, and so does
        a run limited to a number of frames (`RunSettings.frames`).
        `set_max_frame_rate` still caps the frames that run, and
        `run_headless` ignores the mode. Applies once the frame returns.
        """
        _check_running("Time.set_frame_mode", call_location())
        _time()[]._frame_mode = mode

    @staticmethod
    def max_frame_rate() -> Int:
        """The frame-rate cap. `0` unless set, meaning uncapped."""
        return _time()[]._max_frame_rate

    @staticmethod
    @always_inline
    def set_max_frame_rate(fps: Int):
        """Limit the loop to at most `fps` frames per second, or lift the
        cap with `0`.

        A cap tighter than the display's own pacing (vsync, or the CPU
        backend's always-on vsync) slows the loop by sleeping at the end of
        each frame; a cap looser than it does nothing, since presentation is
        already waiting on the display. Not enforced by `run_headless`,
        which has no wall clock to cap against. A negative `fps` stops the
        program.
        """
        _check_running("Time.set_max_frame_rate", call_location())
        if fps < 0:
            _stop(
                "Time.set_max_frame_rate",
                String("fps must be 0 or more, got ", fps),
                call_location(),
            )
        _time()[]._max_frame_rate = fps

    @staticmethod
    @always_inline
    def request_frame():
        """Ask for another frame after this one, without waiting for an
        event: call it every frame while something moves, such as while a
        `Tween` plays. Works in `__init__` too. No effect in
        `FrameMode.CONTINUOUS`, which runs every frame anyway."""
        _check_running("Time.request_frame", call_location())
        _time()[]._frame_requested = True

    @staticmethod
    def is_redraw_needed() -> Bool:
        """Whether this frame has to be drawn in full in
        `FrameMode.ON_DEMAND`: the window's size, the pixel density, the
        design size, or the autoscale changed since the last frame shown, as
        a change of window mode usually does, so the last image no longer
        fits. A frame that draws nothing is then cleared rather than kept.
        Always `False` in `FrameMode.CONTINUOUS`, where every frame is
        drawn."""
        return (
            _time()[]._frame_mode == FrameMode.ON_DEMAND
            and _time()[]._redraw_needed
        )
