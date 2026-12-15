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
size the next frame's mapping is derived from, and the ones the run loop
reads after a frame has been released, `quit` and `rumble`. The time
settings and frame pacing are on `time`. Drawing settings that outlive a frame, such as the font, the
letterbox colour and the autoclear, are on the `Canvas`.

Handed alongside the `Canvas` to `Program.create`, at the start of
frame 1, and to every `Program.update`, frame 1's included.

**Read at frame construction.** The loop re-derives the viewport from
`autoscale` and the design size at the top of each frame. So a dial turned
part-way through `update` applies to the *next* frame: one frame cannot
record under two mappings. Set them in `create` to have them hold from
frame 2, or pass them to `run` to have them hold from frame 1.
`quit` and `rumble` are the exception, and only because the loop reads
them after the frame body returns. A dial read back after such a change
reports the new value, not the one the frame in hand was built with.

Implements `Copyable`, `Deinitable`, `Movable`.

## Fields

- `time: Time`: The run's time: the frame clock, which the run loop ticks before each `update`, its scale and pause, the frame count and rate, and the frame pacing. Read `delta` and `elapsed` here, and set the time's settings through it, such as `context.time.pause()`.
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
