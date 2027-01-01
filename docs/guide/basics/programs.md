# Programs

A Create program is a struct that implements the `Program` trait, handed to `run`. The
[README](../../../README.md#how-a-program-works)'s "Hello, world!" shows a simple one; this page
explains how a program runs, where its state lives, which settings belong to the run and how long
each one lasts, the window it runs in, how to change it while it runs, and what to do when something
goes wrong. If you know Processing, [Coming from Processing](coming-from-processing.md) lists what
works differently, and if Mojo is new to you, [Mojo](mojo.md) explains the parts of it the examples
use.

## `__init__` and `update`

A program has two methods, and can leave out the second:

- `__init__(out self, mut app, mut canvas)`, the program's constructor, called once, at the start of
  the first frame. It builds the program: it gives each of the program's fields its starting value.
- `update(mut self, mut app, mut canvas)`, called once for every frame, the first included. It reads
  input, changes the program's state, and draws the frame. A program that only shows a [still
  picture](#still-pictures) leaves it out.

Both are handed the same two things: `app`, the run's state, with the window, the time, and the
input in it (`app.window`, `app.time`, and `app.input`), and `canvas`, the frame to draw on.
[Parameters and fields](#parameters-and-fields) says more about each.

## Example program

A program that draws a circle at the mouse, orange while the left mouse button is held and blue
otherwise:

```mojo
from create import *


struct Example(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas):
        pass

    def update(mut self, mut app: App, mut canvas: Canvas):
        canvas.background(Color.WHITE)
        if app.input.is_pressed(Mouse.LEFT):  # held this frame
            canvas.fill(Color.ORANGE)
        else:
            canvas.fill(Color.BLUE)
        canvas.circle(app.input.mouse_position, 40)


def main() raises:
    run[Example]()
```

This program keeps nothing from frame to frame, so it has no fields, and its `__init__` has nothing
to do: `pass` says so. Every frame starts cleared to the colour scheme's background, so a program
needs no background call to get a clean frame. `canvas.background(...)` paints the frame another
colour, and paints over everything drawn before it, so call it before anything else you draw (see
[The canvas](../drawing/canvas.md#the-background)). See
[lib/examples/platformer](../../../lib/examples/platformer/main.mojo) for a complete bigger program.

## Running a program

`run[P]()` opens a window and runs `P` in it until it quits. Each of its arguments has a default:

| Argument | Default | What it sets |
|---|---|---|
| `title` | The name of the program's struct in words, so `"Space Game"` for `SpaceGame` | The text in the window's title bar |
| `mode` | `WindowMode.WINDOWED` | `WINDOWED`, `MAXIMIZED`, `FULLSCREEN`, or `BORDERLESS` |
| `width`, `height` | `1280`, `720` | The design size, see [Coordinates](coordinates.md#design-size-and-autoscale) |
| `backend` | `RenderBackend.AUTO` | Which renderer draws the frames, below |
| `resizable` | `True` | Whether the user can resize the window |
| `antialiasing` | `Antialiasing.MEDIUM` | See [The canvas](../drawing/canvas.md#antialiasing) |
| `autoscale` | `Autoscale.FIT` | How the design size maps onto the window |
| `color_scheme` | `ColorScheme.light()` | The colours the canvas starts in: the frame's clear, the starting style, and the widgets, see [Style](../drawing/style.md#colours-by-role) |
| `command_line` | `True` | Whether the command line's flags can change these, see [Settings from the command line](#settings-from-the-command-line) |

Every setting but `backend` is only a starting value, changed later through a setter (see [The run's
settings](#the-runs-settings)).

**The backend** is the part of the computer that draws the frames, and it is fixed for the run. The
graphics card (the GPU) draws them through Vulkan on Linux and Metal on macOS, and the computer's
main processor (the CPU) draws them with Create's own code. The two draw the same frame, apart from
tiny differences along smoothed (antialiased) edges. The graphics card is faster at a large or busy
frame. There are three choices:

- **`RenderBackend.AUTO`**, the default, draws on the graphics card where there is one, and on the
  CPU elsewhere. It also picks the CPU where the graphics driver only imitates a graphics card on
  the CPU, as on many virtual machines, since that is slower than Create's own code.
- **`RenderBackend.GPU`** always draws through Vulkan or Metal, even with a driver that imitates a
  graphics card, and `run` raises an error on a machine where neither is available.
- **`RenderBackend.CPU`** always draws on the CPU.

```mojo
# In `main`:
run[Example](backend=RenderBackend.CPU)
```

`app.window.backend()` is the backend that draws the run's frames, `RenderBackend.GPU` or
`RenderBackend.CPU`, so a program can tell which one `AUTO` picked:

```mojo
# In `__init__`:
if app.window.backend() == RenderBackend.CPU:
    app.window.set_pixel_density(1)  # fewer pixels to draw
```

`app.window.shader_backend()` says the same of your
[shaders](../drawing/shaders.md#where-a-shader-runs): the graphics card can draw the frames and
still not be able to run them.

**On Linux, the graphics card needs a Vulkan driver.** Without one, `AUTO` draws on the CPU.
NVIDIA's own driver includes one. For an AMD or Intel card, install the package
`mesa-vulkan-drivers` on Ubuntu, Debian, or Fedora. Other distributions may name it differently.

**A run without a window draws on the CPU** unless it is given `RenderBackend.GPU`, so it gives the
same pixels on every machine.

The person running a program can choose the backend too, with `--gpu` or `--cpu` on the command line
(see [Settings from the command line](#settings-from-the-command-line)).

**The CPU backend draws on several cores.** A large or busy frame is split into bands of rows, and
each core draws some of the bands at the same time, so the frame is finished sooner. It uses every
hardware thread the program may run on, up to 16: a core that runs two threads at once counts as
two, and on an Intel or Apple processor with fast and slow cores, only the fast ones count. A
container or a CI runner limited to fewer CPUs is given fewer threads. The `CREATE_THREADS`
environment variable sets how many it uses instead: `CREATE_THREADS=1` draws on one core, which
leaves the others free for something else, and `CREATE_THREADS=4` on four. Set it in the command
that runs the program:

```bash
CREATE_THREADS=1 pixi run example hello
```

A value that isn't a whole number of 1 or more is ignored. The frame looks the same however many
cores draw it.

## Settings as a value

`run`'s settings can be kept as a value, a `RunSettings`, and handed to `run` in one. Its fields are
`run`'s keywords, with the same defaults, so `RunSettings()` holds the defaults.
`settings.with(...)` is a copy with some of them changed, which makes it easy to keep two sets that
differ in a few settings, such as one for working on a game and one for playing it:

```mojo
# In `main`:
var development = RunSettings(title="Game", width=800, height=600, backend=RenderBackend.GPU)
var release = development.with(mode=WindowMode.FULLSCREEN)
run[Game](development)
```

The title can be left out here too, and is then the name of the program's struct in words.
`WindowMode.from_name("fullscreen")` and `Autoscale.from_name("extend")` turn a name kept in a
settings file into a setting. The name can be in upper or lower case, and one that matches nothing
gives `None`.

`RunSettings` has two settings `run`'s keywords don't:

- **`headless=True`** runs the program without a window, as `run_headless` does: time advances 16 ms
  a frame, there is no input, and the window's settings are ignored. The run lasts until the program
  calls `app.window.close()`.
- **`frames=N`** quits after N frames, the first included, with a window or without one. It is
  `None` by default, for a run with no limit.

Together they run a program for a few frames and end, such as to check in CI that it starts without
an error. CI runs every example this way.

### Settings from the command line

**Every program takes its settings from the command line too**, so the person running it can change
them without editing it. `run` applies the flags it is given over the settings in the program:
`hello` runs in a window on the GPU where there is one, but run as `./hello --fullscreen --cpu` it
fills the screen and draws on the CPU. The examples take them after their name:

```bash
pixi run example shadows --antialiasing off
pixi run example shadows --headless --frames 60
```

| Flag | Sets |
|---|---|
| `--title "Level 1"` | `title` |
| `--mode windowed`, `maximized`, `fullscreen`, or `borderless` | `mode` |
| `--width 800`, `--height 600` | `width`, `height` |
| `--backend auto`, `cpu`, or `gpu` | `backend` |
| `--resizable true` or `false` | `resizable` |
| `--antialiasing off`, `low`, `medium`, or `high` | `antialiasing` |
| `--autoscale fit`, `extend`, or `off` | `autoscale` |
| `--color-scheme light` or `dark` | `color_scheme`, to a light or a dark one with the program's own accent colours, below |
| `--headless`, or `--headless=true` or `=false` | `headless`, to `True` when no value is given |
| `--frames 60` | `frames` |
| `--gpu`, `--cpu` | `backend`, as `--backend gpu` and `--backend cpu` |
| `--windowed`, `--maximized`, `--fullscreen`, `--borderless` | `mode`, as `--mode windowed` and the others |
| `--light`, `--dark` | `color_scheme`, as `--color-scheme light` and `--color-scheme dark` |

A flag's value can also follow an `=`: `--width=800`. The value of `--headless` can only be given
that way. When a setting is named twice, the last one wins. Arguments `run` doesn't know are left
for the program, so a program can read flags of its own beside these. A value the setting doesn't
take, such as `--width abc`, raises an error naming the flag, and so does a value given to a flag
that takes none, such as `--gpu=false`.

**`--light` and `--dark` keep the program's own colours.** When the scheme given to `run` is already
light, `--light` leaves it as it is, and so does `--dark` with a dark one. Otherwise the scheme
becomes `ColorScheme.light()` or `ColorScheme.dark()` with the accents the program chose: its
`primary`, `secondary`, `tertiary`, and `error`, made darker or lighter where they wouldn't stand
out. Its surface and text colours aren't kept, since they are what makes a scheme light or dark.

**To turn the flags off**, pass `command_line=False` to `run`. A program does so when it reads flags
of the same names for something else, or when its settings must stay as they are:

```mojo
# In `main`:
run[Game]("Game", width=800, height=600, command_line=False)
```

**To let the command line change all but some settings**, read the flags yourself with
`RunSettings.from_arguments(base)`, which is `base` with the flags applied. Set the ones to keep
again with `with`, and pass the result to `run` with the flags turned off, so they aren't applied a
second time. This program runs on the CPU whatever the command line says:

```mojo
# In `main`:
run[Game](
    RunSettings.from_arguments(development).with(backend=RenderBackend.CPU),
    command_line=False,
)
```

## The first frame

**The first frame is `__init__` followed by the first `update`.** `__init__` runs once, at the start
of frame 1, like Processing's `setup`, and the first `update` draws frame 1 straight after it, on
the same canvas. The frame is shown once both have run. In both, `app.time.frame_count()` is 1,
`app.time.delta` is 0, and no key or button is down. (Read the window's size every frame rather than
keeping it from `__init__`; see [The window's size](#the-windows-size).)

- **Draw in `update`, if the program has one.** It runs in the first frame too, so the program draws
  everything there, fields included, and `__init__` only sets the program up.
- **What `__init__` draws stays under the first `update`'s drawing,** such as paper painted once for
  a sketch that keeps its drawing with the autoclear off (see [The canvas](../drawing/canvas.md)).
- **The style `__init__` leaves is the style every frame starts from,** the first included: a fill
  or font set in `__init__` lasts into every `update`. The transform doesn't: the first `update`
  starts without it, as every frame does. The camera lasts, as it does from one frame to the next.
- **Settings that decide the frame's geometry apply from frame 2** when `__init__` sets them: the
  design size, the autoscale, and the pixel density, which the loop reads before the frame starts.
  Pass them to `run` to have them from frame 1.

## Running without a window

**`run_headless[P]()` runs a program without a window and returns its last frame** as an `Image`,
such as to check what it draws in a test, or to save a picture of it:

```mojo
# In `main`:
var image = run_headless[Example](width=320, height=240, frames=10)
image.save("example.png")
```

It runs `frames` frames, the first included, and 1 unless told. The size is `run`'s unless given.
`run_headless[P](settings)` takes them from a `RunSettings` instead. Each frame is 16 ms long
however fast it runs, and there is no input, so every run gives the same picture.

**`HeadlessRun[P]` runs one a frame at a time,** so a test can press keys between frames and look at
the program after them. Making one runs the first frame, and `step` runs the next one, or as many as
it is given:

```mojo
from std.testing import assert_equal
from create import *


struct Counter(Program):
    var count: Int

    def __init__(out self, mut app: App, mut canvas: Canvas):
        self.count = 0

    def update(mut self, mut app: App, mut canvas: Canvas):
        if app.input.just_pressed(Key.SPACE):
            self.count += 1
        canvas.text(String(self.count), (0, 0))


def main() raises:
    var game = HeadlessRun[Counter](width=320, height=240)
    game.press(Key.SPACE)
    game.step()
    assert_equal(game.program().count, 1)
    game.step(10)  # Space is held, not pressed again
    assert_equal(game.program().count, 1)
```

- **What you give it reaches the program in the next frame:** `press` and `release` take a `Key`, a
  `Mouse`, or a `Gamepad` button, `type_text` types, `move_mouse` and `scroll_mouse` move the
  pointer and the wheel, and `move_gamepad_axis` moves a stick or a trigger. A key stays down until
  it is released. A gamepad is connected the first time it is used.
- **Between frames, look at what you need:** `program()` is the program with its fields, `app()` the
  run's `App`, and `image()` the last frame.
- **It ends when the program closes the run,** and `step` then does nothing. To end it as a player
  closing the window does, call `game.app().window.close()` and then `step()`.

## Still pictures

**A program without an `update` shows what its `__init__` drew**, and keeps it on screen until the
window is closed, as a Processing sketch with only a `setup` does:

```mojo
from create import *


struct Rings(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas):
        canvas.disable_fill()
        for i in range(10):
            canvas.circle((0, 0), 30 * (i + 1))


def main() raises:
    run[Rings]()
```

The program then waits, using no CPU or graphics card, whatever its [frame
mode](../motion/time.md#waiting-for-something-to-happen).

- **The picture stays sharp when the window changes size.** It is drawn again at the new size, from
  what `__init__` drew, without running `__init__` again: a picture made with random numbers stays
  the same picture.
- **Its layout is the one `__init__` gave it.** Under `Autoscale.EXTEND` or `OFF`, where the
  canvas's edges move with the window, the picture stays centred and the background fills the rest.
  To lay it out again for the new size, draw it in an `update`.
- **The background is always cleared**, so the autoclear makes no difference.
- **Anything that moves or responds to input needs an `update`**, widgets included. The [built-in
  actions](../interaction/actions.md#built-in-actions), such as F11 for full screen, work without
  one.

**If the window is empty when it shouldn't be, check how `update` is declared.** An `update` with a
misspelt name or other parameters is a method of your own, which Create never calls, so the program
counts as having none. When its `__init__` draws nothing either, Create prints a warning. The
declaration is `def update(mut self, mut app: App, mut canvas: Canvas)`, with `raises` after it if
it calls something that raises.

## Parameters and fields

What the loop hands `__init__` and every `update` is a parameter:

- **`App`** is the run's state and outlives the frame. It holds three groups: `app.window`, the
  window's settings; `app.time`, the clock; and `app.input`, the input devices. Its *readings*, the
  time and the input, are filled in by the loop before each `update`: it advances `app.time` and
  records what happened to the keyboard, the mouse, and the gamepads in `app.input`. Read them, but
  don't change them: the loop works out the next frame's readings from them. Input only arrives this
  way; there are no event callbacks. See [Input](../interaction/input.md).
- **`Canvas`** is where this frame is drawn. The loop builds a fresh one every frame, so don't keep
  it in a field; draw on the one each call receives.

Everything else the program keeps from frame to frame is a field: an `Image`, `Font`, `Sound`,
`Audio`, `Animator`, `Camera`, `Tween`, `Noise`, a `Table` or `JSON`, or an offscreen `Canvas(width,
height)`, which, unlike the frame's canvas, is the program's own to keep (see [Drawing into an
image](../media/images.md#drawing-into-an-image)).

**`__init__` sets every field, by name.** Each field is given its starting value with `self.name =
value`, and the program can't be used until all of them are set: a method of the program, such as
one that lays out its menu, can only be called once the last field is set.

```mojo
from create import *


struct Ball(Program):
    var position: Point
    var velocity: Vector
    var color: Color

    def __init__(out self, mut app: App, mut canvas: Canvas):
        self.position = Point(0, 0)
        self.velocity = Vector(240, 180)
        self.color = Color.ORANGE

    def update(mut self, mut app: App, mut canvas: Canvas):
        self.position = self.position + self.velocity * app.time.delta
        canvas.fill(self.color)
        canvas.circle(self.position, 20)


def main() raises:
    run[Ball]()
```

## Assets and playheads

An `Image`, `Font`, `Animation`, or `Sound` is an **asset**: data loaded once and never changed.
Copies of an asset share its data rather than duplicating it, so keeping one in a plain field, or
copying it, is cheap, and nothing needs wrapping in an `ArcPointer` to share it.

An `Animator`, or a `Playback` (what `audio.play` and `audio.loop` return), is a **playhead**: one
thing's place in an asset, as a record player's needle is its place in a record. Two enemies sharing
one walk `Animation` each have their own `Animator`, so each can be at its own point in the walk. An
animator, like a `Tween`, keeps time on its own: it works out its place from the run's clock
whenever it is asked, so nothing needs to update it each frame. How to drive one is in
[Animations](../motion/animations.md).

## What lasts how long

Some things reset every frame, some last until a `with` block ends, and some last until changed:

| What | Lasts | Where it is explained |
|---|---|---|
| Style, set with a call named after its `Style` keyword (`canvas.fill`, `canvas.stroke`, `canvas.font`, …) or switched with a verb (`canvas.disable_fill`, `canvas.enable_italic`, …) | In `__init__`, every frame, as the style each frame starts from; in `update`, until the end of the frame | [Style](../drawing/style.md#how-long-a-style-lasts) |
| The camera, `canvas.camera` | Until the program moves it, from one frame to the next | [Coordinates](coordinates.md#the-camera) |
| The transform set with `canvas.translate`, `rotate`, and `scale` | Until the end of the frame, or of the `with canvas.transform():` block around it | [Transforms](../math/transforms.md#transforming-what-you-draw) |
| Anything set by a `with` block: `canvas.style(...)`, `transform`, `overlay`, `clip` | Until the block ends | [The canvas](../drawing/canvas.md#transforms-and-guards) |
| The canvas settings: `autoclear`, `antialiasing`, `color_scheme` | Until changed; `color_scheme` from the call on, the others for the whole frame they are set in | [The canvas](../drawing/canvas.md#settings-that-outlive-the-frame) |
| The run's settings on `app.window`, `app.time`, and `app.input`: `title`, `design_size`, `letterbox_color`, `cursor`, … | Until changed; when each takes effect is [below](#when-a-change-applies) | [The run's settings](#the-runs-settings) |
| A recording | Until it stops, or the run ends | [Recording](../media/capture.md#recording) |
| The program's own fields | The whole run | [Parameters and fields](#parameters-and-fields) |

So set the style that never changes and the lasting settings once, in `__init__`, and change the
style in `update` only where one frame needs it.

## The run's settings

`App` holds the run's settings in its three groups: the window's in `app.window`, such as the design
size, the title, and the letterbox colour; the time's in `app.time`, such as the time scale; and the
input's in `app.input`, such as the mouse lock. Write a setting with a `set_` method. Read it with
the setting's name, or an `is_` method for a setting that is on or off. A setting that is on or off
also has a pair of verbs, such as `app.window.disable_resizing()` for
`app.window.set_resizable(False)`, which read better when the choice is fixed; `set_` takes a
condition.

```mojo
# In `__init__`:
app.window.set_autoscale(Autoscale.EXTEND)
app.window.set_title("Level 1")
app.window.disable_resizing()
var mode = app.window.autoscale()  # Autoscale.EXTEND
var resizable = app.window.is_resizable()  # False
```

`App`'s only fields are these three groups, `window`, `time`, and `input`.

You can change the settings passed to `run` from the program. Antialiasing is set through
`canvas.set_antialiasing`, and the others are on `App`'s groups. The backend is chosen at launch,
and `app.window.backend()` reads it.

Set the [pixel density](coordinates.md#pixel-density), [cursor](../interaction/mouse.md#the-cursor),
[mouse lock](../interaction/mouse.md#locking-the-mouse), [text
input](../interaction/typing.md#enabling-text-input), [frame-rate cap](../motion/time.md#frames),
[frame mode](../motion/time.md#waiting-for-something-to-happen), [time scale and
pause](../motion/time.md#slowing-and-pausing-time) from the program. Use `__init__` for a setting
that should hold from the start.

## When a change applies

Each setting takes effect at one of three points:

- The [canvas settings](../drawing/canvas.md#settings-that-outlive-the-frame), window title,
  resizability, cursor, letterbox colour, mouse lock, and text input apply in the frame they are set
  in.
- Design size, autoscale, pixel density, window mode, and window size change the next frame's size
  or shape. A change to the time scale or pause also applies from the next frame, since the current
  frame already has its `delta`. Some desktops take an extra frame to report the new size after a
  change of window mode or size.
- The frame-rate cap, the frame mode, `request_frame()`, `close()`, and `rumble()` take effect when
  `update` returns.

Reading a setting back gives the new value at once, even before it takes effect. Headless runs
ignore the window settings and `rumble`.

## The window

A program runs in a window, which `run` opens with the title and size it is given. How the window
presents itself is its **mode**, set with `run(..., mode=)` or later with
`app.window.set_mode(mode)`:

| Mode | The window |
|---|---|
| `WINDOWED` (default) | An ordinary window, with a title bar and a border, at the design size |
| `MAXIMIZED` | An ordinary window, with its title bar, filling the screen apart from the desktop's own bars and docks |
| `FULLSCREEN` | The whole screen, with no title bar, border, or desktop around it |
| `BORDERLESS` | A window at the design size, with no title bar or border, for a splash screen or a program that draws its own frame |

In `MAXIMIZED` and `FULLSCREEN`, the window is bigger than the design, and the design is scaled up
to fill it as the [autoscale](coordinates.md#design-size-and-autoscale) mode says. A change of mode
applies from the next frame, since the frame being drawn was laid out for the window as it is.

**F11 switches full screen in every program.** F11, or Alt+Enter, takes the window to `FULLSCREEN`,
and pressing it again returns it to the mode it was in. `app.window.toggle_fullscreen()` does the
same from the program, such as for a button in a settings menu. The key is a built-in
[action](../interaction/actions.md#built-in-actions), `Action.FULLSCREEN`, so a program can bind it
to another key, or unbind it:

```mojo
# In `__init__`: full screen on F12 instead of F11 and Alt+Enter.
app.input.unbind(Action.FULLSCREEN)
app.input.bind(Action.FULLSCREEN, Key.F12)
```

`app.window.set_title(text)` changes the text in the window's title bar, such as to show the level
being played, and `app.window.disable_resizing()` stops the player from dragging the window's edges
to resize it. Both show from the frame they are set in, and cost nothing to set every frame, since
the window is only told when they change.

**The window's size is its own, apart from the design's.** `app.window.set_size(width, height)`
resizes the window, in the [logical pixels](coordinates.md#pixel-density) the system's display
settings measure in, and `app.window.size()` reads its size, whether the program set it or the
player dragged it. The design is scaled to the new size, so this makes everything twice as large:

```mojo
# In `update`, in a program with a design size of 320 by 180:
if app.input.just_pressed(Key.F2):
    app.window.set_size(640, 360)
```

A window in full screen or maximized takes the size once it is back in a window, and a desktop that
tiles its windows may refuse it. `app.window.set_design_size` leaves the window as it is, and
changes how much of the world fits in it.

**`app.window.is_focused()` says whether the window has the keyboard,** so a game can pause while
the player is in another window:

```mojo
# In `update`:
if not app.window.is_focused():
    self.paused = True
```

A window usually gets the keyboard a few frames after it opens. `app.window.is_minimized()` says
whether the player has minimised the window, except on Linux under Wayland, where the system doesn't
tell a program and it is always `False`. A minimised window never has the keyboard, so
`is_focused()` covers it on every system.

**Ending the run.** The run ends in two ways: when the player closes the window, and when the
program calls `app.window.close()`, once the current `update` returns. Escape is an ordinary key,
free for a pause menu, so a program that should quit on it says so. The built-in action
`Action.QUIT` quits the run when pressed, and is bound to nothing until the program binds it:

```mojo
# In `__init__`: Escape quits.
app.input.bind(Action.QUIT, Key.ESCAPE)
```

Neither built-in acts while the player is typing, such as into a `TextField`, or on a key a `UI`
used, so Escape bound to quit cancels the edit or closes an open dropdown instead.

A game with a pause menu gives the player a way out from it, such as a Quit button:

```mojo
# In `update`:
if app.input.just_pressed(Key.ESCAPE):
    self.paused = not self.paused
if self.paused and self.quit_button.contains(app.input.mouse_position) and app.input.just_pressed(Mouse.LEFT):
    app.window.close()
```

**Save in the last frame.** `app.window.is_closing()` is `True` in the last `update` of a run that
the player ended, by closing the window or with `Action.QUIT`, and after the program's own call of
`close()`:

```mojo
# At the end of `update`:
if app.window.is_closing():
    self.save()
```

When the run ends, `run` returns, a recording still running is finished and saved, and `main`
carries on from the line after `run`, if it has any.

## Changing a program while it runs

`create watch`, from [`create-cli`](../../../cli/README.md), runs a project and updates it whenever
you save one of its `.mojo` files:

```sh
create watch
```

The program keeps running while the new code is built, which takes several seconds. The new code
then takes over in the same window. If the build fails, the compiler's error is printed in the
terminal, and the program runs on with its old code until you save a version that builds.

**The window's title shows how the build is going.** It ends in `(building...)` while the new code
is built, and in `(build failed)` while the program runs on with old code because the new code
didn't build or couldn't start. `app.window.title()` returns the title without it. Once the new code
runs with the state kept, the terminal says how long that took, such as `Updated in 2.4 s`.

**The program's state is kept.** Its fields keep their values, so a ball in flight flies on, and the
time, the camera, and the run's settings stay as they are too. Only the code changes: the next frame
calls the new `update`. Change a colour, a speed, or a rule in `update`, and you see it where you
are in the program, without playing back to that point.

**`__init__` doesn't run again,** since its work is what the kept state holds. After you change a
starting value there, press **Ctrl+Shift+R** in the program's window to start the program again. The
program doesn't receive that key press. A number you want to adjust as the program runs is easier to
change when `update` reads it from a constant than when `__init__` copies it into a field:

```mojo
from create import *

comptime SPEED = 240  # change it and save: the ball speeds up


struct Ball(Program):
    var x: Float64

    def __init__(out self, mut app: App, mut canvas: Canvas):
        self.x = -600  # change it, save, and press Ctrl+Shift+R

    def update(mut self, mut app: App, mut canvas: Canvas):
        self.x += SPEED * app.time.delta
        canvas.circle((self.x, 0), 20)


def main() raises:
    run[Ball]()
```

### When the program starts again

Some changes make the old state unusable for the new code. The program then starts again from
`__init__`, in the same window, and the terminal says why. That happens when:

- **What the program holds changed.** A field was added, removed, renamed, moved, or given another
  type, in the program's struct or in any struct it holds, such as the `Enemy` in a `List[Enemy]`.
- **The program holds something Create can't compare,** such as a function, a pointer, or a
  `Variant`. Such a program starts again at every save.
- **An argument of `run` changed,** other than the title. The window's size and place stay as they
  are, but a program given another `backend` opens a new window.
- **The program has no `update`.** A [still picture](#still-pictures) is what `__init__` draws, so
  it is drawn again.
- **`main` calls `run` more than once.** The old `main` then ends at its next `run`, so nothing
  after that runs.
- **Mojo or Create was updated.** The program then opens a new window.

### What to know about a kept state

- **`main` runs at every save,** to find out what it now gives `run`. Code in it before and after
  `run`, such as a `print`, runs each time, and twice when the program starts again.
- **A shader set as the fill in `__init__` goes on with its old code.** Press Ctrl+Shift+R after
  changing it. A shader that `update` passes to `canvas.fill` changes at once.
- **A `Dict` or `Set` goes on with the hashes it has.** After you change the `__hash__` or `__eq__`
  of a struct used as a key, press Ctrl+Shift+R: until then, looking up a key that is there can
  fail.
- **The program ends with the code it started with.** Its `__deinit__`, and the lines after `run` in
  `main`, are those of the build that last ran `__init__`.
- **Only `.mojo` files are watched.** A changed image or sound is loaded when the program next
  starts.
- **A crash ends the program,** as it does without `create watch`. It starts again after the next
  save.

## When something goes wrong

**A mistake in the program stops it.** If the program asks for something that Create cannot use,
such as a canvas with a negative width, Create ends the program immediately. The message names the
call, and the next line points to the place to fix.

```text
Canvas: width and height must be more than 0, got width=-1.0, height=60.0
  at /home/me/game/main.mojo:23:18
```

**A problem with a file, device, or data raises an error.** A save file may be missing, an image may
be corrupt, or a JSON field may be absent. Use `try` and `except` to handle a raised error and keep
running (see [Errors](mojo.md#errors)). A stop ends the process even inside a `try` block.

An uncaught error passes out through `__init__` or `update`, `run`, and `main`. The window closes
and Mojo prints the error in the terminal. The message names the failed call and includes the path
for a file error. A recording running when the program crashes leaves its `.partial` file (see
[Recording](../media/capture.md#recording)).

**Printing values.** `print(...)` writes to the terminal, and is the simplest way to see what a
program is doing. Every value Create gives you prints the way it would be written in code, so what
you see can be pasted straight back into the program:

```mojo
# In `update`:
print(app.input.mouse_position)  # Point(-120.0, 45.5)
print(Rectangle((0, 0), 100, 50))  # Rectangle(position=Point(0.0, 0.0), width=100.0, height=50.0)
print(Color.RED)  # Color(255, 0, 0, 255)
```

Printing every frame floods the terminal quickly, so print when something happens, such as when a
key is pressed, or draw the value on the screen instead, where it updates in place:
`canvas.text(String(self.velocity), (0, canvas.top() - 20))`.

## File paths

A relative path given to Create is relative to **the source file that makes the call**, not the
working directory, so `Image.load("assets/player.png")` in `game/main.mojo` opens
`game/assets/player.png` wherever the program is run from. [File paths](../data/files.md#file-paths)
explains the rule in full, and [Files](../data/files.md) how to load and save text, list folders,
and keep save files where the player's system expects them.

## Multiple scenes

A program with a title screen, a game, a pause menu, and a game-over screen keeps each scene as a
plain struct, not a `Program`, in a field of the root `Program`. A field says which scene is
showing, and each scene's `update` returns the scene to show next, its own to stay:

```mojo
# From lib/examples/scenes: `Title`, `Play`, `Pause` and `Over` are plain structs.
def update(mut self, mut app: App, mut canvas: Canvas) raises:
    var next: Scene
    if self.scene == Scene.TITLE:
        next = self.title.update(app, canvas, self.best)
    elif self.scene == Scene.PLAY:
        next = self.play.update(app, canvas)
    elif self.scene == Scene.PAUSE:
        self.play.draw(canvas)  # the game shows through, frozen
        next = self.pause.update(app, canvas)
    else:
        next = self.over.update(app, canvas)
    if next != self.scene:
        self.switch(next)
```

`Scene` is a small struct wrapping an `Int`, with a named constant for each scene, as `WindowMode`
is. Comparing with `Scene.PAUSE` reads better than with a bare number, and a typo is caught when the
program is compiled.

- **Change scenes in one place.** `switch` is the only method that sets `self.scene`, so whatever
  has to happen on a change is found there: starting a new round when play begins, but not when it
  resumes from the pause, or passing the score on as the round ends.
- **Reset a scene with `enter`.** A scene that starts afresh each time it is shown has a plain
  `enter(...)` method for `switch` to call, taking whatever the switch passes on, such as the
  round's score for the game-over screen.
- **Keep what outlasts a scene on the root.** The best score belongs to no one scene, so it is a
  field of the root `Program`, passed to the scenes that show it as an argument.
- **Draw one scene over another** by splitting its drawing from its `update`. The pause menu draws
  the game with `play.draw`, which moves nothing on, then dims it and adds its buttons on top. Since
  the game's `update` isn't called, the game stays where it was.

A scene's `update` takes only what it uses: `app` to read input or time, `canvas` to draw, and
anything else it needs from the root. There is no scene trait, on purpose: a trait would force the
same `update` and `enter` signatures on every scene, and they need to differ. So each scene has a
field of its own type. To keep values of different types in one field or list instead, use `Variant`
from `std.utils`, and check which type it holds with `isa[T]()`. A field typed by a trait can't do
this, since Mojo 1.3 has no dynamic trait dispatch: a field holds one type, fixed when the program
is compiled. See [lib/examples/scenes](../../../lib/examples/scenes/main.mojo).

## The window's size

**Read the screen's size every frame rather than keeping it.** Before the first frame, and after
every `app.window.set_mode`, Create waits a short time for the window to take the size its mode
gives it, so `__init__`'s frame is usually drawn at the window's full screen or maximized size. A
slow window manager can still take longer, and the size then changes a frame or more later. The size
also changes while the program runs: the user can resize the window, and under `EXTEND` the canvas
grows and shrinks with it. So read `canvas.width()`, `canvas.right()`, and the like every frame
instead of storing them.
