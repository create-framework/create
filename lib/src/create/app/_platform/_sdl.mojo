"""Raw SDL3 bindings via `std.ffi._DLHandle`.

Internal only: nothing here is re-exported from the package `__init__`.
`_DLHandle` is a private stdlib API (no public `DLHandle` exists in this
Mojo release); isolating all use of it in this one file means a future
stdlib rename only touches this module.

`_DLHandle.call` requires its `return_type` to be `RegisterPassable`, which
rules out returning pointer types directly. SDL handles (`SDL_Window *`)
and pointer results that are never dereferenced are therefore treated as
opaque `Int` addresses. Where a pointer is read through (error
strings), `Pointer[T, MutUntrackedOrigin]` is used: `MutUntrackedOrigin`
is the concrete origin the stdlib itself uses for FFI-returned pointers.

Every handle kind (window, renderer, texture) is this same opaque `Int`:
nothing here stops passing a texture handle where a renderer handle is
expected; the compiler can't catch a mixup. Distinct nominal wrapper types per
handle kind would close that gap, at the cost of touching every `SDL` method
signature plus both `CPUWindow` and `GPUWindow`. Deliberately deferred: real
gap, but a compile-time-safety nicety rather than a correctness bug, so not
worth the refactor churn until something actually trips over it.
"""

from std.ffi import _DLHandle
from std.math import ceil
from std.sys.info import CompilationTarget

from create._library import load_library
from ._wayland import WaylandFrames
from ._x11 import IgnoredXErrors, X11Window

comptime _SDL_ABI_MAJOR_VERSION: Int32 = 3
"""Major version this file's `SDL_Event` byte offsets were verified
against (concretely 3.4.14, conda-forge): checked at runtime in
`SDL.__init__` via `SDL_GetVersion`. SDL's own versioning policy
guarantees ABI/API stability across the whole 3.x line, so this only
guards against an unexpected major bump (such as a future SDL4 conda
package satisfying `pixi.toml`'s `sdl3` dependency name), not against
the minor/patch range moving."""

comptime SDL_INIT_VIDEO: UInt32 = 0x00000020
comptime SDL_INIT_GAMEPAD: UInt32 = 0x00002000
comptime SDL_WINDOW_FULLSCREEN: UInt64 = 0x0000000000000001
comptime SDL_WINDOW_BORDERLESS: UInt64 = 0x0000000000000010
comptime SDL_WINDOW_RESIZABLE: UInt64 = 0x0000000000000020
comptime SDL_WINDOW_MAXIMIZED: UInt64 = 0x0000000000000080
comptime SDL_WINDOW_HIDDEN: UInt64 = 0x0000000000000008
comptime SDL_WINDOW_HIGH_PIXEL_DENSITY: UInt64 = 0x0000000000002000

comptime SDL_EVENT_QUIT: UInt32 = 0x100
comptime SDL_EVENT_WINDOW_EXPOSED: UInt32 = 0x204
comptime SDL_EVENT_WINDOW_RESIZED: UInt32 = 0x206
comptime SDL_EVENT_WINDOW_FOCUS_LOST: UInt32 = 0x20F
comptime SDL_EVENT_WINDOW_DISPLAY_SCALE_CHANGED: UInt32 = 0x214
comptime SDL_EVENT_KEY_DOWN: UInt32 = 0x300
comptime SDL_EVENT_KEY_UP: UInt32 = 0x301
comptime SDL_EVENT_TEXT_INPUT: UInt32 = 0x303
comptime SDL_EVENT_KEYMAP_CHANGED: UInt32 = 0x304
comptime SDL_EVENT_MOUSE_MOTION: UInt32 = 0x400
comptime SDL_EVENT_MOUSE_BUTTON_DOWN: UInt32 = 0x401
comptime SDL_EVENT_MOUSE_BUTTON_UP: UInt32 = 0x402
comptime SDL_EVENT_MOUSE_WHEEL: UInt32 = 0x403
comptime SDL_EVENT_GAMEPAD_AXIS_MOTION: UInt32 = 0x650
comptime SDL_EVENT_GAMEPAD_BUTTON_DOWN: UInt32 = 0x651
comptime SDL_EVENT_GAMEPAD_BUTTON_UP: UInt32 = 0x652
comptime SDL_EVENT_GAMEPAD_ADDED: UInt32 = 0x653
comptime SDL_EVENT_GAMEPAD_REMOVED: UInt32 = 0x654
comptime SDL_EVENT_CLIPBOARD_UPDATE: UInt32 = 0x900

comptime SDL_JOYSTICK_AXIS_MAX = 32767
"""Full deflection of a gamepad axis; the stick minimum is one further,
-32768, so a normalized value is clamped at -1."""

comptime SDL_EVENT_SIZE = 128
"""Size in bytes of SDL_Event: the union is padded to this size for ABI stability."""

