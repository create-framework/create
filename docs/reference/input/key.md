# Key

```mojo
struct Key
```

A key by its position on the keyboard, what `Input`'s presses take: `app.input.is_pressed(Key.UP)`.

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

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `NONE = Key(Int(0))`
- `LEFT_CTRL = Key(Int(224))`
- `RIGHT_CTRL = Key(Int(228))`
- `LEFT_SHIFT = Key(Int(225))`
- `RIGHT_SHIFT = Key(Int(229))`
- `LEFT_ALT = Key(Int(226))`
- `RIGHT_ALT = Key(Int(230))`
- `LEFT_SUPER = Key(Int(227))`
- `RIGHT_SUPER = Key(Int(231))`
- `CTRL = Key(Int(-1))`
- `SHIFT = Key(Int(-2))`
- `ALT = Key(Int(-3))`
- `SUPER = Key(Int(-4))`
- `UP = Key(Int(82))`
- `DOWN = Key(Int(81))`
- `LEFT = Key(Int(80))`
- `RIGHT = Key(Int(79))`
- `INSERT = Key(Int(73))`
- `HOME = Key(Int(74))`
- `PAGE_UP = Key(Int(75))`
- `PAGE_DOWN = Key(Int(78))`
- `END = Key(Int(77))`
- `ENTER = Key(Int(40))`
- `ESCAPE = Key(Int(41))`
- `BACKSPACE = Key(Int(42))`
- `TAB = Key(Int(43))`
- `SPACE = Key(Int(44))`
- `DELETE = Key(Int(76))`
- `CAPS_LOCK = Key(Int(57))`
- `F1 = Key(Int(58))`
- `F2 = Key(Int(59))`
- `F3 = Key(Int(60))`
- `F4 = Key(Int(61))`
- `F5 = Key(Int(62))`
- `F6 = Key(Int(63))`
- `F7 = Key(Int(64))`
- `F8 = Key(Int(65))`
- `F9 = Key(Int(66))`
- `F10 = Key(Int(67))`
- `F11 = Key(Int(68))`
- `F12 = Key(Int(69))`
- `F13 = Key(Int(104))`
- `F14 = Key(Int(105))`
- `F15 = Key(Int(106))`
- `F16 = Key(Int(107))`
- `F17 = Key(Int(108))`
- `F18 = Key(Int(109))`
- `F19 = Key(Int(110))`
- `F20 = Key(Int(111))`
- `F21 = Key(Int(112))`
- `F22 = Key(Int(113))`
- `F23 = Key(Int(114))`
- `F24 = Key(Int(115))`
- `PRINT_SCREEN = Key(Int(70))`
- `SCROLL_LOCK = Key(Int(71))`
- `PAUSE = Key(Int(72))`
- `NUM_LOCK = Key(Int(83))`
- `MENU = Key(Int(101))`
- `A = Key(Int(4))`
- `B = Key(Int(5))`
- `C = Key(Int(6))`
- `D = Key(Int(7))`
- `E = Key(Int(8))`
- `F = Key(Int(9))`
- `G = Key(Int(10))`
- `H = Key(Int(11))`
- `I = Key(Int(12))`
- `J = Key(Int(13))`
- `K = Key(Int(14))`
- `L = Key(Int(15))`
- `M = Key(Int(16))`
- `N = Key(Int(17))`
- `O = Key(Int(18))`
- `P = Key(Int(19))`
- `Q = Key(Int(20))`
- `R = Key(Int(21))`
- `S = Key(Int(22))`
- `T = Key(Int(23))`
- `U = Key(Int(24))`
- `V = Key(Int(25))`
- `W = Key(Int(26))`
- `X = Key(Int(27))`
- `Y = Key(Int(28))`
- `Z = Key(Int(29))`
- `ONE = Key(Int(30))`
- `TWO = Key(Int(31))`
- `THREE = Key(Int(32))`
- `FOUR = Key(Int(33))`
- `FIVE = Key(Int(34))`
- `SIX = Key(Int(35))`
- `SEVEN = Key(Int(36))`
- `EIGHT = Key(Int(37))`
- `NINE = Key(Int(38))`
- `ZERO = Key(Int(39))`
- `MINUS = Key(Int(45))`
- `EQUALS = Key(Int(46))`
- `LEFT_BRACKET = Key(Int(47))`
- `RIGHT_BRACKET = Key(Int(48))`
- `BACKSLASH = Key(Int(49))`
- `SEMICOLON = Key(Int(51))`
- `APOSTROPHE = Key(Int(52))`
- `GRAVE = Key(Int(53))`
- `COMMA = Key(Int(54))`
- `PERIOD = Key(Int(55))`
- `SLASH = Key(Int(56))`
- `NON_US_BACKSLASH = Key(Int(100))`
- `NUMPAD_ONE = Key(Int(89))`
- `NUMPAD_TWO = Key(Int(90))`
- `NUMPAD_THREE = Key(Int(91))`
- `NUMPAD_FOUR = Key(Int(92))`
- `NUMPAD_FIVE = Key(Int(93))`
- `NUMPAD_SIX = Key(Int(94))`
- `NUMPAD_SEVEN = Key(Int(95))`
- `NUMPAD_EIGHT = Key(Int(96))`
- `NUMPAD_NINE = Key(Int(97))`
- `NUMPAD_ZERO = Key(Int(98))`
- `NUMPAD_DIVIDE = Key(Int(84))`
- `NUMPAD_MULTIPLY = Key(Int(85))`
- `NUMPAD_MINUS = Key(Int(86))`
- `NUMPAD_PLUS = Key(Int(87))`
- `NUMPAD_ENTER = Key(Int(88))`
- `NUMPAD_PERIOD = Key(Int(99))`
- `NUMPAD_EQUALS = Key(Int(103))`

## Fields

- `value: Int`

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

## Methods

### `from_name`

```mojo
@staticmethod
def from_name(name: String) -> Optional[Self]
```

The key whose constant is `name`, case folded: `"up"`, `"page_up"`, `"f1"`, `"left_ctrl"`, `"a"`, `"zero"`, `"slash"`. A single character is the key that types it unshifted on a US layout, so `"/"`, `"7"`, and `"A"` work too, and a key without a constant is its number, as `name` gives it: `"key_135"`. `None` for an unknown name.

### `name`

```mojo
def name(self) -> String
```

The key's name, for saving: its constant's in lower case, such as `"space"` or `"page_up"`, or its number for a key without one, such as `"key_135"`. `from_name` reads it back.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
