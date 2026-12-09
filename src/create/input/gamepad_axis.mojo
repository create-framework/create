struct GamepadAxis(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """One of a gamepad's analogue axes: a stick's x or y, or a trigger.
    A `GamepadEvent` of kind `AXIS` names the axis that moved.

    `NONE` is no axis, what a `GamepadEvent` of another kind holds.
    """

    var value: Int

    comptime NONE = GamepadAxis(-1)
    comptime LEFT_X = GamepadAxis(0)
    """The left stick, left (-1) to right (1)."""
    comptime LEFT_Y = GamepadAxis(1)
    """The left stick, down (-1) to up (1)."""
    comptime RIGHT_X = GamepadAxis(2)
    """The right stick, left (-1) to right (1)."""
    comptime RIGHT_Y = GamepadAxis(3)
    """The right stick, down (-1) to up (1)."""
    comptime LEFT_TRIGGER = GamepadAxis(4)
    """The left trigger, released (0) to pulled all the way (1)."""
    comptime RIGHT_TRIGGER = GamepadAxis(5)
    """The right trigger, released (0) to pulled all the way (1)."""

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: GamepadAxis) -> Bool:
        return self.value == other.value

    def __ne__(self, other: GamepadAxis) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        if self == GamepadAxis.NONE:
            writer.write("GamepadAxis.NONE")
        elif self == GamepadAxis.LEFT_X:
            writer.write("GamepadAxis.LEFT_X")
        elif self == GamepadAxis.LEFT_Y:
            writer.write("GamepadAxis.LEFT_Y")
        elif self == GamepadAxis.RIGHT_X:
            writer.write("GamepadAxis.RIGHT_X")
        elif self == GamepadAxis.RIGHT_Y:
            writer.write("GamepadAxis.RIGHT_Y")
        elif self == GamepadAxis.LEFT_TRIGGER:
            writer.write("GamepadAxis.LEFT_TRIGGER")
        elif self == GamepadAxis.RIGHT_TRIGGER:
            writer.write("GamepadAxis.RIGHT_TRIGGER")
        else:
            writer.write("GamepadAxis(", self.value, ")")