comptime SDL_PIXELFORMAT_RGBA32: UInt32 = 0x16762004
"""`SDL_PIXELFORMAT_ABGR8888` on little-endian (the only platform this
package targets: see `pixi.toml`'s `platforms`); SDL defines
`SDL_PIXELFORMAT_RGBA32` as a byte-order-dependent alias, so this is the
concrete value, not the byte-order-generic macro."""

comptime SDL_TEXTUREACCESS_STREAMING: Int32 = 1

# `SDL_SystemCursor`, the ones `app` maps `Cursor` onto.
comptime SDL_SYSTEM_CURSOR_DEFAULT = 0
comptime SDL_SYSTEM_CURSOR_TEXT = 1
comptime SDL_SYSTEM_CURSOR_WAIT = 2
comptime SDL_SYSTEM_CURSOR_CROSSHAIR = 3
comptime SDL_SYSTEM_CURSOR_PROGRESS = 4
comptime SDL_SYSTEM_CURSOR_NWSE_RESIZE = 5
comptime SDL_SYSTEM_CURSOR_NESW_RESIZE = 6
comptime SDL_SYSTEM_CURSOR_EW_RESIZE = 7
comptime SDL_SYSTEM_CURSOR_NS_RESIZE = 8
comptime SDL_SYSTEM_CURSOR_MOVE = 9
comptime SDL_SYSTEM_CURSOR_NOT_ALLOWED = 10
comptime SDL_SYSTEM_CURSOR_POINTER = 11
comptime SDL_SYSTEM_CURSOR_COUNT = 20
"""How many system cursors SDL defines, the edge resize ones included."""

# Byte offsets into an SDL_Event buffer, shared by every event struct
# variant (SDL_CommonEvent header: type@0, reserved@4, timestamp@8).
comptime _OFF_TIMESTAMP = 8
comptime _OFF_WINDOW_ID = 16
comptime _OFF_WINDOW_DATA1 = 20
comptime _OFF_WINDOW_DATA2 = 24

comptime _OFF_KEY_SCANCODE = 24
comptime _OFF_KEY_KEYCODE = 28
comptime _OFF_KEY_MOD = 32
comptime _OFF_KEY_REPEAT = 37
comptime _MOD_SHIFT: UInt16 = 0x0003
"""Either Shift key, in what `key_mod` reads."""
comptime _MOD_CTRL: UInt16 = 0x00C0
"""Either Ctrl key, in what `key_mod` reads."""

comptime _OFF_TEXT_TEXT = 24

comptime _OFF_MOTION_X = 28
comptime _OFF_MOTION_Y = 32
comptime _OFF_MOTION_XREL = 36
comptime _OFF_MOTION_YREL = 40

comptime _OFF_BUTTON_INDEX = 24
comptime _OFF_BUTTON_CLICKS = 26
comptime _OFF_BUTTON_X = 28
comptime _OFF_BUTTON_Y = 32

comptime _OFF_WHEEL_X = 24
comptime _OFF_WHEEL_Y = 28

# SDL_GamepadDeviceEvent, SDL_GamepadAxisEvent, and SDL_GamepadButtonEvent all
# start with the joystick instance id; axis and button share the next byte.
comptime _OFF_GAMEPAD_ID = 16
comptime _OFF_GAMEPAD_AXIS = 20
comptime _OFF_GAMEPAD_BUTTON = 20
comptime _OFF_GAMEPAD_AXIS_VALUE = 24


