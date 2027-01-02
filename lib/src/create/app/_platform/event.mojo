"""Public `Event` type: window/input events translated from raw SDL3 events."""

from std.memory import ArcPointer
from std.utils import Variant

from ._sdl import (
    SDL,
    SDL_EVENT_GAMEPAD_ADDED,
    SDL_EVENT_GAMEPAD_AXIS_MOTION,
    SDL_EVENT_GAMEPAD_BUTTON_DOWN,
    SDL_EVENT_GAMEPAD_BUTTON_UP,
    SDL_EVENT_GAMEPAD_REMOVED,
    SDL_JOYSTICK_AXIS_MAX,
    SDL_EVENT_KEY_DOWN,
    SDL_EVENT_KEY_UP,
    SDL_EVENT_TEXT_INPUT,
    SDL_EVENT_MOUSE_MOTION,
    SDL_EVENT_MOUSE_BUTTON_DOWN,
    SDL_EVENT_MOUSE_BUTTON_UP,
    SDL_EVENT_MOUSE_WHEEL,
    SDL_EVENT_WINDOW_EXPOSED,
    SDL_EVENT_WINDOW_FOCUS_LOST,
    event_timestamp,
    key_scancode,
    key_ctrl,
    key_keycode,
    key_repeat,
    key_shift,
    text_input_text,
    mouse_x,
    mouse_y,
    mouse_xrel,
    mouse_yrel,
    button_clicks,
    button_index,
    button_x,
    button_y,
    wheel_x,
    wheel_y,
    gamepad_id,
    gamepad_axis,
    gamepad_axis_value,
    gamepad_button,
)


@fieldwise_init
struct Quit(ImplicitlyCopyable, Movable):
    pass


@fieldwise_init
struct Resized(ImplicitlyCopyable, Movable):
    var width: Int
    var height: Int


@fieldwise_init
struct Exposed(ImplicitlyCopyable, Movable):
    """The window has to be drawn again without anything having changed:
    it was uncovered, or the system otherwise lost what it showed."""

    pass


struct FocusLost(ImplicitlyCopyable, Movable):
    """The window lost keyboard focus: another window was raised, or the
    user switched away. Keys and buttons released while it is away send no
    event to it, so whatever is held has to be let go here."""

    var timestamp: Int
    """When SDL saw it, in nanoseconds since SDL started: the window clock.
    0 where nothing stamped it."""

    def __init__(out self, *, timestamp: Int = 0):
        self.timestamp = timestamp


struct KeyDown(ImplicitlyCopyable, Movable):
    """A key went down, or auto-repeated. `scancode` is SDL's: the key's
    position, whatever the layout prints on it. `keycode` is what the layout
    prints there, for the shortcuts that follow the label (Ctrl+C copies on
    any layout); 0 where nothing says."""

    var scancode: Int
    var keycode: Int

    var ctrl: Bool
    """Whether Ctrl was held, though its own press may have come before the
    run that reads this."""
    var shift: Bool
    """Whether Shift was held, as `ctrl` says for Ctrl."""
    var repeat: Bool
    """Whether the key was down already and repeated."""

    var timestamp: Int
    """When SDL saw it, in nanoseconds since SDL started: the window clock.
    0 where nothing stamped it."""

    def __init__(
        out self,
        scancode: Int,
        keycode: Int = 0,
        *,
        ctrl: Bool = False,
        shift: Bool = False,
        repeat: Bool = False,
        timestamp: Int = 0,
    ):
        self.scancode = scancode
        self.keycode = keycode
        self.ctrl = ctrl
        self.shift = shift
        self.repeat = repeat
        self.timestamp = timestamp


struct KeyUp(ImplicitlyCopyable, Movable):
    var scancode: Int

    var timestamp: Int
    """When SDL saw it, in nanoseconds since SDL started: the window clock.
    0 where nothing stamped it."""

    def __init__(out self, scancode: Int, *, timestamp: Int = 0):
        self.scancode = scancode
        self.timestamp = timestamp


