"""The window a run leaves open for the next one, when a reload ends the run
(see `_reload.mojo`)."""

from std.ffi import _Global
from std.os import abort

from create.drawing.render_backend import RenderBackend
from ._platform import CPUWindow, GPUWindow, NativeWindow
from ._window_loop import _reset_window
from .run_settings import RunSettings
from .window import Window
from .window_mode import WindowMode


struct _KeptWindow[W: Deinitable & Movable & NativeWindow](Movable):
    """A window, with what the run that has it was asked for."""

    var window: Self.W
    var backend: RenderBackend
    """What the run was asked to draw with, `AUTO` included."""
    var asked_mode: WindowMode
    """The mode the run was asked for."""
    var mode: WindowMode
    """The mode the window is in, which the program can have changed."""
    var mode_before_fullscreen: WindowMode
    """The mode `Action.FULLSCREEN` returns a fullscreen window to."""

    def __init__(out self, var window: Self.W, settings: RunSettings):
        """A window just opened with `settings`."""
        self.window = window^
        self.backend = settings.backend
        self.asked_mode = settings.mode
        self.mode = settings.mode
        self.mode_before_fullscreen = WindowMode.WINDOWED

    def give_mode(self, mut window: Window, mode: WindowMode):
        """Start a run's `app.window` in `mode`, the window's, with the mode
        to return to from fullscreen."""
        window.set_mode(mode)
        window._mode_before_fullscreen = self.mode_before_fullscreen

    def note_mode(mut self, window: Window):
        """Note the modes a run left its `app.window` with, for the next."""
        self.mode = window._window_mode
        self.mode_before_fullscreen = window._mode_before_fullscreen

    def fit(
        mut self, title: String, settings: RunSettings
    ) raises -> RunSettings:
        """Make the window ready for another run, with `title` and
        `settings`, and return the settings with the mode the window is then
        in. It keeps its size and place, and its mode too, unless this run
        is asked for another mode than the last one was."""
        _reset_window(self.window)
        self.window.set_title(title)
        self.window.set_resizable(settings.resizable)
        if settings.mode != self.asked_mode and settings.mode != self.mode:
            self.window.set_mode(
                fullscreen=settings.mode == WindowMode.FULLSCREEN,
                borderless=settings.mode == WindowMode.BORDERLESS,
                maximized=settings.mode == WindowMode.MAXIMIZED,
            )
        if settings.mode != self.asked_mode:
            self.mode = settings.mode
            self.mode_before_fullscreen = WindowMode.WINDOWED
        self.asked_mode = settings.mode
        var fitted = settings
        fitted.mode = self.mode
        return fitted


struct _KeptWindows(Movable):
    """The window kept, of whichever kind it is; at most one."""

    var cpu: Optional[_KeptWindow[CPUWindow]]
    var gpu: Optional[_KeptWindow[GPUWindow]]

    def __init__(out self):
        self.cpu = None
        self.gpu = None

    def close(mut self):
        """Close the window kept, if there is one."""
        self.cpu = None
        self.gpu = None

    def close_unless_for(mut self, backend: RenderBackend):
        """Close the window kept, unless its run was asked to draw with
        `backend` too. A window kept for `AUTO` is of the kind `AUTO` picked,
        so another `AUTO` run doesn't have to pick again."""
        if self.cpu and self.cpu.value().backend != backend:
            self.cpu = None
        if self.gpu and self.gpu.value().backend != backend:
            self.gpu = None


def _new_kept_windows() -> _KeptWindows:
    return _KeptWindows()


comptime _KEPT_WINDOWS = _Global["create_kept_windows", _new_kept_windows]


def _kept_windows() -> Pointer[_KeptWindows, MutUntrackedOrigin]:
    try:
        return _KEPT_WINDOWS.get_or_create_ptr()
    except e:
        # Only fails if the runtime cannot allocate the global at all.
        abort(String("create: cannot allocate the kept window (", e, ")"))
