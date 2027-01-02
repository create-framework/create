from ._name import _numbered


struct Key(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """A key by its position on the keyboard, what `Input`'s presses
    take: `app.input.is_pressed(Key.UP)`.

    **Positional.** Each constant names a key by where it sits on a US
    layout, whatever the layout prints on it: `Key.W` is the key above `S`,
    which an AZERTY keyboard labels Z, so WASD movement lands under the same
    fingers on every keyboard. To ask for the key labelled Z instead, as a
    shortcut does, pass `by_label=True` with the key:
    `app.input.just_pressed(Key.Z, by_label=True)`.

    Characters are what the layout makes of those keys, and come from
    `app.input.typed_text`, never from a `Key`. So read keys for controls,
    and text for what the user typed.

    `from_name` maps a key's name (`"up"`, `"page_up"`, `"a"`) to it, for a
    binding read from a file, and `name` gives the name back; a misspelled
    constant fails to compile, where a name could only fail to match.
    `Input.label` is what the user's keyboard prints on a key, for showing.

    A wrapped SDL scancode rather than a bare `Int`, so a stray number cannot
    be passed where a key is expected. `Key(scancode)` names any key SDL can
    send, the ones without a constant included.

    `NONE` is no key (SDL's unknown scancode), what `Input.keyboard_key()` reads
    before any press; it is never down.

    `CTRL`, `SHIFT`, `ALT`, and `SUPER` are either side of a modifier: down
    while the left or the right one is. They are queries only, never a key
    SDL sends, so `Input.keyboard_key()` is always the side that was pressed.
    """

    var value: Int

    comptime NONE = Key(0)

    # Modifier keys
    comptime LEFT_CTRL = Key(224)
    comptime RIGHT_CTRL = Key(228)
    comptime LEFT_SHIFT = Key(225)
    comptime RIGHT_SHIFT = Key(229)
    comptime LEFT_ALT = Key(226)
    comptime RIGHT_ALT = Key(230)
    comptime LEFT_SUPER = Key(227)
    comptime RIGHT_SUPER = Key(231)

    # Either side of a modifier. Negative, so no SDL scancode collides.
    comptime CTRL = Key(-1)
    comptime SHIFT = Key(-2)
    comptime ALT = Key(-3)
    comptime SUPER = Key(-4)

    # Arrow keys
    comptime UP = Key(82)
    comptime DOWN = Key(81)
    comptime LEFT = Key(80)
    comptime RIGHT = Key(79)

    # Navigation
    comptime INSERT = Key(73)
    comptime HOME = Key(74)
    comptime PAGE_UP = Key(75)
    comptime PAGE_DOWN = Key(78)
    comptime END = Key(77)

    # Common keys
    comptime ENTER = Key(40)
    comptime ESCAPE = Key(41)
    comptime BACKSPACE = Key(42)
    comptime TAB = Key(43)
    comptime SPACE = Key(44)
    comptime DELETE = Key(76)
    comptime CAPS_LOCK = Key(57)

    # Function keys
    comptime F1 = Key(58)
    comptime F2 = Key(59)
    comptime F3 = Key(60)
    comptime F4 = Key(61)
    comptime F5 = Key(62)
    comptime F6 = Key(63)
    comptime F7 = Key(64)
    comptime F8 = Key(65)
    comptime F9 = Key(66)
    comptime F10 = Key(67)
    comptime F11 = Key(68)
    comptime F12 = Key(69)
    comptime F13 = Key(104)
    comptime F14 = Key(105)
    comptime F15 = Key(106)
    comptime F16 = Key(107)
    comptime F17 = Key(108)
    comptime F18 = Key(109)
    comptime F19 = Key(110)
    comptime F20 = Key(111)
    comptime F21 = Key(112)
    comptime F22 = Key(113)
    comptime F23 = Key(114)
    comptime F24 = Key(115)

    # System keys
    comptime PRINT_SCREEN = Key(70)
    comptime SCROLL_LOCK = Key(71)
    comptime PAUSE = Key(72)
    comptime NUM_LOCK = Key(83)
    # The key that opens a context menu. SDL calls it `APPLICATION`; its own
    # `MENU` (118) is a different, rare key.
    comptime MENU = Key(101)

    # Letter keys, by their place on a US layout
    comptime A = Key(4)
    comptime B = Key(5)
    comptime C = Key(6)
    comptime D = Key(7)
    comptime E = Key(8)
    comptime F = Key(9)
    comptime G = Key(10)
    comptime H = Key(11)
    comptime I = Key(12)
    comptime J = Key(13)
    comptime K = Key(14)
    comptime L = Key(15)
    comptime M = Key(16)
    comptime N = Key(17)
    comptime O = Key(18)
    comptime P = Key(19)
    comptime Q = Key(20)
    comptime R = Key(21)
    comptime S = Key(22)
    comptime T = Key(23)
    comptime U = Key(24)
    comptime V = Key(25)
    comptime W = Key(26)
    comptime X = Key(27)
    comptime Y = Key(28)
    comptime Z = Key(29)

    # Digits on the main row, named in words as the punctuation keys are.
    comptime ONE = Key(30)
    comptime TWO = Key(31)
    comptime THREE = Key(32)
    comptime FOUR = Key(33)
    comptime FIVE = Key(34)
    comptime SIX = Key(35)
    comptime SEVEN = Key(36)
    comptime EIGHT = Key(37)
    comptime NINE = Key(38)
    comptime ZERO = Key(39)

    # Punctuation, named for what a US layout types unshifted there, so
    # `MINUS` is also `_` with shift held.
    comptime MINUS = Key(45)
    comptime EQUALS = Key(46)
    comptime LEFT_BRACKET = Key(47)
    comptime RIGHT_BRACKET = Key(48)
    comptime BACKSLASH = Key(49)
    comptime SEMICOLON = Key(51)
    comptime APOSTROPHE = Key(52)
    comptime GRAVE = Key(53)
    comptime COMMA = Key(54)
    comptime PERIOD = Key(55)
    comptime SLASH = Key(56)
    # The extra key of an ISO keyboard, between left shift and `Z`, which a US
    # layout doesn't have.
    comptime NON_US_BACKSLASH = Key(100)

    # Numeric keypad: the same keys whether Num Lock is on or off, and apart
    # from the main keyboard's, so `NUMPAD_ENTER` is not `ENTER`.
    comptime NUMPAD_ONE = Key(89)
    comptime NUMPAD_TWO = Key(90)
    comptime NUMPAD_THREE = Key(91)
    comptime NUMPAD_FOUR = Key(92)
    comptime NUMPAD_FIVE = Key(93)
    comptime NUMPAD_SIX = Key(94)
    comptime NUMPAD_SEVEN = Key(95)
    comptime NUMPAD_EIGHT = Key(96)
    comptime NUMPAD_NINE = Key(97)
    comptime NUMPAD_ZERO = Key(98)
    comptime NUMPAD_DIVIDE = Key(84)
    comptime NUMPAD_MULTIPLY = Key(85)
    comptime NUMPAD_MINUS = Key(86)
    comptime NUMPAD_PLUS = Key(87)
    comptime NUMPAD_ENTER = Key(88)
    comptime NUMPAD_PERIOD = Key(99)
    comptime NUMPAD_EQUALS = Key(103)

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: Key) -> Bool:
        return self.value == other.value

    def __ne__(self, other: Key) -> Bool:
        return self.value != other.value

    def write_to[W: Writer](self, mut writer: W):
        comptime for i in range(len(_NAMED_KEYS)):
            comptime entry = _NAMED_KEYS[i]
            if self == entry[0]:
                writer.write("Key.", entry[1])
                return
        writer.write("Key(", self.value, ")")

    @staticmethod
    def from_name(name: String) -> Optional[Key]:
        """The key whose constant is `name`, case folded: `"up"`,
        `"page_up"`, `"f1"`, `"left_ctrl"`, `"a"`, `"zero"`, `"slash"`.
        A single character is the key that types it unshifted on a US
        layout, so `"/"`, `"7"`, and `"A"` work too, and a key without a
        constant is its number, as `name` gives it: `"key_135"`. `None` for
        an unknown name.
        """
        var upper = name.upper()
        comptime for i in range(len(_NAMED_KEYS)):
            comptime entry = _NAMED_KEYS[i]
            if upper == entry[1]:
                return entry[0]
        if name.byte_length() == 1:
            return _character_key(Int(name.lower().as_bytes()[0]))
        var number = _numbered(upper, "KEY_")
        if number:
            return Key(number.value())
        return None

    def name(self) -> String:
        """The key's name, for saving: its constant's in lower case, such as
        `"space"` or `"page_up"`, or its number for a key without one, such
        as `"key_135"`. `from_name` reads it back."""
        comptime for i in range(len(_NAMED_KEYS)):
            comptime entry = _NAMED_KEYS[i]
            if self == entry[0]:
                return String(entry[1]).lower()
        return String("key_", self.value)

    def _either_side(self) -> Key:
        """The either-side modifier this key is a side of, such as `SHIFT`
        for `LEFT_SHIFT`; any other key is itself."""
        if self == Key.LEFT_CTRL or self == Key.RIGHT_CTRL:
            return Key.CTRL
        if self == Key.LEFT_SHIFT or self == Key.RIGHT_SHIFT:
            return Key.SHIFT
        if self == Key.LEFT_ALT or self == Key.RIGHT_ALT:
            return Key.ALT
        if self == Key.LEFT_SUPER or self == Key.RIGHT_SUPER:
            return Key.SUPER
        return self

    def _matches(self, pressed: Key) -> Bool:
        """Whether `pressed`, a key SDL sent, is this one: either side, for
        an either-side modifier."""
        return self == pressed or self == pressed._either_side()

    def _has_label(self) -> Bool:
        """Whether a US layout labels this key with a character, so that
        another layout can put that label on another key. Any other key,
        such as `UP`, is the same key by its label as by its position."""
        return (
            Key.A.value <= self.value <= Key.ZERO.value
            or Key.MINUS.value <= self.value <= Key.BACKSLASH.value
            or Key.SEMICOLON.value <= self.value <= Key.SLASH.value
        )

    @staticmethod
    def _is_character(keycode: Int) -> Bool:
        """Whether SDL's `keycode` is a character that shows on a key, rather
        than a control character or a key that types nothing."""
        return (
            ord(" ") < keycode <= _LAST_CHARACTER and keycode != _DELETE_KEYCODE
        )

    def _labelled(self, keycode: Int) -> Key:
        """The key whose US label is the one this key has on the user's
        layout, which SDL gives as `keycode`: the character the key types
        unshifted. On AZERTY, `Key.Q` is labelled `Key.A`.

        This key itself where SDL gave no keycode (0), or where neither the
        layout nor a US one labels it with a character, such as `UP`. `NONE`
        for a label no US key has, such as `é`, and for a key with a US
        label that the layout makes one without a character, such as `R`
        remapped to Escape."""
        if keycode == 0:
            return self
        if not Key._is_character(keycode):
            return Key.NONE if self._has_label() else self
        if ord("a") <= keycode <= ord("z"):
            return Key(Key.A.value + keycode - ord("a"))
        return _character_key(keycode).or_else(Key.NONE)


