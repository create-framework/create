# Time

Anything that moves on the screen moves over time, and a program needs to know how much time has
passed to move it at the right speed. This page explains the run's clock and how to move things by
it, doing something every few seconds, frames and the frame rate, running frames only when something
happens, slowing and pausing time, and the computer's own clock, for showing the date and time.
Moving a value smoothly from one number to another is in [Tweens](tweens.md).

## Moving by time

How many frames a program draws each second, its **frame rate**, depends on the computer and the
display: often 60, but 30 on a slow machine, and 144 on a fast display. Something moved 5 units
every frame would therefore move more than twice as fast on one computer as on another.

So **move things by time, in seconds**, rather than by a fixed step each frame. `app.time.delta()`
is the seconds since the last frame. Multiplying a speed, in units a second, by it gives how far to
move this frame, so things move at the same speed at any frame rate:

```mojo
# In `update`:
self.position = self.position + self.velocity * app.time.delta()  # velocity in units a second
```

**A slow frame counts as at most 0.1 seconds.** Now and then a frame takes far longer than the rest,
such as one that loads a large file. If `delta()` were that long, everything would take one huge
step: a ball could jump through a wall. So `delta()` is never more than 0.1 seconds at normal speed.
After a slow frame, the program runs slow for a moment, then carries on from where it was. A program
whose every frame takes longer than that runs in slow motion.

`app.time.elapsed()` is the seconds since the run started. Use it for what is worked out afresh from
the time every frame rather than moved a step at a time, such as an angle that keeps turning:
`canvas.rotate(app.time.elapsed())`.

**Every duration in Create is in seconds**, as a `Float64`: the clock's readings, a `Tween`'s
duration, and a rumble's length alike. To show one in milliseconds, multiply it by 1000:
`app.time.elapsed() * 1000`.

## The run's clock

The loop advances `app.time` before each `update`. It is zero in `__init__`, and headless runs
advance it a fixed 16 ms a frame, so a test sees the same times every run. It has two clocks side by
side:

| Reading | What it is |
|---|---|
| `delta()`, `elapsed()` | **Scaled time**: the program's, which the time scale slows, a pause stops (below), and a slow frame moves on by at most 0.1 seconds |
| `real_delta()`, `real_elapsed()` | **Real time**: the seconds that actually passed, whatever the scale or pause |

`elapsed()` adds up every `delta()`, so it falls behind `real_elapsed()` after a slow frame. Use
`real_elapsed()` for what has to keep to the clock on the wall, such as a stopwatch.

Every `Animator` and `Tween` keeps time by `elapsed()`, unless it is built on real time (below).
Nothing needs to update one each frame: each works out where it is from the run's clock whenever it
is asked.

## Doing something every few seconds

`app.time.every(2)` is `True` in one frame every two seconds, and `False` in all the frames between:

```mojo
# In `update`:
if app.time.every(2):
    self.add_enemy()
```

Don't count frames for this, as in `app.time.frame_count() % 120 == 0`: how long 120 frames take
depends on the frame rate.

**The seconds are counted from the start of the run**, so everything that asks for `every(2)` acts
in the same frame. Pass `since=` to count from another moment, such as the one an enemy appeared at,
so that each enemy shoots to its own beat. The first `True` comes that many seconds after it:

```mojo
# In `update`, with a list of `enemies`, each with the `app.time.elapsed()` it `appeared_at`:
for enemy in self.enemies:
    if app.time.every(1.5, since=enemy.appeared_at):
        self.shoot_from(enemy.position)
```

It slows and pauses with the program's time. Pass `clock=RunClock.REAL` to keep to real time
instead, such as for saving every minute. It is `True` at most once a frame, so an interval shorter
than a frame gives `True` in every frame. An interval that isn't more than 0 stops the program.

**To do something once, after a while**, keep the time it is due:

```mojo
# In `update`, with a `respawn_at: Float64` field:
if self.just_died():
    self.respawn_at = app.time.elapsed() + 3
```

It is due once `app.time.elapsed() >= self.respawn_at`. When something should move or fade
meanwhile, use a [`Tween`](tweens.md), which also says when it is finished.

## Frames

- `app.time.frame_count()` is the number of the frame being drawn: 1 in `__init__` and in the first
  `update`, which share the first frame.
- `app.time.frame_rate()` is the average frames per second, refreshed about every half second of
  real time. It starts at 0 and shows the first measurable rate while the first sample fills. For an
  overlay, `String(Int(round(app.time.frame_rate())), " FPS")` rounds the displayed value to a whole
  number. For the duration of a single frame, use `app.time.real_delta()`.
