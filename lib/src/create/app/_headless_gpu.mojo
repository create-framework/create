"""The headless GPU loop: `run_headless`'s frame, drawn by a `GPURenderer`
instead of into a `MemorySurface`, then read back into one.

Exists for the same reason `run_headless` does (no window, no display, a
plain owned buffer at the end), but through the GPU backend, so a test can
assert on GPU-only behaviour (batching, texture slots, vertex buffer growth)
that the CPU-vs-GPU parity test is structurally blind to.

Does **not** cover the drawable-size-versus-logical-size distinction that
`_run_gpu.mojo` re-reads every frame: a frame with no window has one size and
no window manager to disagree with it. That stays a windowed-only concern.
"""

from create.app._platform import HeadlessVideo

from create.color.color_scheme import ColorScheme
from create.drawing.antialiasing import Antialiasing
from create.drawing.autoscale import Autoscale
from create.drawing.render_backend import RenderBackend
from create.drawing._gpu_renderer import GPURenderer
from create.drawing.canvas import _PersistentCanvasState
from create.drawing._surface import MemorySurface

from ._step import first_step, step
from .headless import _FRAME_NANOSECONDS
from ._driver import _Driver
from ._reload import _goes_on, _lost_update, _reload
from .run_settings import _more
from create.time._time_state import _time
from create.app._window_state import _window
from create.app.window import Window
from ._run_state import _RunScope, _new_input_frame, _advance_frame


def _run_headless_gpu(
    mut driver: _Driver,
    width: Int,
    height: Int,
    frames: Optional[Int] = 1,
    window_size: Optional[Tuple[Int, Int]] = None,
    antialiasing: Antialiasing = Antialiasing.OFF,
    autoscale: Autoscale = Autoscale.FIT,
    color_scheme: ColorScheme = ColorScheme.light(),
    *,
    reloads: Bool = False,
) raises -> MemorySurface:
    """Run the program `driver` calls through the GPU backend for `frames`
    frames, and return the last one as a `MemorySurface`.

    Same contract as `run_headless`, down to which frame `step` sees: the
    only difference is where the pixels come from: the renderer's frame, read
    back once after the last one rather than replayed onto an owned buffer
    every frame. Raises if there is no graphics device; never falls back to
    the CPU backend, which would let a "GPU" test pass without touching a
    driver.

    `antialiasing` multisamples as in a window.

    `reloads` is `_run_headless`'s: whether the run makes way for newer code.
    """
    var pw = window_size.value()[0] if window_size else width
    var ph = window_size.value()[1] if window_size else height

    # Before the renderer: a graphics device needs SDL's video.
    var video = HeadlessVideo()
    var renderer = GPURenderer()
    var state = _PersistentCanvasState()
    state._backend[].antialiasing = antialiasing
    state.color_scheme = color_scheme
    var scope = _RunScope()
    _window()[]._backend = RenderBackend.GPU
    _time()[]._presents_every_frame = True
    Window.set_design_size(width, height)
    Window.set_autoscale(autoscale)
    # Before `__init__`, from the arguments, as in the windowed loops.
    _window()[]._set_viewport(state, pw, ph)
    first_step(driver, state)
    state._backend[].present_gpu(renderer, pw, ph, state._view.scale)
    var now = 0
    _time()[]._start(now)
    # Frame 1, `__init__` and its `update`, ran in `first_step`.
    var frames_run = 1
    while not _window()[]._closing and _more(frames_run, frames):
        # A run with a frame limit ends by itself, and its last frame may be
        # what the program is after, so only one without makes way for newer
        # code.
        if reloads and not frames and _reload()[].check():
            if not _goes_on(driver):
                break
        frames_run += 1
        # Re-derived every frame, as the windowed loops do, so a dial turned
        # in `__init__` or a previous `update` reaches this one.
        _window()[]._set_viewport(state, pw, ph)
        # This frame's presses, releases, and typed text start empty, as
        # apply_events starts them in the windowed loops: there are no events
        # here, but a program may feed the devices itself.
        _new_input_frame()
        now += _FRAME_NANOSECONDS
        _advance_frame(now)
        # every frame drawn, whatever the frame mode: nothing to wait for
        state._backend[].lend_renderer(renderer, pw, ph)
        state = step(driver, state^)
        if _lost_update(state.still):
            break
        # No window holds the frames back to what the graphics card keeps up
        # with, and SDL keeps the memory of each that waits.
        renderer.gpu.wait_for_idle()
        state._backend[].present_gpu(renderer, pw, ph, state._view.scale)
    state._backend[].captures.finish_recording()
    # A recording that failed to write while the run went on, and that no
    # recording call reported since: raised now rather than lost.
    state._backend[].captures.raise_failure()

    var pixels = renderer.read_frame()
    var mem = MemorySurface(pw, ph)
    mem.data = pixels^

    # The device is closed before SDL's video.
    _ = renderer^
    _ = video^
    _ = scope^  # the run's state, kept until here
    return mem^
