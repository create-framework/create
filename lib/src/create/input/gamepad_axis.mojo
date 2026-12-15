struct GamepadAxis(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """One of a gamepad's analogue axes: a stick's x or y, or a trigger.
    A `GamepadEvent` of kind `AXIS` names the axis that moved, and
    `Input.bind_axis` takes one as what an axis action reads, from -1 to
    1.

    `LEFT_X` and `RIGHT_X` are a stick's sideways position, positive to the
    right, and `LEFT_Y` and `RIGHT_Y` its upwards position, positive up, as
    `Input.gamepad_left_stick` reads them. `LEFT_TRIGGER` and `RIGHT_TRIGGER` read
    from 0 (released) to 1 (pulled all the way). `NONE` is no axis, what a
    `GamepadEvent` of another kind holds.

    `from_name` maps an axis's name (`"left_x"`, `"right_trigger"`) to it,
    for a binding read from a file.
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
            return
        comptime for i in range(len(_NAMED_AXES)):
            comptime entry = _NAMED_AXES[i]
            if self == entry[0]:
                writer.write("GamepadAxis.", entry[1])
                return
        writer.write("GamepadAxis(", self.value, ")")

    @staticmethod
    def from_name(name: String) -> Optional[GamepadAxis]:
        """The axis whose constant is `name`, case folded: `"left_x"`,
        `"right_trigger"`. `None` for an unknown name, and for `"none"`, which
        names no axis."""
        var upper = name.upper()
        comptime for i in range(len(_NAMED_AXES)):
            comptime entry = _NAMED_AXES[i]
            if upper == entry[1]:
                return entry[0]
        return None


# Every `GamepadAxis` constant that names an axis, with its name, for printing
# and `from_name`.
comptime _NAMED_AXES = [
    (GamepadAxis.LEFT_X, StaticString("LEFT_X")),
    (GamepadAxis.LEFT_Y, StaticString("LEFT_Y")),
    (GamepadAxis.RIGHT_X, StaticString("RIGHT_X")),
    (GamepadAxis.RIGHT_Y, StaticString("RIGHT_Y")),
    (GamepadAxis.LEFT_TRIGGER, StaticString("LEFT_TRIGGER")),
    (GamepadAxis.RIGHT_TRIGGER, StaticString("RIGHT_TRIGGER")),
]
