# GamepadEventKind

```mojo
struct GamepadEventKind
```

What happened in a `GamepadEvent`: a button going down or coming up, or an axis moving. Compare kinds with `==`: `event.kind == GamepadEventKind.AXIS`.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `PRESS = GamepadEventKind(Int(0))`: A button went down, or a trigger was pulled past `Input.GAMEPAD_TRIGGER_PRESS`.
- `RELEASE = GamepadEventKind(Int(1))`: A button came up, or was let go because the window lost focus or the pad was unplugged.
- `AXIS = GamepadEventKind(Int(2))`: A stick or a trigger moved.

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
