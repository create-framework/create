from std.reflection import call_location

from create._stop import _stop


struct Stick(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """One of a gamepad's two sticks, for `Input.bind_vector`: the stick
    whose position the action reads, as `Input.gamepad_left_stick` and
    `gamepad_right_stick` do.

    `from_name` maps a stick's name (`"left"`, `"right"`) to it, for a
    binding read from a file.
    """

    var _value: Int

    comptime LEFT = Stick(0)
    comptime RIGHT = Stick(1)

    @always_inline
    def __init__(out self, value: Int):
        """The stick numbered `value`, from 0 to 1 in the order of the
        constants, such as to step through them all. Any other number stops
        the program."""
        if not (0 <= value <= 1):
            _stop(
                "Stick",
                String("value must be from 0 to 1, got ", value),
                call_location(),
            )
        self._value = value

    def value(self) -> Int:
        """The stick's number, which `Stick(value)` turns back into it."""
        return self._value

    def __eq__(self, other: Stick) -> Bool:
        return self._value == other._value

    def __ne__(self, other: Stick) -> Bool:
        return self._value != other._value

    def write_to[W: Writer](self, mut writer: W):
        comptime for i in range(len(_NAMED_STICKS)):
            comptime entry = _NAMED_STICKS[i]
            if self == entry[0]:
                writer.write("Stick.", entry[1])
                return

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


# Every `Stick` constant with its name, for printing and `from_name`.
comptime _NAMED_STICKS = [
    (Stick.LEFT, StaticString("LEFT")),
    (Stick.RIGHT, StaticString("RIGHT")),
]
