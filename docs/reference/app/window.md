# Window

```mojo
struct Window
```

The window a program runs in, and its settings: the design size and how it maps onto the window, the pixel density, the title, resizing, the window mode, the cursor, and the letterbox colour. `save_screenshot` saves what it shows, and `close()` ends the run.

`Window.main()` is the run's window, from anywhere. Set a setting with its
`set_` method, such as `Window.main().set_autoscale(Autoscale.EXTEND)`,
and read it back with the method of its name, such as
`Window.main().autoscale()`, or for a Boolean setting,
`Window.main().is_resizable()`. A headless run has no window, but keeps
the settings, and its design size and autoscale map the frame as a
window's do.

```mojo
# In `__init__`:
ref window = Window.main()
window.set_title("Level 1")
window.set_cursor(Cursor.CROSSHAIR)
```

**The frame's geometry is read at the top of each frame.** The loop
derives the mapping from the design size, the autoscale mode, and the
pixel density before `update` runs, so a change to one of them applies
from the next frame: one frame can't be drawn under two mappings. Set
them in `__init__` to have them hold from frame 2, or pass them to `run`
to have them hold from frame 1. A reading after such a change reports
the new value, not the one the frame in hand was built with. The title,
resizing, the cursor, and the letterbox colour show with the frame they
are set in.

Implements `Deinitable`, `Movable`.

## Methods

### `main`

```mojo
@staticmethod
def main() -> ref[MutUntrackedOrigin] Self
```

The run's window: the one `run` opens, or, in a headless run, the settings of the window it stands in for.

Each run starts its window's settings afresh, so outside a run there
is none, and this stops the program: call it in `__init__` or
`update`, or pass the setting to `run`.

### `backend`

```mojo
def backend(self) -> RenderBackend
```

Which renderer draws the run's frames: `RenderBackend.GPU` or `RenderBackend.CPU`. A run given `RenderBackend.AUTO` reads the one it picked. Fixed for the run, so it has no setter.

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

Choose how the design size maps onto the window: see `Autoscale`. Applies from the next frame.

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

### `save_screenshot`

```mojo
def save_screenshot(
    mut self,
    path: Optional[String] = None,
    *,
    naming: Optional[FileNaming] = None,
) raises
```

Save what the window shows this frame as a PNG, at the frame's own resolution, letterbox bars included.

**The file is written once `update` returns,** so it holds the whole
frame, wherever in the frame this is called. A frame that draws
nothing under `FrameMode.ON_DEMAND` leaves the last image up, and
that image is what is saved.

The window's size and pixel density are in the image, so two machines
don't save the same file. That is right for a bug report or for
sharing a running sketch; use `canvas.save_image` for artwork and
anything that has to be the same everywhere. A headless run saves the
window it stands in for.

The frame is drawn again on the CPU, under either backend, so a frame
the GPU drew differs from its screenshot only along antialiased
edges.

A folder that doesn't exist raises here. The file is written later,
so another failure, such as a full disk, is raised by the next call
of `save_screenshot`, which then saves nothing, or by `run` at the
end if there is none.

`naming` names the file as `canvas.save_image`'s does (see
`FileNaming`); with no path, it is saved as `screenshot-0001.png`,
`screenshot-0002.png`, and so on. A relative `path` is resolved
against the directory of the calling source file.

```mojo
# In `update`:
if Input.just_pressed(Key.F12):
    Window.main().save_screenshot()
```

### `close`

```mojo
def close(mut self)
```

End the run after the current frame, as closing the window does.

Ends a headless run too. The run unwinds normally, so the window
closes cleanly and the program's destructors run, unlike
`std.sys.exit`, which aborts the process.
