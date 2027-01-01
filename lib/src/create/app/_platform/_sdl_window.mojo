"""`_SDLWindow`: what `CPUWindow` and `GPUWindow` share: the native window, its
event pump, the clock, and the gamepads. Each owns one and adds only what it
shows: a pixel buffer, or a graphics device's frames."""

from ._sdl import (
    SDL,
    SDL_EVENT_SIZE,
    SDL_SYSTEM_CURSOR_COUNT,
    SDL_SYSTEM_CURSOR_CROSSHAIR,
    SDL_SYSTEM_CURSOR_DEFAULT,
    SDL_SYSTEM_CURSOR_EW_RESIZE,
    SDL_SYSTEM_CURSOR_MOVE,
    SDL_SYSTEM_CURSOR_NESW_RESIZE,
    SDL_SYSTEM_CURSOR_NOT_ALLOWED,
    SDL_SYSTEM_CURSOR_NS_RESIZE,
    SDL_SYSTEM_CURSOR_NWSE_RESIZE,
    SDL_SYSTEM_CURSOR_POINTER,
    SDL_SYSTEM_CURSOR_PROGRESS,
    SDL_SYSTEM_CURSOR_TEXT,
    SDL_SYSTEM_CURSOR_WAIT,
    SDL_EVENT_QUIT,
    SDL_EVENT_WINDOW_DISPLAY_SCALE_CHANGED,
    SDL_EVENT_WINDOW_RESIZED,
    SDL_EVENT_CLIPBOARD_UPDATE,
    event_type,
    window_data1,
    window_data2,
)
from .event import (
    ClipboardChanged,
    Event,
    GamepadAdded,
    MouseMoved,
    Quit,
    Resized,
    translate_event,
    translate_gamepad_device,
)


comptime _SETTLE_TIMEOUT_NS: UInt64 = 250_000_000
"""How long `settle` waits for a fullscreen window to cover the display,
after which the loop goes on with the size the window has."""

comptime _TITLE_BAR_TIMEOUT_NS: UInt64 = 1_000_000_000
"""How long `set_mode` waits for a title bar to appear or go before it goes on
without."""

comptime _HIDDEN_TIMEOUT_NS: UInt64 = 5_000_000_000
"""How long it waits instead while the window manager has the window hidden,
which it does to add a title bar. GNOME can take two seconds over a program's
first."""

# The system cursors `set_system_cursor` takes, named here so that no SDL
# name leaves the package. The resize ones are named by the line they run
# along, read left to right with y up: rising is `/`, falling `\`.
comptime SYSTEM_CURSOR_ARROW = SDL_SYSTEM_CURSOR_DEFAULT
comptime SYSTEM_CURSOR_CROSSHAIR = SDL_SYSTEM_CURSOR_CROSSHAIR
comptime SYSTEM_CURSOR_HAND = SDL_SYSTEM_CURSOR_POINTER
comptime SYSTEM_CURSOR_TEXT = SDL_SYSTEM_CURSOR_TEXT
comptime SYSTEM_CURSOR_WAIT = SDL_SYSTEM_CURSOR_WAIT
comptime SYSTEM_CURSOR_PROGRESS = SDL_SYSTEM_CURSOR_PROGRESS
comptime SYSTEM_CURSOR_MOVE = SDL_SYSTEM_CURSOR_MOVE
comptime SYSTEM_CURSOR_NOT_ALLOWED = SDL_SYSTEM_CURSOR_NOT_ALLOWED
comptime SYSTEM_CURSOR_RESIZE_HORIZONTAL = SDL_SYSTEM_CURSOR_EW_RESIZE
comptime SYSTEM_CURSOR_RESIZE_VERTICAL = SDL_SYSTEM_CURSOR_NS_RESIZE
comptime SYSTEM_CURSOR_RESIZE_DIAGONAL_RISING = SDL_SYSTEM_CURSOR_NESW_RESIZE
comptime SYSTEM_CURSOR_RESIZE_DIAGONAL_FALLING = SDL_SYSTEM_CURSOR_NWSE_RESIZE


