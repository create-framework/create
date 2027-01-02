from ._name import _numbered


struct Gamepad(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """A gamepad button, for `Input.is_pressed`/`just_pressed`/`just_released`.

    Matches SDL's own button numbering. The face buttons are named by
    position, not label, because the labels disagree: `SOUTH` is Xbox A,
    PlayStation Cross, and Nintendo B alike: the button a thumb rests on, so
    the one to confirm with. `BACK`/`START` are the two small centre buttons
    (View/Menu, Share/Options, -/+), `GUIDE` the logo button between them.

    A wrapped button number rather than a bare `Int`, like `Key`, so a stray
    number cannot be passed where a button is expected.

    `NONE` is no button, what `Input.gamepad_button()` reads before any press
    (SDL's invalid button, since `SOUTH` is 0); it is never down.
    """

    var value: Int

    comptime NONE = Gamepad(-1)
    comptime SOUTH = Gamepad(0)
    comptime EAST = Gamepad(1)
    comptime WEST = Gamepad(2)
    comptime NORTH = Gamepad(3)
    comptime BACK = Gamepad(4)
    comptime GUIDE = Gamepad(5)
    comptime START = Gamepad(6)
    comptime LEFT_STICK = Gamepad(7)
    """Clicking the left stick in."""
    comptime RIGHT_STICK = Gamepad(8)
    comptime LEFT_SHOULDER = Gamepad(9)
    comptime RIGHT_SHOULDER = Gamepad(10)
    comptime DPAD_UP = Gamepad(11)
    comptime DPAD_DOWN = Gamepad(12)
    comptime DPAD_LEFT = Gamepad(13)
    comptime DPAD_RIGHT = Gamepad(14)
    comptime MISC_1 = Gamepad(15)
    """The extra centre button: Xbox Share, PlayStation microphone, Switch
    capture."""
    comptime RIGHT_PADDLE_1 = Gamepad(16)
    comptime LEFT_PADDLE_1 = Gamepad(17)
    comptime RIGHT_PADDLE_2 = Gamepad(18)
    comptime LEFT_PADDLE_2 = Gamepad(19)
    comptime TOUCHPAD = Gamepad(20)
    """Pressing the PlayStation touchpad."""
    comptime MISC_2 = Gamepad(21)
    comptime MISC_3 = Gamepad(22)
    comptime MISC_4 = Gamepad(23)
    comptime MISC_5 = Gamepad(24)
    comptime MISC_6 = Gamepad(25)
    comptime LEFT_TRIGGER = Gamepad(26)
    """The left trigger pulled past halfway, read as a button: not one SDL
    sends, but worked out from `Input.gamepad_left_trigger` so a pull has edges."""
    comptime RIGHT_TRIGGER = Gamepad(27)
    """The right trigger pulled past halfway, like `LEFT_TRIGGER`."""

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: Gamepad) -> Bool:
        return self.value == other.value

    def __ne__(self, other: Gamepad) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        comptime for i in range(len(_NAMED_BUTTONS)):
            comptime entry = _NAMED_BUTTONS[i]
            if self == entry[0]:
                writer.write("Gamepad.", entry[1])
                return
        writer.write("Gamepad(", self.value, ")")

    @staticmethod
    def from_name(name: String) -> Optional[Gamepad]:
        """The button whose constant is `name`, case folded: `"south"`,
        `"start"`, `"right_trigger"`. A
        button without a constant is its number, as `name` gives it:
        `"button_30"`. `None` for an unknown name: for a binding read from
        a file, where a misspelled constant would have failed to compile.
        """
        var upper = name.upper()
        comptime for i in range(len(_NAMED_BUTTONS)):
            comptime entry = _NAMED_BUTTONS[i]
            if upper == entry[1]:
                return entry[0]
        var number = _numbered(upper, "BUTTON_")
        if number:
            return Gamepad(number.value())
        return None

    def name(self) -> String:
        """The button's name, for saving: its constant's in lower case, or its
        number for a button without one, such as `"button_30"`. `from_name`
        reads it back."""
        comptime for i in range(len(_NAMED_BUTTONS)):
            comptime entry = _NAMED_BUTTONS[i]
            if self == entry[0]:
                return String(entry[1]).lower()
        return String("button_", self.value)

    def _bit(self) -> Int:
        """This button's bit in a gamepad's button masks; 0, never set, for
        `NONE` and for a number no mask can hold."""
        if 0 <= self.value < 64:
            return 1 << self.value
        return 0


# Every `Gamepad` constant with its name, for printing and `from_name`.
comptime _NAMED_BUTTONS = [
    (Gamepad.NONE, StaticString("NONE")),
    (Gamepad.SOUTH, StaticString("SOUTH")),
    (Gamepad.EAST, StaticString("EAST")),
    (Gamepad.WEST, StaticString("WEST")),
    (Gamepad.NORTH, StaticString("NORTH")),
    (Gamepad.BACK, StaticString("BACK")),
    (Gamepad.GUIDE, StaticString("GUIDE")),
    (Gamepad.START, StaticString("START")),
    (Gamepad.LEFT_STICK, StaticString("LEFT_STICK")),
    (Gamepad.RIGHT_STICK, StaticString("RIGHT_STICK")),
    (Gamepad.LEFT_SHOULDER, StaticString("LEFT_SHOULDER")),
    (Gamepad.RIGHT_SHOULDER, StaticString("RIGHT_SHOULDER")),
    (Gamepad.DPAD_UP, StaticString("DPAD_UP")),
    (Gamepad.DPAD_DOWN, StaticString("DPAD_DOWN")),
    (Gamepad.DPAD_LEFT, StaticString("DPAD_LEFT")),
    (Gamepad.DPAD_RIGHT, StaticString("DPAD_RIGHT")),
    (Gamepad.MISC_1, StaticString("MISC_1")),
    (Gamepad.RIGHT_PADDLE_1, StaticString("RIGHT_PADDLE_1")),
    (Gamepad.LEFT_PADDLE_1, StaticString("LEFT_PADDLE_1")),
    (Gamepad.RIGHT_PADDLE_2, StaticString("RIGHT_PADDLE_2")),
    (Gamepad.LEFT_PADDLE_2, StaticString("LEFT_PADDLE_2")),
    (Gamepad.TOUCHPAD, StaticString("TOUCHPAD")),
    (Gamepad.MISC_2, StaticString("MISC_2")),
    (Gamepad.MISC_3, StaticString("MISC_3")),
    (Gamepad.MISC_4, StaticString("MISC_4")),
    (Gamepad.MISC_5, StaticString("MISC_5")),
    (Gamepad.MISC_6, StaticString("MISC_6")),
    (Gamepad.LEFT_TRIGGER, StaticString("LEFT_TRIGGER")),
    (Gamepad.RIGHT_TRIGGER, StaticString("RIGHT_TRIGGER")),
]
