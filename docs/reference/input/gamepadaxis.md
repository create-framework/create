# GamepadAxis

```mojo
struct GamepadAxis
```

One of a gamepad's analogue axes: a stick's x or y, or a trigger. A `GamepadEvent` of kind `AXIS` names the axis that moved.

`NONE` is no axis, what a `GamepadEvent` of another kind holds.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `NONE = GamepadAxis(Int(-1))`
- `LEFT_X = GamepadAxis(Int(0))`: The left stick, left (-1) to right (1).
- `LEFT_Y = GamepadAxis(Int(1))`: The left stick, down (-1) to up (1).
- `RIGHT_X = GamepadAxis(Int(2))`: The right stick, left (-1) to right (1).
- `RIGHT_Y = GamepadAxis(Int(3))`: The right stick, down (-1) to up (1).
- `LEFT_TRIGGER = GamepadAxis(Int(4))`: The left trigger, released (0) to pulled all the way (1).
- `RIGHT_TRIGGER = GamepadAxis(Int(5))`: The right trigger, released (0) to pulled all the way (1).

## Fields

- `value: Int`

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
