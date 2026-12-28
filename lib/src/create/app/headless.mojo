from create.app.window import _check_size, _window
from create._stop import _stop
from std.reflection import SourceLocation, call_location
from create.color.color_scheme import ColorScheme
from create.drawing.antialiasing import Antialiasing
from create.drawing.autoscale import Autoscale
from create.drawing.render_backend import RenderBackend
from ._headless_gpu import _run_headless_gpu
from .program import Program
from ._driver import _Driver, _Host, _RunHeadless, _RunSettings
from ._reload import _goes_on, _reload
from .run_settings import RunSettings, _check_frames, _more
from create._native import Slot, address, check, entry
from create.image.image import Image
from ._headless_run import _HeadlessRun, _image_of
from ._run_state import _RunScope


@always_inline
def run_headless[
    P: Program
](
    width: Int,
    height: Int,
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
    with the letterbox painted after each. `frames=1` returns frame 1. `width`
    and `height` are the design size; `window_size` is the pixel size of
    the window it stands in for, the design size when `None`: pass a
    different shape to exercise autoscale, since a design that matches the
    window maps 1:1 and leaves no bars. The returned image is that size.

    Time is synthetic and the input is empty, so the result depends only on
    the program. Every frame runs and is drawn, whatever
    `Time.set_frame_mode` asks for: there are no events to wait for. A
    program that feeds `Input` itself (a test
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
    window_size: Optional[Tuple[Int, Int]] = None,
) raises -> Image:
    """Run `P` without a window with `settings`, and return the last frame
    as an `Image`, as `run_headless`'s other form does.

    The design size, the frame limit, the backend, the antialiasing, the
    autoscale, and the colour scheme are the settings'; `headless` and the window settings are
    ignored. `RenderBackend.AUTO` is the CPU here, so the image is the same
    on every machine. A run whose `frames` is `None` lasts until `Window.main().close()`.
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
    return _start_headless[P](settings, window_size)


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
    var frames = settings.settings.frames
    # `AUTO` is the CPU here: the same pixels on every machine.
    if settings.settings.backend == RenderBackend.GPU:
        var frame = _run_headless_gpu(
            driver,
            settings.settings.width,
            settings.settings.height,
            frames,
            settings.window_size,
            settings.settings.antialiasing,
            settings.settings.autoscale,
            settings.settings.color_scheme,
            reloads=reloads,
        )
        var width = frame.width
        var height = frame.height
        return _image_of(frame^._take_data(), width, height)
    var scope = _RunScope()
    # Frame 1, `__init__` and its `update`.
    var run = _HeadlessRun(driver, settings)
    while not _window()[]._closing and _more(run.frames_run, frames):
        # A run with a frame limit ends by itself, and its last frame may be
        # what the program is after, so only one without makes way for newer
        # code.
        if reloads and not frames and _reload()[].check():
            if not _goes_on(driver):
                break
        if not run.frame(driver):
            break
    run.finish()
    _ = scope^  # the run's state, kept until here
    return run^.take_image()
