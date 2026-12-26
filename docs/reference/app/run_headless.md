# run_headless

```mojo
def run_headless[P: Program](
    width: Int,
    height: Int,
    frames: Int = Int(1),
    window_size: Optional[Tuple[Int, Int]] = None,
    backend: RenderBackend = RenderBackend.CPU,
    antialiasing: Antialiasing = Antialiasing.MEDIUM,
    autoscale: Autoscale = Autoscale.FIT,
    color_scheme: ColorScheme = ColorScheme.light(primary=Optional(None), on_primary=Optional(None), secondary=Optional(None), on_secondary=Optional(None), tertiary=Optional(None), on_tertiary=Optional(None), error=Optional(None), on_error=Optional(None), surface=Optional(None), on_surface=Optional(None)),
) raises -> Image
```

Run `P` without a window for `frames` frames, and return the last one as an `Image`, read back with `pixel(x, y)` in image coordinates (top-left origin, y down).

The same sequence as `run`, minus the window: frame 1 is `__init__`
followed by the first `update`, and each later frame is one `update`,
with the letterbox painted after each. `frames=1` returns frame 1. `width`
and `height` are the design size; `window_size` is the pixel size of
the window it stands in for, the design size when `None`: pass a
different shape to exercise autoscale, since a design that matches the
window maps 1:1 and leaves no bars. The returned image is that size.

Time is synthetic and the input is empty, so the result depends only on
the program. Every frame runs and is drawn, whatever
`app.time.set_frame_mode` asks for: there are no events to wait for. A
program that feeds `app.input` itself (a test
pressing keys) gets the windowed loops' frame boundaries: a press,
release, or typed text lasts the frame it was fed in, while a key held
down stays down.

`backend=RenderBackend.GPU` runs the same frames through the GL backend
into an offscreen framebuffer instead, reading the result back at the
end rather than replaying onto the buffer every frame: see
`_headless_gl.mojo`. It raises if no GL context can be created; it never
falls back to the CPU backend.

`antialiasing` is `run`'s, with the same default, and reaches both
backends as it does in a window.

`autoscale` is `run`'s too: how the design maps onto the framebuffer,
and so is `color_scheme`: the colours the canvas starts in.

A `width`, `height`, `window_size`, or `frames` that isn't more than 0
stops the program.

```mojo
def run_headless[P: Program](
    settings: RunSettings,
    window_size: Optional[Tuple[Int, Int]] = None,
) raises -> Image
```

Run `P` without a window with `settings`, and return the last frame as an `Image`, as `run_headless`'s other form does.

The design size, the frame limit, the backend, the antialiasing, the
autoscale, and the colour scheme are the settings'; `headless` and the window settings are
ignored. `RenderBackend.AUTO` is the CPU here, so the image is the same
on every machine. A run whose `frames` is `None` lasts until `app.window.close()`.
`window_size` is the pixel size of the window the run stands in for, as
in the other form.

A `width`, `height`, `window_size`, or `frames` that isn't more than 0
stops the program.
