from create.drawing.canvas import _PersistentCanvasState
from create.app.app import App
from create.app.window import _check_size
from create._stop import _stop
from std.reflection import SourceLocation, call_location
from create.color.color_scheme import ColorScheme
from create.drawing.antialiasing import Antialiasing
from create.drawing.autoscale import Autoscale
from create.drawing.render_backend import RenderBackend
from ._step import first_step, step
from ._headless_gpu import _run_headless_gpu
from .program import Program
from ._driver import _Driver, _Host, _RunHeadless, _RunSettings
from ._reload import _goes_on, _lost_update, _reload
from .run_settings import RunSettings, _check_frames, _more
from create._native import Slot, address, check, entry
from create.drawing._surface import MemorySurface
from create.image.image import Image
from create.image.pixel_buffer import PixelBuffer

comptime _FRAME_NANOSECONDS = 16_000_000
"""Synthetic frame duration, 16 ms, so a program that integrates delta is
reproducible run to run rather than dependent on how fast the test machine
got through the loop."""


@always_inline
def run_headless[
    P: Program
](
    *,
    width: Int = 1280,
    height: Int = 720,
    frames: Int = 1,
    window_size: Optional[Tuple[Int, Int]] = None,
    backend: RenderBackend = RenderBackend.CPU,
    antialiasing: Antialiasing = Antialiasing.MEDIUM,
    autoscale: Autoscale = Autoscale.FIT,
    color_scheme: ColorScheme = ColorScheme.light(),
) raises -> Image:
    """Run `P` without a window for `frames` frames, and return the last
    one as an `Image`, read back with `pixel(x, y)` in image coordinates
    (top-left origin, y down).

    The same sequence as `run`, minus the window: frame 1 is `__init__`
    followed by the first `update`, and each later frame is one `update`,
    with the letterbox painted after each. `frames=1`, the default, returns
    frame 1. `width` and `height` are the design size, 1280 by 720 as in
    `run`; `window_size` is the pixel size of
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

    `backend=RenderBackend.GPU` runs the same frames through the GPU backend
    instead, Vulkan on Linux and Metal on macOS, and reads the result back at
    the end. It raises where neither is available; it never falls back to the
    CPU backend.

    `antialiasing` is `run`'s, with the same default, and reaches both
    backends as it does in a window.

    `autoscale` is `run`'s too: how the design maps onto the framebuffer,
    and so is `color_scheme`: the colours the canvas starts in.

    A `width`, `height`, `window_size`, or `frames` that isn't more than 0
    stops the program.
    """
    _check_size("run_headless", width, height, call_location())
    _check_frames("run_headless", frames, call_location())
    _check_window_size(window_size, call_location())
    return _start_headless[P](
        RunSettings(
            width=width,
            height=height,
            backend=backend,
            antialiasing=antialiasing,
            autoscale=autoscale,
            color_scheme=color_scheme,
            headless=True,
            frames=frames,
        ),
        window_size,
    )


@always_inline
def run_headless[
    P: Program
](
    settings: RunSettings,
    *,
    window_size: Optional[Tuple[Int, Int]] = None,
) raises -> Image:
    """Run `P` without a window with `settings`, and return the last frame
    as an `Image`, as `run_headless`'s other form does.

    The design size, the frame limit, the backend, the antialiasing, the
    autoscale, and the colour scheme are the settings'; `headless` and the
    window settings are ignored. `RenderBackend.AUTO` is the CPU here, so the
    image is the same on every machine. Settings whose `frames` is `None`
    run 1 frame, as the other form does by default: give a program that ends
    itself with `app.window.close()` a limit it won't reach.
    `window_size` is the pixel size of the window the run stands in for, as
    in the other form.

    A `width`, `height`, `window_size`, or `frames` that isn't more than 0
    stops the program.
    """
    _check_size(
        "run_headless", settings.width, settings.height, call_location()
    )
    _check_frames("run_headless", settings.frames, call_location())
    _check_window_size(window_size, call_location())
    var limited = settings
    limited.frames = settings.frames.or_else(1)
    return _start_headless[P](limited, window_size)


def _check_window_size(
    window_size: Optional[Tuple[Int, Int]], at: SourceLocation
):
    """Stop the program unless `window_size`, if given, is more than 0 each
    way."""
    if window_size:
        var (window_width, window_height) = window_size.value()
        if window_width <= 0 or window_height <= 0:
            _stop(
                "run_headless",
                String(
                    (
                        "window_size's width and height must be more than 0,"
                        " got window_size=("
                    ),
                    window_width,
                    ", ",
                    window_height,
                    ")",
                ),
                at,
            )