# Every `Key` constant with its name, for printing and `from_name`.
comptime _NAMED_KEYS = [
    (Key.NONE, StaticString("NONE")),
    (Key.LEFT_CTRL, StaticString("LEFT_CTRL")),
    (Key.RIGHT_CTRL, StaticString("RIGHT_CTRL")),
    (Key.LEFT_SHIFT, StaticString("LEFT_SHIFT")),
    (Key.RIGHT_SHIFT, StaticString("RIGHT_SHIFT")),
    (Key.LEFT_ALT, StaticString("LEFT_ALT")),
    (Key.RIGHT_ALT, StaticString("RIGHT_ALT")),
    (Key.LEFT_SUPER, StaticString("LEFT_SUPER")),
    (Key.RIGHT_SUPER, StaticString("RIGHT_SUPER")),
    (Key.CTRL, StaticString("CTRL")),
    (Key.SHIFT, StaticString("SHIFT")),
    (Key.ALT, StaticString("ALT")),
    (Key.SUPER, StaticString("SUPER")),
    (Key.UP, StaticString("UP")),
    (Key.DOWN, StaticString("DOWN")),
    (Key.LEFT, StaticString("LEFT")),
    (Key.RIGHT, StaticString("RIGHT")),
    (Key.INSERT, StaticString("INSERT")),
    (Key.HOME, StaticString("HOME")),
    (Key.PAGE_UP, StaticString("PAGE_UP")),
    (Key.PAGE_DOWN, StaticString("PAGE_DOWN")),
    (Key.END, StaticString("END")),
    (Key.ENTER, StaticString("ENTER")),
    (Key.ESCAPE, StaticString("ESCAPE")),
    (Key.BACKSPACE, StaticString("BACKSPACE")),
    (Key.TAB, StaticString("TAB")),
    (Key.SPACE, StaticString("SPACE")),
    (Key.DELETE, StaticString("DELETE")),
    (Key.CAPS_LOCK, StaticString("CAPS_LOCK")),
    (Key.F1, StaticString("F1")),
    (Key.F2, StaticString("F2")),
    (Key.F3, StaticString("F3")),
    (Key.F4, StaticString("F4")),
    (Key.F5, StaticString("F5")),
    (Key.F6, StaticString("F6")),
    (Key.F7, StaticString("F7")),
    (Key.F8, StaticString("F8")),
    (Key.F9, StaticString("F9")),
    (Key.F10, StaticString("F10")),
    (Key.F11, StaticString("F11")),
    (Key.F12, StaticString("F12")),
    (Key.F13, StaticString("F13")),
    (Key.F14, StaticString("F14")),
    (Key.F15, StaticString("F15")),
    (Key.F16, StaticString("F16")),
    (Key.F17, StaticString("F17")),
    (Key.F18, StaticString("F18")),
    (Key.F19, StaticString("F19")),
    (Key.F20, StaticString("F20")),
    (Key.F21, StaticString("F21")),
    (Key.F22, StaticString("F22")),
    (Key.F23, StaticString("F23")),
    (Key.F24, StaticString("F24")),
    (Key.PRINT_SCREEN, StaticString("PRINT_SCREEN")),
    (Key.SCROLL_LOCK, StaticString("SCROLL_LOCK")),
    (Key.PAUSE, StaticString("PAUSE")),
    (Key.NUM_LOCK, StaticString("NUM_LOCK")),
    (Key.MENU, StaticString("MENU")),
    (Key.A, StaticString("A")),
    (Key.B, StaticString("B")),
    (Key.C, StaticString("C")),
    (Key.D, StaticString("D")),
    (Key.E, StaticString("E")),
    (Key.F, StaticString("F")),
    (Key.G, StaticString("G")),
    (Key.H, StaticString("H")),
    (Key.I, StaticString("I")),
    (Key.J, StaticString("J")),
    (Key.K, StaticString("K")),
    (Key.L, StaticString("L")),
    (Key.M, StaticString("M")),
    (Key.N, StaticString("N")),
    (Key.O, StaticString("O")),
    (Key.P, StaticString("P")),
    (Key.Q, StaticString("Q")),
    (Key.R, StaticString("R")),
    (Key.S, StaticString("S")),
    (Key.T, StaticString("T")),
    (Key.U, StaticString("U")),
    (Key.V, StaticString("V")),
    (Key.W, StaticString("W")),
    (Key.X, StaticString("X")),
    (Key.Y, StaticString("Y")),
    (Key.Z, StaticString("Z")),
    (Key.ZERO, StaticString("ZERO")),
    (Key.ONE, StaticString("ONE")),
    (Key.TWO, StaticString("TWO")),
    (Key.THREE, StaticString("THREE")),
    (Key.FOUR, StaticString("FOUR")),
    (Key.FIVE, StaticString("FIVE")),
    (Key.SIX, StaticString("SIX")),
    (Key.SEVEN, StaticString("SEVEN")),
    (Key.EIGHT, StaticString("EIGHT")),
    (Key.NINE, StaticString("NINE")),
    (Key.MINUS, StaticString("MINUS")),
    (Key.EQUALS, StaticString("EQUALS")),
    (Key.LEFT_BRACKET, StaticString("LEFT_BRACKET")),
    (Key.RIGHT_BRACKET, StaticString("RIGHT_BRACKET")),
    (Key.BACKSLASH, StaticString("BACKSLASH")),
    (Key.SEMICOLON, StaticString("SEMICOLON")),
    (Key.APOSTROPHE, StaticString("APOSTROPHE")),
    (Key.GRAVE, StaticString("GRAVE")),
    (Key.COMMA, StaticString("COMMA")),
    (Key.PERIOD, StaticString("PERIOD")),
    (Key.SLASH, StaticString("SLASH")),
    (Key.NON_US_BACKSLASH, StaticString("NON_US_BACKSLASH")),
    (Key.NUMPAD_ONE, StaticString("NUMPAD_ONE")),
    (Key.NUMPAD_TWO, StaticString("NUMPAD_TWO")),
    (Key.NUMPAD_THREE, StaticString("NUMPAD_THREE")),
    (Key.NUMPAD_FOUR, StaticString("NUMPAD_FOUR")),
    (Key.NUMPAD_FIVE, StaticString("NUMPAD_FIVE")),
    (Key.NUMPAD_SIX, StaticString("NUMPAD_SIX")),
    (Key.NUMPAD_SEVEN, StaticString("NUMPAD_SEVEN")),
    (Key.NUMPAD_EIGHT, StaticString("NUMPAD_EIGHT")),
    (Key.NUMPAD_NINE, StaticString("NUMPAD_NINE")),
    (Key.NUMPAD_ZERO, StaticString("NUMPAD_ZERO")),
    (Key.NUMPAD_DIVIDE, StaticString("NUMPAD_DIVIDE")),
    (Key.NUMPAD_MULTIPLY, StaticString("NUMPAD_MULTIPLY")),
    (Key.NUMPAD_MINUS, StaticString("NUMPAD_MINUS")),
    (Key.NUMPAD_PLUS, StaticString("NUMPAD_PLUS")),
    (Key.NUMPAD_ENTER, StaticString("NUMPAD_ENTER")),
    (Key.NUMPAD_PERIOD, StaticString("NUMPAD_PERIOD")),
    (Key.NUMPAD_EQUALS, StaticString("NUMPAD_EQUALS")),
]


