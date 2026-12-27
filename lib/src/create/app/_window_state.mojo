"""Internal: the run's window settings, process-wide. `Window` reads and sets
them, and the run loops apply them."""

from std.ffi import _Global
from std.os import abort

from create.color.color import Color
from create.drawing.autoscale import Autoscale
from create.drawing.canvas import _PersistentCanvasState
from create.drawing.render_backend import RenderBackend
from .window_mode import WindowMode
from .cursor import Cursor


struct _WindowState(Movable):
    """What `Window` reads and sets."""

    var _backend: RenderBackend
    """The renderer the loop draws with, `CPU` or `GPU`, never `AUTO`: the
    GPU loops set it before `__init__`."""
    var _autoscale: Autoscale
    var _design_w: Int
    var _design_h: Int
    var _pixel_density: Float64
    """The density the program asked for, `Float64.MAX` for the display's:
    read back and drawn at no higher than the display's."""
    var _display_density: Float64
    """The window's pixels per logical pixel, measured by the windowed loops
    at the top of each frame; 1 headless."""
    var _title: String
    var _resizable: Bool
    var _window_mode: WindowMode
    var _mode_before_fullscreen: WindowMode
    """The window mode before the last switch to `FULLSCREEN`, however it
    was made, which `Action.FULLSCREEN` returns to."""
    var _cursor: Cursor
    var _cursor_request: Cursor
    """The cursor a `UI` asked for over its widgets, this frame only, when
    `_cursor_requested`; see `_shown_cursor`."""
    var _cursor_requested: Bool
    var _letterbox_color: Color
    var _closing: Bool
    """Whether `close` was called: the loop ends the run after the frame."""
    var _exposed: Bool
    """Whether the window was exposed this frame: uncovered, or its contents
    otherwise lost, so the last frame has to be shown again."""

    def __init__(out self):
        self._backend = RenderBackend.CPU
        self._autoscale = Autoscale.FIT
        self._design_w = 0
        self._design_h = 0
        self._pixel_density = Float64.MAX
        self._display_density = 1.0
        self._title = ""
        self._resizable = True
        self._window_mode = WindowMode.WINDOWED
        self._mode_before_fullscreen = WindowMode.WINDOWED
        self._cursor = Cursor.ARROW
        self._cursor_request = Cursor.ARROW
        self._cursor_requested = False
        self._letterbox_color = Color.BLACK
        self._closing = False
        self._exposed = False

    def _start_frame(mut self):
        """Drop last frame's cursor request, before a frame's `update`."""
        self._cursor_requested = False

    def _request_cursor(mut self, cursor: Cursor):
        """Ask for `cursor` for this frame only, over the program's own: a
        `UI` asks for the hand or the I-beam over the widget under the
        pointer. It lapses when the frame ends, so the program's cursor
        comes back by itself, and `cursor()` keeps reading the program's."""
        self._cursor_request = cursor
        self._cursor_requested = True

    def _measure_display(mut self, logical_width: Float64, drawable_width: Int):
        """Record the display's density from the window's logical width and
        its width in pixels, at the top of a frame."""
        if logical_width > 0.0 and drawable_width > 0:
            self._display_density = Float64(drawable_width) / logical_width

    def _frame_size(self, drawable: Tuple[Int, Int]) -> Tuple[Int, Int]:
        """The size in pixels to draw the frame at, for a window whose
        drawable is `drawable`: the drawable at the display's density, and
        scaled down by the density below it, at least 1 pixel."""
        var density = min(self._pixel_density, self._display_density)
        if density >= self._display_density:
            return (max(drawable[0], 1), max(drawable[1], 1))
        var ratio = density / self._display_density
        return (
            max(Int(round(Float64(drawable[0]) * ratio)), 1),
            max(Int(round(Float64(drawable[1]) * ratio)), 1),
        )

    def _set_viewport(
        self,
        mut state: _PersistentCanvasState,
        pixel_w: Int,
        pixel_h: Int,
        logical: Optional[Tuple[Float64, Float64]] = None,
    ):
        """Remap `state` onto a framebuffer of this size under the design
        size and autoscale settings, at the top of a frame.

        `logical` is the window's logical size, which the framebuffer is
        stretched over: the windowed loops pass it, so `Autoscale.OFF`
        measures in logical pixels whatever density the frame is drawn at,
        and headless runs, which draw at 1, leave it out."""
        state._set_viewport(
            self._autoscale,
            Float64(self._design_w),
            Float64(self._design_h),
            pixel_w,
            pixel_h,
            logical,
        )


def _new_window_state() -> _WindowState:
    return _WindowState()


comptime _WINDOW = _Global["create_run_window", _new_window_state]


def _window() -> Pointer[_WindowState, MutUntrackedOrigin]:
    """The run's window state, process-wide: what `Window`'s methods read
    and write, and what the run loops fill."""
    try:
        return _WINDOW.get_or_create_ptr()
    except e:
        # Only fails if the runtime cannot allocate the global at all.
        abort(String("create: cannot allocate the run's window (", e, ")"))