struct SDL(Movable):
    """Thin wrapper over the dynamically-loaded SDL3 library."""

    var lib: _DLHandle
    # Whether `init_subsystems` got the gamepad subsystem, so
    # `quit_subsystems` releases only what it took.
    var _gamepad: Bool

    def __init__(out self) raises:
        self._gamepad = False
        self.lib = load_library("libSDL3", 0)
        var major = self.get_version() // 1000000
        if major != _SDL_ABI_MAJOR_VERSION:
            raise Error(
                "linked SDL3 major version "
                + String(major)
                + ", expected "
                + String(_SDL_ABI_MAJOR_VERSION)
                + ": SDL_Event field offsets in _sdl.mojo were verified"
                + " against 3.4.14 and are not safe to use against a"
                + " different major version"
            )

    def get_version(self) raises -> Int32:
        """Linked SDL3 library version, encoded as
        `major*1000000 + minor*1000 + micro` (SDL's own `SDL_VERSIONNUM`
        convention). Safe to call before `init_subsystems()`.
        """
        return self.lib.call["SDL_GetVersion", Int32]()

    def get_error(self) raises -> String:
        var ptr = self.lib.call[
            "SDL_GetError", Pointer[UInt8, MutUntrackedOrigin]
        ]()
        return String(unsafe_from_utf8_ptr=ptr)

    def init_subsystems(mut self, offscreen: Bool = False) raises:
        """Starts video, which must work, and gamepads, which may not.

        A missing controller stack (no udev in a sandbox) is no reason to
        stop a program that may never touch a gamepad, so a refused gamepad
        subsystem only means no gamepad events. Once it runs, SDL announces
        every pad already plugged in as an added event.

        `offscreen` starts video on SDL's offscreen driver: windows are never
        shown, and no display server is needed. Except on macOS, where video
        starts on its usual Cocoa driver and a window is created hidden (see
        `_SDLWindow`). That needs a logged-in desktop session, which a Mac
        reached only over SSH may lack.

        SDL reads the driver only when video starts, so the hint is reset
        straight after: once every window has closed and video has shut
        down, the next window gets the usual driver. While video is already
        running it keeps the driver it started with, and `offscreen` changes
        nothing. An `SDL_VIDEODRIVER` environment variable outranks it.

        An offscreen window skips gamepads: it receives no input, and
        starting the subsystem scans and opens every input device, which can
        take a second on a desktop: on every GPU `run_headless`.
        """
        var hint = String("SDL_VIDEO_DRIVER")
        var offscreen_driver = offscreen and not CompilationTarget.is_macos()
        if offscreen_driver:
            var driver = String("offscreen")
            _ = self.lib.call["SDL_SetHint", Bool](
                hint.as_c_string_span().ptr(), driver.as_c_string_span().ptr()
            )
        var started = self.lib.call["SDL_Init", Bool](SDL_INIT_VIDEO)
        if offscreen_driver:
            _ = self.lib.call["SDL_ResetHint", Bool](
                hint.as_c_string_span().ptr()
            )
        if not started:
            raise Error("SDL_Init(SDL_INIT_VIDEO) failed: " + self.get_error())
        if offscreen:
            return
        self._gamepad = self.lib.call["SDL_InitSubSystem", Bool](
            SDL_INIT_GAMEPAD
        )

    def quit(self) raises:
        self.lib.call["SDL_Quit"]()

    def quit_subsystems(self) raises:
        """Decrement the ref counts `init_subsystems` took.

        SDL_Init/SDL_InitSubSystem ref-count each subsystem internally; the
        subsystem only actually shuts down once every matching
        SDL_QuitSubSystem call has landed. `CPUWindow` relies on this instead
        of tracking its own live-window count (which this Mojo release has
        no global mutable state to hold outside a function body). The last
        gamepad release also closes any pads still open.
        """
        if self._gamepad:
            self.lib.call["SDL_QuitSubSystem"](SDL_INIT_GAMEPAD)
        self.lib.call["SDL_QuitSubSystem"](SDL_INIT_VIDEO)

    def open_gamepad(self, id: UInt32) raises -> Bool:
        """Opens the gamepad SDL announced as `id`: SDL sends no axis or
        button events for a pad until it is opened. False if it could not
        be: a pad unplugged in between, whose removal event follows."""
        return self.lib.call["SDL_OpenGamepad", Int](id) != 0

    def close_gamepad(self, id: UInt32) raises:
        """Closes the gamepad opened as `id`, if it still is."""
        var gamepad = self.lib.call["SDL_GetGamepadFromID", Int](id)
        if gamepad != 0:
            self.lib.call["SDL_CloseGamepad"](gamepad)

    def open_gamepads(self) raises -> List[UInt32]:
        """The ids of the gamepads opened and still connected."""
        var open: List[UInt32] = []
        if not self._gamepad:
            return open^
        var count: Int32 = 0
        var ids = self.lib.call["SDL_GetGamepads", Int](Pointer(to=count))
        if ids == 0:
            return open^
        var listed = Pointer[UInt32, MutUntrackedOrigin](
            unsafe_from_address=ids
        )
        for i in range(Int(count)):
            var id = listed[unsafe_offset=i]
            if self.lib.call["SDL_GetGamepadFromID", Int](id) != 0:
                open.append(id)
        self.lib.call["SDL_free"](ids)
        return open^

    def gamepad_name(self, id: UInt32) raises -> String:
        """The open gamepad's product name, or empty if SDL has none."""
        var name = self.lib.call["SDL_GetGamepadNameForID", Int](id)
        if name == 0:
            return ""
        return String(
            unsafe_from_utf8_ptr=Pointer[UInt8, MutUntrackedOrigin](
                unsafe_from_address=name
            )
        )

    def rumble_gamepad(
        self,
        id: UInt32,
        low_frequency: Float64,
        high_frequency: Float64,
        seconds: Float64,
    ) raises:
        """Runs the open gamepad's motors at these strengths (0..1) for
        `seconds`, replacing whatever rumble it was running; for 0 seconds or
        less, it stops them. A pad without motors, or one already gone,
        ignores it."""
        var gamepad = self.lib.call["SDL_GetGamepadFromID", Int](id)
        if gamepad == 0:
            return
        _ = self.lib.call["SDL_RumbleGamepad", Bool](
            gamepad,
            _motor_strength(low_frequency if seconds > 0 else 0.0),
            _motor_strength(high_frequency if seconds > 0 else 0.0),
            _rumble_milliseconds(seconds),
        )

    def primary_display_content_scale(self) raises -> Float64:
        """How much the desktop asks apps to enlarge their UI on the primary
        display, beyond what the platform scales itself: 2.0 for X11 under a
        scaled GNOME, 1.0 on Wayland and macOS, which scale windows for the
        app. 1.0 if SDL can't tell."""
        var display = self.lib.call["SDL_GetPrimaryDisplay", UInt32]()
        if display == 0:
            return 1.0
        var scale = self.lib.call["SDL_GetDisplayContentScale", Float32](
            display
        )
        if scale <= 0:
            return 1.0
        return Float64(scale)

    def create_window(
        self,
        title: String,
        width: Int32,
        height: Int32,
        resizable: Bool,
        fullscreen: Bool = False,
        borderless: Bool = False,
        maximized: Bool = False,
        hidden: Bool = False,
    ) raises -> Int:
        """Every window asks for full pixel density: without it a Retina or
        scaled Wayland display hands it a drawable at the logical size and
        upscales it, blurred. Both loops size their frame from
        `drawable_size()` and `app.window.pixel_density()`, so they draw at the
        display's density unless the program lowers it."""
        var flags: UInt64 = SDL_WINDOW_HIGH_PIXEL_DENSITY
        if hidden:
            flags |= SDL_WINDOW_HIDDEN
        if resizable:
            flags |= SDL_WINDOW_RESIZABLE
        if fullscreen:
            flags |= SDL_WINDOW_FULLSCREEN
        if borderless:
            flags |= SDL_WINDOW_BORDERLESS
        if maximized:
            flags |= SDL_WINDOW_MAXIMIZED
        var nul_terminated = title.copy()
        var window = self.lib.call["SDL_CreateWindow", Int](
            nul_terminated.as_c_string_span().ptr(), width, height, flags
        )
        _ = nul_terminated^
        if window == 0:
            raise Error("SDL_CreateWindow failed: " + self.get_error())
        return window

    def sync_window(self, window: Int) -> Bool:
        """Block until the window manager has applied the window's pending
        size, position, and mode; False if SDL gave up waiting."""
        return self.lib.call["SDL_SyncWindow", Bool](window)

    def pump_events(self):
        """Read the windowing system's pending events into SDL's queue,
        updating what SDL reports about the window, without taking any."""
        self.lib.call["SDL_PumpEvents"]()

    def video_driver(self) raises -> String:
        """The name of the video driver SDL is running, such as "x11" or
        "wayland"; empty before video starts."""
        var ptr = self.lib.call[
            "SDL_GetCurrentVideoDriver",
            Optional[Pointer[UInt8, ImmUntrackedOrigin]],
        ]()
        if not ptr:
            return ""
        return String(unsafe_from_utf8_ptr=ptr.value())

    def is_window_fullscreen(self, window: Int) -> Bool:
        """Whether SDL has `window` in fullscreen, which on X11 it reports
        before the window manager has resized it."""
        var flags = self.lib.call["SDL_GetWindowFlags", UInt64](window)
        return (flags & SDL_WINDOW_FULLSCREEN) != 0

    def is_window_size_fixed(self, window: Int) -> Bool:
        """Whether `window` is fullscreen or maximized, where
        `set_window_size` does nothing."""
        var flags = self.lib.call["SDL_GetWindowFlags", UInt64](window)
        return (flags & (SDL_WINDOW_FULLSCREEN | SDL_WINDOW_MAXIMIZED)) != 0

    def is_window_borderless(self, window: Int) -> Bool:
        """Whether `window` was asked to have no title bar."""
        var flags = self.lib.call["SDL_GetWindowFlags", UInt64](window)
        return (flags & SDL_WINDOW_BORDERLESS) != 0

    def is_window_resizable(self, window: Int) -> Bool:
        """Whether `window` can be resized, which `maximize_window` needs."""
        var flags = self.lib.call["SDL_GetWindowFlags", UInt64](window)
        return (flags & SDL_WINDOW_RESIZABLE) != 0

    def title_bar_height(self, window: Int) -> Int:
        """The height of `window`'s title bar, in the units `get_window_size`
        uses; 0 if it has none yet, or if SDL can't tell."""
        var top = List[Int32](length=1, fill=0)
        # SDL takes null for the sides that aren't wanted.
        if not self.lib.call["SDL_GetWindowBordersSize", Bool](
            window, top.unsafe_ptr(), Int(0), Int(0), Int(0)
        ):
            return 0
        return Int(top[0])

    def x11_window(self, window: Int) raises -> X11Window:
        """The X window behind `window`, when `video_driver` is "x11"."""
        var properties = self.lib.call["SDL_GetWindowProperties", UInt32](
            window
        )
        var display = String("SDL.window.x11.display")
        var number = String("SDL.window.x11.window")
        return X11Window(
            self.lib.call["SDL_GetPointerProperty", Int](
                properties, display.as_c_string_span().ptr(), Int(0)
            ),
            self.lib.call["SDL_GetNumberProperty", Int](
                properties, number.as_c_string_span().ptr(), Int(0)
            ),
        )

    def wayland_frames(self, window: Int) raises -> WaylandFrames:
        """The frames the display server asks for in `window`, when
        `video_driver` is "wayland"."""
        var properties = self.lib.call["SDL_GetWindowProperties", UInt32](
            window
        )
        var display = String("SDL.window.wayland.display")
        var surface = String("SDL.window.wayland.surface")
        return WaylandFrames(
            self.lib.call["SDL_GetPointerProperty", Int](
                properties, display.as_c_string_span().ptr(), Int(0)
            ),
            self.lib.call["SDL_GetPointerProperty", Int](
                properties, surface.as_c_string_span().ptr(), Int(0)
            ),
        )

    def display_size(self, window: Int) -> Tuple[Int, Int]:
        """The size of the display `window` is on, in the units
        `get_window_size` uses; (0, 0) if SDL can't tell."""
        var display = self.lib.call["SDL_GetDisplayForWindow", UInt32](window)
        var rect = List[Int32](length=4, fill=0)
        if display == 0 or not self.lib.call["SDL_GetDisplayBounds", Bool](
            display, rect.unsafe_ptr()
        ):
            return 0, 0
        return Int(rect[2]), Int(rect[3])

    def mouse_position(self, window: Int) -> Optional[Tuple[Float64, Float64]]:
        """Where the pointer is in `window`, as mouse events give it; `None`
        while it isn't over the window."""
        if self.lib.call["SDL_GetMouseFocus", Int]() != window:
            return None
        var x = List[Float32](length=1, fill=0)
        var y = List[Float32](length=1, fill=0)
        _ = self.lib.call["SDL_GetMouseState", UInt32](
            x.unsafe_ptr(), y.unsafe_ptr()
        )
        return (Float64(x[0]), Float64(y[0]))

    def delay_ms(self, ms: Int):
        """Sleep the calling thread for `ms` milliseconds."""
        self.lib.call["SDL_Delay"](UInt32(ms))

    def destroy_window(self, window: Int) raises:
        self.lib.call["SDL_DestroyWindow"](window)

    def poll_event(self, buf: Pointer[UInt8, _]) raises -> Bool:
        return self.lib.call["SDL_PollEvent", Bool](buf)

    def wait_event_timeout(self, timeout_ms: Int) raises -> Bool:
        """Block until an event is queued or `timeout_ms` milliseconds pass,
        forever for `-1`; True if an event is waiting. The event stays in
        the queue for `poll_event`, since no buffer is given to take it."""
        return self.lib.call["SDL_WaitEventTimeout", Bool](
            Int(0), Int32(timeout_ms)
        )

    def window_refresh_rate(self, window: Int) raises -> Float64:
        """The refresh rate of the display `window` is on, in frames per
        second; 0.0 if SDL can't tell."""
        var display = self.lib.call["SDL_GetDisplayForWindow", UInt32](window)
        if display == 0:
            return 0.0
        var mode = self.lib.call["SDL_GetCurrentDisplayMode", Int](display)
        if mode == 0:
            return 0.0
        # `SDL_DisplayMode.refresh_rate`, a float after two 32-bit ids, `w`,
        # `h`, and `pixel_density`.
        return Float64(
            Pointer[Float32, MutUntrackedOrigin](
                unsafe_from_address=mode + 20
            )[]
        )

    def push_event(self, buf: Pointer[UInt8, _]) raises -> Bool:
        """Queues a caller-built `SDL_Event` buffer for the next `poll_event`.

        Test-only entry point (used by `lib/tests/test_event_translation.mojo`
        to exercise the real poll -> translate path instead of just the
        offset readers), not used by `CPUWindow` itself.
        """
        return self.lib.call["SDL_PushEvent", Bool](buf)

    def start_text_input(self, window: Int) raises:
        """Turns on `SDL_EVENT_TEXT_INPUT` delivery for `window`.

        SDL sends text events after this call. On some platforms it also
        activates an input method or shows an on-screen keyboard.
        """
        if not self.lib.call["SDL_StartTextInput", Bool](window):
            raise Error("SDL_StartTextInput failed: " + self.get_error())

    def keycode(self, scancode: Int) raises -> Int:
        """What the user's layout makes of the key `scancode`, unshifted: the
        keycode its key events carry, 0 for none."""
        return Int(
            self.lib.call["SDL_GetKeyFromScancode", UInt32](
                Int32(scancode), UInt16(0), True
            )
        )

    def clipboard_text(self) raises -> String:
        """The clipboard's text, or empty when it holds none (or something
        that isn't text)."""
        var text = self.lib.call["SDL_GetClipboardText", Int]()
        if text == 0:
            return ""
        var copied = String(
            unsafe_from_utf8_ptr=Pointer[UInt8, MutUntrackedOrigin](
                unsafe_from_address=text
            )
        )
        # SDL hands over a copy of its own, which is ours to free.
        self.lib.call["SDL_free"](text)
        return copied^

    def set_clipboard_text(self, text: String) -> Bool:
        """Put `text` on the clipboard. A request: a driver without a
        clipboard keeps its own, process-wide."""
        var nul_terminated = text.copy()
        var set = self.lib.call["SDL_SetClipboardText", Bool](
            nul_terminated.as_c_string_span().ptr()
        )
        _ = nul_terminated^
        return set

    def stop_text_input(self, window: Int) -> Bool:
        """Turns `SDL_EVENT_TEXT_INPUT` delivery for `window` back off,
        closing any IME composition and on-screen keyboard. A request."""
        return self.lib.call["SDL_StopTextInput", Bool](window)

    def get_ticks_ns(self) raises -> UInt64:
        return self.lib.call["SDL_GetTicksNS", UInt64]()

    def get_window_size(self, window: Int) raises -> Tuple[Int, Int]:
        var w = List[Int32](length=1, fill=0)
        var h = List[Int32](length=1, fill=0)
        self.lib.call["SDL_GetWindowSize"](
            window, w.unsafe_ptr(), h.unsafe_ptr()
        )
        return Int(w[0]), Int(h[0])

    def get_window_size_in_pixels(self, window: Int) raises -> Tuple[Int, Int]:
        """Drawable size in pixels: differs from `get_window_size` under
        display scaling (HiDPI, Wayland fractional scale), where the window's
        logical size and its backing pixel size are not the same number."""
        var w = List[Int32](length=1, fill=0)
        var h = List[Int32](length=1, fill=0)
        self.lib.call["SDL_GetWindowSizeInPixels"](
            window, w.unsafe_ptr(), h.unsafe_ptr()
        )
        return Int(w[0]), Int(h[0])

    def create_renderer(self, window: Int) raises -> Int:
        # `name=0` (NULL) lets SDL auto-select the best available driver,
        # same as any normal app would get.
        var renderer = self.lib.call["SDL_CreateRenderer", Int](window, Int(0))
        if renderer == 0:
            raise Error("SDL_CreateRenderer failed: " + self.get_error())
        return renderer

    def destroy_renderer(self, renderer: Int) raises:
        self.lib.call["SDL_DestroyRenderer"](renderer)

    def create_texture(
        self, renderer: Int, width: Int32, height: Int32
    ) raises -> Int:
        var texture = self.lib.call["SDL_CreateTexture", Int](
            renderer,
            SDL_PIXELFORMAT_RGBA32,
            SDL_TEXTUREACCESS_STREAMING,
            width,
            height,
        )
        if texture == 0:
            raise Error("SDL_CreateTexture failed: " + self.get_error())
        return texture

    def destroy_texture(self, texture: Int) raises:
        self.lib.call["SDL_DestroyTexture"](texture)

    def update_texture(
        self, texture: Int, pixels: Pointer[UInt8, _], pitch: Int32
    ) raises:
        # `rect=0` (NULL) updates the whole texture.
        if not self.lib.call["SDL_UpdateTexture", Bool](
            texture, Int(0), pixels, pitch
        ):
            raise Error("SDL_UpdateTexture failed: " + self.get_error())

    def render_texture(self, renderer: Int, texture: Int) raises:
        # `srcrect=0, dstrect=0` (NULL) draws the whole texture, stretched
        # to fill the whole render target.
        if not self.lib.call["SDL_RenderTexture", Bool](
            renderer, texture, Int(0), Int(0)
        ):
            raise Error("SDL_RenderTexture failed: " + self.get_error())

    def render_present(self, renderer: Int) raises:
        if not self.lib.call["SDL_RenderPresent", Bool](renderer):
            raise Error("SDL_RenderPresent failed: " + self.get_error())

    def set_render_vsync(self, renderer: Int, enabled: Bool) raises:
        var vsync: Int32 = 1 if enabled else 0
        if not self.lib.call["SDL_SetRenderVSync", Bool](renderer, vsync):
            raise Error("SDL_SetRenderVSync failed: " + self.get_error())

    def set_window_fullscreen(self, window: Int, enabled: Bool) raises:
        if not self.lib.call["SDL_SetWindowFullscreen", Bool](window, enabled):
            raise Error("SDL_SetWindowFullscreen failed: " + self.get_error())

    def set_window_title(self, window: Int, title: String) raises:
        var nul_terminated = title.copy()
        var set = self.lib.call["SDL_SetWindowTitle", Bool](
            window, nul_terminated.as_c_string_span().ptr()
        )
        _ = nul_terminated^
        if not set:
            raise Error("SDL_SetWindowTitle failed: " + self.get_error())

    def set_window_size(self, window: Int, width: Int, height: Int) -> Bool:
        """A request, like `maximize_window`, in the units `get_window_size`
        uses. It does nothing to a fullscreen or maximized window."""
        return self.lib.call["SDL_SetWindowSize", Bool](
            window, Int32(width), Int32(height)
        )

    def set_window_resizable(self, window: Int, enabled: Bool) -> Bool:
        """A request, like `maximize_window`: since SDL 3.4.18 a driver that
        can't change it (dummy, offscreen) fails rather than doing nothing."""
        return self.lib.call["SDL_SetWindowResizable", Bool](window, enabled)

    def set_window_bordered(self, window: Int, enabled: Bool) raises -> Bool:
        """A request, like `set_window_resizable`, and for the same reason.

        On X11, SDL gives a focused window the focus again once it has
        switched the title bar. The window manager can hide the window for a
        moment just then, to add or remove the title bar, and focusing a hidden
        window is an X error, which ends the program. So X errors are ignored
        during the call: SDL waits for the X server's answers before it
        returns, so the error can't arrive later."""
        if self.video_driver() != "x11":
            return self.lib.call["SDL_SetWindowBordered", Bool](window, enabled)
        with IgnoredXErrors():
            return self.lib.call["SDL_SetWindowBordered", Bool](window, enabled)

    def maximize_window(self, window: Int) -> Bool:
        """A request the window manager may ignore, and some video drivers
        do not support at all, so it reports rather than raises."""
        return self.lib.call["SDL_MaximizeWindow", Bool](window)

    def restore_window(self, window: Int) -> Bool:
        """A request, like `maximize_window`."""
        return self.lib.call["SDL_RestoreWindow", Bool](window)

    def create_system_cursor(self, id: Int) -> Int:
        """An `SDL_SYSTEM_CURSOR_*` as a cursor handle, or 0 where the video
        driver has none (dummy, offscreen), so it reports rather than
        raises, like `maximize_window`. Freed with `destroy_cursor`."""
        return self.lib.call["SDL_CreateSystemCursor", Int](Int32(id))

    def set_cursor(self, cursor: Int) -> Bool:
        """Make `cursor` the mouse cursor. A request, like
        `create_system_cursor`. SDL holds no reference: the handle must
        outlive its use."""
        return self.lib.call["SDL_SetCursor", Bool](cursor)

    def destroy_cursor(self, cursor: Int):
        self.lib.call["SDL_DestroyCursor"](cursor)

    def show_cursor(self) -> Bool:
        """A request, like `set_cursor`."""
        return self.lib.call["SDL_ShowCursor", Bool]()

    def hide_cursor(self) -> Bool:
        """A request, like `set_cursor`."""
        return self.lib.call["SDL_HideCursor", Bool]()

    def set_window_relative_mouse_mode(
        self, window: Int, enabled: Bool
    ) -> Bool:
        """Lock the pointer to `window`, hidden, reporting only motion, or
        release it. A request: a driver without a pointer refuses it."""
        return self.lib.call["SDL_SetWindowRelativeMouseMode", Bool](
            window, enabled
        )