- `app.time.set_max_frame_rate(30)` limits the program to at most 30 frames a second, and `0`, the
  default, removes the limit. Most displays already hold a program to their own refresh rate, often
  60 frames a second, so a limit below that slows the program down to the limit, and one above it
  changes nothing. It applies when `update` returns, and headless runs ignore it. A negative limit
  stops the program. With fewer than 20 frames a second, `delta()` can be as long as two of those
  frames rather than 0.1 seconds, so things still move at full speed.

## Running frames only when something happens

**By default, the loop runs a frame every frame**, whether anything changed or not. That suits a
game, where something moves all the time. A program that changes only when the user does something,
such as a tool built with [widgets](../ui/widgets.md), a still picture or a chart, uses the
computer's CPU or graphics card for nothing between those moments, which drains a laptop's battery
and spins up its fan. Two things save that work, and the second builds on the first:

1. **Waiting for something to happen**, with one call in `__init__`: the loop runs no frames while
   nothing happens. This is all most programs need.
2. **Drawing only on a change**, a way of writing `update`: the program also skips drawing the
   frames where something happened but nothing it shows changed, such as a move of the mouse over
   empty space. It works only while the loop waits for something to happen.

### Waiting for something to happen

`app.time.set_frame_mode(FrameMode.ON_DEMAND)` runs a frame only when something happens. Once
`update` returns, the loop waits, using no CPU or graphics card, until there is an event: a key, the
mouse, a gamepad, or the window being resized, uncovered, or closed. Then it runs the next frame as
usual, so a program that draws its whole scene in every `update` keeps working as it is.
`app.time.frame_mode()` reads the mode back, and `FrameMode.CONTINUOUS` returns to a frame every
frame:

```mojo
# In `__init__`:
app.time.set_frame_mode(FrameMode.ON_DEMAND)
```

**Ask for frames while something moves.** A `Tween` or an `Animator` moves with no event to wake the
loop, so while one plays, `app.time.request_frame()` asks for another frame after this one:

```mojo
# In `update`, with a `tween: Tween` field:
if self.tween.is_playing() or self.tween.is_waiting():
    app.time.request_frame()
```

