"""The GPU run loop: the same frame, drawn by the graphics card instead of into
a buffer.

It differs from `run.mojo` in exactly three places, and each is forced:

- the window is a `GPUWindow`, which has no host pixel buffer at all;
- the frame is stretched over the window by `GPURenderer.present`, where the CPU
  loop resizes its pixel buffer with `CPUWindow.resize` and SDL stretches that;
- presenting is `present_gpu`, which draws the frame, plus
  `GPURenderer.present`, which shows it, rather than `present` onto a `Surface`.
  A window can refuse a frame, and is then shown it again until it takes it.

Everything else (the event arms, the clock, `step`) is shared code, so the
two loops cannot drift in what a frame is.
"""

from create.app._platform import GPUWindow

from create.drawing._gpu import is_software_renderer
from create.drawing._gpu_renderer import GPURenderer
from create.drawing.canvas import _PersistentCanvasState
from create.drawing.render_backend import RenderBackend
from create.app.app import App

from ._events import apply_events
from ._step import first_step, step
from ._window_loop import (
    _AppliedWindow,
    _apply_title,
    _apply_window_dials,
    _apply_window_mode,
    _FramePacer,
    _finish_frame,
    _has_size,
    _idle_ms,
    _ShownFrame,
    _wait_if_idle,
)
from ._driver import _Driver
from ._kept_window import _KeptWindow, _kept_windows
from ._reload import _goes_on, _lost_update, _reload
from ._extra_windows import _extra_windows
from .run_settings import RunSettings, _more
from .window_mode import WindowMode


comptime _RETRY_MS = 100
"""How long an idle loop waits before it shows a frame again that the window
refused."""


def _open_window(
    title: String, settings: RunSettings, vsync: Bool = True
) raises -> GPUWindow:
    return GPUWindow(
        title,
        settings.width,
        settings.height,
        fullscreen=settings.mode == WindowMode.FULLSCREEN,
        resizable=settings.resizable,
        borderless=settings.mode == WindowMode.BORDERLESS,
        maximized=settings.mode == WindowMode.MAXIMIZED,
        vsync=vsync,
    )


def _update_dimensions(
    mut win: GPUWindow, mut state: _PersistentCanvasState, mut app: App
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
    mut win: GPUWindow, mut state: _PersistentCanvasState, mut app: App
) raises:
    # Same bogus (1, 1) as the windowed loop: pump until the size is usable.
    win.settle()
    _ = _update_dimensions(win, state, app)
    while not _has_size(
        state._view, win.window_size(), app.window._window_mode
    ):
        _ = win.events()
        _ = _update_dimensions(win, state, app)


def _present(
    mut win: GPUWindow,
    mut renderer: GPURenderer,
    mut state: _PersistentCanvasState,
) raises -> Bool:
    """Draw the frame and show it; return whether the window took it."""
    # The frame's size is the viewport's, taken after events at the top of
    # the frame. The window's is its own by now, and the frame is stretched
    # over it.
    state._backend[].present_gpu(
        renderer,
        state._view.pixel_w,
        state._view.pixel_h,
        state._view.scale,
    )
    return _show(win, renderer)


def _show(mut win: GPUWindow, mut renderer: GPURenderer) raises -> Bool:
    """Show the last frame drawn once the display can take it; return whether
    the window took it."""
    win.wait_for_display()
    return renderer.present()


def _wait_until_shown(
    mut win: GPUWindow,
    mut renderer: GPURenderer,
    mut applied: _AppliedWindow,
    app: App,
    every_frame: Bool,
    mut refused: Bool,
) raises -> Int:
    """`_wait_if_idle`, which also tries every `_RETRY_MS` to show the last
    frame while the window has `refused` it: nothing says when a window takes
    frames again, and an idle program may never draw another. Newer code of the
    program ends it, as it ends `_wait_if_idle`."""
    var start = win.ticks()
    while refused:
        var idle = _idle_ms(win, app, every_frame)
        if idle == 0 or _reload()[].check():
            break
        _apply_title(win, applied, app)
        var timeout_ms = _RETRY_MS if idle < 0 else min(idle, _RETRY_MS)
        if win.wait_events(timeout_ms):
            return win.ticks() - start
        refused = not _show(win, renderer)
    var tried = win.ticks() - start
    return tried + _wait_if_idle(win, applied, app, every_frame)