def _motor_strength(strength: Float64) -> UInt16:
    return UInt16(min(max(strength, 0.0), 1.0) * 65535.0)


def _rumble_milliseconds(seconds: Float64) -> UInt32:
    """`seconds` as SDL's duration, in whole milliseconds. SDL runs the motors
    with no end for a duration of 0, so a rumble shorter than a millisecond is
    rounded up to one, and only one of 0 seconds or less, which has no
    strength, is 0."""
    if not seconds > 0:  # NaN included
        return 0
    return UInt32(min(ceil(seconds * 1000.0), Float64(UInt32.max)))


# --- SDL_Event field readers -------------------------------------------
#
# Each takes a pointer to an `SDL_EVENT_SIZE`-byte buffer previously filled
# by `SDL.poll_event` and reads the field at its fixed byte offset. Which
# reader is valid depends on `event_type(buf)`: same layout SDL itself
# uses for the `SDL_Event` union.


def event_type(buf: Pointer[UInt8, _]) -> UInt32:
    return buf.unsafe_bitcast[UInt32]()[]


def event_timestamp(buf: Pointer[UInt8, _]) -> UInt64:
    """When SDL saw the event, in nanoseconds since SDL started: the clock
    `SDL.get_ticks_ns` reads."""
    return buf.unsafe_offset(_OFF_TIMESTAMP).unsafe_bitcast[UInt64]()[]


