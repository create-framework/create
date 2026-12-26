"""The GPU run loop: the same frame, presented from GL instead of a buffer.

It differs from `run.mojo` in exactly three places, and each is forced:

- the window is a `GLWindow`, so there is a context for `GLRenderer` to bind
  against and no host pixel buffer at all;
- the frame is stretched over the window by the renderer, in `present_gpu`,
  where the CPU loop resizes its pixel buffer with `CPUWindow.resize` and SDL
  stretches that: the GPU has no host buffer of its own to resize;
- presenting is `present_gpu` plus `swap_buffers` rather than `present` onto a
  `Surface`.

Everything else (the event arms, the clock, `step`) is shared code, so the
two loops cannot drift in what a frame is.
"""

from create.app._platform import GLWindow

from create.drawing._gpu import is_software_renderer
from create.drawing._gl_backend import GLRenderer
from create.drawing.canvas import _PersistentCanvasState
from create.drawing.render_backend import RenderBackend
from create.app.app import App

from ._events import apply_events
from ._step import first_step, step
from ._window_loop import (
    _AppliedWindow,
    _apply_window_dials,
    _apply_window_mode,
    _FramePacer,
    _finish_frame,
    _ShownFrame,
    _wait_if_idle,
)
from ._driver import _Driver
from .run_settings import RunSettings, _more
from .window_mode import WindowMode


def _open_window(title: String, settings: RunSettings) raises -> GLWindow:
    """A GL window, single-sampled: antialiasing is the renderer's, drawn
    into an offscreen multisampled framebuffer and resolved into this one,
    so it can change at runtime without recreating the window and its
    GL context."""
    return GLWindow(
        title,
        settings.width,
        settings.height,
        fullscreen=settings.mode == WindowMode.FULLSCREEN,
        resizable=settings.resizable,
        borderless=settings.mode == WindowMode.BORDERLESS,
        maximized=settings.mode == WindowMode.MAXIMIZED,
    )


def _update_dimensions(
    mut win: GLWindow, mut state: _PersistentCanvasState, mut app: App
) raises -> Float64:
    """Point the viewport at the frame, the drawable at the density the
    program draws at; return what to multiply a pointer position by to have
    it in the frame's pixels.

    The ratio goes to the event arms, which receive pointer positions in
    SDL's coordinates and must map them through a viewport measured in
    pixels. `window_size()` is in those coordinates, and differs from the
    drawable's under HiDPI or fractional scaling. A window with no area
    keeps the viewport it had, as on the CPU.
    """
    var window = win.window_size()
    var drawable = win.drawable_size()
    if min(window[0], window[1], drawable[0], drawable[1]) < 1:
        return app.window.pixel_density()
    var logical = win.logical_size()
    app.window._measure_display(logical[0], drawable[0])
    var frame = app.window._frame_size(drawable)
    app.window._set_viewport(state, frame[0], frame[1], logical)
    return Float64(frame[0]) / Float64(window[0])


def _wait_for_dimensions(
    mut win: GLWindow, mut state: _PersistentCanvasState, mut app: App
) raises:
    # Same bogus (1, 1) as the windowed loop: pump until the size is usable.
    win.settle()
    _ = _update_dimensions(win, state, app)
    while state._view.width <= 1 or state._view.height <= 1:
        _ = win.events()
        _ = _update_dimensions(win, state, app)


def _present(
    mut win: GLWindow, mut gl: GLRenderer, mut state: _PersistentCanvasState
) raises:
    # The frame's size is the viewport's, taken after events at the top of
    # the frame; the drawable is re-read, so the stretch reaches its edges.
    state._backend[].present_gpu(
        gl,
        state._view.pixel_w,
        state._view.pixel_h,
        state._view.scale,
        drawable=win.drawable_size(),
    )
    win.swap_buffers()


def _run_loop(
    mut driver: _Driver,
    mut win: GLWindow,
    var gl: GLRenderer,
    var state: _PersistentCanvasState,
    mut app: App,
    var applied: _AppliedWindow,
    frames: Optional[Int],
    unpaced: Bool,
) raises:
    """The frames after the first. `unpaced` when presenting doesn't wait for
    the display though it was asked to, so the loop has to."""
    app.time._start(win.ticks())
    var pacer = _FramePacer()
    var shown = _ShownFrame(state._view)
    # Frame 1, `__init__` and its `update`, ran in `first_step`.
    var frames_run = 1
    # the nanoseconds the last frame's mode change waited for the window
    var settling = 0
    while (
        win.is_open() and not app.window._closing and _more(frames_run, frames)
    ):
        frames_run += 1
        # In `FrameMode.ON_DEMAND`, nothing runs until something happens,
        # unless a recording or a frame limit has to run every frame.
        var waited = (
            _wait_if_idle(
                win,
                app,
                Bool(state._backend[].captures.recording) or Bool(frames),
            )
            + settling
        )
        var pointer_scale = _update_dimensions(win, state, app)
        if apply_events(win.events(), state._view, app, pointer_scale):
            win.close()
        # Re-read after events: a resize this frame changed the drawable, and
        # the bars have to reach the edge of the *new* one. The viewport is
        # re-derived from it too: the mapping taken before the events is one
        # frame stale, and rendering against it puts the whole frame in a corner
        # of the resized drawable.
        _ = _update_dimensions(win, state, app)
        var frame_start = win.ticks()
        app._advance_frame(frame_start, waited)
        app.time._redraw_needed = not shown.fits(state._view)
        # A capture made with the autoclear off starts from the last frame,
        # which the renderer's frame target still holds.
        state._backend[].lend_renderer(
            gl, state._view.pixel_w, state._view.pixel_h
        )
        state = step(driver, app, state^)
        _apply_window_dials(win, applied, app)
        var recording = Bool(state._backend[].captures.recording)
        var kept = app.time._keeps_last_image(state.drew, recording)
        if kept:
            # The renderer's frame target still holds the last frame: drop
            # this one's commands, and copy the target to the window again
            # only if the window lost it.
            state._backend[]._keep_last_frame()
            if app.window._exposed:
                _present(win, gl, state)
        else:
            _present(win, gl, state)
            shown = _ShownFrame(state._view)
        settling = _apply_window_mode(win, applied, app)
        _finish_frame(win, app, pacer, unpaced=kept or unpaced)
    state._backend[].captures.finish_recording()
    # A recording that failed to write while the run went on, and that no
    # recording call reported since: raised now rather than lost.
    state._backend[].captures.raise_failure()
    # Rule 3 from `_gl.mojo`: the context owner must outlive the last GL call,
    # and the renderer makes them when it is destroyed.
    _ = gl^
    _ = win


