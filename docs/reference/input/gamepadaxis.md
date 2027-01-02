# GamepadAxis

```mojo
struct GamepadAxis
```

One of a gamepad's analogue axes: a stick's x or y, or a trigger. A `GamepadEvent` for an axis names the one that moved, and `Input.bind_axis` takes one as what an axis action reads, from -1 to 1.

`LEFT_X` and `RIGHT_X` are a stick's sideways position, positive to the
right, and `LEFT_Y` and `RIGHT_Y` its upwards position, positive up, as
`Input.gamepad_left_stick` reads them. `LEFT_TRIGGER` and `RIGHT_TRIGGER` read
from 0 (released) to 1 (pulled all the way). `NONE` is no axis, what a
`GamepadEvent` for a button holds.

`from_name` maps an axis's name (`"left_x"`, `"right_trigger"`) to it,
for a binding read from a file.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `NONE = GamepadAxis(Int(-1))`
- `LEFT_X = GamepadAxis(Int(0))`: The left stick, left (-1) to right (1).
- `LEFT_Y = GamepadAxis(Int(1))`: The left stick, down (-1) to up (1).
- `RIGHT_X = GamepadAxis(Int(2))`: The right stick, left (-1) to right (1).
- `RIGHT_Y = GamepadAxis(Int(3))`: The right stick, down (-1) to up (1).
- `LEFT_TRIGGER = GamepadAxis(Int(4))`: The left trigger, released (0) to pulled all the way (1).
- `RIGHT_TRIGGER = GamepadAxis(Int(5))`: The right trigger, released (0) to pulled all the way (1).

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

The axis numbered `value`, from -1 to 5 in the order of the constants, where -1 is `NONE`. Any other number stops the program.

## Methods

### `value`

```mojo
def value(self) -> Int
```

The axis's number, which `GamepadAxis(value)` turns back into it.

### `from_name`

```mojo
@staticmethod
def from_name(name: String) -> Optional[Self]
```

The axis whose constant is `name`, case folded: `"left_x"`, `"right_trigger"`. `None` for an unknown name, and for `"none"`, which names no axis.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
