# Clickable

```mojo
trait Clickable
```

A widget the mouse presses. `is_down` reports whether it is held. `just_pressed` and `just_released` report events from its most recent `update`.

Implements `Hoverable`.

## Methods

### `just_pressed`

```mojo
def just_pressed(self) -> Bool
```

Whether the left button went down over it this frame.

### `is_down`

```mojo
def is_down(self) -> Bool
```

Whether it is held: pressed on it, and the button not let go since, wherever the pointer has moved.

### `just_released`

```mojo
def just_released(self) -> Bool
```

Whether it was clicked this frame: let go over it, after being pressed on it. A press that starts elsewhere doesn't count. In a `UI`, a widget that Enter, Space or a gamepad's south button press as a click does (a button, checkbox, switch or dropdown) reports that too.
