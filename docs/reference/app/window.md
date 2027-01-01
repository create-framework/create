# Window

```mojo
struct Window
```

The run's window and its settings: the design size and how it maps onto the window, the pixel density, the title, the size, resizing, the window mode, the cursor, and the letterbox colour; what the user did to it, such as `is_focused()`; and `close()`, which ends the run.

Set a setting with its `set_` method, such as
`app.window.set_autoscale(Autoscale.EXTEND)`, and read it back with
the method of its name, such as `app.window.autoscale()`, or for a
Boolean setting, `app.window.is_resizable()`. A headless run has no
window, but keeps the settings, and its design size and autoscale map
the frame as a window's do.

**The frame's geometry is read at the top of each frame.** The loop
derives the mapping from the design size, the autoscale mode, and the
pixel density before `update` runs, so a change to one of them applies
from the next frame: one frame can't be drawn under two mappings. Set
them in `__init__` to have them hold from frame 2, or pass them to `run`
to have them hold from frame 1. A reading after such a change reports
the new value, not the one the frame in hand was built with. The title,
resizing, the cursor, and the letterbox colour show with the frame they
are set in.

Implements `Copyable`, `Deinitable`, `Movable`.

## Constructors

```mojo
@staticmethod
def __init__(out self)
```

## Methods

### `backend`

```mojo
def backend(self) -> RenderBackend
```

Which renderer draws the run's frames: `RenderBackend.GPU` or `RenderBackend.CPU`. A run given `RenderBackend.AUTO` reads the one it picked. Fixed for the run, so it has no setter.

### `shader_backend`

```mojo
def shader_backend(self) -> RenderBackend
```

Where a `Shader` that fills a shape or the background, or filters the canvas, runs: `RenderBackend.GPU` for the graphics card, or `RenderBackend.CPU`.

It is `CPU` when `backend()` is, and when no graphics card that can run
a shader is found, so a frame can be drawn by the graphics card and its
shaders still run on the CPU. A heavy shader can be many times slower
there, so a program can read this to pick a cheaper one.

Read it in `__init__` or in any frame. It can change once, from `GPU`
to `CPU`, after a frame whose shader the card turned out not to run.
Shapes of fewer pixels than a 16 by 16 square are always shaded on the
CPU, and so is `image.filter`.

Reading or saving the frame shades it again on the CPU, whatever this
says: `color_at`, `snapshot`, `save_image`, `save_screenshot`, and each
frame of a recording. With a heavy shader, that makes the frame many
times slower.

### `design_size`

```mojo
def design_size(self) -> Tuple[Int, Int]
```

The width and height the program is authored in: the size passed to `run` unless set.

### `set_design_size`

```mojo
def set_design_size(mut self, width: Int, height: Int)
```

Author this program in a fixed world size, scaled to any window. The window keeps its own size: `set_size` changes that.

Overrides the size passed to `run`, so a program can pin its own
coordinate space no matter how it is launched, including fullscreen,
where the window size is the display's rather than the caller's.

Takes effect on the next frame. The frame being rendered keeps the
mapping it was built with. `run`'s `width` and `height` are the
size frame 1 is drawn at.

A `width` or `height` that isn't more than 0 stops the program.

### `size`

```mojo
def size(self) -> Tuple[Int, Int]
```

The window's width and height in logical pixels, whatever the design size: as the program set it or the user dragged it, or the screen's in full screen. In a headless run, the size in pixels of the window it stands in for.

### `set_size`

```mojo
def set_size(mut self, width: Int, height: Int)
```

Resize the window to `width` by `height` logical pixels, the units the system's display settings measure in.

The design size stays as it is, and is scaled to the new window as
the autoscale says; under `Autoscale.OFF`, the canvas takes the
window's size. Works whether or not the user can resize the window.

Applies from the next frame, like `set_mode`. A window in full screen
or maximized takes the size once it is back in a window. A window
manager may refuse, such as one that tiles its windows, and `size()`
then reads the size the window has. A headless run ignores it.