trait NativeWindow:
    """What a run loop needs of a window, whatever it presents through."""

    def is_open(self) -> Bool:
        ...

    def close(mut self):
        ...

    def ticks(self) raises -> Int:
        """Nanoseconds since SDL library init."""
        ...

    def rumble_gamepad(
        self,
        id: Int,
        low_frequency: Float64,
        high_frequency: Float64,
        seconds: Float64,
    ) raises:
        """Runs gamepad `id`'s motors (strengths 0..1) for `seconds`; see
        `SDL.rumble_gamepad`."""
        ...

    def events(mut self) raises -> List[Event]:
        """Drains all pending SDL events for this frame as translated
        `Event`s. A quit event also flips the window to closed."""
        ...

    def wait_events(mut self, timeout_ms: Int) raises -> Bool:
        """Block until an event arrives or `timeout_ms` milliseconds pass,
        forever for `-1`; return whether one arrived. Takes no event:
        `events()` drains them after."""
        ...

    def refresh_rate(self) raises -> Int:
        """How many times a second the window's display shows a new image,
        rounded; 60 if the system can't tell."""
        ...

    def is_focused(self) -> Bool:
        """Whether the keyboard types into the window."""
        ...

    def is_minimized(self) -> Bool:
        """Whether the window is minimised, where the system tells."""
        ...

    def logical_size(self) raises -> Tuple[Float64, Float64]:
        """The window's size in logical pixels."""
        ...

    def is_size_fixed(self) -> Bool:
        """Whether the window is fullscreen or maximized, whoever asked for
        it, where `set_size` does nothing."""
        ...

    def set_size(mut self, width: Int, height: Int) raises:
        """Ask for a size in logical pixels. A window manager may refuse, and
        the size follows later, as `set_mode`'s does."""
        ...

    def set_title(mut self, title: String) raises:
        ...

    def set_resizable(mut self, enabled: Bool) raises:
        """Whether the user can drag the window's edges to resize it."""
        ...

    def set_system_cursor(mut self, id: Int) raises:
        """Show the `SYSTEM_CURSOR_*` `id` over the window. A request:
        a video driver without cursors leaves the cursor as it is."""
        ...

    def show_cursor(mut self, visible: Bool) raises:
        """Show or hide the mouse cursor over the window; a request, like
        `set_system_cursor`."""
        ...

    def clipboard(self) raises -> String:
        """The clipboard's text, empty for none."""
        ...

    def set_clipboard(mut self, text: String) raises:
        """Put `text` on the clipboard; a request, like `set_system_cursor`."""
        ...

    def set_text_input(mut self, enabled: Bool) raises:
        """Deliver typed text (and with it the IME, or an on-screen keyboard
        on a handheld), or stop. On as the window opens."""
        ...

    def lock_mouse(mut self, enabled: Bool) raises:
        """Hide the pointer and hold it in the window, reporting motion only,
        or let it go; a request, like `set_system_cursor`."""
        ...

    def start_over(mut self) raises:
        """Forget what the window holds of the run that used it: the events
        waiting, the pixels, and the gamepads' rumble. The next `events()`
        announces the gamepads already connected and the pointer over the
        window, as a new window's does."""
        ...

    def settle(mut self) raises:
        """Wait until the window manager has given the window the size its
        mode asks for, so the next frame is drawn at that size."""
        ...

    def set_mode(
        mut self, fullscreen: Bool, borderless: Bool, maximized: Bool
    ) raises:
        """Switch how the window presents itself: at most one flag set,
        none for an ordinary decorated window. The size follows
        asynchronously: `settle` waits for it, and as a window manager can
        still settle it a frame late, read it each frame rather
        than caching what this leaves behind."""
        ...