def run_gl(
    mut driver: _Driver,
    title: String,
    settings: RunSettings,
    vsync: Bool = True,
) raises:
    """Open a GL window and run the program `driver` calls on the GPU
    backend, with `settings`, until it quits or reaches `settings.frames`.

    `settings.mode` covers the display (`WindowMode.FULLSCREEN`/`BORDERLESS`);
    the design size is still `width`/`height`, so the program is authored
    in the same space either way and the viewport scales it to whatever the
    display turns out to be.

    `settings.antialiasing` is the multisampling level, capped at the
    driver's maximum; pixel reads replay at the same level on the CPU. See
    `Antialiasing`.

    `vsync=False` is for benchmarking only: without it every frame waits for
    the display and the measurement is the refresh rate rather than the
    renderer.

    The design-size contract is `run`'s, unchanged: `width`/`height` are
    both the window size and the space the program is authored in, scaled to
    the window by `autoscale`. `settings.backend` and `settings.headless`
    are the caller's to have read: this is the windowed GPU loop whatever
    they say.
    """
    var win = _open_window(title, settings)
    # Built after the window because its GL resources need a current context.
    var gl = GLRenderer()
    _run_in(win, gl^, driver, title, settings, vsync)


def run_gl_on_hardware(
    mut driver: _Driver, title: String, settings: RunSettings
) raises -> Bool:
    """`run_gl` where a graphics card draws the frames, for
    `RenderBackend.AUTO`; return whether the program ran.

    `False` means no window or OpenGL 3.3 context could be made, that the
    context draws on the CPU, or that the graphics card can't hold the run's
    frames. The window is closed again and the program not yet built, so the
    caller can run it on the CPU instead. An error from the run itself
    raises: the program has started, and can't start again.
    """
    var win: GLWindow
    var gl: GLRenderer
    try:
        win = _open_window(title, settings)
        gl = GLRenderer()
    except:
        return False
    if is_software_renderer(gl.gl.renderer()) or not _holds_frames(
        win, gl, settings
    ):
        # The renderer first: it deletes its GL objects in the window's
        # context.
        _ = gl^
        _ = win^
        return False
    _run_in(win, gl^, driver, title, settings, vsync=True)
    return True


def _holds_frames(
    mut win: GLWindow, mut gl: GLRenderer, settings: RunSettings
) -> Bool:
    """Whether the graphics card has room for a frame that fills `win`, at
    the antialiasing `settings` ask for. The framebuffer this makes is the
    one the first frame is drawn into."""
    try:
        # A fullscreen or maximised window only now has its size.
        win.settle()
        var size = win.drawable_size()
        gl.prepare(max(size[0], 1), max(size[1], 1), settings.antialiasing)
        return True
    except:
        return False


def _run_in(
    mut win: GLWindow,
    var gl: GLRenderer,
    mut driver: _Driver,
    title: String,
    settings: RunSettings,
    vsync: Bool,
) raises:
    """`run_gl`, in a window already open and with its renderer built."""
    var mode = settings.mode
    var width = settings.width
    var height = settings.height
    var resizable = settings.resizable
    # A driver that can't change it (WSLg's) keeps its own interval, which
    # may be none: the loop then holds frames to the display's rate itself.
    var changed = win.set_swap_interval(1 if vsync else 0)
    var unpaced = vsync and not changed
    # The state carries the viewport, so it has to exist before
    # `_wait_for_dimensions` rather than inside the loop.
    var state = _PersistentCanvasState()
    state._backend[].antialiasing = settings.antialiasing
    state.color_scheme = settings.color_scheme
    var app = App()
    app.window._backend = RenderBackend.GPU
    app.window.set_design_size(width, height)
    app.window.set_autoscale(settings.autoscale)
    app.window.set_title(title)
    app.window.set_resizable(resizable)
    app.window.set_mode(mode)
    # Before `__init__`, from `run`'s arguments, as in the CPU loop.
    _wait_for_dimensions(win, state, app)
    app.input._clipboard = win.clipboard()
    var applied = _AppliedWindow(app)
    first_step(driver, app, state)
    _apply_window_dials(win, applied, app)
    _present(win, gl, state)
    # The clock starts in the loop, so a wait here never reaches a delta.
    _ = _apply_window_mode(win, applied, app)
    _run_loop(driver, win, gl^, state^, app, applied^, settings.frames, unpaced)
