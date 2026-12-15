from create.math.number import Number
from create.math.point import Point
from create.math.vector import Vector

from .mouse_button import MouseButton
from .mouse_event_kind import MouseEventKind


struct MouseEvent(Copyable, ImplicitlyCopyable, Movable, Writable):
    """One thing the mouse did this frame: the pointer moving, a button
    going down or coming up, or the wheel turning.
    `context.input.mouse_events()` lists them in the order they came.

    The mouse's readings say where the frame ended, and the events keep
    what they lose: every point the pointer passed through, and where each
    of two clicks in one frame happened.

    ```mojo
    # In `update`, with `drawing` and `last` fields: draw the pointer's
    # whole path while the left button is held.
    for event in context.input.mouse_events():
        if event.is_press():
            self.drawing = True
        elif event.is_release():
            self.drawing = False
        elif event.kind == MouseEventKind.MOVE and self.drawing:
            canvas.line(self.last, event.position)
        self.last = event.position
    ```

    A field the kind doesn't use holds its empty value: `button` is
    `MouseButton.NONE` but for `PRESS` and `RELEASE`, `movement` is zero but
    for `MOVE`, and `wheel` is zero but for `WHEEL`.
    """

    var kind: MouseEventKind
    """What happened: `PRESS`, `RELEASE`, `MOVE` or `WHEEL`."""
    var position: Point
    """Where the pointer was, in screen space, as `context.input.mouse_position`
    is."""
    var button: MouseButton
    """The button that went down or came up, for `PRESS` and `RELEASE`."""
    var movement: Vector
    """How far the pointer moved, in screen units, y up, for `MOVE`. It
    keeps counting where `position` stops, as `context.input.mouse_movement`
    does."""
    var wheel: Vector
    """How far the wheel turned, for `WHEEL`: in notches, y up, fractional
    from a trackpad."""
    var time: Float64
    """When it happened, in seconds on the `context.time.real_elapsed`
    clock: the moment the system saw it, not the moment the frame read it,
    so it is never later than the frame's `real_elapsed`. It is unaffected
    by the time scale or pause. One that came while `create` was running
    comes before the clock started, and is negative."""

    def __init__(
        out self,
        kind: MouseEventKind,
        position: Point,
        *,
        button: MouseButton = MouseButton.NONE,
        movement: Vector = Vector.ZERO,
        wheel: Vector = Vector.ZERO,
        time: Number = 0.0,
    ):
        self.kind = kind
        self.position = position
        self.button = button
        self.movement = movement
        self.wheel = wheel
        self.time = Float64(time)

    def is_press(self, button: MouseButton = MouseButton.LEFT) -> Bool:
        """Whether this is `button` going down, the left one unless told
        otherwise. Whether a button is held now is `Mouse.is_pressed`."""
        return self.kind == MouseEventKind.PRESS and self.button == button

    def is_release(self, button: MouseButton = MouseButton.LEFT) -> Bool:
        """Whether this is `button` coming up, the left one unless told
        otherwise."""
        return self.kind == MouseEventKind.RELEASE and self.button == button

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "MouseEvent(kind=",
            self.kind,
            ", position=",
            self.position,
            ", button=",
            self.button,
            ", movement=",
            self.movement,
            ", wheel=",
            self.wheel,
            ", time=",
            self.time,
            ")",
        )