def _run_loop(
    mut driver: _Driver,
    mut win: GPUWindow,
    var renderer: GPURenderer,
    var state: _PersistentCanvasState,
    mut app: App,
    var applied: _AppliedWindow,
    frames: Optional[Int],
    var refused: Bool,
) raises:
    """The frames after the first. `refused` says that the window didn't take
    the last frame drawn, which is then still to be shown."""
    app.time._start(win.ticks())
    var pacer = _FramePacer()
    var shown = _ShownFrame(state._view)
    # Frame 1, `__init__` and its `update`, ran in `first_step`.
    var frames_run = 1
    # the nanoseconds the last frame's mode change waited for the window
    var settling = 0
    while (
        (win.is_open() or _extra_windows()[].any_open())
        and not app.window._closing
        and _more(frames_run, frames)
    ):
        frames_run += 1
        # In `FrameMode.ON_DEMAND`, nothing runs until something happens,
        # unless a recording or a frame limit has to run every frame.
        var waited = (
            _wait_until_shown(
                win,
                renderer,
                applied,
                app,
                Bool(state._backend[].captures.recording) or Bool(frames),
                refused,
            )
            + settling
        )
        var reloaded = _reload()[].check()
        if reloaded:
            var start = win.ticks()
            if not _goes_on(driver, app):
                break
            waited += win.ticks() - start
        var pointer_scale = _update_dimensions(win, state, app)
        var events = win.events()
        if apply_events(
            events, state._view, app, pointer_scale, win.event_sources()
        ):
            win.close()
            app.window._closing = True
        if _extra_windows()[].main_closed and win.is_open():
            win.close()
            if _extra_windows()[].any_open():
                win.hide()
        if _reload()[].is_pending():
            break  # Ctrl+Shift+R
        # Re-read after events: a resize this frame changed the drawable, and
        # the bars have to reach the edge of the *new* one. The viewport is
        # re-derived from it too: the mapping taken before the events is one
        # frame stale, and rendering against it puts the whole frame in a corner
        # of the resized drawable.
        _ = _update_dimensions(win, state, app)
        _extra_windows()[].measure()
        var frame_start = win.ticks()
        app._advance_frame(frame_start, waited)
        # New code can draw something else, so the last image doesn't stand.
        app.time._redraw_needed = reloaded or not shown.fits(state._view)
        # A capture made with the autoclear off starts from the last frame,
        # which the renderer's frame target still holds.
        state._backend[].lend_renderer(
            renderer, state._view.pixel_w, state._view.pixel_h
        )
        state = step(driver, app, state^)
        if _lost_update(app, state.still):
            break
        _apply_window_dials(win, applied, app)
        var recording = Bool(state._backend[].captures.recording)
        var kept = app.time._keeps_last_image(state.drew, recording)
        # Whether the window took a frame, which waits for the display.
        var took = False
        if not win.is_open():
            state._backend[]._keep_last_frame()
            refused = False
        elif kept:
            # The renderer's frame target still holds the last frame: drop
            # this one's commands, and show the target in the window again
            # only if the window lost it or never took it.
            state._backend[]._keep_last_frame()
            if app.window._exposed or refused:
                took = _show(win, renderer)
                refused = not took
        else:
            took = _present(win, renderer, state)
            refused = not took
            shown = _ShownFrame(state._view)
        var waited_for_display = _extra_windows()[].finish(main_waited=took)
        settling = _apply_window_mode(win, applied, app)
        _finish_frame(win, app, pacer, unpaced=not waited_for_display)
    state._backend[].captures.finish_recording()
    # A recording that failed to write while the run went on, and that no
    # recording call reported since: raised now rather than lost.
    state._backend[].captures.raise_failure()
    # PROTOTYPE: before the main window's renderer. Each has a graphics device
    # of its own, and releasing a window on one crashes in NVIDIA's driver once
    # the device opened first is gone.
    _extra_windows()[].stop()
    # The renderer lets go of the window when it is destroyed.
    _ = renderer^
    _ = win


