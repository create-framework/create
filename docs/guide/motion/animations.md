# Animations

A sprite comes alive by showing a sequence of pictures one after another, quickly enough that the
eye sees movement, as in a flip book: a character's legs moving as it walks, a coin turning, a flag
waving. This page explains how to make an animation from a sprite sheet or a folder of images and
how to play it. Moving a value smoothly from one number to another, such as sliding a menu in, is a
different job, done by a [Tween](tweens.md).

## Animations and animators

Two types share the work. An **`Animation`** is the artwork: a sequence of frames, and the rate they
play at. An **`Animator`** is one character's place in an animation: which animation it is showing,
and how far through it is. Two enemies can share one walk animation and still each be at their own
point in the walk, because each has an animator of its own. `canvas.image` draws an animator's
current frame:

```mojo
# In `__init__`, building the `idle`, `run` and `animator` fields:
var sheet = Image.load("assets/character.png")
var idle = Animation.from_sheet(sheet, 32, 32, start=0, count=4, fps=6.0)
var run = Animation.from_sheet(sheet, 32, 32, start=4, count=4, fps=12.0)
var animator = Animator(idle)

# In `update`, with `velocity` and `position` fields:
if self.velocity.x != 0:
    self.animator.set_animation(self.run)
else:
    self.animator.set_animation(self.idle)
canvas.image(self.animator, self.position, 128, 128)
```

## Making an animation

There are three ways to make an animation. Each takes an `fps=`, the frames per second it plays at,
which is 12 by default. The rate belongs to the artwork, so it is set on the animation rather than
the animator.

- A **sprite sheet** is one image holding all the frames side by side in a grid, as many artists
  deliver them. `Animation.from_sheet(sheet, frame_width, frame_height, start=, count=)` cuts the
  frames out of one. Its cells are numbered from 0, left to right and then top to bottom, so one
  sheet can hold several animations, as above.
- A **folder** of images, one per frame: `Animation.from_folder(path)` loads every image in the
  folder, in natural order: the names are compared from the start, character by character, except
  that numbers in them are compared by value, so `walk_2.png` comes before `walk_10.png`. Name the
  frames alike apart from their number, such as `walk_1.png` to `walk_12.png`: `walk10.png` would
  come before `walk_2.png`, since `1` comes before `_`.
- A **list** of images already loaded: `Animation(frames)` takes a `List[Image]`.

`animation.fps()` reads the rate back, and `animation.duration()` is how many seconds it takes to
show every frame once. An animation never changes once made, so to play the same frames at another
rate, make another: `walk.with(fps=24)` shares `walk`'s frames rather than copying them. An animator
keeps its place when `set_animation` gives it the same frames at another rate, so a walk can follow
the character's speed: `animator.set_animation(walk.with(fps=speed / 10))`. A rate that isn't more
than 0 stops the program, as an empty list of frames does.

## Playing an animation

An animator starts stopped, on frame 0. There are two ways to drive it, for two kinds of situation:

- **Call `set_animation(animation)` every frame to choose what should be showing.** Setting the same
  animation keeps its place, and a stopped animator or one switching to a different animation starts
  looping from frame 0. It never interrupts: an animation started with `play` runs to its end first,
  and a paused animator stays paused. So an attack can be played once on a key press, with
  `set_animation` still called every frame for the walk that follows it.
- **Commands, for something that just happened**, such as a key press or a hit: `play(animation)`
  plays once and holds the last frame; `loop(animation)` loops forever; `ping_pong(animation)` runs
  forwards, then backwards, and so on forever, as a pendulum swings. All three always start from
  frame 0, so calling them every frame keeps the animation stuck on its first frame. Without an
  argument they restart the animation already held. `pause()` freezes it, `resume()` continues from
  there, and `stop()` rewinds to frame 0. `resume()` does nothing to an animator that isn't paused.

Reading an animator back:

- `animation()` is the selected animation.
- `frame_index()` is the number of the frame showing, counted from 0, and `frame()` is that frame as
  an `Image`.
- `progress()` is how far through the animation it is, from 0 to 1. During a `ping_pong` it runs up
  to 1 and back down to 0.
- `is_playing()` is whether it is advancing, and `is_paused()` whether `pause()` is holding it.
- `is_finished()` is whether a `play` has finished, such as when a character can start its next
  move. A `loop` or a `ping_pong` never finishes.
- `just_finished()` is true only in the frame a `play` finishes in, so it is where to do something
  once, such as removing an explosion that has burnt out.

## Animations and time

Nothing needs to update an animator each frame. It works out its frame from the run's clock whenever
it is asked. It follows changes made with `app.time.set_scale` and `app.time.set_paused` (see
[Slowing and pausing time](time.md#slowing-and-pausing-time)). Use `Animator(animation,
clock=Clock.REAL)` for a pause menu's own animations, which need to keep playing while the game is
paused.

See [lib/examples/animations](../../../lib/examples/animations/main.mojo).
