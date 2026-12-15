# Gamepad

```mojo
struct Gamepad
```

One gamepad's state for one frame, read as `context.input.gamepad(player)`.

`is_pressed` is true every frame a button is held. `just_pressed` and
`just_released` report the button going down or coming up in this
frame. Name buttons through `GamepadButton`.

Sticks are `Vector`s in screen orientation (y up, like every other
direction in the library), inside the unit circle, so
`position += pad.left_stick * speed * context.time.delta` moves at
`speed` at full tilt and never faster on a diagonal. Each has a radial
dead zone of `STICK_DEAD_ZONE`, rescaled so the stick still eases up
from zero past it: a resting stick reads exactly `Vector.ZERO` rather
than drifting. Triggers are 0 (released) to 1 (pulled all the way), and
also buttons, `GamepadButton.LEFT_TRIGGER`/`RIGHT_TRIGGER`, so "fire on
pull" is `pad.just_pressed(GamepadButton.RIGHT_TRIGGER)`: down from
`TRIGGER_PRESS` and up again below `TRIGGER_RELEASE`, so a trigger held
near halfway doesn't flicker between the two.

A slot that holds no gamepad reads all zero and `connected` False, so a
program can read player two's pad before one is plugged in.
`connected_this_frame` and `disconnected_this_frame` are the edges of
`connected`, true only in the frame the pad arrived or left: the frame
to show "Player 2 joined" or to pause. In the frame a pad leaves, its
slot still has its `name`, so the message can say which.

`events()` lists the frame's presses, releases and axis moves in the
order they came, each with its time, for what the fields lose: a button
tapped twice in one frame, or which of two buttons went down first.

Implements `Copyable`, `Deinitable`, `Movable`, `Writable`.

## Constants

- `STICK_DEAD_ZONE = 0.20000000000000001`: How far a stick moves before it reads anything, as a fraction of full tilt. A resting stick sits up to about a quarter of the way off centre on a worn pad; 0.2 hides that on most without making small moves sluggish.
- `TRIGGER_PRESS = 0.5`: How far a trigger is pulled before it reads as its button down.
- `TRIGGER_RELEASE = 0.40000000000000002`: How far a trigger falls back before its button reads up again: below `TRIGGER_PRESS`, so a pull resting near the line stays one press.

## Fields

- `connected: Bool`: Whether a gamepad is in this slot.
- `connected_this_frame: Bool`: Whether the gamepad arrived in this slot this frame.
- `disconnected_this_frame: Bool`: Whether the gamepad left this slot this frame. Its `name` stays for the frame, so a message can say which pad left.
- `name: String`: The product name, such as "Xbox Series X Controller": for showing, not for telling layouts apart. Empty when the pad reports none.
- `left_stick: Vector`: Where the left stick points, y up, inside the unit circle, with the dead zone applied; `Vector.ZERO` at rest.
- `right_stick: Vector`: Where the right stick points, as `left_stick` does.
- `left_trigger: Float64`: How far the left trigger is pulled, from 0 (released) to 1.
- `right_trigger: Float64`: How far the right trigger is pulled, from 0 (released) to 1.
- `button: GamepadButton`: The most recent button pressed (`GamepadButton.NONE` before any). Kept until the next press.

## Constructors

```mojo
@staticmethod
def __init__(out self)
```

## Methods

### `events`

```mojo
def events(self) -> ref[self._events] List[GamepadEvent]
```

This frame's events for this pad, in the order they came: every press, release and axis move, each with its time. Empty on a frame nothing happened.

The fields say where the frame ended; the events keep what they
lose. A button tapped twice in one frame is two `PRESS`es, though
`just_pressed` is true once, and an `AXIS` event holds the reading
before the dead zone.

### `is_pressed`

```mojo
def is_pressed(self, button: GamepadButton) -> Bool
```

Whether `button` is held right now.

### `just_pressed`

```mojo
def just_pressed(self, button: GamepadButton) -> Bool
```

Whether `button` went down this frame: true once per press.

### `just_released`

```mojo
def just_released(self, button: GamepadButton) -> Bool
```

Whether `button` came up this frame: true once per release.