def window_id(buf: Pointer[UInt8, _]) -> UInt32:
    return buf.unsafe_offset(_OFF_WINDOW_ID).unsafe_bitcast[UInt32]()[]


def window_data1(buf: Pointer[UInt8, _]) -> Int32:
    return buf.unsafe_offset(_OFF_WINDOW_DATA1).unsafe_bitcast[Int32]()[]


def window_data2(buf: Pointer[UInt8, _]) -> Int32:
    return buf.unsafe_offset(_OFF_WINDOW_DATA2).unsafe_bitcast[Int32]()[]


def key_scancode(buf: Pointer[UInt8, _]) -> UInt32:
    return buf.unsafe_offset(_OFF_KEY_SCANCODE).unsafe_bitcast[UInt32]()[]


def key_keycode(buf: Pointer[UInt8, _]) -> UInt32:
    return buf.unsafe_offset(_OFF_KEY_KEYCODE).unsafe_bitcast[UInt32]()[]


def key_mod(buf: Pointer[UInt8, _]) -> UInt16:
    return buf.unsafe_offset(_OFF_KEY_MOD).unsafe_bitcast[UInt16]()[]


def key_ctrl(buf: Pointer[UInt8, _]) -> Bool:
    """Whether Ctrl was held, whichever window the press of it went to."""
    return key_mod(buf) & _MOD_CTRL != 0


