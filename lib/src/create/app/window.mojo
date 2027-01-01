from std.reflection import SourceLocation, call_location

from create.math import OptionalNumber
from create._stop import _stop
from create.color.color import Color
from create.drawing._gpu_shading import has_device
from create.drawing.autoscale import Autoscale
from create.drawing.canvas import _PersistentCanvasState
from create.drawing.render_backend import RenderBackend
from .window_mode import WindowMode
from .cursor import Cursor


@fieldwise_init
struct _Mapping(Equatable, ImplicitlyCopyable, Movable):
    """The settings that map the design onto the window, which the loop reads
    at the top of each frame."""

    var autoscale: Autoscale
    var design_w: Int
    var design_h: Int
    var pixel_density: Float64


struct Window(Copyable, Movable):
    """The run's window and its settings: the design size and how it maps
    onto the window, the pixel density, the title, the size, resizing, the
    window mode, the cursor, and the letterbox colour; what the user did to
    it, such as `is_focused()`; and `close()`, which ends the run.

    Set a setting with its `set_` method, such as
    `app.window.set_autoscale(Autoscale.EXTEND)`, and read it back with
    the method of its name, such as `app.window.autoscale()`, or for a
    Boolean setting, `app.window.is_resizable()`. A headless run has no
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
    """

    var _backend: RenderBackend
    """The renderer the loop draws with, `CPU` or `GPU`, never `AUTO`: the
    GPU loops set it before `__init__`."""
    var _shades_on_gpu: Bool
    """Whether shaders are to run on the graphics card: the GPU loops set it
    before `__init__`, and after each frame from what the frame's shaders did.
    """
    var _autoscale: Autoscale
    var _design_w: Int
    var _design_h: Int
    var _pixel_density: Optional[Float64]
    """The density the program asked for, or `None` for the display's. Drawn
    at no higher than the display's (`_drawn_density`)."""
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
    `_cursor_requested`; see `App._shown_cursor`."""
    var _cursor_requested: Bool
    var _letterbox_color: Color
    var _closing: Bool
    """Whether the user closed the window or `close` was called: the loop
    ends the run after the frame."""
    var _quitting: Bool
    """Whether `Action.QUIT` was pressed: the next frame is the last, and is
    `_closing` from its start. The action is acted on after `update`, so the
    frame it was pressed in can't tell."""
    var _focused: Bool
    var _minimized: Bool
    var _size: Tuple[Int, Int]
    """The window's size in logical pixels, read at the top of each frame, or
    the one just asked for."""
    var _asked_size: Tuple[Int, Int]
    """What `set_size` last asked for."""
    var _size_requests: Int
    """How many times `set_size` was called, so the loop sends each once."""
    var _frame_mapping: _Mapping
    """The mapping settings the frame started with; see `_needs_remap`."""
    var _exposed: Bool
    """Whether the window was exposed this frame: uncovered, or its contents
    otherwise lost, so the last frame has to be shown again."""

    def __init__(out self):
        self._backend = RenderBackend.CPU
        self._shades_on_gpu = False
        self._autoscale = Autoscale.FIT
        self._design_w = 0
        self._design_h = 0
        self._pixel_density = None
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
        self._quitting = False
        self._focused = True
        self._minimized = False
        self._size = (0, 0)
        self._asked_size = (0, 0)
        self._size_requests = 0
        self._frame_mapping = _Mapping(Autoscale.FIT, 0, 0, 1.0)
        self._exposed = False

    def backend(self) -> RenderBackend:
        """Which renderer draws the run's frames: `RenderBackend.GPU` or
        `RenderBackend.CPU`. A run given `RenderBackend.AUTO` reads the one it
        picked. Fixed for the run, so it has no setter."""
        return self._backend

    def shader_backend(self) -> RenderBackend:
        """Where a `Shader` that fills a shape or the background, or filters
        the canvas, runs: `RenderBackend.GPU` for the graphics card, or
        `RenderBackend.CPU`.

        It is `CPU` when `backend()` is, and when no graphics card that can run
        a shader is found, so a frame can be drawn by the graphics card and its
        shaders still run on the CPU. A heavy shader can be many times slower
        there, so a program can read this to pick a cheaper one.

        Read it in `__init__` or in any frame. It can change once, from `GPU`
        to `CPU`, after a frame whose shader the card turned out not to run.
        Shapes of fewer pixels than a 16 by 16 square are always shaded on the
        CPU, and so is `image.filter`.

        Reading or saving the frame shades it again on the CPU, whatever this
        says: `color_at`, `snapshot`, `save_image`, `save_screenshot`, and each
        frame of a recording. With a heavy shader, that makes the frame many
        times slower."""
        # The program's own code asks for the device, since the compiled
        # library holds none of what runs on the card.
        if self._shades_on_gpu and has_device():
            return RenderBackend.GPU
        return RenderBackend.CPU

    def design_size(self) -> Tuple[Int, Int]:
        """The width and height the program is authored in: the size passed
        to `run` unless set."""
        return (self._design_w, self._design_h)

    @always_inline
    def set_design_size(mut self, width: Int, height: Int):
        """Author this program in a fixed world size, scaled to any window.
        The window keeps its own size: `set_size` changes that.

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

    def size(self) -> Tuple[Int, Int]:
        """The window's width and height in logical pixels, whatever the
        design size: as the program set it or the user dragged it, or the
        screen's in full screen. In a headless run, the size in pixels of
        the window it stands in for."""
        return self._size

    @always_inline
    def set_size(mut self, width: Int, height: Int):
        """Resize the window to `width` by `height` logical pixels, the units
        the system's display settings measure in.

        The design size stays as it is, and is scaled to the new window as
        the autoscale says; under `Autoscale.OFF`, the canvas takes the
        window's size. Works whether or not the user can resize the window.

        Applies from the next frame, like `set_mode`. A window in full screen
        or maximized takes the size once it is back in a window. A window
        manager may refuse, such as one that tiles its windows, and `size()`
        then reads the size the window has. A headless run ignores it.

        A `width` or `height` that isn't more than 0 stops the program.
        """
        _check_size("Window.set_size", width, height, call_location())
        self._size = (width, height)
        self._asked_size = (width, height)
        self._size_requests += 1

    def autoscale(self) -> Autoscale:
        """How the design size maps onto the window. `FIT` unless set."""
        return self._autoscale

    def set_autoscale(mut self, autoscale: Autoscale):
        """Choose how the design size maps onto the window: see
        `Autoscale`. Applies from the next frame."""
        self._autoscale = autoscale

    def pixel_density(self) -> Optional[Float64]:
        """The density set with `set_pixel_density`, or `None` while the
        frame follows the display's, as it does unless set.

        It reads back just what was set, so a program can lower the density
        for a while and then put it back:

        ```mojo
        # In `update`:
        var density = app.window.pixel_density()
        app.window.set_pixel_density(1)
        # ...and later:
        app.window.set_pixel_density(density)
        ```

        A density above the display's is drawn at the display's, which
        `display_density()` reads. A headless run draws at 1 whatever this
        reads."""
        return self._pixel_density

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
        drawn at the display's. `None` follows the
        display, as the default does, so a window moved to a denser display
        draws at its density. Applies from the next frame, which starts
        cleared, as after a resize. A density that isn't more than 0 stops
        the program.
        """
        if not density:
            self._pixel_density = None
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
        self.set_resizable(True)

    def disable_resizing(mut self):
        """Stop the user from resizing the window by dragging its edges.
        Applied with the frame it is set in, like `title`. A headless run
        ignores it."""
        self.set_resizable(False)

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

    def toggle_fullscreen(mut self):
        """Switch to `WindowMode.FULLSCREEN`, or from it back to the mode the
        window was in before, as F11 does: `WINDOWED`, `MAXIMIZED`, or
        `BORDERLESS`. A run started in full screen goes to `WINDOWED`.
        Applies from the next frame, like `set_mode`."""
        if self._window_mode == WindowMode.FULLSCREEN:
            var before = self._mode_before_fullscreen
            self.set_mode(before)
        else:
            self.set_mode(WindowMode.FULLSCREEN)

    def is_focused(self) -> Bool:
        """Whether the window has the keyboard: `False` while the user is in
        another window, such as to pause a game until they come back.

        A window usually gets the keyboard a few frames after it opens. A
        headless run always has it."""
        return self._focused

    def is_minimized(self) -> Bool:
        """Whether the user has minimised the window. On Linux under Wayland
        this is always `False`, since the system doesn't tell a program;
        `is_focused()` is `False` for a minimised window everywhere. A
        headless run never is."""
        return self._minimized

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

    def close(mut self):
        """End the run after the current frame, as closing the window does.

        Ends a headless run too. The run unwinds normally, so the window
        closes cleanly and the program's destructors run, unlike
        `std.sys.exit`, which aborts the process.
        """
        self._closing = True

    def is_closing(self) -> Bool:
        """Whether this is the run's last frame, since the user closed the
        window, `Action.QUIT` was pressed in the frame before, or the program
        called `close()` in this one: the time to save.

        ```mojo
        # In `update`:
        if app.window.is_closing():
            self.save()
        ```

        A run that ends another way, at its `frames` limit or with an error,
        never reads `True`."""
        return self._closing

    def _drawn_density(self) -> Float64:
        """The density frames are drawn at: the one asked for, and no higher
        than the display's. The frame's size is rounded to whole pixels, so
        its own density can differ slightly."""
        return min(
            self._pixel_density.or_else(self._display_density),
            self._display_density,
        )

    def _start_frame(mut self):
        """Drop last frame's cursor request, note the settings this frame is
        mapped by, and whether it is the last, before its `update`."""
        if self._quitting:
            self._closing = True
        self._cursor_requested = False
        self._frame_mapping = self._mapping()

    def _mapping(self) -> _Mapping:
        return _Mapping(
            self._autoscale,
            self._design_w,
            self._design_h,
            self._drawn_density(),
        )

    def _needs_remap(self) -> Bool:
        """Whether the program changed the design size, autoscale, or pixel
        density since the frame started. The change applies from the next
        frame, so the loop runs that one without waiting for an event."""
        return self._mapping() != self._frame_mapping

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
        var density = self._drawn_density()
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