@fieldwise_init
struct ClipboardChanged(ImplicitlyCopyable, Movable):
    """The clipboard changed (copied to here or from another program),
    and now holds `text` (empty for none, or for something not text)."""

    var text: String


struct KeyboardLayoutChanged(ImplicitlyCopyable, Movable):
    """The user switched to another keyboard layout, which gives the keys
    `keycodes`, by scancode from 0."""

    var keycodes: ArcPointer[List[Int]]
    """Shared, so that an event copies as cheaply as the others do."""

    def __init__(out self, var keycodes: List[Int]):
        self.keycodes = ArcPointer(keycodes^)


struct TextInput(ImplicitlyCopyable, Movable):
    """Text the user typed, UTF-8: usually one character, but an IME can
    commit several at once. Arrives beside, not instead of, the `KeyDown`
    events of the keys that produced it."""

    var text: String

    var timestamp: Int
    """When SDL saw it, in nanoseconds since SDL started: the window clock.
    0 where nothing stamped it."""

    def __init__(out self, text: String, *, timestamp: Int = 0):
        self.text = text
        self.timestamp = timestamp


struct MouseMoved(ImplicitlyCopyable, Movable):
    """Pointer positions are SDL's logical window coordinates, fractional on
    a scaled display and kept so: rounding here would quantise the pointer to
    whole logical units, several pixels apart on a HiDPI screen.

    `x_motion`/`y_motion` are how far it moved, in the same units, y down.
    They keep counting at the window's edge and while the pointer is locked,
    where the position stops."""

    var x: Float64
    var y: Float64
    var x_motion: Float64
    var y_motion: Float64

    var timestamp: Int
    """When SDL saw it, in nanoseconds since SDL started: the window clock.
    0 where nothing stamped it."""

    def __init__(
        out self,
        x: Float64,
        y: Float64,
        x_motion: Float64 = 0.0,
        y_motion: Float64 = 0.0,
        *,
        timestamp: Int = 0,
    ):
        self.x = x
        self.y = y
        self.x_motion = x_motion
        self.y_motion = y_motion
        self.timestamp = timestamp


struct MouseButtonDown(ImplicitlyCopyable, Movable):
    var button: Int
    var x: Float64
    var y: Float64

    var clicks: Int
    """Which click in a row it is: 2 for the second of a double click."""

    var timestamp: Int
    """When SDL saw it, in nanoseconds since SDL started: the window clock.
    0 where nothing stamped it."""

    def __init__(
        out self,
        button: Int,
        x: Float64,
        y: Float64,
        *,
        clicks: Int = 1,
        timestamp: Int = 0,
    ):
        self.button = button
        self.clicks = clicks
        self.x = x
        self.y = y
        self.timestamp = timestamp


struct MouseButtonUp(ImplicitlyCopyable, Movable):
    var button: Int
    var x: Float64
    var y: Float64

    var clicks: Int
    """Which click in a row it is: 2 for the second of a double click."""

    var timestamp: Int
    """When SDL saw it, in nanoseconds since SDL started: the window clock.
    0 where nothing stamped it."""

    def __init__(
        out self,
        button: Int,
        x: Float64,
        y: Float64,
        *,
        clicks: Int = 1,
        timestamp: Int = 0,
    ):
        self.button = button
        self.clicks = clicks
        self.x = x
        self.y = y
        self.timestamp = timestamp


struct MouseWheel(ImplicitlyCopyable, Movable):
    """A scroll, in notches of a wheel: fractional from a trackpad or a
    smooth-scrolling mouse, which send many small ones."""

    var x: Float64
    var y: Float64

    var timestamp: Int
    """When SDL saw it, in nanoseconds since SDL started: the window clock.
    0 where nothing stamped it."""

    def __init__(out self, x: Float64, y: Float64, *, timestamp: Int = 0):
        self.x = x
        self.y = y
        self.timestamp = timestamp


