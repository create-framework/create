from create.app._platform.cpu_window import CPUWindow
from create.color.color_scheme import ColorScheme
from create.drawing.antialiasing import Antialiasing
from create.drawing.autoscale import Autoscale
from create.drawing.render_backend import RenderBackend
from create.drawing.canvas import _PersistentCanvasState
from create.app.app import App
from create.app.window import _check_size
from std.reflection import call_location
from ._events import apply_events
from ._step import first_step, step
from ._window_loop import (
    _AppliedWindow,
    _apply_window_dials,
    _apply_window_mode,
    _FramePacer,
    _finish_frame,
    _has_size,
    _ShownFrame,
    _wait_if_idle,
)
from create.drawing._surface import Surface
from .program import Program
from .window_mode import WindowMode
from ._run_gpu import run_gpu, run_gpu_on_hardware
from ._driver import _Driver, _Host, _Run, _RunSettings
from ._kept_window import _KeptWindow, _kept_windows
from ._reload import _MAKES_WAY, _Capture, _goes_on, _lost_update, _reload
from .headless import _run_headless
from ._extra_windows import _extra_windows
from .run_settings import RunSettings, _check_frames, _more
from create._native import Slot, address, check, entry


def _update_dimensions(
    mut win: CPUWindow, mut state: _PersistentCanvasState, mut app: App
) raises -> Float64:
    """Size the pixel buffer for the window and the density, and point the
    viewport at it; return what to multiply a pointer position by to have it
    in the buffer's pixels.

    The buffer is sized from the drawable, not the window's own size, so
    a display scaled above 100% is drawn at its full density, as on the GPU,
    unless the program lowers it with `set_pixel_density`. The ratio goes to
    the event arms, which receive pointer positions in SDL's coordinates.

    A window with no area, such as a minimised one on some platforms, keeps
    the buffer and viewport it had: a buffer can't be sized to nothing, and
    the frame it holds is still wanted when the window comes back.
    """
    var window = win.window_size()
    var drawable = win.drawable_size()
    if min(window[0], window[1], drawable[0], drawable[1]) < 1:
        return app.window.pixel_density()
    var logical = win.logical_size()
    app.window._measure_display(logical[0], drawable[0])
    var frame = app.window._frame_size(drawable)
    win.resize(frame[0], frame[1])
    app.window._set_viewport(state, frame[0], frame[1], logical)
    return Float64(frame[0]) / Float64(window[0])


def _wait_for_dimensions(
    mut win: CPUWindow, mut state: _PersistentCanvasState, mut app: App
) raises:
    # For fullscreen, SDL fires a bogus (1, 1) Resized before reporting real
    # dimensions, so pump events until the window reports a usable size.
    win.settle()
    _ = _update_dimensions(win, state, app)
    while not _has_size(
        state._view, win.window_size(), app.window._window_mode
    ):
        _ = win.events()
        _ = _update_dimensions(win, state, app)


def _process_events(
    mut win: CPUWindow,
    state: _PersistentCanvasState,
    mut app: App,
    pointer_scale: Float64,
) raises:
    var events = win.events()
    if apply_events(
        events, state._view, app, pointer_scale, win.event_sources()
    ):
        win.close()
        app.window._closing = True
    ref extra = _extra_windows()[]
    if extra.main_closed and win.is_open():
        win.close()
        if extra.any_open():
            win.hide()


def _present(mut win: CPUWindow, mut state: _PersistentCanvasState) raises:
    var pixel_w = win.width()
    var pixel_h = win.height()
    state._backend[].present(
        Surface(win.pixels(), pixel_w, pixel_h), state._view.scale
    )
    if _extra_windows()[].any_open():
        win.set_vsync(True)  # see `_ExtraWindow.finish`
    win.present()


