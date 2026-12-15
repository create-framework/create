# Context

```mojo
struct Context
```

The run's state: everything that outlives a frame.

Before each `update`, the loop fills in `time`, `keyboard`, `mouse`
and the gamepads, and reads every player's actions from them. The
program sets the run's settings with `set_`
methods such as `context.set_autoscale(Autoscale.EXTEND)`. Read them
with methods such as `context.autoscale()` or, for Boolean settings,
`context.is_resizable()`.

The dials are the run's, not the drawing's: the autoscale mode and design
size the next frame's mapping is derived from, the time scale and pause
the next frame's clock tick reads, and the ones the run loop
reads after a frame has been released, `max_frame_rate`, `quit` and
`rumble`. Drawing settings that outlive a frame, such as the font, the
letterbox colour and the autoclear, are on the `Canvas`.

Handed alongside the `Canvas` to `Program.create`, at the start of
frame 1, and to every `Program.update`, frame 1's included.

**Read at frame construction.** The loop re-derives the viewport from
`autoscale` and the design size at the top of each frame. So a dial turned
part-way through `update` applies to the *next* frame: one frame cannot
record under two mappings. Set them in `create` to have them hold from
frame 2, or pass them to `run` to have them hold from frame 1.
`max_frame_rate`, `quit` and `rumble` are the exception, and only because
the loop reads them after the frame body returns. A dial read back after such a change
reports the new value, not the one the frame in hand was built with.

Implements `Copyable`, `Deinitable`, `Movable`.

## Fields

- `time: Time`: The frame clock. The run loop ticks it before each `update`; read `delta` and `elapsed` here, and don't write it: the loop derives the next delta from it.
- `keyboard: Keyboard`: The keyboard: keys and typed text. The run loop folds each frame's events into it before `update`, so it is settled for the whole frame. Read it, don't write it: the loop carries it into the next frame.
- `mouse: Mouse`: The mouse: position, buttons and wheel, in screen space. Settled before `update` and carried between frames, like `keyboard`.

## Constructors

```mojo
@staticmethod
def __init__(out self)
```

## Methods

### `design_size`

```mojo
def design_size(self) -> Tuple[Int, Int]
```

The width and height the program is authored in: the size passed to `run` unless set.

### `set_design_size`

```mojo
def set_design_size(mut self, width: Int, height: Int)
```

Author this program in a fixed world size, scaled to any window.

Overrides the size passed to `run`, so a program can pin its own
coordinate space no matter how it is launched, including fullscreen,
where the window size is the display's rather than the caller's.

Takes effect on the next frame. The frame being rendered keeps the
mapping it was built with. `run`'s `width` and `height` are the
size frame 1 is drawn at.

A `width` or `height` that isn't more than 0 stops the program.

### `autoscale`

```mojo
def autoscale(self) -> Autoscale
```

How the design size maps onto the window. `FIT` unless set.

### `set_autoscale`

```mojo
def set_autoscale(mut self, mode: Autoscale)
```

Choose how the design size maps onto the window: see `Autoscale`.

### `pixel_density`

```mojo
def pixel_density(self) -> Float64
```

The density asked for with `set_pixel_density`, capped at the display's: the display's density unless set lower. The frame's size is rounded to whole pixels, so its own density can differ slightly; a headless run draws at 1 whatever this reads.

### `set_pixel_density`

```mojo
def set_pixel_density(mut self, density: OptionalNumber)
```

Draw the frame at `density` pixels to each of the window's logical pixels, and stretch it over the window; `None` draws at the display's density again.

Every frame is drawn at the display's density unless this lowers it,
so it is sharp on a display the system scales above 100%. A lower
density draws fewer pixels, which is faster on the CPU backend, at
the cost of sharpness: `set_pixel_density(1)` on a display at 200%
draws a quarter of the pixels. A density above the display's is
drawn at the display's, and read back as it. `None` follows the
display, as the default does, so a window moved to a denser display
draws at its density. Applies from the next frame, which starts
cleared, as after a resize. A density that isn't more than 0 stops
the program.

