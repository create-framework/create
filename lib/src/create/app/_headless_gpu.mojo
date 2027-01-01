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
from create.app.app import App
from create.drawing._surface import MemorySurface

from ._step import first_step, step
from .headless import _FRAME_NANOSECONDS
from ._driver import _Driver
from ._reload import _goes_on, _lost_update, _reload
from .run_settings import _more


def _shade_on_gpu(mut renderer: GPURenderer, mut app: App):
    """Have the frames from here on shade on the graphics card, where they can:
    at the start of a run, and again in new code of the program, which may have
    a shader that the card refused put right. A shader that crashed the card
    leaves it unusable, which `has_device` then says."""
    renderer.planner.shades_on_gpu = True
    app.window._shades_on_gpu = True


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
    var app = App()
    app.window._backend = RenderBackend.GPU
    _shade_on_gpu(renderer, app)
    app.time._presents_every_frame = True
    app.window.set_design_size(width, height)
    app.window.set_autoscale(autoscale)
    # Before `__init__`, from the arguments, as in the windowed loops.
    app.window._set_viewport(state, pw, ph)
    app.window._size = (pw, ph)
    first_step(driver, app, state)
    state._backend[].present_gpu(renderer, pw, ph, state._view.scale)
    app.window._shades_on_gpu = renderer.planner.shades_on_gpu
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
            _shade_on_gpu(renderer, app)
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
        state._backend[].lend_renderer(renderer, pw, ph)
        state = step(driver, app, state^)
        if _lost_update(app, state.still):
            break
        # No window holds the frames back to what the graphics card keeps up
        # with, and SDL keeps the memory of each that waits.
        renderer.gpu.wait_for_idle()
        state._backend[].present_gpu(renderer, pw, ph, state._view.scale)
        app.window._shades_on_gpu = renderer.planner.shades_on_gpu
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
    return mem^