`is_waiting()` is for a tween with a [delay](tweens.md#waiting-before-starting), which isn't playing
until the delay is over. The delay passes only while frames run, so without it the tween would never
start. A tween on `RunClock.REAL` is different: its delay passes while the loop waits, but without a
frame nothing shows the tween moving, so it needs `is_waiting()` too. An `Animator` has no delay, so
`is_playing()` is enough for one.

**Ask for a frame later with a delay.** `app.time.request_frame(delay=1)` runs the next frame one
second after this one, and the program uses nothing until then. That suits what changes now and
then, such as a clock that shows the minutes, or a message that disappears after a while:

```mojo
# In `update`, with a `message_until: Float64` field, a time on the real clock:
var left = self.message_until - app.time.real_elapsed()
if left > 0:
    canvas.text("Saved", (0, 0))
    app.time.request_frame(delay=left)
```

An event can run a frame sooner, and **a request lasts only until the next frame**, so ask in every
frame that still needs one, as the example does. The delay is in real time, so pausing doesn't hold
it up, and a negative one stops the program.

`request_frame` works in `__init__` too, and has no effect in `CONTINUOUS`, which runs every frame
anyway. Widgets ask for the frames they need by themselves, such as a text field's caret blinking
(see [Widgets](../ui/widgets.md#running-on-demand)).

- **Time stops while the loop waits.** The time spent waiting is left out of `app.time.delta()` and
  `elapsed()`, as a pause leaves it out: the first frame after a wait moves things on only by the
  time the loop was running, so no tween or animator jumps ahead. `real_delta()` and
  `real_elapsed()` count it, since they are the seconds that actually passed. So
  `app.time.frame_rate()` reads low while little happens, which is true.
- **A change made after drawing shows from the next frame**, which an on-demand loop runs only for
  the next event. Ask for it with `app.time.request_frame()`, or make the change before drawing. A
  `UI` asks for it itself when a widget is clicked or changed, so a change made in response to one
  shows at once. The loop also runs the next frame by itself after a change of the design size,
  autoscale, or pixel density, which applies from that frame.
- **When the window is covered and uncovered**, the loop shows the last image again by itself,
  without running `update`.
- **A recording runs every frame** while it records, whatever the mode, and so does a run limited to
  a number of frames, with `frames=` or `--frames` (see [Settings as a
  value](../basics/programs.md#settings-as-a-value)). `frame_mode()` still reads back the mode you
  set.
- **`set_max_frame_rate` still caps** the frames that run, and headless runs ignore the mode, as
  they ignore the window's settings.

### Drawing only on a change

A program that draws its whole scene in every `update`, as most do, still draws a full frame for
every event, such as every move of the mouse, and saves only while nothing happens. Waking up and
running `update` costs little; drawing the frame is what costs. So to save on those frames too, draw
only when something you show has changed.

**In `ON_DEMAND`, a frame that draws nothing keeps the last image.** When `update` draws nothing,
the loop leaves the last frame on the screen instead of clearing it to grey, and doesn't draw it
again. That is what makes skipping a frame's drawing safe. Keep a field that says whether anything
changed, and draw when it is set:

```mojo
# In `update`, with `changed: Bool` and `slider: Slider` fields:
self.slider.update(app, canvas)
if self.slider.just_changed():
    self.changed = True
if self.changed or app.time.is_redraw_needed():
    canvas.background(Color.WHITE)
    canvas.draw(self.slider)
    self.changed = False
```

Anything drawn counts, `canvas.background` included, and so do the canvas settings that change the
frame, such as `canvas.set_antialiasing`.

**A frame that keeps the last image is paced like one that draws.** The loop runs no more of them a
second than the display shows images, or than `set_max_frame_rate` allows, if that is fewer. So a
quick stream of events, such as a fast mouse moved over the window, runs at most one frame for each
image the display shows, not one for every event.

**In `CONTINUOUS`, a frame that draws nothing is cleared**, as it always is, so drawing only on a
change shows a grey screen between changes. Use it with `ON_DEMAND`. (With the autoclear off, every
frame starts from the last one's pixels in either mode, so nothing is cleared; see [The
background](../drawing/canvas.md#the-background).)

**A change of the window's size has to be drawn.** After the window is resized, or the pixel
density, design size, or autoscale changes, the last image no longer fits the window.
`app.time.is_redraw_needed()` is then `True` for a frame, and if that frame draws nothing, it is
cleared rather than kept, so check it beside your own field, as above. Under `Autoscale.EXTEND` or
`OFF`, the canvas's edges move with the window, so only the program can lay out the new frame. It is
always `False` in `CONTINUOUS`, where every frame is drawn anyway.

**A program with widgets draws them every `update`.** A `UI` wakes the loop by itself when it needs
to, such as for a caret's blink or a tooltip's delay, but with no event the program can see, so a
field of its own can't tell that the frame should be drawn. Waiting for something to happen still
saves every frame between them.

## Slowing and pausing time

`delta()` and `elapsed()` are **scaled time**: `app.time.set_scale(0.5)` runs them at half speed,
and `app.time.pause()` stops them: `delta()` reads zero until `app.time.resume()`. Time doesn't run
backwards, so a negative scale stops the program, and so does an infinite one. What moves by
`delta()`, and every animator and tween, slows and stops together, so slow motion and a pause screen
are one call each.

`app.time.set_paused(paused)` takes a condition, so one key can pause and resume:

```mojo
# In `update`:
if app.input.just_pressed(Key.P):
    app.time.set_paused(not app.time.is_paused())
self.position = self.position + self.velocity * app.time.delta()  # holds while paused
```

The pause is separate from the scale, so unpausing returns to the scale that was set, slow motion
included. Both apply from the next frame. The scale multiplies `delta()` after a slow frame has been
limited, so at double speed `delta()` is at most 0.2 seconds. **Real time**, `app.time.real_delta()`
and `real_elapsed()`, ignores both, for what must keep moving while the program's time stands still.
`app.time.frame_rate()`, recordings, and audio run on real time.

An animator or tween keeps time by scaled time unless it is built on real time, as a pause menu's
own animations must be to keep moving while the game behind them is paused:

```mojo
# In `__init__`:
var blink = Tween(0.6, Easing.IN_OUT_SINE, clock=RunClock.REAL)
var cursor = Animator(cursor_animation, clock=RunClock.REAL)
```

A `Tween` given only a duration, as `blink` is, runs from 0 to 1.

**A `RunClock` can be read on its own too.** `RunClock.SCALED.now()` is the same time as
`app.time.elapsed()`, and `RunClock.REAL.now()` the same as `app.time.real_elapsed()`. Use them in a
part of a program that isn't handed the `app`, such as an enemy that works out how long ago it was
hit.

## The date and time

`DateTime.now()` reads the computer's local date and time, as of the moment it is called, into the
fields `year`, `month`, `day`, `hour`, `minute`, `second`, and `millisecond`. Call it once a frame
and read every field from that one reading. Calling it again for each field could give fields from
either side of a change, such as a minute from just before the hour turns and an hour from just
after it:

```mojo
# In `update`:
var now = DateTime.now()
canvas.text(String(now.hour) + " o'clock", (0, 0))
```

It has nothing to do with the run's clock: pausing or scaling time doesn't change it. See
[lib/examples/clock](../../../lib/examples/clock/main.mojo).

**A `DateTime` can be built by hand**, such as for a countdown's target: `DateTime(2027, 1, 1)` is
midnight at the start of 2027, and the hour, minute, second, and millisecond can follow the day.
`now.with(...)` is a copy with some fields changed, so `now.with(hour=0, minute=0, second=0,
millisecond=0)` is the midnight that started today.

**`now.add(...)` is a later date and time**, or an earlier one for amounts below 0, and it always
gives a date the calendar has:

```mojo
# In `update`:
var now = DateTime.now()
var tomorrow = now.add(days=1)
var last_month = now.add(months=-1)
var alarm = now.add(hours=1.5)
```

- `years`, `months`, and `days` move the date and keep the time of day. When the new month is too
  short for the day, it becomes the month's last: a month after 31 January is 28 February.
- `hours`, `minutes`, and `seconds` are time that passes, and can be fractions. On a night the
  clocks change, 24 hours later isn't the same time of day as 1 day later.

**`now.days_until(other)` counts the days between two dates**, whatever their times of day: 1 when
`other` is tomorrow, and below 0 when it is in the past. So it is the number a countdown shows:

```mojo
# In `update`, with a `new_year: DateTime` field set to `DateTime(2028, 1, 1)`:
var days = DateTime.now().days_until(self.new_year)
canvas.text(String(days) + " days to go", (0, 0))
```

**A reading can say more than its fields:**

- `now.weekday()` is the day of the week, from `DateTime.SUNDAY` (0) to `DateTime.SATURDAY` (6).
- `now.day_of_year()` counts the days from 1 January, which is 1, so it makes a seed that changes
  once a day: `Random(now.year * 1000 + now.day_of_year())`.
- `now.time_of_day()` is the seconds since midnight, milliseconds included, as a `Float64` that
  moves smoothly, for a clock's hands or a sky that follows the real day.

**`now.format(pattern)` writes a reading as text**, with the codes of C's `strftime`: `%Y` is the
year, `%m` the month, `%d` the day, `%H`, `%M`, and `%S` the hour, minute, and second, `%A` and `%B`
the weekday's and the month's names, and `%I` and `%p` the hour on a 12-hour clock with `AM` or
`PM`. Each number but the year has two digits, with a zero in front where it needs one, and a `-`
after the `%` leaves the zero out. The API reference for `DateTime.format` lists every code.

```mojo
# In `update`:
var now = DateTime.now()
canvas.text(now.format("%H:%M:%S"), (0, 40))  # 14:07:09
canvas.text(now.format("%A %-d %B %Y"), (0, 0))  # Saturday 5 September 2026
```

`DateTime.month_names()` and `DateTime.weekday_names()` are the names as lists, in English, from
January and from Sunday, such as for a `Dropdown` of months or a calendar's header. Given
`short=True`, they are three letters long: `Jan`, `Sun`.

These stop the program when the reading has a field outside its range, such as a month of 13 in a
`DateTime` built by hand.

**Two readings compare by their date and time**, from the year down to the millisecond, so `if
DateTime.now() >= self.deadline:` asks whether the deadline has passed, and `==` whether two show
the same date and time. A `DateTime` doesn't keep the time zone's offset, so in the hour the clocks
repeat when summer time ends, a reading from the second pass can compare as earlier than one from
the first.

**`now.timestamp()` is the moment as one number**, its Unix time: the seconds since the start of
1970 in UTC, milliseconds included. One number sorts and subtracts as the moments do, so it is what
to keep in a save file, and `DateTime.from_timestamp(seconds)` reads it back as a local date and
time. The difference of two is the seconds between them, such as for a countdown to the second:

```mojo
# In `update`, with a `deadline: DateTime` field:
var left = self.deadline.timestamp() - DateTime.now().timestamp()
canvas.text(String(Int(left)) + " seconds to go", (0, 0))
```

**The calendar's rules** are on `DateTime` too. `DateTime.is_leap_year(year)` says whether a year
has a 29 February, and `DateTime.days_in_month(year, month)` how many days a month has, from 28
to 31.
