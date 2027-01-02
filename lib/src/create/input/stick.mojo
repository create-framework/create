struct Stick(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """One of a gamepad's two sticks, for `Input.bind_vector`: the stick
    whose position the action reads, as `Input.gamepad_left_stick` and
    `gamepad_right_stick` do.

    `from_name` maps a stick's name (`"left"`, `"right"`) to it, for a
    binding read from a file.
    """

    var value: Int

    comptime LEFT = Stick(0)
    comptime RIGHT = Stick(1)

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: Stick) -> Bool:
        return self.value == other.value

    def __ne__(self, other: Stick) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        comptime for i in range(len(_NAMED_STICKS)):
            comptime entry = _NAMED_STICKS[i]
            if self == entry[0]:
                writer.write("Stick.", entry[1])
                return
        writer.write("Stick(", self.value, ")")

    @staticmethod
    def from_name(name: String) -> Optional[Stick]:
        """The stick whose constant is `name`, case folded: `"left"` or
        `"right"`. `None` for an unknown name."""
        var upper = name.upper()
        comptime for i in range(len(_NAMED_STICKS)):
            comptime entry = _NAMED_STICKS[i]
            if upper == entry[1]:
                return entry[0]
        return None

    def name(self) -> String:
        """The stick's name, for saving: `"left"` or `"right"`. `from_name`
        reads it back."""
        return "right" if self == Stick.RIGHT else "left"


# Every `Stick` constant with its name, for printing and `from_name`.
comptime _NAMED_STICKS = [
    (Stick.LEFT, StaticString("LEFT")),
    (Stick.RIGHT, StaticString("RIGHT")),
]
