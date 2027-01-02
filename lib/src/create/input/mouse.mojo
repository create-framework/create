from ._name import _numbered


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

    The wheel is a button too, one for each way it turns: `WHEEL_UP`,
    `WHEEL_DOWN`, `WHEEL_LEFT`, and `WHEEL_RIGHT`. Each goes down and comes up
    again in the frame the wheel turns a whole notch, so it is pressed but
    never held. Bound to an axis or a vector, it pulls by how far the wheel
    turned.

    `NONE` is no button, what `Input.mouse_button()` reads before any press;
    it is never down.
    """

    var value: Int

    comptime NONE = Mouse(0)
    comptime LEFT = Mouse(1)
    comptime MIDDLE = Mouse(2)
    comptime RIGHT = Mouse(3)
    comptime BACK = Mouse(4)
    comptime FORWARD = Mouse(5)

    # The wheel, turned a notch: not buttons SDL sends, but worked out from
    # the scrolling. Negative, so no SDL button collides.
    comptime WHEEL_UP = Mouse(-1)
    """The wheel turned away from the user: `mouse_wheel.y` above 0."""
    comptime WHEEL_DOWN = Mouse(-2)
    comptime WHEEL_LEFT = Mouse(-3)
    """The wheel tilted left, or a trackpad scrolled left."""
    comptime WHEEL_RIGHT = Mouse(-4)

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: Mouse) -> Bool:
        return self.value == other.value

    def __ne__(self, other: Mouse) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        comptime for i in range(len(_NAMED_MOUSE_BUTTONS)):
            comptime entry = _NAMED_MOUSE_BUTTONS[i]
            if self == entry[0]:
                writer.write("Mouse.", entry[1])
                return
        writer.write("Mouse(", self.value, ")")

    @staticmethod
    def from_name(name: String) -> Optional[Mouse]:
        """The button whose constant is `name`, case folded: `"left"`,
        `"right"`, `"back"`. A
        button without a constant is its number, as `name` gives it:
        `"button_8"`. `None` for an unknown name: for a binding read from
        a file, where a misspelled constant would have failed to compile.
        """
        var upper = name.upper()
        comptime for i in range(len(_NAMED_MOUSE_BUTTONS)):
            comptime entry = _NAMED_MOUSE_BUTTONS[i]
            if upper == entry[1]:
                return entry[0]
        var number = _numbered(upper, "BUTTON_")
        if number:
            return Mouse(number.value())
        return None

    def name(self) -> String:
        """The button's name, for saving: its constant's in lower case, or its
        number for a button without one, such as `"button_8"`. `from_name`
        reads it back."""
        comptime for i in range(len(_NAMED_MOUSE_BUTTONS)):
            comptime entry = _NAMED_MOUSE_BUTTONS[i]
            if self == entry[0]:
                return String(entry[1]).lower()
        return String("button_", self.value)

    def _bit(self) -> Int:
        """This button's bit in the mouse's button masks; 0, never set, for
        `NONE` and for a number no mask can hold."""
        if 1 <= self.value < _FIRST_WHEEL_BIT:
            return 1 << self.value
        if self._is_wheel():
            return 1 << (_FIRST_WHEEL_BIT - 1 - self.value)
        return 0

    def _is_wheel(self) -> Bool:
        """Whether it is the wheel turning one way, rather than a button."""
        return Mouse.WHEEL_RIGHT.value <= self.value <= Mouse.WHEEL_UP.value


comptime _FIRST_WHEEL_BIT = 60
"""The mouse's masks keep their last four bits for the wheel, and the ones
before for its buttons, by number."""


# Every `Mouse` constant with its name, for printing and `from_name`.
comptime _NAMED_MOUSE_BUTTONS = [
    (Mouse.NONE, StaticString("NONE")),
    (Mouse.LEFT, StaticString("LEFT")),
    (Mouse.MIDDLE, StaticString("MIDDLE")),
    (Mouse.RIGHT, StaticString("RIGHT")),
    (Mouse.BACK, StaticString("BACK")),
    (Mouse.FORWARD, StaticString("FORWARD")),
    (Mouse.WHEEL_UP, StaticString("WHEEL_UP")),
    (Mouse.WHEEL_DOWN, StaticString("WHEEL_DOWN")),
    (Mouse.WHEEL_LEFT, StaticString("WHEEL_LEFT")),
    (Mouse.WHEEL_RIGHT, StaticString("WHEEL_RIGHT")),
]
