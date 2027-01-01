"""`GPUWindow`: a window whose frames come from a graphics device, through SDL's
GPU API, and `HeadlessVideo`: what such a device needs when there is no window.

Neither opens the device, or calls anything of it: `drawing`'s `GPURenderer` does,
and takes the window as its `handle()`. `CPUWindow` is the companion for frames
drawn on the CPU.
"""

from ._sdl import SDL
from ._sdl_window import NativeWindow, _SDLWindow
from ._wayland import WaylandFrames
from .event import Event


struct HeadlessVideo(Movable):
    """SDL's video subsystem running with no window, for as long as this
    lives: a graphics device can't be opened without it.

    It needs no display on Linux, and a logged-in desktop session on macOS (see
    `SDL.init_subsystems`)."""

    var _sdl: SDL

    def __init__(out self) raises:
        self._sdl = SDL()
        self._sdl.init_subsystems(offscreen=True)

    def __deinit__(deinit self):
        try:
            self._sdl.quit_subsystems()
        except:
            pass


struct GPUWindow(Movable, NativeWindow):
    """A window for a `GPURenderer` to show frames in.

    The renderer must be destroyed first: it holds on to the window until it
    is."""

    var _native: _SDLWindow
    var _frames: Optional[WaylandFrames]
    """What `wait_for_display` waits for, or `None` where the graphics driver is
    the one to wait."""

    def __init__(
        out self,
        title: String,
        width: Int,
        height: Int,
        fullscreen: Bool = False,
        resizable: Bool = True,
        borderless: Bool = False,
        maximized: Bool = False,
        offscreen: Bool = False,
        vsync: Bool = True,
    ) raises:
        """`fullscreen` and `maximized` make SDL ignore the size asked for, as
        with `CPUWindow`: `width()` and `height()` are what it got. `offscreen`
        never shows the window and needs no display, unless another window
        already holds SDL's video subsystem, whose driver it then shares (see
        `SDL.init_subsystems`). On Linux, SDL shows no frames in such a window.
        `vsync` False makes `wait_for_display` never wait."""
        self._native = _SDLWindow(
            title,
            width,
            height,
            resizable,
            fullscreen,
            borderless,
            maximized,
            offscreen=offscreen,
        )
        self._frames = None
        if vsync and self._native.sdl.video_driver() == "wayland":
            self._frames = self._native.sdl.wayland_frames(self._native.handle)

    def __deinit__(deinit self):
        # Before the window, whose surface they are asked of.
        _ = self._frames^
        _ = self._native^

    def handle(self) -> Int:
        """The `SDL_Window`, for `GPURenderer.show_in`."""
        return self._native.handle

    def waits_for_display(self) -> Bool:
        """Whether `wait_for_display` is what waits for the display before each
        frame, so the graphics driver mustn't: on Wayland, where the driver's
        wait doesn't end while the window is out of sight."""
        return Bool(self._frames)

    def wait_for_display(mut self):
        """Wait until the display can take another frame, for 50 ms at most.
        Call it just before each frame is shown. It returns at once unless
        `waits_for_display`."""
        if self._frames:
            self._frames.value().wait()

    def settle(mut self) raises:
        self._native.settle()

    def start_over(mut self) raises:
        # The pixels are the renderer's, which goes with its run.
        self._native.start_over()

    def is_open(self) -> Bool:
        return self._native.open

    def close(mut self):
        self._native.open = False

    def ticks(self) raises -> Int:
        return Int(self._native.sdl.get_ticks_ns())

    def width(self) -> Int:
        return self._native.width

    def height(self) -> Int:
        return self._native.height

    def window_size(self) raises -> Tuple[Int, Int]:
        """The window's size in SDL's coordinates, which pointer positions
        are measured in. Asked of SDL, as `drawable_size()` is, so the two agree even
        before a resize's event is delivered, where `width()` waits for it.
        """
        return self._native.sdl.get_window_size(self._native.handle)

    def logical_size(self) raises -> Tuple[Float64, Float64]:
        """The window's size in logical pixels, the units of a program that
        doesn't scale its design: `window_size()` over the system's display
        scale where SDL sizes windows in pixels, and equal to it elsewhere."""
        return self._native.logical_size()

    def drawable_size(self) raises -> Tuple[Int, Int]:
        """The window's size in the display's pixels, which a frame that fills
        it is drawn at.

        Not `width()` and `height()` under display scaling: those are SDL's
        size, which is what resize events report. Read it once events are
        pumped."""
        return self._native.sdl.get_window_size_in_pixels(self._native.handle)

    def is_focused(self) -> Bool:
        return self._native.is_focused()

    def is_minimized(self) -> Bool:
        return self._native.is_minimized()

    def is_size_fixed(self) -> Bool:
        return self._native.is_size_fixed()

    def set_size(mut self, width: Int, height: Int) raises:
        self._native.set_size(width, height)

    def set_title(mut self, title: String) raises:
        self._native.set_title(title)

    def set_resizable(mut self, enabled: Bool) raises:
        self._native.set_resizable(enabled)

    def set_system_cursor(mut self, id: Int) raises:
        self._native.set_system_cursor(id)

    def show_cursor(mut self, visible: Bool) raises:
        self._native.show_cursor(visible)

    def lock_mouse(mut self, enabled: Bool) raises:
        self._native.lock_mouse(enabled)

    def set_text_input(mut self, enabled: Bool) raises:
        self._native.set_text_input(enabled)

    def clipboard(self) raises -> String:
        return self._native.clipboard()

    def set_clipboard(mut self, text: String) raises:
        self._native.set_clipboard(text)

    def set_mode(
        mut self, fullscreen: Bool, borderless: Bool, maximized: Bool
    ) raises:
        self._native.set_mode(fullscreen, borderless, maximized)

    def rumble_gamepad(
        self,
        id: Int,
        low_frequency: Float64,
        high_frequency: Float64,
        seconds: Float64,
    ) raises:
        self._native.rumble_gamepad(id, low_frequency, high_frequency, seconds)

    def wait_events(mut self, timeout_ms: Int) raises -> Bool:
        return self._native.wait_events(timeout_ms)

    def refresh_rate(self) raises -> Int:
        return self._native.refresh_rate()

    def events(mut self) raises -> List[Event]:
        """A resize updates `width()`/`height()` only: SDL makes the textures
        the window shows."""
        return self._native.events()
