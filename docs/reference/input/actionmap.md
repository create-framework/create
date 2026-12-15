# ActionMap

```mojo
struct ActionMap
```

One player's actions and the keys, buttons and sticks bound to them, read as `context.input.actions(player)`.

An action bound with `bind` is read as a device is: `is_pressed` is true
every frame one of its bindings is held, and `just_pressed` and
`just_released` report the action starting and ending in this frame.
Its bindings merge, so pressing Space while W already holds "jump" is
not a second press.

An action bound with `bind_axis` is read as a number from -1 to 1 with
`axis`, and one bound with `bind_vector` as a `Vector` inside the unit
circle with `vector`: keys and a gamepad's sticks or triggers merged,
which is how a game reads movement.

The loop reads the bindings once a frame, before `update`, so an action
bound or unbound during `update` reads its new bindings from the next
frame. A gamepad binding reads the pad of this map's player; a key or
mouse button reads the keyboard or the mouse, whichever map holds it.

Reading an action that was never bound stops the program, naming it,
so a mistyped name is caught at once rather than reading as never
pressed. So does reading an action in a way it isn't bound for, such as
`is_pressed` on a vector, and binding an action in another way than it is
bound already. An action unbound with `unbind` is still known, reads as
never down, and can be bound again in any way; a built-in action only
as buttons, since the run and a `UI` read it so.

Every map starts with the built-in actions (see `Action`): player 0's
with their keys, such as `Action.FULLSCREEN` on F11 and Alt+Enter and
`Action.UI_NEXT` on Tab, and every player's with their gamepad
buttons, such as `Action.UI_ACCEPT` on the south button.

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

Bind each of `bindings` to `action`, beside any it already has. A binding it already has is not added twice. An action bound as an axis or a vector stops the program: unbind it first.

```mojo
# In `create`:
context.input.actions().bind("jump", Key.SPACE, Key.W, GamepadButton.SOUTH)
```

### `bind_axis`

```mojo
def bind_axis(
    mut self,
    action: Action,
    *,
    negative: Binding = Binding(Key.NONE, ctrl=False, shift=False, alt=False, super=False),
    positive: Binding = Binding(Key.NONE, ctrl=False, shift=False, alt=False, super=False),
    gamepad_axis: Optional[GamepadAxis] = None,
)
```

Bind `action` as an axis, read with `axis` as a number from -1 to 1: `negative` held reads -1, `positive` held reads 1, and `gamepad_axis` adds how far a stick is pushed or a trigger pulled. Each is optional, and a call adds to what `action` already has, so a second call binds more keys. An action bound as buttons or a vector stops the program: unbind it first. So does a built-in action, which is always bound as buttons.

```mojo
# In `create`: Q and E, or the right stick's sideways push, turn.
context.input.actions().bind_axis(
    "turn", negative=Key.Q, positive=Key.E, gamepad_axis=GamepadAxis.RIGHT_X
)
```

### `bind_vector`

```mojo
def bind_vector(
    mut self,
    action: Action,
    *,
    left: Binding = Binding(Key.NONE, ctrl=False, shift=False, alt=False, super=False),
    right: Binding = Binding(Key.NONE, ctrl=False, shift=False, alt=False, super=False),
    down: Binding = Binding(Key.NONE, ctrl=False, shift=False, alt=False, super=False),
    up: Binding = Binding(Key.NONE, ctrl=False, shift=False, alt=False, super=False),
    stick: Optional[Stick] = None,
)
```

Bind `action` as a vector, read with `vector` as a `Vector` inside the unit circle: each of `left`, `right`, `down` and `up` held pulls it that way, and `stick` adds where that stick points. Each is optional, and a call adds to what `action` already has, so a second call binds the arrows beside WASD. An action bound as buttons or an axis stops the program: unbind it first. So does a built-in action, which is always bound as buttons.

```mojo
# In `create`: WASD, the arrows or the left stick move.
context.input.actions().bind_vector(
    "move", left=Key.A, right=Key.D, down=Key.S, up=Key.W, stick=Stick.LEFT
)
context.input.actions().bind_vector(
    "move", left=Key.LEFT, right=Key.RIGHT, down=Key.DOWN, up=Key.UP
)
```

### `unbind`

```mojo
def unbind(mut self, action: Action)
```

Remove every binding from `action`, which then reads as never down, or as zero. Binding it again starts from none, in any way (a built-in action only as buttons), which is how a program changes an action's keys.

```mojo
# In `create`: the jump key, read from a settings file.
context.input.actions().unbind("jump")
context.input.actions().bind("jump", Key.from_name(name).or_else(Key.SPACE))
```

### `bindings`

```mojo
def bindings(self, action: Action) -> List[Binding]
```

The keys and buttons bound to `action`, in the order they were bound; empty for an action that was never bound. A stick or a gamepad axis is not a `Binding`, so it isn't listed.

### `is_pressed`

```mojo
def is_pressed(self, action: Action) -> Bool
```

Whether one of `action`'s bindings is held right now: true every frame it stays down. An action never bound, or bound as an axis or a vector, stops the program.

### `just_pressed`

```mojo
def just_pressed(self, action: Action) -> Bool
```

Whether `action` started this frame: true once, however many of its bindings went down. An action never bound, or bound as an axis or a vector, stops the program.

### `just_released`

```mojo
def just_released(self, action: Action) -> Bool
```

Whether `action` ended this frame: the last of its held bindings came up. An action never bound, or bound as an axis or a vector, stops the program.

### `axis`

```mojo
def axis(self, action: Action) -> Float64
```

The axis `action` reads this frame, from -1 to 1: the keys held and the gamepad axes added up, and capped at -1 and 1. Opposite keys held together cancel out. An action never bound, or not bound as an axis, stops the program.

### `vector`

```mojo
def vector(self, action: Action) -> Vector
```

The vector `action` reads this frame: the keys held and the sticks added up, and shortened to a magnitude of 1 if longer, so two keys held on a diagonal move no faster than one. Use it as a velocity's direction: `position + context.input.actions().vector("move") * speed * delta`. An action never bound, or not bound as a vector, stops the program.
