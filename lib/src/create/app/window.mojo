from std.ffi import _Global
from std.os import abort
from std.os.path import isdir
from std.reflection import SourceLocation, call_location

from create.math import OptionalNumber
from create._native import Slot, address, check, entry
from create._path import _caller_relative
from create._running import _check_running
from create._stop import _stop
from create.color.color import Color
from create.drawing.autoscale import Autoscale
from create.drawing.canvas import _PersistentCanvasState
from create.drawing.file_naming import FileNaming, _capture_path
from create.drawing.render_backend import RenderBackend
from .window_mode import WindowMode
from .cursor import Cursor

comptime _SaveScreenshot = def(Int, Int, Bool, Int, Int) thin abi("C") -> Bool


struct Window(Movable):
    """The window a program runs in, and its settings: the design size and
    how it maps onto the window, the pixel density, the title, resizing, the
    window mode, the cursor, and the letterbox colour. `save_screenshot`
    saves what it shows, and `close()` ends the run.

    `Window.main()` is the run's window, from anywhere. Set a setting with its
    `set_` method, such as `Window.main().set_autoscale(Autoscale.EXTEND)`,
    and read it back with the method of its name, such as
    `Window.main().autoscale()`, or for a Boolean setting,
    `Window.main().is_resizable()`. A headless run has no window, but keeps
    the settings, and its design size and autoscale map the frame as a
    window's do.

    ```mojo
    # In `__init__`:
    ref window = Window.main()
    window.set_title("Level 1")
    window.set_cursor(Cursor.CROSSHAIR)
    ```

    **The frame's geometry is read at the top of each frame.** The loop
    derives the mapping from the design size, the autoscale mode, and the
    pixel density before `update` runs, so a change to one of them applies
    from the next frame: one frame can't be drawn under two mappings. Set
    them in `__init__` to have them hold from frame 2, or pass them to `run`
    to have them hold from frame 1. A reading after such a change reports
    the new value, not the one the frame in hand was built with. The title,
    resizing, the cursor, and the letterbox colour show with the frame they
    are set in.
    """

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
    var _screenshots: List[String]
    """The files `save_screenshot` was asked for this frame, which `_frame`
    writes once `update` has returned."""
    var _screenshot_failure: Optional[String]
    """Why a screenshot wasn't written, kept for the next call or the run's
    end to raise, since nothing of the program's is on the stack then."""

    def __init__(out self, *, _title: String):
        """A window called `_title`, with the settings a run starts from. For
        the library: a program's window is `Window.main()`."""
        self._backend = RenderBackend.CPU
        self._autoscale = Autoscale.FIT
        self._design_w = 0
        self._design_h = 0
        self._pixel_density = Float64.MAX
        self._display_density = 1.0
        self._title = _title
        self._resizable = True
        self._window_mode = WindowMode.WINDOWED
        self._mode_before_fullscreen = WindowMode.WINDOWED
        self._cursor = Cursor.ARROW
        self._cursor_request = Cursor.ARROW
        self._cursor_requested = False
        self._letterbox_color = Color.BLACK
        self._closing = False
        self._exposed = False
        self._screenshots = List[String]()
        self._screenshot_failure = None

    @staticmethod
    @always_inline
    def main() -> ref[MutUntrackedOrigin] Self:
        """The run's window: the one `run` opens, or, in a headless run, the
        settings of the window it stands in for.

        Each run starts its window's settings afresh, so outside a run there
        is none, and this stops the program: call it in `__init__` or
        `update`, or pass the setting to `run`.
        """
        _check_running("Window.main", call_location())
        return _window()[]

    def backend(self) -> RenderBackend:
        """Which renderer draws the run's frames: `RenderBackend.GPU` or
        `RenderBackend.CPU`. A run given `RenderBackend.AUTO` reads the one it
        picked. Fixed for the run, so it has no setter."""
        return self._backend

    def design_size(self) -> Tuple[Int, Int]:
        """The width and height the program is authored in: the size passed
        to `run` unless set."""
        return (self._design_w, self._design_h)

    @always_inline
    def set_design_size(mut self, width: Int, height: Int):
        """Author this program in a fixed world size, scaled to any window.

        Overrides the size passed to `run`, so a program can pin its own
        coordinate space no matter how it is launched, including fullscreen,
        where the window size is the display's rather than the caller's.

        Takes effect on the next frame. The frame being rendered keeps the
        mapping it was built with. `run`'s `width` and `height` are the
        size frame 1 is drawn at.

        A `width` or `height` that isn't more than 0 stops the program.
        """
        _check_size("Window.set_design_size", width, height, call_location())
        self._design_w = width
        self._design_h = height

    def autoscale(self) -> Autoscale:
        """How the design size maps onto the window. `FIT` unless set."""
        return self._autoscale

    def set_autoscale(mut self, mode: Autoscale):
        """Choose how the design size maps onto the window: see
        `Autoscale`. Applies from the next frame."""
        self._autoscale = mode

    def pixel_density(self) -> Float64:
        """The density asked for with `set_pixel_density`, capped at the
        display's: the display's density unless set lower. The frame's size
        is rounded to whole pixels, so its own density can differ slightly;
        a headless run draws at 1 whatever this reads."""
        return min(self._pixel_density, self._display_density)

    @always_inline
    def set_pixel_density(mut self, density: OptionalNumber):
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
        if not density:
            self._pixel_density = Float64.MAX
            return
        if not density.value() > 0.0:  # NaN included
            _stop(
                "Window.set_pixel_density",
                String("density must be more than 0, got ", density.value()),
                call_location(),
            )
        self._pixel_density = density.value()

    def display_density(self) -> Float64:
        """How many of the display's pixels there are to each of the
        window's logical pixels: 2.0 on a display the system scales to
        200%, 1.25 at 125%, and 1.0 unscaled or headless. It follows the
        window to a display at another scale."""
        return self._display_density

    def title(self) -> String:
        """The window's title: `run`'s `title` unless set."""
        return self._title

    def set_title(mut self, title: String):
        """Retitle the window: a score, a level name, an unsaved mark.

        Shows with the frame it is set in: the loop applies it before
        presenting, and only when it changed, so setting it every frame
        costs nothing. A headless run has no window and ignores it.
        """
        self._title = title

    def is_resizable(self) -> Bool:
        """Whether the user can resize the window: `run`'s `resizable`
        unless set."""
        return self._resizable

    def set_resizable(mut self, enabled: Bool):
        """Let the user drag the window's edges to resize it, or stop them.

        Applied with the frame it is set in, like `title`. A headless run
        ignores it. For a fixed choice, `enable_resizing()` and
        `disable_resizing()` read better.
        """
        self._resizable = enabled

    def enable_resizing(mut self):
        """Let the user drag the window's edges to resize it, as they can by
        default. Applied with the frame it is set in, like `title`."""
        self._resizable = True

    def disable_resizing(mut self):
        """Stop the user from resizing the window by dragging its edges.
        Applied with the frame it is set in, like `title`. A headless run
        ignores it."""
        self._resizable = False

    def mode(self) -> WindowMode:
        """How the window presents itself: `run`'s `mode` unless set."""
        return self._window_mode

    def set_mode(mut self, mode: WindowMode):
        """Switch between windowed, fullscreen, borderless, and maximized.

        Applies from the next frame, like `autoscale`: the frame being drawn
        was laid out for the window as it is, so the loop switches after
        presenting it and waits a short time for the window to take its new
        size, so the next frame is usually drawn at that size. A slow window
        manager can take a frame or two longer ("The window's size" in
        docs/guide/basics/programs.md). A window manager may refuse to
        maximize; a headless run ignores it.
        """
        if (
            mode == WindowMode.FULLSCREEN
            and self._window_mode != WindowMode.FULLSCREEN
        ):
            self._mode_before_fullscreen = self._window_mode
        self._window_mode = mode

    def cursor(self) -> Cursor:
        """The mouse cursor over the window: `ARROW` unless set."""
        return self._cursor

    def set_cursor(mut self, cursor: Cursor):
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
        self._cursor = cursor

    def letterbox_color(self) -> Color:
        """The colour of the bars outside the design area. Black unless set."""
        return self._letterbox_color

    def set_letterbox_color(mut self, color: Color):
        """Colour the bars outside the design area under `Autoscale.FIT`.

        The bars are painted after `update` returns, so this frame's bars
        take the colour wherever in the frame it is set, and it lasts until
        changed: set it once in `__init__`. A headless run paints them too.
        """
        self._letterbox_color = color

    @always_inline
    def save_screenshot(
        mut self,
        path: Optional[String] = None,
        *,
        naming: Optional[FileNaming] = None,
    ) raises:
        """Save what the window shows this frame as a PNG, at the frame's own
        resolution, letterbox bars included.

        **The file is written once `update` returns,** so it holds the whole
        frame, wherever in the frame this is called. A frame that draws
        nothing under `FrameMode.ON_DEMAND` leaves the last image up, and
        that image is what is saved.

        The window's size and pixel density are in the image, so two machines
        don't save the same file. That is right for a bug report or for
        sharing a running sketch; use `canvas.save_image` for artwork and
        anything that has to be the same everywhere. A headless run saves the
        window it stands in for.

        The frame is drawn again on the CPU, under either backend, so a frame
        the GPU drew differs from its screenshot only along antialiased
        edges.

        A folder that doesn't exist raises here. The file is written later,
        so another failure, such as a full disk, is raised by the next call
        of `save_screenshot`, which then saves nothing, or by `run` at the
        end if there is none.

        `naming` names the file as `canvas.save_image`'s does (see
        `FileNaming`); with no path, it is saved as `screenshot-0001.png`,
        `screenshot-0002.png`, and so on. A relative `path` is resolved
        against the directory of the calling source file.

        ```mojo
        # In `update`:
        if Input.just_pressed(Key.F12):
            Window.main().save_screenshot()
        ```
        """
        self._save_screenshot(
            _caller_relative(path.or_else("screenshot.png")),
            Bool(path),
            naming,
        )

    def _save_screenshot(
        mut self, path: String, given: Bool, naming: Optional[FileNaming]
    ) raises:
        """`save_screenshot`, to a path already resolved, `given` whether the
        program gave it."""
        var error = Slot(String())
        var ok = entry[_SaveScreenshot, "create_window_save_screenshot"]()(
            address(self),
            address(path),
            given,
            address(naming),
            error.address(),
        )
        check(ok, error^)

    def _save_screenshot_here(
        mut self, path: String, given: Bool, naming: Optional[FileNaming]
    ) raises:
        """`_save_screenshot`, in the library, which adds the subject to what
        this raises."""
        if not isdir(String(path[byte = : path.rfind("/") + 1])):
            raise Error(
                "cannot write the PNG (its folder doesn't exist): ", path
            )
        self._screenshots.append(_capture_path(path, given, naming))

    def _raise_screenshot_failure(mut self) raises:
        """Raise the first failure to write a screenshot since the last one
        raised, once. Nothing happens when there is none."""
        if self._screenshot_failure:
            raise Error(self._screenshot_failure.take())

    def close(mut self):
        """End the run after the current frame, as closing the window does.

        Ends a headless run too. The run unwinds normally, so the window
        closes cleanly and the program's destructors run, unlike
        `std.sys.exit`, which aborts the process.
        """
        self._closing = True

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


def _new_window() -> Window:
    return Window(_title="")


comptime _WINDOW = _Global["create_run_window", _new_window]


def _window() -> Pointer[Window, MutUntrackedOrigin]:
    """The run's window, process-wide: `Window.main()` without its check that
    a program is running, for the run loops and the library's own reads."""
    try:
        return _WINDOW.get_or_create_ptr()
    except e:
        # Only fails if the runtime cannot allocate the global at all.
        abort(String("create: cannot allocate the run's window (", e, ")"))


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