def key_shift(buf: Pointer[UInt8, _]) -> Bool:
    """Whether Shift was held, whichever window the press of it went to."""
    return key_mod(buf) & _MOD_SHIFT != 0


def key_repeat(buf: Pointer[UInt8, _]) -> Bool:
    return buf.unsafe_offset(_OFF_KEY_REPEAT).unsafe_bitcast[UInt8]()[] != 0


def text_input_text(buf: Pointer[UInt8, _]) -> String:
    """The event's UTF-8 text, copied out: SDL owns the bytes only until the
    next poll."""
    var text = buf.unsafe_offset(_OFF_TEXT_TEXT).unsafe_bitcast[
        Pointer[UInt8, MutUntrackedOrigin]
    ]()[]
    return String(unsafe_from_utf8_ptr=text)


def mouse_x(buf: Pointer[UInt8, _]) -> Float32:
    return buf.unsafe_offset(_OFF_MOTION_X).unsafe_bitcast[Float32]()[]


def mouse_y(buf: Pointer[UInt8, _]) -> Float32:
    return buf.unsafe_offset(_OFF_MOTION_Y).unsafe_bitcast[Float32]()[]


def mouse_xrel(buf: Pointer[UInt8, _]) -> Float32:
    return buf.unsafe_offset(_OFF_MOTION_XREL).unsafe_bitcast[Float32]()[]


