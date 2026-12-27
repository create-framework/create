from std.reflection import SourceLocation, call_location

from create.math import OptionalNumber
from create._running import _check_running
from create._stop import _stop
from create.color.color import Color
from create.drawing.autoscale import Autoscale
from create.drawing.render_backend import RenderBackend
from .window_mode import WindowMode
from .cursor import Cursor
from create.app._window_state import _window


struct Window:
    """The run's window and its settings: the design size and how it maps
    onto the window, the pixel density, the title, resizing, the window
    mode, the cursor, and the letterbox colour, and `close()`, which ends the
    run.

    Set a setting with its `set_` method, such as
    `Window.set_autoscale(Autoscale.EXTEND)`, and read it back with
    the method of its name, such as `Window.autoscale()`, or for a
    Boolean setting, `Window.is_resizable()`. A headless run has no
    window, but keeps the settings, and its design size and autoscale map
    the frame as a window's do.

    **The frame's geometry is read at the top of each frame.** The loop
    derives the mapping from the design size, the autoscale mode, and the
    pixel density before `update` runs, so a change to one of them applies
    from the next frame: one frame can't be drawn under two mappings. Set
    them in `__init__` to have them hold from frame 2, or pass them to `run`
    to have them hold from frame 1. A reading after such a change reports
    the new value, not the one the frame in hand was built with. The title,
    resizing, the cursor, and the letterbox colour show with the frame they
    are set in.

    Its methods are called on the type, from anywhere: `Window.close()`.
    There is one window, the run's, and each run starts its settings afresh.
    Outside a run there is nothing to set, so a call that changes a setting,
    and `close()`, stop the program: call them in `__init__` or `update`, or
    pass the setting to `run`.
    """

    @staticmethod
    def backend() -> RenderBackend:
        """Which renderer draws the run's frames: `RenderBackend.GPU` or
        `RenderBackend.CPU`. A run given `RenderBackend.AUTO` reads the one it
        picked. Fixed for the run, so it has no setter."""
        return _window()[]._backend

    @staticmethod
    def design_size() -> Tuple[Int, Int]:
        """The width and height the program is authored in: the size passed
        to `run` unless set."""
        return (_window()[]._design_w, _window()[]._design_h)

    @staticmethod
    @always_inline
    def set_design_size(width: Int, height: Int):
        """Author this program in a fixed world size, scaled to any window.

        Overrides the size passed to `run`, so a program can pin its own
        coordinate space no matter how it is launched, including fullscreen,
        where the window size is the display's rather than the caller's.

        Takes effect on the next frame. The frame being rendered keeps the
        mapping it was built with. `run`'s `width` and `height` are the
        size frame 1 is drawn at.

        A `width` or `height` that isn't more than 0 stops the program.
        """
        _check_running("Window.set_design_size", call_location())
        _check_size("Window.set_design_size", width, height, call_location())
        _window()[]._design_w = width
        _window()[]._design_h = height

    @staticmethod
    def autoscale() -> Autoscale:
        """How the design size maps onto the window. `FIT` unless set."""
        return _window()[]._autoscale

    @staticmethod
    @always_inline
    def set_autoscale(mode: Autoscale):
        """Choose how the design size maps onto the window: see
        `Autoscale`. Applies from the next frame."""
        _check_running("Window.set_autoscale", call_location())
        _window()[]._autoscale = mode

    @staticmethod
    def pixel_density() -> Float64:
        """The density asked for with `set_pixel_density`, capped at the
        display's: the display's density unless set lower. The frame's size
        is rounded to whole pixels, so its own density can differ slightly;
        a headless run draws at 1 whatever this reads."""
        return min(_window()[]._pixel_density, _window()[]._display_density)

    @staticmethod
    @always_inline
    def set_pixel_density(density: OptionalNumber):
        """Draw the frame at `density` pixels to each of the window's logical
        pixels, and stretch it over the window; `None` draws at the
        display's density again.

        Every frame is drawn at the display's density unless this lowers it,
        so it is sharp on a display the system scales above 100%. A lower
        density draws fewer pixels, which is faster on the CPU backend, at
        the cost of sharpness: `set_pixel_density(1)` on a display at 200%
        draws a quarter of the pixels. A density above the display's is
        drawn at the display's, and read back as it. `None` follows the
        display, as the default does, so a window moved to a denser display
        draws at its density. Applies from the next frame, which starts
        cleared, as after a resize. A density that isn't more than 0 stops
        the program.
        """
        _check_running("Window.set_pixel_density", call_location())
        if not density:
            _window()[]._pixel_density = Float64.MAX
            return
        if not density.value() > 0.0:  # NaN included
            _stop(
                "Window.set_pixel_density",
                String("density must be more than 0, got ", density.value()),
                call_location(),
            )
        _window()[]._pixel_density = density.value()

    @staticmethod
    def display_density() -> Float64:
        """How many of the display's pixels there are to each of the
        window's logical pixels: 2.0 on a display the system scales to
        200%, 1.25 at 125%, and 1.0 unscaled or headless. It follows the
        window to a display at another scale."""
        return _window()[]._display_density

    @staticmethod
    def title() -> String:
        """The window's title: `run`'s `title` unless set."""
        return _window()[]._title

    @staticmethod
    @always_inline
    def set_title(title: String):
        """Retitle the window: a score, a level name, an unsaved mark.

        Shows with the frame it is set in: the loop applies it before
        presenting, and only when it changed, so setting it every frame
        costs nothing. A headless run has no window and ignores it.
        """
        _check_running("Window.set_title", call_location())
        _window()[]._title = title

    @staticmethod
    def is_resizable() -> Bool:
        """Whether the user can resize the window: `run`'s `resizable`
        unless set."""
        return _window()[]._resizable

    @staticmethod
    @always_inline
    def set_resizable(enabled: Bool):
        """Let the user drag the window's edges to resize it, or stop them.

        Applied with the frame it is set in, like `title`. A headless run
        ignores it. For a fixed choice, `enable_resizing()` and
        `disable_resizing()` read better.
        """
        _check_running("Window.set_resizable", call_location())
        _window()[]._resizable = enabled

    @staticmethod
    @always_inline
    def enable_resizing():
        """Let the user drag the window's edges to resize it, as they can by
        default. Applied with the frame it is set in, like `title`."""
        _check_running("Window.enable_resizing", call_location())
        _window()[]._resizable = True

    @staticmethod
    @always_inline
    def disable_resizing():
        """Stop the user from resizing the window by dragging its edges.
        Applied with the frame it is set in, like `title`. A headless run
        ignores it."""
        _check_running("Window.disable_resizing", call_location())
        _window()[]._resizable = False

    @staticmethod
    def mode() -> WindowMode:
        """How the window presents itself: `run`'s `mode` unless set."""
        return _window()[]._window_mode

    @staticmethod
    @always_inline
    def set_mode(mode: WindowMode):
        """Switch between windowed, fullscreen, borderless, and maximized.

        Applies from the next frame, like `autoscale`: the frame being drawn
        was laid out for the window as it is, so the loop switches after
        presenting it and waits a short time for the window to take its new
        size, so the next frame is usually drawn at that size. A slow window
        manager can take a frame or two longer ("The window's size" in
        docs/guide/basics/programs.md). A window manager may refuse to
        maximize; a headless run ignores it.
        """
        _check_running("Window.set_mode", call_location())
        if (
            mode == WindowMode.FULLSCREEN
            and _window()[]._window_mode != WindowMode.FULLSCREEN
        ):
            _window()[]._mode_before_fullscreen = _window()[]._window_mode
        _window()[]._window_mode = mode

    @staticmethod
    def cursor() -> Cursor:
        """The mouse cursor over the window: `ARROW` unless set."""
        return _window()[]._cursor

    @staticmethod
    @always_inline
    def set_cursor(cursor: Cursor):
        """Change the mouse cursor over the window (`Cursor.CROSSHAIR` for
        aiming, `HAND` over something clickable), or hide it with
        `Cursor.HIDDEN`, like Processing's `cursor()` and `noCursor()`.

        Shows with the frame it is set in, like `title`, and only when it
        changed, so setting it every frame from a hover test costs nothing.
        A `UI` shows the hand or the I-beam over its widgets in its place,
        frame by frame, unless it is `HIDDEN` or the mouse is locked; this
        still reads back the program's own.
        Set it in `__init__` to have it from the first frame. A headless run
        ignores it, and so does a video driver without cursors.
        """
        _check_running("Window.set_cursor", call_location())
        _window()[]._cursor = cursor

    @staticmethod
    def letterbox_color() -> Color:
        """The colour of the bars outside the design area. Black unless set."""
        return _window()[]._letterbox_color

    @staticmethod
    @always_inline
    def set_letterbox_color(color: Color):
        """Colour the bars outside the design area under `Autoscale.FIT`.

        The bars are painted after `update` returns, so this frame's bars
        take the colour wherever in the frame it is set, and it lasts until
        changed: set it once in `__init__`. A headless run paints them too.
        """
        _check_running("Window.set_letterbox_color", call_location())
        _window()[]._letterbox_color = color

    @staticmethod
    @always_inline
    def close():
        """End the run after the current frame, as closing the window does.

        Ends a headless run too. The run unwinds normally, so the window
        closes cleanly and the program's destructors run, unlike
        `std.sys.exit`, which aborts the process.
        """
        _check_running("Window.close", call_location())
        _window()[]._closing = True


@always_inline
def _check_size(
    subject: StaticString, width: Int, height: Int, at: SourceLocation
):
    """Stop the program unless `width` and `height` are a design size: both
    more than 0."""
    if width <= 0 or height <= 0:
        _stop(
            subject,
            String(
                "width and height must be more than 0, got width=",
                width,
                ", height=",
                height,
            ),
            at,
        )