struct _SDLWindow(Movable):
    var sdl: SDL
    var handle: Int
    var open: Bool
    var width: Int
    """SDL's size: what resize events report, not the backing pixels."""
    var height: Int
    var content_scale: Float64
    """SDL's window coordinates to one logical pixel: the system's display
    scale where SDL sizes windows in pixels (X11), and 1 where it sizes them
    in logical pixels (Wayland, macOS)."""
    var windowed_scale: Float64
    """The `content_scale` the window's windowed size was set at. It differs
    from `content_scale` only after the scale changed in fullscreen or
    maximized, until the window leaves that mode."""
    var lacks_title_bars: Bool
    """Whether the last wait for a title bar ran out, as it does under a window
    manager that adds none, and none has been seen since."""
    var cursors: List[Int]
    """Each system cursor's handle by `SYSTEM_CURSOR_*` id, created on
    first use and kept: SDL holds no reference to the one it shows. 0 where
    not yet created, or where the driver had none."""
    var announced: List[Event]
    """Events of the window's own for the next `events()` to begin with."""

    def __init__(
        out self,
        title: String,
        width: Int,
        height: Int,
        resizable: Bool,
        fullscreen: Bool,
        borderless: Bool,
        maximized: Bool,
        offscreen: Bool = False,
    ) raises:
        """`offscreen` as for `SDL.init_subsystems`; its window is created
        hidden, which the offscreen driver never shows anyway and which is what
        keeps it off the screen on macOS."""
        self.sdl = SDL()
        self.lacks_title_bars = False
        self.announced = []
        self.cursors = List[Int](length=SDL_SYSTEM_CURSOR_COUNT, fill=0)
        self.sdl.init_subsystems(offscreen)
        self.content_scale = 1.0
        var window_width = width
        var window_height = height
        try:
            # Where SDL sizes windows in pixels (X11), the requested
            # size is scaled by the display's content scale so it covers as
            # much of the screen as on Wayland and macOS, where SDL sizes in
            # logical units and the content scale is 1. Taken from the primary
            # display, since the window has none before it exists, and X11 has
            # one scale for every display.
            if not offscreen:
                self.content_scale = self.sdl.primary_display_content_scale()
                window_width = Int(round(Float64(width) * self.content_scale))
                window_height = Int(round(Float64(height) * self.content_scale))
            self.handle = self.sdl.create_window(
                title,
                Int32(window_width),
                Int32(window_height),
                resizable,
                fullscreen=fullscreen,
                borderless=borderless,
                maximized=maximized,
                hidden=offscreen,
            )
        except e:
            self.sdl.quit_subsystems()
            raise e
        self.windowed_scale = self.content_scale
        try:
            # Fullscreen and maximized make SDL ignore the requested size, so
            # the real one has to be queried before anything is sized from it.
            self.width = window_width
            self.height = window_height
            if fullscreen or maximized:
                self.width, self.height = self.sdl.get_window_size(self.handle)
        except e:
            self.sdl.destroy_window(self.handle)
            self.sdl.quit_subsystems()
            raise e
        self.open = True

    def __deinit__(deinit self):
        for cursor in self.cursors:
            if cursor != 0:
                self.sdl.destroy_cursor(cursor)
        try:
            self.sdl.destroy_window(self.handle)
            self.sdl.quit_subsystems()
        except:
            pass

    def logical_size(self) raises -> Tuple[Float64, Float64]:
        """The window's size in logical pixels, the same on every platform:
        SDL's size over `content_scale`. Not rounded, so that both axes have
        the same number of pixels to a logical one."""
        var size = self.sdl.get_window_size(self.handle)
        return (
            Float64(size[0]) / self.content_scale,
            Float64(size[1]) / self.content_scale,
        )

    def is_focused(self) -> Bool:
        return self.sdl.is_window_focused(self.handle)

    def is_minimized(self) -> Bool:
        return self.sdl.is_window_minimized(self.handle)

    def is_size_fixed(self) -> Bool:
        return self.sdl.is_window_size_fixed(self.handle)

    def set_size(mut self, width: Int, height: Int) raises:
        # The size is for the scale as it is, so none is left to bring it to.
        self.windowed_scale = self.content_scale
        _ = self.sdl.set_window_size(
            self.handle,
            max(Int(round(Float64(width) * self.content_scale)), 1),
            max(Int(round(Float64(height) * self.content_scale)), 1),
        )

    def set_content_scale(mut self, scale: Float64) raises:
        """Follow the system's display scale to `scale`, asking for the size
        that keeps the window's logical size. A fullscreen or maximized
        window keeps its size in pixels, so its logical size changes until it
        leaves that mode."""
        if scale == self.content_scale:
            return
        self.content_scale = scale
        self._rescale_windowed_size()

    def _rescale_windowed_size(mut self) raises:
        """Bring the window's size from `windowed_scale` to `content_scale`.
        A fullscreen or maximized window can't be resized, so its windowed
        size waits until the window is back at it."""
        if self.windowed_scale == self.content_scale:
            return
        if self.sdl.is_window_size_fixed(self.handle):
            return
        var size = self.sdl.get_window_size(self.handle)
        var ratio = self.content_scale / self.windowed_scale
        self.windowed_scale = self.content_scale
        _ = self.sdl.set_window_size(
            self.handle,
            max(Int(round(Float64(size[0]) * ratio)), 1),
            max(Int(round(Float64(size[1]) * ratio)), 1),
        )
        # X11 applies the size later: without the wait, a frame would be drawn
        # at the new scale in a window of the old size.
        _ = self.sdl.sync_window(self.handle)

    def settle(mut self) raises:
        """Wait until the window has the size its mode gives it, so the
        next frame is drawn at that size rather than the one it had before.

        `SDL_SyncWindow` waits for the window manager to apply the mode,
        which is enough on Wayland. On X11 a window manager can report a
        window fullscreen before it has the display's size (GNOME first
        leaves room for its top bar), so there fullscreen also waits, for at
        most `_SETTLE_TIMEOUT_NS`, until the window covers the display. Only
        there: elsewhere a fullscreen window can rightly stay smaller than
        the display (below a MacBook's notch), and the wait would run out
        its timeout on every switch."""
        var start = self.sdl.get_ticks_ns()
        _ = self.sdl.sync_window(self.handle)
        if not self.sdl.is_window_fullscreen(self.handle):
            return
        if self.sdl.video_driver() != "x11":
            return
        var display = self.sdl.display_size(self.handle)
        while (
            display[0] > 0
            and self.sdl.get_window_size(self.handle) != display
            and self.sdl.get_ticks_ns() - start < _SETTLE_TIMEOUT_NS
        ):
            self.sdl.delay_ms(1)
            self.sdl.pump_events()

    def start_over(mut self) raises:
        # Drained rather than flushed, so a resize or a closed window among
        # them still counts.
        _ = self.events()
        for id in self.sdl.open_gamepads():
            self.sdl.rumble_gamepad(id, 0, 0, 0)
            self.announced.append(
                Event(GamepadAdded(Int(id), self.sdl.gamepad_name(id)))
            )
        # SDL reports a pointer at rest only as it enters the window.
        var pointer = self.sdl.mouse_position(self.handle)
        if pointer:
            self.announced.append(
                Event(MouseMoved(pointer.value()[0], pointer.value()[1]))
            )

    def set_title(mut self, title: String) raises:
        self.sdl.set_window_title(self.handle, title)

    def set_resizable(mut self, enabled: Bool) raises:
        _ = self.sdl.set_window_resizable(self.handle, enabled)

    def set_system_cursor(mut self, id: Int) raises:
        """SDL's cursor is the process's, not this window's: with one window
        a run, the same thing."""
        if self.cursors[id] == 0:
            self.cursors[id] = self.sdl.create_system_cursor(id)
        if self.cursors[id] != 0:
            _ = self.sdl.set_cursor(self.cursors[id])

    def show_cursor(mut self, visible: Bool) raises:
        if visible:
            _ = self.sdl.show_cursor()
        else:
            _ = self.sdl.hide_cursor()

    def lock_mouse(mut self, enabled: Bool) raises:
        _ = self.sdl.set_window_relative_mouse_mode(self.handle, enabled)

    def clipboard(self) raises -> String:
        return self.sdl.clipboard_text()

    def set_clipboard(mut self, text: String) raises:
        _ = self.sdl.set_clipboard_text(text)

    def set_text_input(mut self, enabled: Bool) raises:
        if enabled:
            self.sdl.start_text_input(self.handle)
        else:
            _ = self.sdl.stop_text_input(self.handle)

    def set_mode(
        mut self, fullscreen: Bool, borderless: Bool, maximized: Bool
    ) raises:
        """Leave whatever mode the window is in, then enter the one asked
        for, so any mode can follow any other.

        The title bar is only ever switched to what the new mode wants: shown
        for a moment on the way to borderless, its height could stay in the
        window's size. Fullscreen hides it anyway, so it is left as it is.

        Restoring and maximizing are requests a window manager may ignore,
        so a refusal leaves the window as it is rather than raising; the
        loop reads the size it ends up with each frame either way."""
        self.sdl.set_window_fullscreen(self.handle, False)
        _ = self.sdl.restore_window(self.handle)
        if fullscreen:
            self.sdl.set_window_fullscreen(self.handle, True)
            return
        # SDL refuses to maximize a window that can't be resized, so there is
        # nothing to wait for.
        var maximizes = maximized and self.sdl.is_window_resizable(self.handle)
        if maximizes and self.sdl.is_window_borderless(self.handle):
            # The last title bar can still be on its way out. Its height would
            # be taken for the new one's.
            self._wait_for_title_bar()
        _ = self.sdl.set_window_bordered(self.handle, not borderless)
        if maximizes:
            self._wait_for_title_bar()
        if maximized:
            _ = self.sdl.maximize_window(self.handle)

    def _wait_for_title_bar(mut self) raises:
        """Wait on X11 until the window's title bar has appeared or gone, as
        `set_window_bordered` last asked, for at most `_TITLE_BAR_TIMEOUT_NS`,
        or `_HIDDEN_TIMEOUT_NS` while the window manager has it hidden.

        Mutter adds a title bar some time after it is asked to: it hides the
        window, puts it in a frame that holds the title bar, and shows it
        again. Asked to maximize a hidden window, SDL sends no request, so the
        window isn't maximized. Maximized before it is hidden, the window
        keeps a size to come back to that is short by the title bar's height.
        So a title bar has appeared once the window is in a frame and visible.
        Its height alone doesn't tell, as Mutter can report it before then.

        A window manager may give windows no title bar. The first wait for one
        then runs out its timeout, and later ones are skipped until a title
        bar is seen."""
        if self.sdl.video_driver() != "x11":
            return
        var wanted = not self.sdl.is_window_borderless(self.handle)
        var window = self.sdl.x11_window(self.handle)
        var start = self.sdl.get_ticks_ns()
        self.sdl.pump_events()
        while True:
            var visible = window.is_visible()
            var has_title_bar = self.sdl.title_bar_height(self.handle) > 0
            if wanted:
                has_title_bar = has_title_bar and window.is_framed()
            if visible and has_title_bar:
                self.lacks_title_bars = False
            if visible and has_title_bar == wanted:
                break
            if visible and wanted and self.lacks_title_bars:
                return
            var timeout = (
                _TITLE_BAR_TIMEOUT_NS if visible else _HIDDEN_TIMEOUT_NS
            )
            if self.sdl.get_ticks_ns() - start >= timeout:
                self.lacks_title_bars = wanted and visible
                return
            self.sdl.delay_ms(1)
            self.sdl.pump_events()
        _ = self.sdl.sync_window(self.handle)

    def rumble_gamepad(
        self,
        id: Int,
        low_frequency: Float64,
        high_frequency: Float64,
        seconds: Float64,
    ) raises:
        self.sdl.rumble_gamepad(
            UInt32(id), low_frequency, high_frequency, seconds
        )

    def wait_events(mut self, timeout_ms: Int) raises -> Bool:
        """Block until an event arrives or `timeout_ms` milliseconds pass,
        forever for `-1`; return whether one arrived, left for `events()`."""
        return self.sdl.wait_event_timeout(timeout_ms)

    def refresh_rate(self) raises -> Int:
        """The display's refresh rate, rounded; 60 if SDL can't tell."""
        var rate = Int(round(self.sdl.window_refresh_rate(self.handle)))
        return rate if rate > 0 else 60

    def events(mut self) raises -> List[Event]:
        """Drains this frame's events; quit closes, resize updates
        `width`/`height`. The owner reacts to the new size afterwards."""
        var events = self.announced^
        self.announced = []
        var buf = Array[UInt8, SDL_EVENT_SIZE](fill=0)
        var ptr = buf.unsafe_ptr()
        while self.sdl.poll_event(ptr):
            var kind = event_type(ptr)
            if kind == SDL_EVENT_QUIT:
                self.open = False
                events.append(Event(Quit()))
            elif kind == SDL_EVENT_WINDOW_RESIZED:
                self.width = Int(window_data1(ptr))
                self.height = Int(window_data2(ptr))
                events.append(Event(Resized(self.width, self.height)))
                # Leaving fullscreen or maximized, whether the program or the
                # user asked, reports the windowed size here.
                self._rescale_windowed_size()
            elif kind == SDL_EVENT_WINDOW_DISPLAY_SCALE_CHANGED:
                # Sent on Wayland and macOS too, where the content scale
                # stays 1 and SDL keeps the window's logical size itself.
                self.set_content_scale(self.sdl.primary_display_content_scale())
            elif kind == SDL_EVENT_CLIPBOARD_UPDATE:
                # Read as it changes rather than when asked, so the program
                # reads it from its `App` with no window in reach.
                events.append(
                    Event(ClipboardChanged(self.sdl.clipboard_text()))
                )
            else:
                var translated = translate_gamepad_device(self.sdl, kind, ptr)
                if not translated:
                    translated = translate_event(kind, ptr)
                if translated:
                    events.append(translated.value())
        return events^
