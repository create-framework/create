# Tween

```mojo
struct Tween
```

A value moving from one number to another over a fixed duration.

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

Implements `Copyable`, `Deinitable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Fields

- `start: Float64`: The value at `progress` 0.
- `end: Float64`: The value at `progress` 1.
- `curve: Easing`: The easing curve applied to `progress` to get `value`.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    start: Number,
    end: Number,
    duration: Number,
    curve: Easing = Easing.LINEAR,
    clock: Clock = Clock.SCALED,
    *,
    delay: Number = 0,
)
```

A tween from `start` to `end` over `duration` seconds, timed by `clock`, waiting `delay` seconds after each start before it moves. A `duration` that isn't more than 0, or a `delay` below 0, stops the program.

```mojo
@staticmethod
def __init__(
    out self,
    duration: Number,
    curve: Easing = Easing.LINEAR,
    clock: Clock = Clock.SCALED,
    *,
    delay: Number = 0,
)
```

A tween from 0 to 1: the fraction `Vector.lerp` and `Color.lerp` take, and the form to reach for when animating anything that is not a plain number. It waits `delay` seconds after each start before it moves. A `duration` that isn't more than 0, or a `delay` below 0, stops the program.

## Methods

### `duration`

```mojo
def duration(self) -> Float64
```

Seconds for a full run, start to end.

### `set_duration`

```mojo
def set_duration(mut self, seconds: Number)
```

Take `seconds` for a full run from now on. A run under way keeps the seconds it has already run, so its `progress` jumps to match: half a second into a one-second run is halfway, and becomes a quarter of the way at two seconds. A run already longer than `seconds` finishes at once, and a finished run stays finished, however long `seconds` is. `seconds` must be more than 0, or the program stops.

### `delay`

```mojo
def delay(self) -> Float64
```

Seconds each run waits, holding `start`, before it moves.

### `set_delay`

```mojo
def set_delay(mut self, seconds: Number)
```

Wait `seconds` before moving, from the next `play`, `loop`, or `ping_pong` on: a run already started keeps the delay it started with. `seconds` below 0 stops the program.

### `clock`

```mojo
def clock(self) -> Clock
```

The run's clock the tween keeps time by, chosen when it is built: `Clock.SCALED`, which the time scale and pause apply to, unless built with `Clock.REAL`.

### `value`

```mojo
def value(self) -> Float64
```

The eased value, between `start` and `end`.

### `progress`

```mojo
def progress(self) -> Float64
```

How far through the duration, 0 to 1, *before* easing.

The raw time fraction, so it is what a progress bar wants to render,
and what `value` is derived from. While ping-ponging it runs back down
to 0.

### `play`

```mojo
def play(mut self)
```

Run once from the start, holding `end` at the finish. A tween with a `delay` waits it out first.

### `play_to`

```mojo
def play_to(mut self, end: Number)
```

Run once from the current value to `end`, over the whole `duration`: the way to change where a tween is heading without a jump, even part of the way through a run.

```mojo
# In `update`, with `grow: Tween` built as `Tween(1, 1, 0.2)`:
if hovered != self.hovered:
    self.hovered = hovered
    self.grow.play_to(1.2 if hovered else 1)
```

`start` becomes the current value, and `end` the one given. Like
`play`, it starts a new run each time, and waits out a `delay` first,
so call it when the target changes rather than every frame.

### `loop`

```mojo
def loop(mut self)
```

Run from the start, snapping back and repeating forever.

The snap is visible whenever `start` and `end` differ, which is what
`ping_pong` exists to avoid: reach for this only when the value wraps
naturally, like a rotation through a full turn.

### `ping_pong`

```mojo
def ping_pong(mut self)
```

Run to `end`, back to `start`, forever: the usual way to loop a tween, since it never snaps.

`progress` runs back down on the return leg, so the easing curve is
travelled backwards too and a `Easing.OUT_CUBIC` pulse decelerates into
both ends rather than into one.

### `pause`

```mojo
def pause(mut self)
```

Freeze at the current value. `resume` continues from here. Paused while waiting out its delay, it waits the rest after `resume`.

### `resume`

```mojo
def resume(mut self)
```

Continue a paused tween without rewinding. Does nothing to one that isn't paused: a stopped tween stays stopped, and a finished `play` stays finished.

### `stop`

```mojo
def stop(mut self)
```

Halt and rewind, putting `value` back to `start`.

### `is_playing`

```mojo
def is_playing(self) -> Bool
```

True while the playhead is advancing: false when stopped, waiting out its delay, paused, or finished.

### `is_waiting`

```mojo
def is_waiting(self) -> Bool
```

True while a run waits out its delay: false when stopped, paused, or under way.

In `FrameMode.ON_DEMAND`, ask for frames while this is true as well
as while `is_playing()` is. Without them, a delay on `Clock.SCALED`
stands still while the loop waits. One on `Clock.REAL` passes, but no
frame runs to show the tween moving.

Also true, with or without a delay, for a tween started in one run
and kept for the next, whose clock starts again from 0: the tween
holds `start` until the clock reaches the time it was started at.
`play` starts it afresh.

### `has_started`

```mojo
def has_started(self) -> Bool
```

True once a run has waited out its delay and left `start`, and still true while it is paused or finished. False while stopped and while waiting: the time to leave something with a delay undrawn.

### `is_paused`

```mojo
def is_paused(self) -> Bool
```

True while `pause` holds the tween, until `resume`, `stop`, or another start.

### `is_finished`

```mojo
def is_finished(self) -> Bool
```

True once a `play` reached `end`. Never true for `loop` or `ping_pong`, which have no end to reach.

### `just_finished`

```mojo
def just_finished(self) -> Bool
```

True in the frame a `play` reached `end` in, and false after it: the time to do something once, such as start the next tween. Never true for `loop` or `ping_pong`.