def mouse_yrel(buf: Pointer[UInt8, _]) -> Float32:
    return buf.unsafe_offset(_OFF_MOTION_YREL).unsafe_bitcast[Float32]()[]


def button_index(buf: Pointer[UInt8, _]) -> UInt8:
    return buf.unsafe_offset(_OFF_BUTTON_INDEX).unsafe_bitcast[UInt8]()[]


def button_clicks(buf: Pointer[UInt8, _]) -> UInt8:
    """Which click in a row it is: 1 for a single click, 2 for the second of a
    double click."""
    return buf.unsafe_offset(_OFF_BUTTON_CLICKS).unsafe_bitcast[UInt8]()[]


def button_x(buf: Pointer[UInt8, _]) -> Float32:
    return buf.unsafe_offset(_OFF_BUTTON_X).unsafe_bitcast[Float32]()[]


def button_y(buf: Pointer[UInt8, _]) -> Float32:
    return buf.unsafe_offset(_OFF_BUTTON_Y).unsafe_bitcast[Float32]()[]


def wheel_x(buf: Pointer[UInt8, _]) -> Float32:
    return buf.unsafe_offset(_OFF_WHEEL_X).unsafe_bitcast[Float32]()[]


def wheel_y(buf: Pointer[UInt8, _]) -> Float32:
    return buf.unsafe_offset(_OFF_WHEEL_Y).unsafe_bitcast[Float32]()[]


def gamepad_id(buf: Pointer[UInt8, _]) -> UInt32:
    return buf.unsafe_offset(_OFF_GAMEPAD_ID).unsafe_bitcast[UInt32]()[]


def gamepad_axis(buf: Pointer[UInt8, _]) -> UInt8:
    return buf.unsafe_offset(_OFF_GAMEPAD_AXIS).unsafe_bitcast[UInt8]()[]


def gamepad_axis_value(buf: Pointer[UInt8, _]) -> Int16:
    return buf.unsafe_offset(_OFF_GAMEPAD_AXIS_VALUE).unsafe_bitcast[Int16]()[]


def gamepad_button(buf: Pointer[UInt8, _]) -> UInt8:
    return buf.unsafe_offset(_OFF_GAMEPAD_BUTTON).unsafe_bitcast[UInt8]()[]
