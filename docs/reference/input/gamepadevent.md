# GamepadEvent

```mojo
struct GamepadEvent
```

One thing a gamepad did this frame: a button going down or coming up, a stick or trigger moving, or the pad connecting or disconnecting. `app.input.gamepad_events(player=player)` lists that pad's events in the order they came.

The gamepad's readings say where the frame ended, and the events keep
what they lose: a button tapped twice in one frame is two presses,
and of two buttons pressed in one frame, the one that went down first
comes first in the list.

```mojo
# In `update`: count every tap of the south button.
for event in app.input.gamepad_events():
    if event.is_press(Gamepad.SOUTH):
        self.taps += 1
```

The `is_` methods say what happened. A field the event doesn't use holds
its empty value: `button` is `Gamepad.NONE` but for a press or a release,
and `axis` is `GamepadAxis.NONE` and `value` 0 but for an axis moving.

Implements `Copyable`, `Deinitable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Fields

- `button: Gamepad`: The button that went down or came up, for a press or a release. A trigger pulled past `Input.GAMEPAD_TRIGGER_PRESS` is `Gamepad.LEFT_TRIGGER` or `RIGHT_TRIGGER`.
- `axis: GamepadAxis`: The axis that moved, if one did.
- `value: Float64`: Where the axis moved to: -1 to 1 for a stick, y up, and 0 to 1 for a trigger. It is the reading as the pad sent it, before the stick's dead zone, so it shows every small move.
- `time: Float64`: When it happened, in seconds on the `app.time.real_elapsed` clock: the moment the system saw it, not the moment the frame read it, so it is never later than the frame's `real_elapsed`. It is unaffected by the time scale or pause. One that came while `__init__` was running comes before the clock started, and is negative.

## Methods

### `is_press`

```mojo
def is_press(self) -> Bool
```

Whether this is a button going down, whichever it is.

```mojo
def is_press(self, button: Gamepad) -> Bool
```

Whether this is `button` going down. Whether a button is held now is `Input.is_pressed`.

### `is_release`

```mojo
def is_release(self) -> Bool
```

Whether this is a button coming up, whichever it is, or let go because the window lost focus or the pad disconnected.

```mojo
def is_release(self, button: Gamepad) -> Bool
```

Whether this is `button` coming up.

### `is_axis`

```mojo
def is_axis(self) -> Bool
```

Whether this is a stick or a trigger moving: `axis` says which, and `value` where to.

### `is_connect`

```mojo
def is_connect(self) -> Bool
```

Whether this is the pad being connected.

### `is_disconnect`

```mojo
def is_disconnect(self) -> Bool
```

Whether this is the pad being disconnected. The buttons it held are released first, each with an event of its own.