struct GamepadAdded(ImplicitlyCopyable, Movable):
    """A gamepad was connected, or was already when the window opened. `id`
    names it in every later gamepad event until `GamepadRemoved`; `name` is
    the product name SDL knows it by, empty if none."""

    var id: Int
    var name: String

    var timestamp: Int
    """When SDL saw it, in nanoseconds since SDL started: the window clock.
    0 where nothing stamped it."""

    def __init__(out self, id: Int, name: String, *, timestamp: Int = 0):
        self.id = id
        self.name = name
        self.timestamp = timestamp


struct GamepadRemoved(ImplicitlyCopyable, Movable):
    var id: Int

    var timestamp: Int
    """When SDL saw it, in nanoseconds since SDL started: the window clock.
    0 where nothing stamped it."""

    def __init__(out self, id: Int, *, timestamp: Int = 0):
        self.id = id
        self.timestamp = timestamp


struct GamepadAxisMoved(ImplicitlyCopyable, Movable):
    """`axis` in SDL's numbering (left x, left y, right x, right y, left
    trigger, right trigger). `value` is -1..1 for a stick, positive right
    and *down* as SDL reports it, and 0..1 for a trigger."""

    var id: Int
    var axis: Int
    var value: Float64

    var timestamp: Int
    """When SDL saw it, in nanoseconds since SDL started: the window clock.
    0 where nothing stamped it."""

    def __init__(
        out self, id: Int, axis: Int, value: Float64, *, timestamp: Int = 0
    ):
        self.id = id
        self.axis = axis
        self.value = value
        self.timestamp = timestamp


struct GamepadButtonDown(ImplicitlyCopyable, Movable):
    var id: Int
    var button: Int

    var timestamp: Int
    """When SDL saw it, in nanoseconds since SDL started: the window clock.
    0 where nothing stamped it."""

    def __init__(out self, id: Int, button: Int, *, timestamp: Int = 0):
        self.id = id
        self.button = button
        self.timestamp = timestamp


struct GamepadButtonUp(ImplicitlyCopyable, Movable):
    var id: Int
    var button: Int

    var timestamp: Int
    """When SDL saw it, in nanoseconds since SDL started: the window clock.
    0 where nothing stamped it."""

    def __init__(out self, id: Int, button: Int, *, timestamp: Int = 0):
        self.id = id
        self.button = button
        self.timestamp = timestamp


comptime Event = Variant[
    Quit,
    Resized,
    Exposed,
    FocusLost,
    ClipboardChanged,
    KeyboardLayoutChanged,
    KeyDown,
    KeyUp,
    TextInput,
    MouseMoved,
    MouseButtonDown,
    MouseButtonUp,
    MouseWheel,
    GamepadAdded,
    GamepadRemoved,
    GamepadAxisMoved,
    GamepadButtonDown,
    GamepadButtonUp,
]
"""A window/input event. Check the concrete kind with `.isa[T]()`, then
read fields with `[T]`, for example `if e.isa[KeyDown](): print(e[KeyDown].scancode)`.
"""


