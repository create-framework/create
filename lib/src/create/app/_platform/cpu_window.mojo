"""Public `CPUWindow` type: the Mojo-facing wrapper over an SDL3 window."""

from ._sdl_window import NativeWindow, _SDLWindow
from .event import Event

comptime _BYTES_PER_PIXEL = 4


struct CPUWindow(Movable, NativeWindow):
    var _native: _SDLWindow
    var _width: Int
    """The pixel buffer's size, which the run loop sets with `resize`. At
    SDL's size for the window until it does."""
    var _height: Int
    var _renderer: Int
    var _texture: Int
    var _pixels: List[UInt8]

    def __init__(
        out self,
        title: String,
        width: Int,
        height: Int,
        fullscreen: Bool = False,
        resizable: Bool = True,
        borderless: Bool = False,
        maximized: Bool = False,
    ) raises:
        # A raise below destroys `_native`, and with it the window.
        self._native = _SDLWindow(
            title, width, height, resizable, fullscreen, borderless, maximized
        )
        self._width = self._native.width
        self._height = self._native.height
        self._renderer = self._native.sdl.create_renderer(self._native.handle)
        try:
            self._native.sdl.set_render_vsync(self._renderer, True)
            self._texture = self._native.sdl.create_texture(
                self._renderer, Int32(self._width), Int32(self._height)
            )
        except e:
            self._native.sdl.destroy_renderer(self._renderer)
            raise e
        self._pixels = List[UInt8](
            length=self._width * self._height * _BYTES_PER_PIXEL, fill=0
        )

    def __deinit__(deinit self):
        # Before `_native` goes: the renderer belongs to its window.
        try:
            self._native.sdl.destroy_texture(self._texture)
            self._native.sdl.destroy_renderer(self._renderer)
        except:
            pass

    def settle(mut self) raises:
        self._native.settle()

    def start_over(mut self) raises:
        self._native.start_over()
        # A program with the autoclear off draws over the last frame's pixels.
        for ref byte in self._pixels:
            byte = 0

    def is_open(self) -> Bool:
        return self._native.open

    def close(mut self):
        self._native.open = False

    def ticks(self) raises -> Int:
        return Int(self._native.sdl.get_ticks_ns())

    def width(self) -> Int:
        """The pixel buffer's width, not the window's."""
        return self._width

    def height(self) -> Int:
        return self._height

    def window_size(self) raises -> Tuple[Int, Int]:
        """The window's size in SDL's coordinates, which pointer positions
        are measured in. Asked of SDL, as `drawable_size()` is, so the two agree even
        before a resize's event is delivered."""
        return self._native.sdl.get_window_size(self._native.handle)

    def logical_size(self) raises -> Tuple[Float64, Float64]:
        """The window's size in logical pixels, the units of a program that
        doesn't scale its design: `window_size()` over the system's display
        scale where SDL sizes windows in pixels, and equal to it elsewhere."""
        return self._native.logical_size()

    def drawable_size(self) raises -> Tuple[Int, Int]:
        """The window's size in the display's pixels: larger than
        `window_size()` on a display scaled above 100%, where a buffer of
        this size is drawn at the display's full density."""
        return self._native.sdl.get_window_size_in_pixels(self._native.handle)

    def pixels(
        mut self,
    ) -> Pointer[UInt8, origin_of(self._pixels[0])]:
        """Mutable RGBA8 framebuffer, row-major top-down,
        `width() * height() * 4` bytes. Write into it, then call
        `present()` to show it, stretched over the whole window.
        Reallocated (and cleared) by `resize`.
        """
        return self._pixels.unsafe_ptr()

    def present(mut self) raises:
        """Uploads the framebuffer and shows it in the window."""
        var pitch = Int32(self._width * _BYTES_PER_PIXEL)
        self._native.sdl.update_texture(
            self._texture, self._pixels.unsafe_ptr(), pitch
        )
        self._native.sdl.render_texture(self._renderer, self._texture)
        self._native.sdl.render_present(self._renderer)

    def set_vsync(mut self, enabled: Bool) raises:
        self._native.sdl.set_render_vsync(self._renderer, enabled)

    def set_fullscreen(mut self, enabled: Bool) raises:
        self._native.sdl.set_window_fullscreen(self._native.handle, enabled)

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

    def resize(mut self, width: Int, height: Int) raises:
        """Size the pixel buffer `width` by `height`, clearing it; nothing
        happens at the size it already has. The window keeps its own size:
        `present` stretches the buffer over it."""
        if width == self._width and height == self._height:
            return
        var new_texture = self._native.sdl.create_texture(
            self._renderer, Int32(width), Int32(height)
        )
        self._native.sdl.destroy_texture(self._texture)
        self._texture = new_texture
        self._width = width
        self._height = height
        self._pixels = List[UInt8](
            length=width * height * _BYTES_PER_PIXEL, fill=0
        )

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
        """A resize changes `window_size()`, not the pixel buffer: the loop
        sizes that with `resize`, for the density it draws at."""
        return self._native.events()
