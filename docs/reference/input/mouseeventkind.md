# MouseEventKind

```mojo
struct MouseEventKind
```

What happened in a `MouseEvent`: the pointer moving, a button going down or coming up, or the wheel turning. Compare kinds with `==`: `event.kind == MouseEventKind.MOVE`.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `PRESS = MouseEventKind(Int(0))`: A button went down.
- `RELEASE = MouseEventKind(Int(1))`: A button came up, or was let go because the window lost focus.
- `MOVE = MouseEventKind(Int(2))`: The pointer moved.
- `WHEEL = MouseEventKind(Int(3))`: The wheel turned, or a trackpad scrolled.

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
