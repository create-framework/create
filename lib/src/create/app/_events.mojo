"""The one translation from SDL events to the devices in `context.input`.

Both run loops pump events and both have to fold them into the same place,
so the arms live here rather than once per loop: a key handled in
one and not the other would be a silent divergence between the CPU and GPU
paths.

The window itself is deliberately absent: the arms only ever need to say
*whether* the window should close, never to close it, so this is shared by
`Window` and `GLWindow` without being generic over either.
"""

from create.app._window.event import (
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

from create.app.context import Context
from create.input.gamepad_button import GamepadButton
from create.input.key import Key
from create.input.mouse_button import MouseButton
from create.drawing._viewport import Viewport


def apply_events(
    events: List[Event],
    view: Viewport,
    mut context: Context,
    px_per_point: Float64 = 1.0,
) -> Bool:
    """Fold a frame's events into `context`'s keyboard, mouse and gamepads;
    True means quit.

    Takes the viewport and the context rather than a `Canvas` because this
    runs *before* the canvas is built: pointer positions have to be mapped with
    this frame's mapping, which the loop has just re-derived.

    `px_per_point` converts a pointer position from SDL's logical window
    coordinates into the frame's pixels the viewport was built from: the
    frame's width over the window's logical width. It is the display's
    density at the default `pixel_density`, and 1 when the two agree.
    """
    context._new_input_frame()
    var quit = False
    for event in events:
        if event.isa[Quit]():
            quit = True
        elif event.isa[Exposed]():
            context._exposed = True
        elif event.isa[KeyDown]():
            ref down = event[KeyDown]
            context.input.keyboard._key_down(
                Key(down.scancode),
                down.keycode,
                context.time._seconds_at(down.timestamp),
            )
        elif event.isa[KeyUp]():
            ref up = event[KeyUp]
            context.input.keyboard._key_up(
                Key(up.scancode), context.time._seconds_at(up.timestamp)
            )
        elif event.isa[TextInput]():
            ref typed = event[TextInput]
            context.input.keyboard._type_text(
                typed.text, context.time._seconds_at(typed.timestamp)
            )
        elif event.isa[MouseMoved]():
            var e = event[MouseMoved]
            # Pointer positions reach the program in screen space, the same
            # camera-independent space `canvas.left`/`right`/`bottom`/`top` use.
            var position = _to_screen(view, e.x, e.y, px_per_point)
            # The motion mapped as the position is (scaled, y flipped), by
            # mapping where the pointer came from.
            var origin = _to_screen(
                view, e.x - e.x_motion, e.y - e.y_motion, px_per_point
            )
            context.input.mouse._move(
                position,
                position - origin,
                context.time._seconds_at(e.timestamp),
            )
        elif event.isa[MouseButtonDown]():
            var e = event[MouseButtonDown]
            context.input.mouse._button_down(
                MouseButton(e.button),
                _to_screen(view, e.x, e.y, px_per_point),
                context.time._seconds_at(e.timestamp),
            )
        elif event.isa[MouseButtonUp]():
            var e = event[MouseButtonUp]
            context.input.mouse._button_up(
                MouseButton(e.button),
                _to_screen(view, e.x, e.y, px_per_point),
                context.time._seconds_at(e.timestamp),
            )
        elif event.isa[MouseWheel]():
            var e = event[MouseWheel]
            context.input.mouse._scroll(
                Vector(e.x, e.y), context.time._seconds_at(e.timestamp)
            )
        elif event.isa[GamepadAdded]():
            ref added = event[GamepadAdded]
            context.input._gamepads._connect(added.id, added.name)
        elif event.isa[GamepadRemoved]():
            ref removed = event[GamepadRemoved]
            context.input._gamepads._disconnect(
                removed.id, context.time._seconds_at(removed.timestamp)
            )
        elif event.isa[GamepadAxisMoved]():
            var e = event[GamepadAxisMoved]
            context.input._gamepads._axis_moved(
                e.id, e.axis, e.value, context.time._seconds_at(e.timestamp)
            )
        elif event.isa[GamepadButtonDown]():
            var e = event[GamepadButtonDown]
            context.input._gamepads._button_down(
                e.id,
                GamepadButton(e.button),
                context.time._seconds_at(e.timestamp),
            )
        elif event.isa[GamepadButtonUp]():
            var e = event[GamepadButtonUp]
            context.input._gamepads._button_up(
                e.id,
                GamepadButton(e.button),
                context.time._seconds_at(e.timestamp),
            )
        elif event.isa[ClipboardChanged]():
            context.input._clipboard = event[ClipboardChanged].text
        elif event.isa[FocusLost]():
            context.input._release_held(
                context.time._seconds_at(event[FocusLost].timestamp)
            )
        elif event.isa[Resized]():
            pass  # The viewport is re-derived every frame regardless.
    return quit


def _to_screen(
    view: Viewport, x: Float64, y: Float64, px_per_point: Float64
) -> Point:
    """A pointer position from SDL's window coordinates into screen space."""
    return view.pixel_to_screen(Point(x * px_per_point, y * px_per_point))
