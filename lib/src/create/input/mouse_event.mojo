from create.math.point import Point
from create.math.vector import Vector

from ._modifiers import _Modifiers
from .mouse import Mouse


struct _MouseEventKind(Equatable, ImplicitlyCopyable, Movable, Writable):
    """What happened in a `MouseEvent`."""

    var value: Int

    comptime PRESS = _MouseEventKind(0)
    """A button went down."""
    comptime RELEASE = _MouseEventKind(1)
    """A button came up, or was let go because the window lost focus."""
    comptime MOVE = _MouseEventKind(2)
    """The pointer moved."""
    comptime WHEEL = _MouseEventKind(3)
    """The wheel turned, or a trackpad scrolled."""

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: _MouseEventKind) -> Bool:
        return self.value == other.value

    def write_to[W: Writer](self, mut writer: W):
        """The kind as its event prints it, named as its `is_` method is."""
        if self == _MouseEventKind.PRESS:
            writer.write("press")
        elif self == _MouseEventKind.RELEASE:
            writer.write("release")
        elif self == _MouseEventKind.MOVE:
            writer.write("move")
        else:
            writer.write("wheel")


struct MouseEvent(Copyable, ImplicitlyCopyable, Movable, Writable):
    """One thing the mouse did this frame: the pointer moving, a button
    going down or coming up, or the wheel turning.
    `app.input.mouse_events()` lists them in the order they came.

    The mouse's readings say where the frame ended, and the events keep
    what they lose: every point the pointer passed through, and where each
    of two clicks in one frame happened.

    ```mojo
    # In `update`, with `drawing` and `last` fields: draw the pointer's
    # whole path while the left button is held.
    for event in app.input.mouse_events():
        if event.is_press(Mouse.LEFT):
            self.drawing = True
        elif event.is_release(Mouse.LEFT):
            self.drawing = False
        elif event.is_move() and self.drawing:
            canvas.line(self.last, event.position)
        self.last = event.position
    ```

    The `is_` methods say what happened. A field the event doesn't use holds
    its empty value: `button` is `Mouse.NONE` but for a press or a release,
    `clicks` is 0 but for them too, `movement` is zero but for a move, and
    `wheel` is zero but for a turn of the wheel.
    """

    var _kind: _MouseEventKind
    var position: Point
    """Where the pointer was, in screen space, as `app.input.mouse_position`
    is."""
    var button: Mouse
    """The button that went down or came up, for a press or a release."""
    var clicks: Int
    """Which click in a row it is, for a press or a release: 1 for a single
    click, 2 for the second of a double click, and so on. The system decides
    how soon after the last click, and how near to it, one has to come to
    count."""
    var movement: Vector
    """How far the pointer moved, in screen units, y up, for a move. It
    keeps counting where `position` stops, as `app.input.mouse_movement`
    does."""
    var wheel: Vector
    """How far the wheel turned: in notches, y up, fractional
    from a trackpad."""
    var ctrl: Bool
    """Whether either Ctrl key was held at the time."""
    var shift: Bool
    """Whether either Shift key was held at the time."""
    var alt: Bool
    """Whether either Alt key was held at the time."""
    var super_key: Bool
    """Whether either Super key (Command on a Mac, the Windows key on a PC)
    was held at the time."""
    var time: Float64
    """When it happened, in seconds on the `app.time.real_elapsed`
    clock: the moment the system saw it, not the moment the frame read it,
    so it is never later than the frame's `real_elapsed`. It is unaffected
    by the time scale or pause. One that came while `__init__` was running
    comes before the clock started, and is negative."""

    def __init__(
        out self,
        *,
        _kind: _MouseEventKind,
        _position: Point,
        _button: Mouse = Mouse.NONE,
        _movement: Vector = Vector.ZERO,
        _wheel: Vector = Vector.ZERO,
        _clicks: Int = 0,
        _modifiers: _Modifiers = _Modifiers(),
        _time: Float64 = 0.0,
    ):
        self._kind = _kind
        self.position = _position
        self.button = _button
        self.clicks = _clicks
        self.movement = _movement
        self.wheel = _wheel
        self.ctrl = _modifiers.ctrl()
        self.shift = _modifiers.shift()
        self.alt = _modifiers.alt()
        self.super_key = _modifiers.super()
        self.time = _time

    def is_press(self) -> Bool:
        """Whether this is a button going down, whichever it is."""
        return self._kind == _MouseEventKind.PRESS

    def is_press(self, button: Mouse) -> Bool:
        """Whether this is `button` going down. Whether a button is held now
        is `Input.is_pressed`."""
        return self._kind == _MouseEventKind.PRESS and self.button == button

    def is_release(self) -> Bool:
        """Whether this is a button coming up, whichever it is, or let go
        because the window lost focus."""
        return self._kind == _MouseEventKind.RELEASE

    def is_release(self, button: Mouse) -> Bool:
        """Whether this is `button` coming up."""
        return self._kind == _MouseEventKind.RELEASE and self.button == button

    def is_move(self) -> Bool:
        """Whether this is the pointer moving, by `movement`."""
        return self._kind == _MouseEventKind.MOVE

    def is_wheel(self) -> Bool:
        """Whether this is the wheel turning, or a trackpad scrolling, by
        `wheel`."""
        return self._kind == _MouseEventKind.WHEEL

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "MouseEvent(",
            self._kind,
            ", position=",
            self.position,
            ", button=",
            self.button,
            ", clicks=",
            self.clicks,
            ", movement=",
            self.movement,
            ", wheel=",
            self.wheel,
            ", ctrl=",
            self.ctrl,
            ", shift=",
            self.shift,
            ", alt=",
            self.alt,
            ", super_key=",
            self.super_key,
            ", time=",
            self.time,
            ")",
        )
