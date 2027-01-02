# Gamepad

```mojo
struct Gamepad
```

A gamepad button, for `Input.is_pressed`/`just_pressed`/`just_released`.

Matches SDL's own button numbering. The face buttons are named by
position, not label, because the labels disagree: `SOUTH` is Xbox A,
PlayStation Cross, and Nintendo B alike: the button a thumb rests on, so
the one to confirm with. `BACK`/`START` are the two small centre buttons
(View/Menu, Share/Options, -/+), `GUIDE` the logo button between them.

A wrapped button number rather than a bare `Int`, like `Key`, so a stray
number cannot be passed where a button is expected.

`NONE` is no button, what `Input.gamepad_button()` reads before any press
(SDL's invalid button, since `SOUTH` is 0); it is never down.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `NONE = Gamepad(Int(-1))`
- `SOUTH = Gamepad(Int(0))`
- `EAST = Gamepad(Int(1))`
- `WEST = Gamepad(Int(2))`
- `NORTH = Gamepad(Int(3))`
- `BACK = Gamepad(Int(4))`
- `GUIDE = Gamepad(Int(5))`
- `START = Gamepad(Int(6))`
- `LEFT_STICK = Gamepad(Int(7))`: Clicking the left stick in.
- `RIGHT_STICK = Gamepad(Int(8))`
- `LEFT_SHOULDER = Gamepad(Int(9))`
- `RIGHT_SHOULDER = Gamepad(Int(10))`
- `DPAD_UP = Gamepad(Int(11))`
- `DPAD_DOWN = Gamepad(Int(12))`
- `DPAD_LEFT = Gamepad(Int(13))`
- `DPAD_RIGHT = Gamepad(Int(14))`
- `MISC_1 = Gamepad(Int(15))`: The extra centre button: Xbox Share, PlayStation microphone, Switch capture.
- `RIGHT_PADDLE_1 = Gamepad(Int(16))`
- `LEFT_PADDLE_1 = Gamepad(Int(17))`
- `RIGHT_PADDLE_2 = Gamepad(Int(18))`
- `LEFT_PADDLE_2 = Gamepad(Int(19))`
- `TOUCHPAD = Gamepad(Int(20))`: Pressing the PlayStation touchpad.
- `MISC_2 = Gamepad(Int(21))`
- `MISC_3 = Gamepad(Int(22))`
- `MISC_4 = Gamepad(Int(23))`
- `MISC_5 = Gamepad(Int(24))`
- `MISC_6 = Gamepad(Int(25))`
- `LEFT_TRIGGER = Gamepad(Int(26))`: The left trigger pulled past halfway, read as a button: not one SDL sends, but worked out from `Input.gamepad_left_trigger` so a pull has edges.
- `RIGHT_TRIGGER = Gamepad(Int(27))`: The right trigger pulled past halfway, like `LEFT_TRIGGER`.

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

The button whose constant is `name`, case folded: `"south"`, `"start"`, `"right_trigger"`. A button without a constant is its number, as `name` gives it: `"button_30"`. `None` for an unknown name: for a binding read from a file, where a misspelled constant would have failed to compile.

### `name`

```mojo
def name(self) -> String
```

The button's name, for saving: its constant's in lower case, or its number for a button without one, such as `"button_30"`. `from_name` reads it back.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
