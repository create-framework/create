"""The one translation from SDL events to the devices in `app.input`.

Both run loops pump events and both have to fold them into the same place,
so the arms live here rather than once per loop: a key handled in
one and not the other would be a silent divergence between the CPU and GPU
paths.

The window itself is deliberately absent: the arms only ever need to say
*whether* the window should close, never to close it, so this is shared by
`CPUWindow` and `GPUWindow` without being generic over either.
"""

from create.app._platform.event import (
    ClipboardChanged,
    Event,
    Exposed,
    FocusLost,
    GamepadAdded,
    GamepadAxisMoved,
    GamepadButtonDown,
    GamepadButtonUp,
    GamepadRemoved,
    KeyDown,
    KeyUp,
    MouseButtonDown,
    MouseButtonUp,
    MouseMoved,
    MouseWheel,
    Quit,
    Resized,
    TextInput,
)

from create.math.point import Point
from create.math.vector import Vector

from create.app.app import App
from create.input.gamepad import Gamepad
from create.input.key import Key
from create.input.mouse import Mouse
from create.drawing._viewport import Viewport
from ._reload import _reload


def apply_events(
    events: List[Event],
    view: Viewport,
    mut app: App,
    pointer_scale: Float64 = 1.0,
) -> Bool:
    """Fold a frame's events into `app`'s keyboard, mouse, and gamepads;
    True means quit.

    Takes the viewport and the app rather than a `Canvas` because this
    runs *before* the canvas is built: pointer positions have to be mapped with
    this frame's mapping, which the loop has just re-derived.

    `pointer_scale` converts a pointer position from SDL's window coordinates
    into the frame's pixels the viewport was built from: the frame's width
    over SDL's width for the window. It isn't the pixel density where SDL
    sizes windows in pixels (X11), and is 1 when the two agree.
    """
    app._new_input_frame()
    var quit = False
    var restart = False
    for event in events:
        if event.isa[Quit]():
            quit = True
        elif event.isa[Exposed]():
            app.window._exposed = True
        elif event.isa[KeyDown]():
            ref down = event[KeyDown]
            if _reload()[].is_on() and _is_restart_key(down):
                # Held down, it repeats, which the program doesn't see either.
                restart = restart or not down.repeat
                continue
            app.input._key_down(
                _key(down.scancode),
                down.keycode,
                app.time._seconds_at(down.timestamp),
            )
        elif event.isa[KeyUp]():
            ref up = event[KeyUp]
            app.input._key_up(
                _key(up.scancode), app.time._seconds_at(up.timestamp)
            )
        elif event.isa[TextInput]():
            ref typed = event[TextInput]
            app.input._type_text(
                typed.text, app.time._seconds_at(typed.timestamp)
            )
        elif event.isa[MouseMoved]():
            var e = event[MouseMoved]
            # Pointer positions reach the program in screen space, the same
            # camera-independent space `canvas.left`/`right`/`bottom`/`top` use.
            var position = _to_screen(view, e.x, e.y, pointer_scale)
            # The motion mapped as the position is (scaled, y flipped), by
            # mapping where the pointer came from.
            var origin = _to_screen(
                view, e.x - e.x_motion, e.y - e.y_motion, pointer_scale
            )
            app.input._mouse_move(
                position,
                position - origin,
                app.time._seconds_at(e.timestamp),
            )
        elif event.isa[MouseButtonDown]():
            var e = event[MouseButtonDown]
            app.input._mouse_button_down(
                Mouse(e.button),
                _to_screen(view, e.x, e.y, pointer_scale),
                app.time._seconds_at(e.timestamp),
            )
        elif event.isa[MouseButtonUp]():
            var e = event[MouseButtonUp]
            app.input._mouse_button_up(
                Mouse(e.button),
                _to_screen(view, e.x, e.y, pointer_scale),
                app.time._seconds_at(e.timestamp),
            )
        elif event.isa[MouseWheel]():
            var e = event[MouseWheel]
            app.input._mouse_scroll(
                Vector(e.x, e.y), app.time._seconds_at(e.timestamp)
            )
        elif event.isa[GamepadAdded]():
            ref added = event[GamepadAdded]
            app.input._gamepads._connect(added.id, added.name)
        elif event.isa[GamepadRemoved]():
            ref removed = event[GamepadRemoved]
            app.input._gamepads._disconnect(
                removed.id, app.time._seconds_at(removed.timestamp)
            )
        elif event.isa[GamepadAxisMoved]():
            var e = event[GamepadAxisMoved]
            app.input._gamepads._axis_moved(
                e.id, e.axis, e.value, app.time._seconds_at(e.timestamp)
            )
        elif event.isa[GamepadButtonDown]():
            var e = event[GamepadButtonDown]
            if not _is_named_button(e.button):
                continue
            app.input._gamepads._button_down(
                e.id,
                Gamepad(e.button),
                app.time._seconds_at(e.timestamp),
            )
        elif event.isa[GamepadButtonUp]():
            var e = event[GamepadButtonUp]
            if not _is_named_button(e.button):
                continue
            app.input._gamepads._button_up(
                e.id,
                Gamepad(e.button),
                app.time._seconds_at(e.timestamp),
            )
        elif event.isa[ClipboardChanged]():
            app.input._clipboard = event[ClipboardChanged].text
        elif event.isa[FocusLost]():
            app.input._release_held(
                app.time._seconds_at(event[FocusLost].timestamp)
            )
        elif event.isa[Resized]():
            pass  # The viewport is re-derived every frame regardless.
    if restart and not quit:
        _reload()[].start_again()
    return quit


def _key(scancode: Int) -> Key:
    """The key SDL calls `scancode`, or `Key.NONE` for a number outside its
    scancodes: what a device sends must never stop the program."""
    return Key(scancode) if 0 <= scancode <= 511 else Key.NONE


def _is_named_button(button: Int) -> Bool:
    """Whether `button` is a gamepad button SDL has a name for. A newer SDL
    could send more, whose numbers `Gamepad` uses for the triggers, so their
    events are left out."""
    return 0 <= button <= Gamepad.MISC_6.value()


def _is_restart_key(down: KeyDown) -> Bool:
    """Whether `down` is Ctrl+Shift+R, which starts a program again under
    `create watch`: the key labelled R, or the one where a US layout has it if
    the press came with no label. The modifiers are the event's own, since a
    program just started again hasn't seen them go down."""
    if not (down.ctrl and down.shift):
        return False
    return _key(down.scancode)._labelled(down.keycode) == Key.R


def _to_screen(
    view: Viewport, x: Float64, y: Float64, pointer_scale: Float64
) -> Point:
    """A pointer position from SDL's window coordinates into screen space."""
    return view.pixel_to_screen(Point(x * pointer_scale, y * pointer_scale))
