# Binding

```mojo
struct Binding
```

One key or button bound to an action: a `Key`, a `MouseButton` or a `GamepadButton`. Each converts to a `Binding`, so `bind` takes them as they are: `bind("jump", Key.SPACE, GamepadButton.SOUTH)`.

A trigger is bound as its button, `GamepadButton.RIGHT_TRIGGER`, which
is held while the trigger is pulled past `Input.GAMEPAD_TRIGGER_PRESS`.

A key binding can need modifiers held with it, a shortcut such as
Ctrl+S: `Binding(Key.S, ctrl=True)`. Each modifier is either side of
the keyboard, as `Key.CTRL` is. When several of a map's bindings on the
same key match, only those needing the most modifiers count, so Ctrl+S
held reads as the action bound to Ctrl+S and not as the one bound to S.

It prints as it is written in a `bind`: `Key.SPACE`, or
`Binding(Key.S, ctrl=True)` with modifiers.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    key: Key,
    *,
    ctrl: Bool = False,
    shift: Bool = False,
    alt: Bool = False,
    super: Bool = False,
)
```

A binding to `key`, held with the modifiers given as `True`: `ctrl`, `shift`, `alt` and `super` (the Windows key on a PC, Command on a Mac).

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