### `display_density`

```mojo
def display_density(self) -> Float64
```

How many of the display's pixels there are to each of the window's logical pixels: 2.0 on a display the system scales to 200%, 1.25 at 125%, and 1.0 unscaled or headless.

### `title`

```mojo
def title(self) -> String
```

The window's title: `run`'s `title` unless set.

### `set_title`

```mojo
def set_title(mut self, title: String)
```

Retitle the window: a score, a level name, an unsaved mark.

Shows with the frame it is set in: the loop applies it before
presenting, and only when it changed, so setting it every frame
costs nothing. A headless run has no window and ignores it.

### `is_resizable`

```mojo
def is_resizable(self) -> Bool
```

Whether the user can resize the window: `run`'s `resizable` unless set.

### `set_resizable`

```mojo
def set_resizable(mut self, enabled: Bool)
```

Let the user drag the window's edges to resize it, or stop them.

Applied with the frame it is set in, like `title`. A headless run
ignores it. For a fixed choice, `enable_resizing()` and
`disable_resizing()` read better.

### `enable_resizing`

```mojo
def enable_resizing(mut self)
```

Let the user drag the window's edges to resize it, as they can by default. Applied with the frame it is set in, like `title`.

### `disable_resizing`

```mojo
def disable_resizing(mut self)
```

Stop the user from resizing the window by dragging its edges. Applied with the frame it is set in, like `title`. A headless run ignores it.

### `cursor`

```mojo
def cursor(self) -> Cursor
```

The mouse cursor over the window: `ARROW` unless set.

### `set_cursor`

```mojo
def set_cursor(mut self, cursor: Cursor)
```

Change the mouse cursor over the window (`Cursor.CROSSHAIR` for aiming, `HAND` over something clickable), or hide it with `Cursor.HIDDEN`, like Processing's `cursor()` and `noCursor()`.

Shows with the frame it is set in, like `title`, and only when it
changed, so setting it every frame from a hover test costs nothing.
A `UI` shows the hand or the I-beam over its widgets in its place,
frame by frame, unless it is `HIDDEN` or the mouse is locked; this
still reads back the program's own.
Set it in `create` to have it from the first frame. A headless run
ignores it, and so does a video driver without cursors.

### `is_mouse_locked`

```mojo
def is_mouse_locked(self) -> Bool
```

Whether the program has asked to lock the mouse pointer. Starts off and reads back as soon as `set_mouse_locked` returns. The loop applies the request to the window with the frame it was made in.

### `set_mouse_locked`

```mojo
def set_mouse_locked(mut self, enabled: Bool)
```

Lock the pointer to the window, for a first-person camera or an endless drag: it is hidden and held in place, and the mouse reports only `context.mouse.movement`, which keeps counting where a free pointer would stop at the screen's edge. `False` lets it go.

Applied with the frame it is set in, like `title`. Unlock it for a
pause menu, where the pointer is needed again. A headless run, and a
video driver without a pointer, ignore it. For a fixed choice,
`lock_mouse()` and `unlock_mouse()` read better.

### `lock_mouse`

```mojo
def lock_mouse(mut self)
```

Lock the pointer to the window: it is hidden and held in place, and the mouse reports only `context.mouse.movement`. Applied with the frame it is set in, like `title`. See `set_mouse_locked`.

### `unlock_mouse`

```mojo
def unlock_mouse(mut self)
```

Let the pointer go again, as it is by default: shown, and free to leave the window. Applied with the frame it is set in.

### `is_text_input_enabled`

```mojo
def is_text_input_enabled(self) -> Bool
```

Whether the window is asked to take typed text. Starts off.

### `set_text_input_enabled`

```mojo
def set_text_input_enabled(mut self, enabled: Bool)
```

Take typed text, or stop.

