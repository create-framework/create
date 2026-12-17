# KeyboardEventKind

```mojo
struct KeyboardEventKind
```

What happened in a `KeyboardEvent`: a key going down, repeating, or coming up, or text typed. Compare kinds with `==`: `event.kind == KeyboardEventKind.TEXT`.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `PRESS = KeyboardEventKind(Int(0))`: A key went down.
- `REPEAT = KeyboardEventKind(Int(1))`: A held key repeated, at the system's repeat rate.
- `RELEASE = KeyboardEventKind(Int(2))`: A key came up, or was let go because the window lost focus.
- `TEXT = KeyboardEventKind(Int(3))`: Text was typed: the event's `text` holds it.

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