def _start_headless[
    P: Program
](
    settings: RunSettings, window_size: Optional[Tuple[Int, Int]]
) raises -> Image:
    """Run `P` headless in the compiled library, with arguments
    `run_headless` has checked where it is inlined."""
    # On the heap, since the library writes the program into it.
    var host = Slot(_Host[P]())
    var driver = _Driver.of[P](host.address())
    var run_settings = _RunSettings("headless", settings, window_size)
    var image = Slot(Optional[Image]())
    var error = Slot(String())
    var ok = entry[_RunHeadless, "create_run_headless"]()(
        address(run_settings), address(driver), image.address(), error.address()
    )
    # Passed by address only, so kept alive past the call by hand.
    _ = run_settings^
    _ = driver^
    _ = host^
    check(ok, error^)
    var last = image^.take()
    return last.take()


def _run_headless(
    settings: _RunSettings, mut driver: _Driver, *, reloads: Bool = False
) raises -> Image:
    """`run_headless`, in the compiled library. `reloads` for a `run` without
    a window, which makes way for newer code. `run_headless` itself never
    does: a program's `main` can call it on the way to `run`, and only `run`
    says what a build runs (see `_reload.mojo`)."""
    var width = settings.settings.width
    var height = settings.settings.height
    var frames = settings.settings.frames
    var window_size = settings.window_size
    var backend = settings.settings.backend
    var antialiasing = settings.settings.antialiasing
    var autoscale = settings.settings.autoscale
    var color_scheme = settings.settings.color_scheme
    # `AUTO` is the CPU here: the same pixels on every machine.
    if backend == RenderBackend.GPU:
        return _image_of(
            _run_headless_gpu(
                driver,
                width,
                height,
                frames,
                window_size,
                antialiasing,
                autoscale,
                color_scheme,
                reloads=reloads,
            )
        )
    var pw = window_size.value()[0] if window_size else width
    var ph = window_size.value()[1] if window_size else height
    var mem = MemorySurface(pw, ph)
    var state = _PersistentCanvasState()
    state._backend[].antialiasing = antialiasing
    state.color_scheme = color_scheme
    var app = App()
    app.time._presents_every_frame = True
    app.window.set_design_size(width, height)
    app.window.set_autoscale(autoscale)
    # Before `__init__`, from the arguments, as in the windowed loops.
    app.window._set_viewport(state, pw, ph)
    app.window._size = (pw, ph)
    first_step(driver, app, state)
    state._backend[].present(mem.surface(), state._view.scale)
    var now = 0
    app.time._start(now)
    # Frame 1, `__init__` and its `update`, ran in `first_step`.
    var frames_run = 1
    while not app.window._closing and _more(frames_run, frames):
        # A run with a frame limit ends by itself, and its last frame may be
        # what the program is after, so only one without makes way for newer
        # code.
        if reloads and not frames and _reload()[].check():
            if not _goes_on(driver, app):
                break
        frames_run += 1
        # Re-derived every frame, as the windowed loops do, so a dial turned
        # in `__init__` or a previous `update` reaches this one.
        app.window._set_viewport(state, pw, ph)
        app.window._size = (pw, ph)
        # This frame's presses, releases, and typed text start empty, as
        # apply_events starts them in the windowed loops: there are no events
        # here, but a program may feed the app's devices itself.
        app._new_input_frame()
        now += _FRAME_NANOSECONDS
        app._advance_frame(now)
        # every frame drawn, whatever the frame mode: nothing to wait for
        state._backend[].lend_window(mem.data.unsafe_ptr(), pw, ph)
        state = step(driver, app, state^)
        if _lost_update(app, state.still):
            break
        state._backend[].present(mem.surface(), state._view.scale)
    state._backend[].captures.finish_recording()
    # A recording that failed to write while the run went on, and that no
    # recording call reported since: raised now rather than lost.
    state._backend[].captures.raise_failure()
    return _image_of(mem^)


def _image_of(var mem: MemorySurface) raises -> Image:
    """`mem`'s pixels as an `Image`, taken over without a copy."""
    var buffer = PixelBuffer(0, 0)
    buffer._width = mem.width
    buffer._height = mem.height
    buffer._data = mem^._take_data()
    return Image(buffer^)
