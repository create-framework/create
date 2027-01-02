from std.reflection import call_location

from create._stop import _stop


struct Mouse(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """A mouse button, for `Input.is_pressed`/`just_pressed`/`just_released`.

    Matches SDL's own button numbering, not named after it: `BACK`/`FORWARD`
    are the side thumb buttons (SDL's X1/X2), named for what a mouse driver
    or browser calls them, not SDL's internal label, since nobody looks at
    their mouse and thinks "that's my X1 button."

    A wrapped button number rather than a bare `Int`, like `Key`, so a stray
    number cannot be passed where a button is expected: the numbering is not
    what anyone guesses (`RIGHT` is 3, not 2). `Mouse(n)` names a
    button past `FORWARD` on a mouse that has one.

    `NONE` is no button, what `Input.mouse_button` reads before any press;
    it is never down.
    """

    var _value: Int

    comptime NONE = Mouse(0)
    comptime LEFT = Mouse(1)
    comptime MIDDLE = Mouse(2)
    comptime RIGHT = Mouse(3)
    comptime BACK = Mouse(4)
    comptime FORWARD = Mouse(5)

    @always_inline
    def __init__(out self, value: Int):
        """The button numbered `value`, from 0 to 255, the most a mouse can
        have. Any other number stops the program."""
        if not (0 <= value <= 255):
            _stop(
                "Mouse",
                String("value must be from 0 to 255, got ", value),
                call_location(),
            )
        self._value = value

    def value(self) -> Int:
        """The button's number, which `Mouse(value)` turns back into it."""
        return self._value

    def __eq__(self, other: Mouse) -> Bool:
        return self._value == other._value

    def __ne__(self, other: Mouse) -> Bool:
        return self._value != other._value

    def write_to[W: Writer](self, mut writer: W):
        comptime for i in range(len(_NAMED_MOUSE_BUTTONS)):
            comptime entry = _NAMED_MOUSE_BUTTONS[i]
            if self == entry[0]:
                writer.write("Mouse.", entry[1])
                return
        writer.write("Mouse(", self._value, ")")

    @staticmethod
    def from_name(name: String) -> Optional[Mouse]:
        """The button whose constant is `name`, case folded: `"left"`, `"right"`, `"back"`. `None`
        for an unknown name: for a binding read from a file, where a
        misspelled constant would have failed to compile.
        """
        var upper = name.upper()
        comptime for i in range(len(_NAMED_MOUSE_BUTTONS)):
            comptime entry = _NAMED_MOUSE_BUTTONS[i]
            if upper == entry[1]:
                return entry[0]
        return None

    def _bit(self) -> Int:
        """This button's bit in the mouse's button masks; 0, never set, for
        `NONE` and for a number past 63, which no mask can hold."""
        if 1 <= self._value < 64:
            return 1 << self._value
        return 0


# Every `Mouse` constant with its name, for printing and `from_name`.
comptime _NAMED_MOUSE_BUTTONS = [
    (Mouse.NONE, StaticString("NONE")),
    (Mouse.LEFT, StaticString("LEFT")),
    (Mouse.MIDDLE, StaticString("MIDDLE")),
    (Mouse.RIGHT, StaticString("RIGHT")),
    (Mouse.BACK, StaticString("BACK")),
    (Mouse.FORWARD, StaticString("FORWARD")),
]
