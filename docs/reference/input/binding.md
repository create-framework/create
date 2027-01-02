# Binding

```mojo
struct Binding
```

One key or button bound to an action: a `Key`, a `Mouse`, or a `Gamepad`. Each converts to a `Binding`, so `bind` takes them as they are: `bind("jump", Key.SPACE, Gamepad.SOUTH)`.

A trigger is bound as its button, `Gamepad.RIGHT_TRIGGER`, which
is held while the trigger is pulled past `Input.GAMEPAD_TRIGGER_PRESS`,
and the wheel as `Mouse.WHEEL_UP` and the other ways it turns. In an axis
or a vector, both pull by how far they are pulled or turned.

A key binding can need modifiers held with it, a shortcut such as
Ctrl+S: `Binding(Key.S, ctrl=True, by_label=True)`. Each modifier is
either side of the keyboard, as `Key.CTRL` is. When several of a map's
bindings on the same key match, only those needing the most modifiers
count, so Ctrl+S held reads as the action bound to Ctrl+S and not as the
one bound to S.

With `by_label=True`, the key is the one with that label on the user's
keyboard, rather than the one in its place on a US keyboard, as people
expect of a shortcut they know by its letter. It makes no difference to a
key whose label isn't a character, such as `Key.F1`.

To keep one in a settings file, save its `name`, such as `"ctrl+s"` or
`"gamepad_south"`, and read it back with `from_name`. To show one to the
player, use `Input.label`, which knows their keyboard.

It prints as it is written in a `bind`: `Key.SPACE`, or
`Binding(Key.S, ctrl=True)` with modifiers or `by_label`.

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
    by_label: Bool = False,
)
```

A binding to `key`, held with the modifiers given as `True`: `ctrl`, `shift`, `alt`, and `super` (the Windows key on a PC, Command on a Mac). With `by_label`, `key` is the key with that label on the user's keyboard, rather than the one in its place on a US keyboard.

```mojo
@staticmethod
def __init__(out self, button: Mouse)
```

A binding to a mouse button.

```mojo
@staticmethod
def __init__(out self, button: Gamepad)
```

A binding to a gamepad button, on the pad of the player whose map holds it.

## Methods

### `from_name`

```mojo
@staticmethod
def from_name(name: String) -> Optional[Self]
```

The binding called `name`, as `name()` gives it, case folded: a key's name, such as `"space"`, `"page_up"`, or `"/"`, a mouse button's after `mouse_`, such as `"mouse_left"`, or a gamepad button's after `gamepad_`, such as `"gamepad_south"`. A key's modifiers come before it, each followed by a `+`, and `label_` just before the key finds it by its label: `"ctrl+shift+s"`, `"ctrl+label_z"`. Spaces around a part are ignored. `None` for a name that is none of these.

### `name`

```mojo
def name(self) -> String
```

The binding's name, for saving, which `from_name` reads back: `"space"`, `"ctrl+shift+s"`, `"ctrl+label_z"` for a key found by its label, `"mouse_left"`, or `"gamepad_south"`.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
