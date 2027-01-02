from .gamepad_axis import GamepadAxis
from .gamepad import Gamepad


struct _GamepadEventKind(Equatable, ImplicitlyCopyable, Movable, Writable):
    """What happened in a `GamepadEvent`."""

    var value: Int

    comptime PRESS = _GamepadEventKind(0)
    """A button went down."""
    comptime RELEASE = _GamepadEventKind(1)
    """A button came up, or was let go because the window lost focus or
    the pad disconnected."""
    comptime AXIS = _GamepadEventKind(2)
    """A stick or a trigger moved."""
    comptime CONNECT = _GamepadEventKind(3)
    """The pad was connected."""
    comptime DISCONNECT = _GamepadEventKind(4)
    """The pad was disconnected."""

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: _GamepadEventKind) -> Bool:
        return self.value == other.value

    def write_to[W: Writer](self, mut writer: W):
        """The kind as its event prints it, named as its `is_` method is."""
        if self == _GamepadEventKind.PRESS:
            writer.write("press")
        elif self == _GamepadEventKind.RELEASE:
            writer.write("release")
        elif self == _GamepadEventKind.AXIS:
            writer.write("axis")
        elif self == _GamepadEventKind.CONNECT:
            writer.write("connect")
        else:
            writer.write("disconnect")


struct GamepadEvent(Copyable, ImplicitlyCopyable, Movable, Writable):
    """One thing a gamepad did this frame: a button going down or coming up,
    a stick or trigger moving, or the pad connecting or disconnecting. `app.input.gamepad_events(player=player)` lists
    that pad's events in the order they came.

    The gamepad's readings say where the frame ended, and the events keep
    what they lose: a button tapped twice in one frame is two presses,
    and of two buttons pressed in one frame, the one that went down first
    comes first in the list.

    ```mojo
    # In `update`: count every tap of the south button.
    for event in app.input.gamepad_events():
        if event.is_press(Gamepad.SOUTH):
            self.taps += 1
    ```

    The `is_` methods say what happened. A field the event doesn't use holds
    its empty value: `button` is `Gamepad.NONE` but for a press or a release,
    and `axis` is `GamepadAxis.NONE` and `value` 0 but for an axis moving.
    """

    var _kind: _GamepadEventKind
    var button: Gamepad
    """The button that went down or came up, for a press or a release. A
    trigger pulled past `Input.GAMEPAD_TRIGGER_PRESS` is
    `Gamepad.LEFT_TRIGGER` or `RIGHT_TRIGGER`."""
    var axis: GamepadAxis
    """The axis that moved, if one did."""
    var value: Float64
    """Where the axis moved to: -1 to 1 for a stick, y up, and 0
    to 1 for a trigger. It is the reading as the pad sent it, before the
    stick's dead zone, so it shows every small move."""
    var time: Float64
    """When it happened, in seconds on the `app.time.real_elapsed`
    clock: the moment the system saw it, not the moment the frame read it,
    so it is never later than the frame's `real_elapsed`. It is unaffected
    by the time scale or pause. One that came while `__init__` was running
    comes before the clock started, and is negative."""

    def __init__(
        out self,
        *,
        _kind: _GamepadEventKind,
        _button: Gamepad = Gamepad.NONE,
        _axis: GamepadAxis = GamepadAxis.NONE,
        _value: Float64 = 0.0,
        _time: Float64 = 0.0,
    ):
        self._kind = _kind
        self.button = _button
        self.axis = _axis
        self.value = _value
        self.time = _time

    def is_press(self) -> Bool:
        """Whether this is a button going down, whichever it is."""
        return self._kind == _GamepadEventKind.PRESS

    def is_press(self, button: Gamepad) -> Bool:
        """Whether this is `button` going down. Whether a button is held now
        is `Input.is_pressed`."""
        return self._kind == _GamepadEventKind.PRESS and self.button == button

    def is_release(self) -> Bool:
        """Whether this is a button coming up, whichever it is, or let go
        because the window lost focus or the pad disconnected."""
        return self._kind == _GamepadEventKind.RELEASE

    def is_release(self, button: Gamepad) -> Bool:
        """Whether this is `button` coming up."""
        return self._kind == _GamepadEventKind.RELEASE and self.button == button

    def is_axis(self) -> Bool:
        """Whether this is a stick or a trigger moving: `axis` says which, and
        `value` where to."""
        return self._kind == _GamepadEventKind.AXIS

    def is_connect(self) -> Bool:
        """Whether this is the pad being connected."""
        return self._kind == _GamepadEventKind.CONNECT

    def is_disconnect(self) -> Bool:
        """Whether this is the pad being disconnected. The buttons it held
        are released first, each with an event of its own."""
        return self._kind == _GamepadEventKind.DISCONNECT

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "GamepadEvent(",
            self._kind,
            ", button=",
            self.button,
            ", axis=",
            self.axis,
            ", value=",
            self.value,
            ", time=",
            self.time,
            ")",
        )
