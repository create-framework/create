# Tweens

A tween moves a number from one value to another over a set time: a menu sliding in from the edge of
the screen, a coin fading out once collected, a button growing slightly when the pointer is over it.
The name comes from animation, where the frames *in between* two key poses are called in-betweens.
This page explains how to build a tween, play it, and use it to move things that aren't plain
numbers.

## Building and playing a tween

`Tween(start, end, duration, curve)` moves from `start` to `end` over `duration` seconds, shaped by
an easing curve. A tween does nothing until it is played, and `tween.value()` is where it is now:

```mojo
# In `__init__`, building the `slide` field:
var slide = Tween(-300, 0, 0.5, Easing.OUT_BACK)  # from -300 to 0 over half a second

# In `update`:
if app.input.just_pressed(Key.SPACE):
    self.slide.play()
canvas.rectangle((self.slide.value(), 0), 100, 100)
```

The **easing curve** decides how the value travels between its two ends: at an even speed
(`Easing.LINEAR`, the default), starting slowly and speeding up, slowing down at the end, or
overshooting and settling back, as `OUT_BACK` does above. The curves, and what each one looks like,
are explained in [Easing](../math/easing.md).

## Controlling a tween

| Call | What it does |
|---|---|
| `play()` | Runs once from the start, and holds the end value when it gets there |
| `play_to(end)` | Runs once from the current value to a new end |
| `loop()` | Runs from the start over and over, jumping back to the start each time |
| `ping_pong()` | Runs to the end, back to the start, and so on forever |
| `pause()` | Freezes where it is |
| `resume()` | Continues from where it was paused, and does nothing to a tween that isn't paused |
| `stop()` | Stops and rewinds, so `value()` is the start value again |

`play`, `loop`, and `ping_pong` always start from the beginning, so call them once, when the tween
should start, such as on a key press. Called every frame, they would keep it stuck at its start.

`play_to` changes where a tween is heading without a jump. A button that grows under the pointer may
be left while it is still growing, and has to shrink from the size it has reached:

```mojo
# In `__init__`, building the `grow` field, which starts at 1 and stays there:
var grow = Tween(1, 1, 0.2, Easing.OUT_CUBIC)

# In `update`, when the pointer comes onto the button or leaves it:
if hovered != self.hovered:
    self.hovered = hovered
    self.grow.play_to(1.2 if hovered else 1)
```

The tween's `start` becomes the value it had and its `end` the one given, and the run takes the
whole duration. Like `play`, it starts a new run each time, so call it when the target changes.

`loop` jumps back to the start each time round. The jump shows, unless the value wraps round
naturally, as an angle making full turns does. To go back and forth smoothly, such as a gently
pulsing glow, use `ping_pong`.

Reading a tween back:

- `value()` is the current value, eased, between `start` and `end`.
- `progress()` is how far through its duration it is, from 0 to 1, before easing. It is what a
  progress bar should show.
- `is_playing()` is whether it is moving right now, and `is_finished()` whether a `play` has reached
  its end. A looping tween never finishes.
- `just_finished()` is true only in the frame a `play` reaches its end in, so it is where to do
  something once, such as starting the next tween.
- `has_started()` is whether it has left its start: true from then on while it plays, while it is
  paused, and once it finishes, and false while it is stopped or waiting out a delay.
- `is_waiting()` is whether it is waiting out a delay before it moves (below).
- `is_paused()` is whether `pause()` is holding it.
- `duration()` is how many seconds a run takes. `set_duration(seconds)` changes it, even while the
  tween runs: the seconds already run stay the same, so its progress jumps to match. A run already
  longer than that finishes at once, and one that has finished stays finished.

A duration that isn't more than 0 stops the program: a run has to take some time.

## Waiting before starting

`delay=` makes a tween wait a number of seconds after each `play()`, `loop()`, or `ping_pong()`
before it moves, holding its start value meanwhile. A looping tween waits once, before its first
run, not before every one. Giving several tweens different delays and playing them all at once
starts them one after another:

```mojo
# In `__init__`, building the `drops` field: each drop falls a tenth of a second after the last.
var drops = List[Tween]()
for i in range(5):
    drops.append(Tween(-50, 400, 0.8, Easing.OUT_BOUNCE, delay=0.1 * Float64(i)))

# In `update`, when the drops should fall:
for ref drop in self.drops:
    drop.play()
```

While a tween waits, `has_started()` is false, so a program can leave the thing it animates undrawn
until it appears. `delay()` is how long it waits, and `set_delay(seconds)` changes that from the
next start on. A delay below 0 stops the program.

A waiting tween isn't playing yet: `is_playing()` is false and `is_waiting()` is true. A program
that [runs frames only when something happens](time.md#running-frames-only-when-something-happens)
has to ask for frames during both.

## Tweening other things

`Tween(duration, curve)`, given only a duration, runs from 0 to 1. That is the fraction the `lerp`
methods take, so one tween can move a position, a colour, or anything else that can be mixed:

```mojo
# In `__init__`:
var slide = Tween(0.3, Easing.OUT_CUBIC)

# In `update`: move from one point to another, and fade between two colours.
var position = self.from_position.lerp(self.to_position, self.slide.value())
canvas.fill(Color.RED.lerp(Color.BLUE, self.slide.value()))
```

What `lerp` does, and why it is so useful, is explained in
[Interpolation](../math/interpolation.md).

## Tweens and time

Nothing needs to update a tween each frame. It remembers when it was started and works out its value
from the run's clock whenever it is asked. So it follows the run's time: it slows down with
`app.time.set_scale` and stops while `app.time.is_paused()` is true. A tween that must keep moving
while the game is paused, such as one in the pause menu itself, is built on real time instead, with
`clock=Clock.REAL` (see [Slowing and pausing time](time.md#slowing-and-pausing-time)). `clock()`
reads back which clock a tween was built on.

Each thing being animated owns its own `Tween`, kept as a field. Tweens are cheap: a whole tween is
a few numbers. Animating a sprite through the frames of a sprite sheet is a different job, done by
an `Animator` (see [Animations](animations.md)).
