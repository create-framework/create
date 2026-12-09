# Binding

```mojo
struct Binding
```

One key or button bound to an action: a `Key`, a `MouseButton` or a `GamepadButton`. Each converts to a `Binding`, so `bind` takes them as they are: `bind("jump", Key.SPACE, GamepadButton.SOUTH)`.

A trigger is bound as its button, `GamepadButton.RIGHT_TRIGGER`, which
is down while the trigger is pulled past `Gamepad.TRIGGER_PRESS`.

It prints as the key or button it reads, as it is written in a `bind`.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constructors

```mojo
@staticmethod
def __init__(out self, key: Key)
```

A binding to `key`.

```mojo
@staticmethod
def __init__(out self, button: MouseButton)
```

A binding to a mouse button.

```mojo
@staticmethod
def __init__(out self, button: GamepadButton)
```

A binding to a gamepad button, on the pad of the player whose map holds it.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
