"""The headless GPU loop: `run_headless`'s frame, presented into an offscreen
`_GLTarget` instead of a `MemorySurface`, then read back into one.

Exists for the same reason `run_headless` does (no window, no display, a
plain owned buffer at the end), but through the GL backend, so a test can
assert on GPU-only behaviour (batching, texture-unit coexistence, vertex
buffer growth) that the CPU-vs-GPU parity test is structurally blind to.

Does **not** cover the drawable-size-versus-logical-size distinction that
`_run_gl.mojo` re-reads every frame: an FBO has one size and no
window manager to disagree with it. That stays a windowed-only concern.
"""

from create.app._platform import GLWindow

from create.drawing._gl import GL
from create.drawing._gl_target import _GLTarget
from create.color.color_scheme import ColorScheme
from create.drawing.antialiasing import Antialiasing
from create.drawing.autoscale import Autoscale
from create.drawing.render_backend import RenderBackend
from create.drawing._gl_backend import GLRenderer
from create.drawing.canvas import _PersistentCanvasState
from create.app.app import App
from create.drawing._surface import MemorySurface

from ._step import first_step, step
from .headless import _FRAME_NANOSECONDS
from ._driver import _Driver
from .run_settings import _more


def _open_headless_window() raises -> GLWindow:
    """Tiny and never rendered into: the frame lands in the `_GLTarget` FBO,
    and this exists only because a GL context needs a window to belong to.
    So it is not multisampled either, and offscreen: never shown, no display
    needed.

    This is what raises when there is no GL context at all.
    """
    return GLWindow("headless", 64, 64, offscreen=True)


def _run_headless_gl(
    mut driver: _Driver,
    width: Int,
    height: Int,
    frames: Optional[Int] = 1,
    window_size: Optional[Tuple[Int, Int]] = None,
    antialiasing: Antialiasing = Antialiasing.OFF,
    autoscale: Autoscale = Autoscale.FIT,
    color_scheme: ColorScheme = ColorScheme.light(),
) raises -> MemorySurface:
    """Run the program `driver` calls through the GPU backend for `frames`
    frames, and return the last one as a `MemorySurface`.

    Same contract as `run_headless`, down to which frame `step` sees: the
    only difference is where the pixels come from: a `_GLTarget` framebuffer
    object, read back once after the last frame rather than replayed onto an
    owned buffer every frame. Raises if no GL context can be created; never
    falls back to the CPU backend, which would let a "GPU" test pass without
    touching a driver.

    `antialiasing` multisamples as in a window: the renderer draws into its
    own multisampled framebuffer and resolves into the `_GLTarget`.
    """
    var pw = window_size.value()[0] if window_size else width
    var ph = window_size.value()[1] if window_size else height

    var win = _open_headless_window()
    var target = _GLTarget(GL(), pw, ph)

    # After the window: its GL resources need a current context.
    var gl = GLRenderer()
    var state = _PersistentCanvasState()
    state._backend[].antialiasing = antialiasing
    state.color_scheme = color_scheme
    var app = App()
    app.window._backend = RenderBackend.GPU
    app.time._presents_every_frame = True
    app.window.set_design_size(width, height)
    app.window.set_autoscale(autoscale)
    # Before `__init__`, from the arguments, as in the windowed loops.
    app.window._set_viewport(state, pw, ph)
    first_step(driver, app, state)
    state._backend[].present_gpu(gl, pw, ph, state._view.scale)
    var now = 0
    app.time._start(now)
    # Frame 1, `__init__` and its `update`, ran in `first_step`.
    var frames_run = 1
    while not app.window._closing and _more(frames_run, frames):
        frames_run += 1
        # Re-derived every frame, as the windowed loops do, so a dial turned
        # in `__init__` or a previous `update` reaches this one.
        app.window._set_viewport(state, pw, ph)
        # This frame's presses, releases, and typed text start empty, as
        # apply_events starts them in the windowed loops: there are no events
        # here, but a program may feed the app's devices itself.
        app._new_input_frame()
        now += _FRAME_NANOSECONDS
        app._advance_frame(now)
        # every frame drawn, whatever the frame mode: nothing to wait for
        state._backend[].lend_renderer(gl, pw, ph)
        state = step(driver, app, state^)
        state._backend[].present_gpu(gl, pw, ph, state._view.scale)
    state._backend[].captures.finish_recording()
    # A recording that failed to write while the run went on, and that no
    # recording call reported since: raised now rather than lost.
    state._backend[].captures.raise_failure()

    var pixels = gl.read_frame(pw, ph)
    var mem = MemorySurface(pw, ph)
    mem.data = pixels^

    # Rule 3 from `_gl.mojo`: the context owner must outlive the last GL
    # call, and both the renderer and `target` make them when torn down.
    _ = gl^
    _ = target^
    _ = win^
    return mem^