Off by default. Switch it on to read `context.keyboard.text` in a
windowed run. A `TextField` with focus takes typed text whatever
this says, and leaves it as the program set it when focus moves
away. While text input is on, the system may show an input
method's composition window or an on-screen keyboard.

Applied with the frame it is set in, like `title`. A headless run
ignores it: there, text is whatever the program feeds in. For a fixed
choice, `enable_text_input()` and `disable_text_input()` read better.

### `enable_text_input`

```mojo
def enable_text_input(mut self)
```

Take typed text, to read `context.keyboard.text` in a windowed run. Applied with the frame it is set in, like `title`. See `set_text_input_enabled`.

### `disable_text_input`

```mojo
def disable_text_input(mut self)
```

Stop taking typed text, as by default. A `TextField` with focus still takes it. Applied with the frame it is set in.

### `clipboard`

```mojo
def clipboard(self) -> String
```

The system clipboard's text, empty when it holds none.

Read as it changes, so this costs nothing and is the same all frame:
another program's copy shows from the next frame. A headless run has
a clipboard of its own, empty to start.

### `set_clipboard`

```mojo
def set_clipboard(mut self, text: String)
```

Put `text` on the system clipboard, for pasting anywhere.

Reads back at once; the windowed loops hand it to the system with
the frame it is set in, like `title`.

### `window_mode`

```mojo
def window_mode(self) -> WindowMode
```

How the window presents itself: `run`'s `mode` unless set.

### `set_window_mode`

```mojo
def set_window_mode(mut self, mode: WindowMode)
```

Switch between windowed, fullscreen, borderless and maximized.

Applies from the next frame, like `autoscale`: the frame being drawn
was laid out for the window as it is, so the loop switches after
presenting it and waits a short time for the window to take its new
size, so the next frame is usually drawn at that size. A slow window
manager can take a frame or two longer ("The window's size" in
docs/guide/basics/programs.md). A window manager may refuse to
maximize; a headless run ignores it.

### `frame_count`

```mojo
def frame_count(self) -> Int
```

Frames rendered so far: 1 in `create` and in the first `update`, which share frame 1.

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
window) or a frame was asked for with `request_frame()`. A frame
whose `update` draws nothing keeps the last image on screen, unless
`is_redraw_needed()`. The time spent waiting is left out of
`context.time.delta` and `elapsed`, as a pause is, so no animation
jumps ahead after a wait; `real_elapsed` counts it.

A running recording runs every frame, whatever the mode, and so does
a run limited to a number of frames (`RunSettings.frames`).
`set_max_frame_rate` still caps the frames that run, and
`run_headless` ignores the mode. Applies once the frame returns.

### `request_frame`

```mojo
def request_frame(mut self)
```

Ask for another frame after this one, without waiting for an event: call it every frame while something moves, such as while a `Tween` plays. Works in `create` too. No effect in `FrameMode.CONTINUOUS`, which runs every frame anyway.

### `is_redraw_needed`

```mojo
def is_redraw_needed(self) -> Bool
```

Whether this frame has to be drawn in full in `FrameMode.ON_DEMAND`: the window's size, the pixel density, the design size or the autoscale changed since the last frame shown, as a change of window mode usually does, so the last image no longer fits. A frame that draws nothing is then cleared rather than kept. Always `False` in `FrameMode.CONTINUOUS`, where every frame is drawn.

### `frame_rate`

```mojo
def frame_rate(self) -> Float64
```

Average frames per second, refreshed about every half second of real time. The time scale and pause do not affect it.

Starts at `0.0` and uses the first measurable rate until the first
sample is complete. For one frame's duration, read `time.real_delta`.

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

### `time_scale`

```mojo
def time_scale(self) -> Float64
```

How fast the run's scaled time runs against real time. `1.0` unless set.

### `set_time_scale`

```mojo
def set_time_scale(mut self, scale: Number)
```

