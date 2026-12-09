# ActionMap

```mojo
struct ActionMap
```

One player's actions and the keys and buttons bound to them, read as `context.actions(player)`.

An action is read as a device is: `is_down` is true every frame one of
its bindings is held, and `just_pressed` and `just_released` report the
action starting and ending in this frame. Its bindings merge, so
pressing Space while W already holds "jump" is not a second press.

The loop reads the bindings once a frame, before `update`, so an action
bound or unbound during `update` reads its new bindings from the next
frame. A gamepad binding reads the pad of this map's player; a key or
mouse button reads the keyboard or the mouse, whichever map holds it.

Reading an action that was never bound stops the program, naming it,
so a mistyped name is caught at once rather than reading as never
pressed. An action unbound with `unbind` is still known, and reads as
never down.

It prints each action with its bindings:
`ActionMap(jump=[Key.SPACE, GamepadButton.SOUTH])`.

Implements `Copyable`, `Deinitable`, `Movable`, `Writable`.

## Constructors

```mojo
@staticmethod
def __init__(out self)
```

A map with no actions.

## Methods

### `bind`

```mojo
def bind(mut self, action: Action, *bindings: Binding)
```

Bind each of `bindings` to `action`, beside any it already has. A binding it already has is not added twice.

```mojo
# In `create`:
context.actions().bind("jump", Key.SPACE, Key.W, GamepadButton.SOUTH)
```

### `unbind`

```mojo
def unbind(mut self, action: Action)
```

Remove every binding from `action`, which then reads as never down. Binding it again starts from none, which is how a program changes an action's keys.

```mojo
# In `create`: the jump key, read from a settings file.
context.actions().unbind("jump")
context.actions().bind("jump", Key.from_name(name).or_else(Key.SPACE))
```

### `bindings`

```mojo
def bindings(self, action: Action) -> List[Binding]
```

The bindings of `action`, in the order they were bound; empty for an action that was never bound.

### `is_down`

```mojo
def is_down(self, action: Action) -> Bool
```

Whether one of `action`'s bindings is held right now: true every frame it stays down. An action never bound stops the program.

### `just_pressed`

```mojo
def just_pressed(self, action: Action) -> Bool
```

Whether `action` started this frame: true once, however many of its bindings went down. An action never bound stops the program.

### `just_released`

```mojo
def just_released(self, action: Action) -> Bool
```

Whether `action` ended this frame: the last of its held bindings came up. An action never bound stops the program.
