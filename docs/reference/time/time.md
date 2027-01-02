# Time

```mojo
struct Time
```

The run's time: the frame clock, ticked once per frame by the run loop, its scale and pause, the frame count and rate, and when the loop runs a frame.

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

Implements `Copyable`, `Deinitable`, `Movable`, `Writable`.

## Constructors

```mojo
@staticmethod
def __init__(out self)
```

## Methods

### `delta`

```mojo
def delta(self) -> Float64
```

Seconds of scaled time since the previous frame: multiply motion by this.

Zero while the run's time is paused. A frame longer than 0.1 s counts
as 0.1 s, before the time scale, so a slow frame is never one huge
step. A `set_max_frame_rate` below 20 raises that limit to the length
of two of its frames, so they count in full.

### `elapsed`

```mojo
def elapsed(self) -> Float64
```

Seconds of scaled time accumulated since the first frame: every `delta()` added up, so it falls behind `real_elapsed()` after a slow frame.

### `real_delta`

```mojo
def real_delta(self) -> Float64
```

Seconds of real time since the previous frame, whatever the time scale.

### `real_elapsed`

```mojo
def real_elapsed(self) -> Float64
```

Seconds of real time accumulated since the first frame.

### `every`

```mojo
def every(
    self,
    seconds: Number,
    *,
    since: Number = 0,
    clock: RunClock = RunClock.SCALED,
) -> Bool
```

Whether another `seconds` have passed: `True` in one frame out of each `seconds`, and `False` in the frames between.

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

### `scale`

```mojo
def scale(self) -> Float64
```

How fast scaled time runs against real time. `1.0` unless set.

### `set_scale`

```mojo
def set_scale(mut self, scale: Number)
```

Run the program's time at `scale` times real time: `0.5` is slow motion, `2.0` double speed.

Scales `delta()` and `elapsed()`, and so every `Animator` and `Tween`,
which keep time by them; `real_delta()` and `real_elapsed()` are
untouched, as are audio and recordings. Applies from the next
frame's tick: the frame being drawn keeps the delta it was given. A
negative scale stops the program, since time does not run
backwards, and so does one that isn't finite. A scale of `0.0` stops
time. Use `pause()` to stop it and keep the scale to resume at.

### `is_paused`

```mojo
def is_paused(self) -> Bool
```

Whether scaled time is paused. `False` unless set.

### `set_paused`

```mojo
def set_paused(mut self, paused: Bool)
```

Pause the program's time, or let it run on.

While paused, `delta()` is zero and `elapsed()` holds, so every
`Animator` and `Tween` freezes, and so does anything the program
moves by `delta()`. Real time runs on, for a pause menu to animate
by. Separate from the scale, so resuming returns to the scale that
was set, slow motion included. Applies from the next frame's tick,
like `set_scale`. For a fixed choice, `pause()` and `resume()` read
better.

### `pause`

```mojo
def pause(mut self)
```

Pause the program's time: from the next frame, `delta()` is zero and `elapsed()` holds, so every `Animator` and `Tween` freezes. Real time runs on. See `set_paused`.

### `resume`

```mojo
def resume(mut self)
```

Let the program's time run on after `pause()`, at the scale that was set. Applies from the next frame's tick.

### `frame_count`

```mojo
def frame_count(self) -> Int
```

Frames rendered so far: 1 in `__init__` and in the first `update`, which share frame 1.

### `frame_rate`

```mojo
def frame_rate(self) -> Float64
```

Average frames per second, refreshed about every half second of real time. The scale and pause do not affect it.

Starts at `0.0` and uses the first measurable rate until the first
sample is complete. For one frame's duration, read `real_delta()`.

### `frame_mode`

```mojo
def frame_mode(self) -> FrameMode
```

When the loop runs a frame. `FrameMode.CONTINUOUS` unless set.

### `set_frame_mode`

```mojo
def set_frame_mode(mut self, mode: FrameMode)
```

Run a frame every frame (`FrameMode.CONTINUOUS`, the default), or only when something happens (`FrameMode.ON_DEMAND`).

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

### `max_frame_rate`

```mojo
def max_frame_rate(self) -> Int
```

The frame-rate cap. `0` unless set, meaning uncapped.

### `set_max_frame_rate`

```mojo
def set_max_frame_rate(mut self, fps: Int)
```

Limit the loop to at most `fps` frames per second, or lift the cap with `0`.

A cap tighter than the display's own pacing (vsync, or the CPU
backend's always-on vsync) slows the loop by sleeping at the end of
each frame; a cap looser than it does nothing, since presentation is
already waiting on the display. Not enforced by `run_headless`,
which has no wall clock to cap against. A negative `fps` stops the
program.

### `request_frame`

```mojo
def request_frame(mut self, *, delay: Number = 0)
```

Ask for another frame after this one, without waiting for an event: call it every frame while something moves, such as while a `Tween` plays or waits out its delay (`is_playing()` or `is_waiting()`).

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

### `is_redraw_needed`

```mojo
def is_redraw_needed(self) -> Bool
```

Whether this frame has to be drawn in full in `FrameMode.ON_DEMAND`: the window's size, the pixel density, the design size, or the autoscale changed since the last frame shown, as a change of window mode usually does, so the last image no longer fits. A frame that draws nothing is then cleared rather than kept. Always `False` in `FrameMode.CONTINUOUS`, where every frame is drawn.