def _run_loop(
    mut driver: _Driver,
    mut win: CPUWindow,
    var state: _PersistentCanvasState,
    mut app: App,
    var applied: _AppliedWindow,
    frames: Optional[Int],
) raises:
    # Seeded here rather than in run() so the program's `__init__` (which may
    # load fonts or decode audio) does not land in the first frame's delta.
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
            _wait_if_idle(
                win,
                applied,
                app,
                Bool(state._backend[].captures.recording) or Bool(frames),
            )
            + settling
        )
        var reloaded = _reload()[].check()
        if reloaded:
            var start = win.ticks()
            if not _goes_on(driver, app):
                break
            waited += win.ticks() - start
        # Dimensions are refreshed before events so pointer positions are
        # mapped with this frame's scale, not the previous one's.
        var pointer_scale = _update_dimensions(win, state, app)
        _process_events(win, state, app, pointer_scale)
        if _reload()[].is_pending():
            break  # Ctrl+Shift+R
        # Re-derive after events: a resize this frame changed the window, so
        # the buffer is resized for it here and the mapping taken above is
        # one frame stale. Rendering that frame against the old mapping puts
        # it in a corner of the new buffer: one crooked frame, and a
        # permanent ghost in a program that never clears. A density set with
        # `set_pixel_density` in the last `update` reaches the buffer here too.
        _ = _update_dimensions(win, state, app)
        _extra_windows()[].measure()
        var frame_start = win.ticks()
        app._advance_frame(frame_start, waited)
        # New code can draw something else, so the last image doesn't stand.
        app.time._redraw_needed = reloaded or not shown.fits(state._view)
        # The Surface is taken in `_present`, after the buffer was last
        # resized: one taken before could point at freed memory. Its extent
        # comes from the window's buffer rather than the viewport for the
        # same reason: a stale width would run the raster loops off it.
        # A capture made with the autoclear off starts from the last frame,
        # which the window's pixels still hold until this one is presented.
        state._backend[].lend_window(win.pixels(), win.width(), win.height())
        state = step(driver, app, state^)
        if _lost_update(app, state.still):
            break
        _apply_window_dials(win, applied, app)
        var recording = Bool(state._backend[].captures.recording)
        var kept = app.time._keeps_last_image(state.drew, recording)
        if not win.is_open():
            state._backend[]._keep_last_frame()
        elif kept:
            # The pixel buffer still holds the last frame: drop this one's
            # commands, and show the buffer again only if the window lost it.
            state._backend[]._keep_last_frame()
            if app.window._exposed:
                _present(win, state)
        else:
            _present(win, state)
            shown = _ShownFrame(state._view)
        var waited_for_display = _extra_windows()[].finish(
            main_waited=win.is_open() and not kept
        )
        settling = _apply_window_mode(win, applied, app)
        _finish_frame(win, app, pacer, unpaced=not waited_for_display)
    # A recording still running when the window closes gets its last frame
    # and its trailer, so the file is complete.
    state._backend[].captures.finish_recording()
    # A recording that failed to write while the run went on, and that no
    # recording call reported since: raised now rather than lost.
    state._backend[].captures.raise_failure()