# The keys `from_name` reads from a single character: what a US layout
# types on each unshifted. Letters match their constants' names, and `1`-`9`
# are a run, so neither needs listing.
comptime _CHARACTER_KEYS = [
    (ord(" "), Key.SPACE),
    (ord("-"), Key.MINUS),
    (ord("="), Key.EQUALS),
    (ord("["), Key.LEFT_BRACKET),
    (ord("]"), Key.RIGHT_BRACKET),
    (ord("\\"), Key.BACKSLASH),
    (ord(";"), Key.SEMICOLON),
    (ord("'"), Key.APOSTROPHE),
    (ord("`"), Key.GRAVE),
    (ord(","), Key.COMMA),
    (ord("."), Key.PERIOD),
    (ord("/"), Key.SLASH),
    (ord("0"), Key.ZERO),
]

# SDL's keycodes are the characters keys type, as code points, apart from
# Delete's, which is a control character, and those above every code point,
# which name keys that type nothing.
comptime _DELETE_KEYCODE = 127
comptime _LAST_CHARACTER = 0x10FFFF


def _character_key(character: Int) -> Optional[Key]:
    """The key that types `character`, a code point that isn't a letter,
    unshifted on a US layout."""
    if ord("1") <= character <= ord("9"):
        return Key(Key.ONE.value + character - ord("1"))
    comptime for i in range(len(_CHARACTER_KEYS)):
        comptime entry = _CHARACTER_KEYS[i]
        if character == entry[0]:
            return entry[1]
    return None