def run_gpu(
    mut driver: _Driver,
    title: String,
    settings: RunSettings,
    vsync: Bool = True,
) raises:
    """Open a window and run the program `driver` calls on the GPU
    backend, with `settings`, until it quits or reaches `settings.frames`.

    `settings.mode` covers the display (`WindowMode.FULLSCREEN`/`BORDERLESS`);
    the design size is still `width`/`height`, so the program is authored
    in the same space either way and the viewport scales it to whatever the
    display turns out to be.

    `settings.antialiasing` is the multisampling level, capped at the
    graphics card's maximum; pixel reads replay at the same level on the CPU. See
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
    if _run_in_kept_window(driver, title, settings, vsync):
        return
    var win = _open_window(title, settings, vsync)
    var renderer = _open_renderer(win)
    _run_and_keep(
        _KeptWindow(win^, settings), renderer^, driver, title, settings, vsync
    )


def _open_renderer(win: GPUWindow) raises -> GPURenderer:
    """A renderer that shows its frames in `win`. A graphics device needs SDL's
    video, which the window started."""
    var renderer = GPURenderer()
    renderer.show_in(win.handle(), waits=not win.waits_for_display())
    return renderer^


def _run_in_kept_window(
    mut driver: _Driver, title: String, settings: RunSettings, vsync: Bool
) raises -> Bool:
    """`run_gpu` in the GPU window the last run kept open for this one; return
    whether there was one. The renderer is new, so nothing it keeps, such as
    an image's texture, is the last program's."""
    ref windows = _kept_windows()[]
    if not windows.gpu:
        return False
    var kept = windows.gpu.take()
    var fitted = kept.fit(title, settings)
    var renderer = _open_renderer(kept.window)
    _run_and_keep(kept^, renderer^, driver, title, fitted, vsync)
    return True


def _run_and_keep(
    var kept: _KeptWindow[GPUWindow],
    var renderer: GPURenderer,
    mut driver: _Driver,
    title: String,
    settings: RunSettings,
    vsync: Bool,
) raises:
    """`_run_in`, then keep the window open if a reload ended the run."""
    _run_in(kept, renderer^, driver, title, settings, vsync)
    if _reload()[].is_pending():
        _kept_windows()[].gpu = kept^


def run_gpu_on_hardware(
    mut driver: _Driver, title: String, settings: RunSettings
) raises -> Bool:
    """`run_gpu` where a graphics card draws the frames, for
    `RenderBackend.AUTO`; return whether the program ran.

    `False` means no window could be made, that there is no graphics card or
    it can't show frames in the window, that its driver draws on the CPU, or
    that it can't hold the run's frames. The window is closed again and the
    program not yet built, so the caller can run it on the CPU instead. An
    error from the run itself raises: the program has started, and can't start
    again.
    """
    if _run_in_kept_window(driver, title, settings, vsync=True):
        return True
    var win: GPUWindow
    var renderer: GPURenderer
    try:
        win = _open_window(title, settings)
        renderer = _open_renderer(win)
    except:
        return False
    if is_software_renderer(renderer.gpu.name()) or not _holds_frames(
        win, renderer, settings
    ):
        # The renderer first: it lets go of the window.
        _ = renderer^
        _ = win^
        return False
    _run_and_keep(
        _KeptWindow(win^, settings),
        renderer^,
        driver,
        title,
        settings,
        vsync=True,
    )
    return True


def _holds_frames(
    mut win: GPUWindow, mut renderer: GPURenderer, settings: RunSettings
) -> Bool:
    """Whether the graphics card has room for a frame that fills `win`, at
    the antialiasing `settings` ask for. The target this makes is the
    one the first frame is drawn into."""
    try:
        # A fullscreen or maximised window only now has its size.
        win.settle()
        var size = win.drawable_size()
        renderer.prepare(
            max(size[0], 1), max(size[1], 1), settings.antialiasing
        )
        return True
    except:
        return False


def _run_in(
    mut kept: _KeptWindow[GPUWindow],
    var renderer: GPURenderer,
    mut driver: _Driver,
    title: String,
    settings: RunSettings,
    vsync: Bool,
) raises:
    """`run_gpu`, in a window already open and with its renderer built. The
    renderer is gone when this returns, and the window still open, unless it
    was closed. `kept` then has the mode the program left it in."""
    ref win = kept.window
    var mode = settings.mode
    var width = settings.width
    var height = settings.height
    var resizable = settings.resizable
    if not vsync:
        _ = renderer.set_vsync(False)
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
    kept.give_mode(app.window, mode)
    # Before `__init__`, from `run`'s arguments, as in the CPU loop.
    _wait_for_dimensions(win, state, app)
    app.input._clipboard = win.clipboard()
    var applied = _AppliedWindow(app)
    _extra_windows()[].start(True, settings.antialiasing, settings.color_scheme)
    first_step(driver, app, state)
    _apply_window_dials(win, applied, app)
    var refused = not _present(win, renderer, state)
    _ = _extra_windows()[].finish(main_waited=not refused)
    # The clock starts in the loop, so a wait here never reaches a delta.
    _ = _apply_window_mode(win, applied, app)
    _run_loop(
        driver,
        win,
        renderer^,
        state^,
        app,
        applied^,
        settings.frames,
        refused,
    )
    _extra_windows()[].stop()
    kept.note_mode(app.window)