Run the program's time at `scale` times real time: `0.5` is slow motion, `2.0` double speed.

Scales `context.time.delta` and `elapsed`, and so every `Animator`
and `Tween`, which keep time by them; `real_delta` and
`real_elapsed` are untouched, as are audio and recordings. Applies
from the next frame's tick: the frame being drawn keeps the delta it
was given. A negative scale stops the program, since time does not
run backwards. A scale of `0.0` stops time. Use `set_time_paused`
to pause and keep the scale to resume at.

### `is_time_paused`

```mojo
def is_time_paused(self) -> Bool
```

Whether the run's scaled time is paused. `False` unless set.

### `set_time_paused`

```mojo
def set_time_paused(mut self, paused: Bool)
```

Pause the program's time, or let it run on.

While paused, `context.time.delta` is zero and `elapsed` holds, so
every `Animator` and `Tween` freezes, and so does anything the
program moves by `delta`. Real time runs on, for a pause menu to
animate by. Separate from `time_scale`, so unpausing returns to the
scale that was set, slow motion included. Applies from the next
frame's tick, like `time_scale`. For a fixed choice, `pause_time()`
and `resume_time()` read better.

### `pause_time`

```mojo
def pause_time(mut self)
```

Pause the program's time: from the next frame, `context.time.delta` is zero and `elapsed` holds, so every `Animator` and `Tween` freezes. Real time runs on. See `set_time_paused`.

### `resume_time`

```mojo
def resume_time(mut self)
```

Let the program's time run on after `pause_time()`, at the time scale that was set. Applies from the next frame's tick.

### `quit`

```mojo
def quit(mut self)
```

Ask the run loop to stop after the current frame.

Unwinds normally, so the window tears down cleanly and program
destructors run, unlike `std.sys.exit`, which aborts the process.

### `gamepad`

```mojo
def gamepad(self, player: Int = Int(0)) -> Gamepad
```

Player `player`'s gamepad, a copy of its state this frame: player one is 0, the default, so a one-player program needs no argument.

Each pad takes the lowest free slot as it connects and keeps it until
it disconnects. A slot no pad holds reads as a disconnected
`Gamepad()`, all zero and nothing down, so a program needs no check
first. A negative `player` stops the program.

### `actions`

```mojo
def actions[mut: Bool, origin: Origin[mut=mut], //](
    ref[origin] self,
    player: Int = Int(0),
) -> ref[origin._actions["element"]] ActionMap
```

Player `player`'s actions, to bind keys and buttons to and to read: player one is 0, the default, so a one-player program needs no argument.

```mojo
# In `create`:
context.actions().bind("jump", Key.SPACE, GamepadButton.SOUTH)

# In `update`:
if context.actions().just_pressed("jump"):
    self.jump()
```

A gamepad binding reads this player's pad, `context.gamepad(player)`;
a key or mouse button reads the keyboard or the mouse. Every
player starts with the built-in actions (see `Action`): player 0's
with their keys, and every player's with their gamepad buttons.

It reads through any `Context`, so a function that takes the
context without `mut` can read actions too; binding needs `mut`.
A `mut` context makes a player's actions the first time they are
asked for. One without `mut` can't, so asking it for a player's
actions that nothing has made yet stops the program, as a
negative `player` does.

### `rumble`

```mojo
def rumble(
    mut self,
    seconds: Number,
    low_frequency: Number = SIMD(1),
    high_frequency: Number = SIMD(1),
    player: Int = Int(0),
)
```

Shake player `player`'s gamepad for `seconds`.

Most pads have two motors: `low_frequency` is the heavy one, a thud
or an engine, and `high_frequency` the light buzz; each is 0 (off) to
1 (full). Both at full by default, so `context.rumble(0.2)` is a
short jolt. A new rumble replaces the one running, so
`context.rumble(0, 0, 0)` stops it early. Sent after `update`
returns, like `quit`; a pad without motors, an empty slot and a
headless run ignore it.