def translate_event(kind: UInt32, ptr: Pointer[UInt8, _]) -> Optional[Event]:
    """Translates one already-polled raw SDL event buffer into an `Event`.

    Covers every event kind except `SDL_EVENT_QUIT` and
    `SDL_EVENT_WINDOW_RESIZED`, which callers handle themselves (they touch
    caller state (`_open`, pixel buffer/dimensions) that this free
    function has no access to), and gamepads being added or removed, which
    `translate_gamepad_device` handles because they need SDL. Returns `None`
    for any other event kind, which the caller skips.
    """
    var timestamp = Int(event_timestamp(ptr))
    if kind == SDL_EVENT_KEY_DOWN:
        return Event(
            KeyDown(
                Int(key_scancode(ptr)),
                Int(key_keycode(ptr)),
                ctrl=key_ctrl(ptr),
                shift=key_shift(ptr),
                repeat=key_repeat(ptr),
                timestamp=timestamp,
            )
        )
    elif kind == SDL_EVENT_KEY_UP:
        return Event(KeyUp(Int(key_scancode(ptr)), timestamp=timestamp))
    elif kind == SDL_EVENT_TEXT_INPUT:
        return Event(TextInput(text_input_text(ptr), timestamp=timestamp))
    elif kind == SDL_EVENT_WINDOW_EXPOSED:
        return Event(Exposed())
    elif kind == SDL_EVENT_WINDOW_FOCUS_LOST:
        return Event(FocusLost(timestamp=timestamp))
    elif kind == SDL_EVENT_MOUSE_MOTION:
        return Event(
            MouseMoved(
                Float64(mouse_x(ptr)),
                Float64(mouse_y(ptr)),
                Float64(mouse_xrel(ptr)),
                Float64(mouse_yrel(ptr)),
                timestamp=timestamp,
            )
        )
    elif kind == SDL_EVENT_MOUSE_BUTTON_DOWN:
        return Event(
            MouseButtonDown(
                Int(button_index(ptr)),
                Float64(button_x(ptr)),
                Float64(button_y(ptr)),
                clicks=Int(button_clicks(ptr)),
                timestamp=timestamp,
            )
        )
    elif kind == SDL_EVENT_MOUSE_BUTTON_UP:
        return Event(
            MouseButtonUp(
                Int(button_index(ptr)),
                Float64(button_x(ptr)),
                Float64(button_y(ptr)),
                clicks=Int(button_clicks(ptr)),
                timestamp=timestamp,
            )
        )
    elif kind == SDL_EVENT_MOUSE_WHEEL:
        return Event(
            MouseWheel(
                Float64(wheel_x(ptr)),
                Float64(wheel_y(ptr)),
                timestamp=timestamp,
            )
        )
    elif kind == SDL_EVENT_GAMEPAD_AXIS_MOTION:
        var value = Float64(gamepad_axis_value(ptr)) / Float64(
            SDL_JOYSTICK_AXIS_MAX
        )
        return Event(
            GamepadAxisMoved(
                Int(gamepad_id(ptr)),
                Int(gamepad_axis(ptr)),
                max(value, -1.0),
                timestamp=timestamp,
            )
        )
    elif kind == SDL_EVENT_GAMEPAD_BUTTON_DOWN:
        return Event(
            GamepadButtonDown(
                Int(gamepad_id(ptr)),
                Int(gamepad_button(ptr)),
                timestamp=timestamp,
            )
        )
    elif kind == SDL_EVENT_GAMEPAD_BUTTON_UP:
        return Event(
            GamepadButtonUp(
                Int(gamepad_id(ptr)),
                Int(gamepad_button(ptr)),
                timestamp=timestamp,
            )
        )
    else:
        return None


def translate_gamepad_device(
    sdl: SDL, kind: UInt32, ptr: Pointer[UInt8, _]
) raises -> Optional[Event]:
    """Opens a gamepad as SDL announces it and closes it on removal, as the
    events saying so.

    Kept out of `translate_event` because these two need SDL: a pad sends
    nothing until it is opened, and its name is read from the open pad. A
    pad that could not be opened is never announced, since it will send
    nothing; its removal still arrives and is ignored downstream. Shared by
    `CPUWindow` and `GPUWindow`, which try it before `translate_event`.
    """
    if kind == SDL_EVENT_GAMEPAD_ADDED:
        var id = gamepad_id(ptr)
        if not sdl.open_gamepad(id):
            return None
        return Event(
            GamepadAdded(
                Int(id),
                sdl.gamepad_name(id),
                timestamp=Int(event_timestamp(ptr)),
            )
        )
    elif kind == SDL_EVENT_GAMEPAD_REMOVED:
        var id = gamepad_id(ptr)
        sdl.close_gamepad(id)
        return Event(
            GamepadRemoved(Int(id), timestamp=Int(event_timestamp(ptr)))
        )
    return None