def _us_character(key: Key) -> Int:
    """The code point of what a US layout types on `key` unshifted; for a key
    that has a label (`Key._has_label`)."""
    if Key.A.value <= key.value <= Key.Z.value:
        return ord("a") + key.value - Key.A.value
    if Key.ONE.value <= key.value <= Key.NINE.value:
        return ord("1") + key.value - Key.ONE.value
    comptime for i in range(len(_CHARACTER_KEYS)):
        comptime entry = _CHARACTER_KEYS[i]
        if key == entry[1]:
            return entry[0]
    return 0


struct _KeySet(Copyable, Movable):
    """A set of keys, held as a short list.

    SDL3 scancodes run to 511, AltGr's `MODE` among them, while only a
    handful of keys are ever down at once, so a linear scan over a short
    list is cheaper than clearing a 512-bit mask every frame, and accepts
    every scancode SDL can send.
    """

    var _keys: List[Key]

    def __init__(out self):
        self._keys = []

    def set(mut self, key: Key):
        if not self.has(key):
            self._keys.append(key)

    def clear(mut self, key: Key):
        for i in range(len(self._keys)):
            if self._keys[i] == key:
                _ = self._keys.pop(i)
                return

    def test(self, key: Key) -> Bool:
        """Whether `key` is in the set; an either-side modifier is if
        either of its sides is. `Key.NONE` never is, though the set holds
        it while a key SDL has no scancode for is down."""
        if key == Key.NONE:
            return False
        for held in self._keys:
            if key._matches(held):
                return True
        return False

    def has(self, key: Key) -> Bool:
        """Whether exactly `key` was added, `Key.NONE` included."""
        for held in self._keys:
            if held == key:
                return True
        return False

    def clear_all(mut self):
        self._keys.clear()
