from std.reflection import SourceLocation, call_location

from create._native import Slot, address, check, entry
from create._stop import _stop
from create.color.color_scheme import ColorScheme
from create.drawing.antialiasing import Antialiasing
from create.drawing.autoscale import Autoscale
from create.drawing.render_backend import RenderBackend
from create.image.image import Image
from ._driver import _Driver, _Host, _RunHeadless, _RunSettings
from ._headless_loop import _HeadlessLoop
from ._reload import _goes_on, _reload
from ._title import _title_of
from .program import Program
from .run_settings import RunSettings, _check_frames, _more
from .window import _check_size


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
    `app.time.set_frame_mode` asks for: there are no events to wait for. To
    give the program input, or to look at it between frames, step a
    `HeadlessRun` instead.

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
    _check_window_size("run_headless", window_size, call_location())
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
    _check_window_size("run_headless", window_size, call_location())
    var limited = settings
    limited.frames = settings.frames.or_else(1)
    return _start_headless[P](limited, window_size)


def _check_window_size(
    subject: StaticString,
    window_size: Optional[Tuple[Int, Int]],
    at: SourceLocation,
):
    """Stop the program unless `window_size`, if given, is more than 0 each
    way."""
    if window_size:
        var (window_width, window_height) = window_size.value()
        if window_width <= 0 or window_height <= 0:
            _stop(
                subject,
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
    var run_settings = _RunSettings(_title_of[P](), settings, window_size)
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
    var loop = _HeadlessLoop(settings)
    loop.start(driver)
    var frames = settings.settings.frames
    while not loop.has_ended and _more(loop.frames_run, frames):
        # A run with a frame limit ends by itself, and its last frame may be
        # what the program is after, so only one without makes way for newer
        # code.
        if reloads and not frames and _reload()[].check():
            if not _goes_on(driver, loop.app):
                break
            loop.shade_on_gpu()
        if not loop.step(driver):
            break
    loop.finish()
    return loop.image()