@always_inline
def run[
    P: Program
](
    title: Optional[String] = None,
    mode: WindowMode = WindowMode.WINDOWED,
    width: Int = 1280,
    height: Int = 720,
    backend: RenderBackend = RenderBackend.AUTO,
    resizable: Bool = True,
    antialiasing: Antialiasing = Antialiasing.MEDIUM,
    autoscale: Autoscale = Autoscale.FIT,
    color_scheme: ColorScheme = ColorScheme.light(),
    *,
    command_line: Bool = True,
) raises:
    """Open a window and run `P` in it until it quits.

    `title` is the text in the window's title bar. Left out, it is the name
    of the program's struct, split into words where a capital letter or a
    number starts one, so `run[SpaceGame]()` opens a window titled
    "Space Game".

    `width`/`height` are the design size: the space the program is
    **authored** in, and the one `canvas.width()`/`height()`, the canvas edges, and
    `app.input.mouse_position` are reported in. They are not a window size that happens to double as one: a
    `WINDOWED` or `BORDERLESS` launch opens a window of that size because the
    two coincide there, while `FULLSCREEN` and `MAXIMIZED` take the display or
    its work area and the design is scaled onto it. `mode=FULLSCREEN` with a
    size therefore means *author at that size, present fullscreen*.

    The scaling is `autoscale`, `Autoscale.FIT` by default, so a program keeps
    its layout on any display:

    | call                                          | FIT / EXTEND             | OFF            |
    |-----------------------------------------------|--------------------------|----------------|
    | `run("T", width=1000, height=1000)`           | design 1000x1000, scaled | world = window |
    | `run("T", FULLSCREEN, width=1000, height=1000)`| design 1000x1000, scaled | world = monitor|
    | `run("T", WindowMode.FULLSCREEN)`             | design 1280x720, scaled  | world = monitor|

    `Autoscale.OFF` is the opt-out, and the only way the size here stops
    meaning anything: the design size goes unused and coordinates become
    the window's logical pixels, which is how a program authors against the
    window rather than against a fixed space, at the size the system's
    display settings ask for. `app.window.set_autoscale(mode)`
    switches it later in the run.

    `app.window.set_design_size(w, h)` pins the same space from inside `__init__`, which
    is where a program with an opinion of its own states it. The size here is
    the shorthand for the common case where the window and the design agree.

    `backend` is what draws the frames. `RenderBackend.AUTO`, the default,
    draws them on the graphics card, through Vulkan on Linux and Metal on
    macOS, and falls back to the CPU on a machine that has none that can.
    `RenderBackend.GPU` raises on such a machine instead, and
    `RenderBackend.CPU` always draws on the CPU. The frame is the same either
    way, apart from tiny differences along antialiased edges, and
    `app.window.backend()` says which one draws it.

    `antialiasing` smooths the edges of shapes on either backend
    (`Antialiasing.MEDIUM` by default, `OFF` for hard pixels). See
    `Antialiasing`.

    `color_scheme` is the colours the canvas starts in: the background each
    frame is cleared to, the stroke, text, and fill of the style it starts
    with, and the widgets (`ColorScheme.light()` by default). The person
    running the program can pick `--light` or `--dark`; a program that sets
    its own with `canvas.set_color_scheme` overrides both.

    The settings can be kept as a value instead, a `RunSettings`, and given
    to `run`'s other form, which can also run without a window or for a set
    number of frames.

    The command line can change every setting: `./game --fullscreen --gpu`.
    Its flags are `RunSettings.from_arguments`'s, applied over the settings
    given here, and a flag's bad value raises. `command_line=False` ignores
    them, for a program that reads such flags itself or keeps its settings
    as they are.

    A `width` or `height` that isn't more than 0 stops the program.
    """
    _check_size("run", width, height, call_location())
    _start[P](
        _title_of[P](title),
        RunSettings(
            mode=mode,
            width=width,
            height=height,
            backend=backend,
            resizable=resizable,
            antialiasing=antialiasing,
            autoscale=autoscale,
            color_scheme=color_scheme,
        ),
        command_line,
    )


@always_inline
def run[
    P: Program
](title: String, settings: RunSettings, *, command_line: Bool = True) raises:
    """Run `P` with `settings` until it quits: in a window, or without one
    when `settings.headless` is set.

    The settings mean what `run`'s keywords mean. A `frames` limit quits
    after that many frames, frame 1 (`__init__` and the first `update`)
    included, with a window or without one. A headless run draws as `run_headless` does, 16 ms a frame with no
    input, and lasts until `app.window.close()` or the frame limit; its title and
    window settings are ignored.

    ```mojo
    var development = RunSettings(width=800, height=600, backend=RenderBackend.GPU)
    run[Game]("Game", development)
    ```

    The command line changes the settings as it does for `run`'s other form,
    unless `command_line` is `False`. To let it change all but some, read it
    with `RunSettings.from_arguments`, set those again with `with`, and pass
    `command_line=False`:

    ```mojo
    run[Game](
        "Game",
        RunSettings.from_arguments(development).with(backend=RenderBackend.CPU),
        command_line=False,
    )
    ```

    A `width`, `height`, or `frames` that isn't more than 0 stops the
    program.
    """
    _check_size("run", settings.width, settings.height, call_location())
    _check_frames("run", settings.frames, call_location())
    _start[P](title, settings, command_line)


