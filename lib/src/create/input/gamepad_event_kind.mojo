struct GamepadEventKind(
    Copyable, Equatable, ImplicitlyCopyable, Movable, Writable
):
    """What happened in a `GamepadEvent`: a button going down or coming up,
    or an axis moving. Compare kinds with `==`:
    `event.kind == GamepadEventKind.AXIS`.
    """

    var value: Int

    comptime PRESS = GamepadEventKind(0)
    """A button went down, or a trigger was pulled past
    `Input.GAMEPAD_TRIGGER_PRESS`."""
    comptime RELEASE = GamepadEventKind(1)
    """A button came up, or was let go because the window lost focus or the
    pad was unplugged."""
    comptime AXIS = GamepadEventKind(2)
    """A stick or a trigger moved."""

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: GamepadEventKind) -> Bool:
        return self.value == other.value

    def __ne__(self, other: GamepadEventKind) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        if self == GamepadEventKind.PRESS:
            writer.write("GamepadEventKind.PRESS")
        elif self == GamepadEventKind.RELEASE:
            writer.write("GamepadEventKind.RELEASE")
        elif self == GamepadEventKind.AXIS:
            writer.write("GamepadEventKind.AXIS")
        else:
            writer.write("GamepadEventKind(", self.value, ")")