A `width` or `height` that isn't more than 0 stops the program.

### `autoscale`

```mojo
def autoscale(self) -> Autoscale
```

How the design size maps onto the window. `FIT` unless set.

### `set_autoscale`

```mojo
def set_autoscale(mut self, autoscale: Autoscale)
```

Choose how the design size maps onto the window: see `Autoscale`. Applies from the next frame.

### `pixel_density`

```mojo
def pixel_density(self) -> Optional[Float64]
```

The density set with `set_pixel_density`, or `None` while the frame follows the display's, as it does unless set.

It reads back just what was set, so a program can lower the density
for a while and then put it back:

```mojo
# In `update`:
var density = app.window.pixel_density()
app.window.set_pixel_density(1)
# ...and later:
app.window.set_pixel_density(density)
```

A density above the display's is drawn at the display's, which
`display_density()` reads. A headless run draws at 1 whatever this
reads.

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
drawn at the display's. `None` follows the
display, as the default does, so a window moved to a denser display
draws at its density. Applies from the next frame, which starts
cleared, as after a resize. A density that isn't more than 0 stops
the program.

### `display_density`

```mojo
def display_density(self) -> Float64
```

How many of the display's pixels there are to each of the window's logical pixels: 2.0 on a display the system scales to 200%, 1.25 at 125%, and 1.0 unscaled or headless. It follows the window to a display at another scale.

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

### `mode`

```mojo
def mode(self) -> WindowMode
```

How the window presents itself: `run`'s `mode` unless set.

### `set_mode`

```mojo
def set_mode(mut self, mode: WindowMode)
```

Switch between windowed, fullscreen, borderless, and maximized.

Applies from the next frame, like `autoscale`: the frame being drawn
was laid out for the window as it is, so the loop switches after
presenting it and waits a short time for the window to take its new
size, so the next frame is usually drawn at that size. A slow window
manager can take a frame or two longer ("The window's size" in
docs/guide/basics/programs.md). A window manager may refuse to
maximize; a headless run ignores it.

### `toggle_fullscreen`

```mojo
def toggle_fullscreen(mut self)
```

Switch to `WindowMode.FULLSCREEN`, or from it back to the mode the window was in before, as F11 does: `WINDOWED`, `MAXIMIZED`, or `BORDERLESS`. A run started in full screen goes to `WINDOWED`. Applies from the next frame, like `set_mode`.

### `is_focused`

```mojo
def is_focused(self) -> Bool
```

Whether the window has the keyboard: `False` while the user is in another window, such as to pause a game until they come back.

A window usually gets the keyboard a few frames after it opens. A
headless run always has it.

### `is_minimized`

```mojo
def is_minimized(self) -> Bool
```

Whether the user has minimised the window. On Linux under Wayland this is always `False`, since the system doesn't tell a program; `is_focused()` is `False` for a minimised window everywhere. A headless run never is.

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
Set it in `__init__` to have it from the first frame. A headless run
ignores it, and so does a video driver without cursors.

### `letterbox_color`

```mojo
def letterbox_color(self) -> Color
```

The colour of the bars outside the design area. Black unless set.

### `set_letterbox_color`

```mojo
def set_letterbox_color(mut self, color: Color)
```

Colour the bars outside the design area under `Autoscale.FIT`.

The bars are painted after `update` returns, so this frame's bars
take the colour wherever in the frame it is set, and it lasts until
changed: set it once in `__init__`. A headless run paints them too.

### `close`

```mojo
def close(mut self)
```

End the run after the current frame, as closing the window does.

Ends a headless run too. The run unwinds normally, so the window
closes cleanly and the program's destructors run, unlike
`std.sys.exit`, which aborts the process.

### `is_closing`

```mojo
def is_closing(self) -> Bool
```

Whether this is the run's last frame, since the user closed the window, `Action.QUIT` was pressed in the frame before, or the program called `close()` in this one: the time to save.

```mojo
# In `update`:
if app.window.is_closing():
    self.save()
```

A run that ends another way, at its `frames` limit or with an error,
never reads `True`.