@always_inline
def run[P: Program](settings: RunSettings, *, command_line: Bool = True) raises:
    """Run `P` with `settings` until it quits, in a window titled with the
    name of the program's struct in words, as `run`'s `title` is when left
    out: `run[SpaceGame](settings)` is `run[SpaceGame]("Space Game", settings)`.

    A `width` or `height` that isn't more than 0, or a negative `frames`,
    stops the program.
    """
    _check_size("run", settings.width, settings.height, call_location())
    _check_frames("run", settings.frames, call_location())
    _start[P](_title_of[P](None), settings, command_line)


def _title_of[P: Program](title: Optional[String]) -> String:
    """`title`, or the name of `P`'s struct in words when it is `None`."""
    if title:
        return title.value()
    return _words_of(reflect[P].base_name())


def _words_of(name: StringSpan) -> String:
    """`name` with a space before each word but the first, where a capital
    letter or a number starts a word: `SpaceGame` is "Space Game", `HTTPServer`
    is "HTTP Server", `Asteroids3D` is "Asteroids 3D", and `Level2Boss` is
    "Level 2 Boss"."""
    var bytes = name.as_bytes()
    var words = String()
    var start = 0
    for i in range(1, len(bytes)):
        var before = bytes[i - 1]
        var byte = bytes[i]
        var after = bytes[i + 1] if i + 1 < len(bytes) else UInt8(0)
        var starts_word = (
            _is_upper(byte)
            and (
                _is_lower(before)
                or (
                    (_is_upper(before) or _is_digit(before))
                    and _is_lower(after)
                )
            )
        ) or (_is_digit(byte) and (_is_lower(before) or _is_upper(before)))
        if starts_word:
            words += name[byte=start:i]
            words += " "
            start = i
    words += name[byte = start : len(bytes)]
    return words^


def _is_upper(byte: UInt8) -> Bool:
    return byte >= UInt8(ord("A")) and byte <= UInt8(ord("Z"))


def _is_lower(byte: UInt8) -> Bool:
    return byte >= UInt8(ord("a")) and byte <= UInt8(ord("z"))


def _is_digit(byte: UInt8) -> Bool:
    return byte >= UInt8(ord("0")) and byte <= UInt8(ord("9"))


def _start[
    P: Program
](title: String, settings: RunSettings, command_line: Bool) raises:
    """Run `P` in the compiled library with `settings`, which `run` has
    checked: the checks stay in `run`, which is inlined into the program, so
    a program whose settings are constants compiles none of them. The
    command line is read in the library too, so no program compiles the
    flags' parser."""
    # On the heap, since the library writes the program into it.
    var host = Slot(_Host[P]())
    var driver = _Driver.of[P](host.address())
    var run_settings = _RunSettings(title, settings, command_line=command_line)
    var error = Slot(String())
    var ok = entry[_Run, "create_run"]()(
        address(run_settings), address(driver), error.address()
    )
    # Passed by address only, so kept alive past the call by hand: the
    # program in `host` is dropped here, once the run is over.
    _ = run_settings^
    _ = driver^
    _ = host^
    check(ok, error^)


