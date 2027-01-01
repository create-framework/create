# Animator

```mojo
struct Animator
```

The playhead over one `Animation`.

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

Implements `Copyable`, `Deinitable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constructors

```mojo
@staticmethod
def __init__(out self, var animation: Animation, clock: Clock = Clock.SCALED)
```

Hold `animation`, stopped on frame 0, to play it timed by `clock`.

An animator always has an animation, so there is no empty state to
guard against when rendering.

## Methods

### `animation`

```mojo
def animation(self) -> Animation
```

The animation being played, sharing its frames. Switch it with `set_animation`, `play`, `loop`, or `ping_pong`.

### `clock`

```mojo
def clock(self) -> Clock
```

The run's clock the animator keeps time by, chosen when it is built: `Clock.SCALED`, which the time scale and pause apply to, unless built with `Clock.REAL`.

### `frame_index`

```mojo
def frame_index(self) -> Int
```

The frame showing, counted from 0.

### `frame`

```mojo
def frame(self) -> Image
```

The frame showing, as an image: `animation().frame(frame_index())`. Cheap: an `Image` copy shares its pixels.

### `progress`

```mojo
def progress(self) -> Float64
```

How far through the animation, from 0 to 1, moving smoothly between frames.

A `play` reaches 1 as it finishes, and a `loop` starts again from 0
each time round. While ping-ponging it reaches 1 as the last frame
appears, then runs back down to 0 as the first one does.

### `set_animation`

```mojo
def set_animation(mut self, var animation: Animation)
```

Show `animation`, looping: the call to make every frame from the branch that decides which animation applies.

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

### `play`

```mojo
def play(mut self)
```

Play once from frame 0, holding the last frame at the end.

```mojo
def play(mut self, var animation: Animation)
```

Switch to `animation` and play it once from frame 0: restarting it if it is the one already held.

### `loop`

```mojo
def loop(mut self)
```

Play from frame 0, wrapping to the start forever.

```mojo
def loop(mut self, var animation: Animation)
```

Switch to `animation` and loop it from frame 0: restarting it if it is the one already held. Call `set_animation` to keep a running loop's place.

### `ping_pong`

```mojo
def ping_pong(mut self)
```

Play from frame 0 to the last frame, back to frame 0, and so on forever, showing each end once every time it gets there.

```mojo
def ping_pong(mut self, var animation: Animation)
```

Switch to `animation` and run it forwards and backwards from frame 0: restarting it if it is the one already held.

### `pause`

```mojo
def pause(mut self)
```

Freeze on the current frame. `resume` continues from here.

### `resume`

```mojo
def resume(mut self)
```

Continue a paused animation without rewinding. Does nothing to one that isn't paused: a stopped animator stays stopped, and a finished `play` stays finished.

### `stop`

```mojo
def stop(mut self)
```

Halt and rewind to frame 0.

### `is_playing`

```mojo
def is_playing(self) -> Bool
```

True while the playhead is advancing: false when stopped, paused, or finished.

### `is_paused`

```mojo
def is_paused(self) -> Bool
```

True while `pause` holds the animator, until `resume`, `stop`, or another start.

### `is_finished`

```mojo
def is_finished(self) -> Bool
```

True once a `play` has shown its last frame for a frame's length. Never true for `loop` or `ping_pong`.

### `just_finished`

```mojo
def just_finished(self) -> Bool
```

True in the frame a `play` finished in, and false after it: the time to do something once, such as start the next animation. Never true for `loop` or `ping_pong`.