def _run(settings: _RunSettings, mut driver: _Driver) raises:
    """`run`, in the compiled library: apply the command line's flags unless
    the program said not to, then run the loop the settings pick, headless,
    on the GPU, or on the CPU.

    The backend is a branch, taken once, rather than a value the loop holds,
    because Mojo has no dynamic trait dispatch: each loop calls its own
    replay directly.

    While a reload is pending, the program is on its way out, so a further
    `run` in its `main` raises, which ends `main`, even one that calls `run`
    in a loop. While a run looks at a newer build (`_capture`), `run` only
    notes what it is given, and raises once it has noted two: more say
    nothing new."""
    ref reload = _reload()[]
    if reload.is_pending() and not reload.noting:
        raise Error(_MAKES_WAY)
    var run = settings.settings
    if settings.command_line:
        run = RunSettings.from_arguments(run)
    if reload.noting:
        reload.captures.append(
            _Capture(
                build_frame=driver.build_frame,
                update_frame=driver.update_frame,
                layout=driver.layout.copy(),
                title=settings.title,
                settings=run,
            )
        )
        if len(reload.captures) > 1:
            raise Error(_MAKES_WAY)
        return
    reload.title = settings.title
    reload.settings = run
    if run.headless:
        # The last run's window, which this one doesn't take over.
        _kept_windows()[].close()
        _ = _run_headless(
            _RunSettings(settings.title, run), driver, reloads=True
        )
        return
    var title = settings.title
    ref windows = _kept_windows()[]
    windows.close_unless_for(run.backend)
    if run.backend == RenderBackend.GPU:
        run_gpu(driver, title, run)
        return
    if run.backend == RenderBackend.AUTO and not windows.cpu:
        if run_gpu_on_hardware(driver, title, run):
            return
    var kept: _KeptWindow[CPUWindow]
    if windows.cpu:
        kept = windows.cpu.take()
        run = kept.fit(title, run)
    else:
        kept = _KeptWindow(
            CPUWindow(
                title,
                run.width,
                run.height,
                fullscreen=run.mode == WindowMode.FULLSCREEN,
                resizable=run.resizable,
                borderless=run.mode == WindowMode.BORDERLESS,
                maximized=run.mode == WindowMode.MAXIMIZED,
            ),
            run,
        )
    _run_in(kept, driver, title, run)
    if _reload()[].is_pending():
        windows.cpu = kept^


def _run_in(
    mut kept: _KeptWindow[CPUWindow],
    mut driver: _Driver,
    title: String,
    settings: RunSettings,
) raises:
    """Run the program `driver` calls on the CPU backend, in a window already
    open, which is still open when this returns unless it was closed. `kept`
    then has the mode the program left it in."""
    ref win = kept.window
    # Style and loaded fonts live here rather than in the Canvas, which is
    # rebuilt every frame; the transform stack deliberately does not, so each
    # frame starts unrotated and untranslated.
    var state = _PersistentCanvasState()
    state._backend[].antialiasing = settings.antialiasing
    state.color_scheme = settings.color_scheme
    # The size the program is authored against is always what the caller asked
    # for, never what the display handed back. In fullscreen SDL ignores the
    # requested size, so seeding this from the window would make the design
    # space a property of the user's monitor rather than of the program.
    #
    # Scaling that design to the window is the default because the alternative
    # punishes the obvious way to write a program: laid-out coordinates that
    # break on a display the author never had. `autoscale=Autoscale.OFF` opts
    # back out.
    var app = App()
    app.window.set_design_size(settings.width, settings.height)
    app.window.set_autoscale(settings.autoscale)
    app.window.set_title(title)
    app.window.set_resizable(settings.resizable)
    kept.give_mode(app.window, settings.mode)
    # The mapping comes from `run`'s arguments and is in place before
    # `__init__`, so a dial `__init__` turns applies from the next frame, as it
    # does from `update`.
    _wait_for_dimensions(win, state, app)
    # Later changes arrive as events; this is what was copied before.
    app.input._clipboard = win.clipboard()
    var applied = _AppliedWindow(app)
    _extra_windows()[].start(
        False, settings.antialiasing, settings.color_scheme
    )
    first_step(driver, app, state)
    _apply_window_dials(win, applied, app)
    _present(win, state)
    _ = _extra_windows()[].finish(main_waited=True)
    # The clock starts in the loop, so a wait here never reaches a delta.
    _ = _apply_window_mode(win, applied, app)
    _run_loop(driver, win, state^, app, applied^, settings.frames)
    _extra_windows()[].stop()
    kept.note_mode(app.window)
