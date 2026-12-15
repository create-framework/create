# create.input

The run's input, `Input`, which `Context` holds: every key, mouse button, gamepad button and action, read with one call whatever the device, the devices' readings, and the input settings. Beside it, the `Key`, `MouseButton` and `GamepadButton` presses are read with, the events each device keeps in the order they came (`KeyboardEvent`, `MouseEvent`, `GamepadEvent`), and what actions are bound with: `Action`, `Binding`, `GamepadAxis` and `Stick`.

## Types

| Type | Description |
|---|---|
| [`Input`](input.md) | The run's input: every key, mouse button, gamepad button and action, the mouse's and the gamepads' readings, the typed text, and the input settings, such as the mouse lock, text input and the clipboard. Read as `context.input`. |
| [`KeyboardEvent`](keyboardevent.md) | One thing the keyboard did this frame: a key going down, repeating or coming up, or text typed. `context.input.keyboard_events()` lists them in the order they came. |
| [`KeyboardEventKind`](keyboardeventkind.md) | What happened in a `KeyboardEvent`: a key going down, repeating or coming up, or text typed. Compare kinds with `==`: `event.kind == KeyboardEventKind.TEXT`. |
| [`Key`](key.md) | A key by its position on the keyboard, what `Input`'s presses take: `context.input.is_pressed(Key.UP)`. |
| [`MouseEvent`](mouseevent.md) | One thing the mouse did this frame: the pointer moving, a button going down or coming up, or the wheel turning. `context.input.mouse_events()` lists them in the order they came. |
| [`MouseEventKind`](mouseeventkind.md) | What happened in a `MouseEvent`: the pointer moving, a button going down or coming up, or the wheel turning. Compare kinds with `==`: `event.kind == MouseEventKind.MOVE`. |
| [`MouseButton`](mousebutton.md) | A mouse button, for `Input.is_pressed`/`just_pressed`/`just_released`. |
| [`GamepadAxis`](gamepadaxis.md) | One of a gamepad's analogue axes: a stick's x or y, or a trigger. A `GamepadEvent` of kind `AXIS` names the axis that moved, and `Input.bind_axis` takes one as what an axis action reads, from -1 to 1. |
| [`GamepadEvent`](gamepadevent.md) | One thing a gamepad did this frame: a button going down or coming up, or a stick or trigger moving. `context.input.gamepad_events(player=player)` lists that pad's events in the order they came. |
| [`GamepadEventKind`](gamepadeventkind.md) | What happened in a `GamepadEvent`: a button going down or coming up, or an axis moving. Compare kinds with `==`: `event.kind == GamepadEventKind.AXIS`. |
| [`GamepadButton`](gamepadbutton.md) | A gamepad button, for `Input.is_pressed`/`just_pressed`/`just_released`. |
| [`Action`](action.md) | A name for something the player does, such as "jump", which keys and buttons are bound to with `context.input.bind`. |
| [`Binding`](binding.md) | One key or button bound to an action: a `Key`, a `MouseButton` or a `GamepadButton`. Each converts to a `Binding`, so `bind` takes them as they are: `bind("jump", Key.SPACE, GamepadButton.SOUTH)`. |
| [`Stick`](stick.md) | One of a gamepad's two sticks, for `Input.bind_vector`: the stick whose position the action reads, as `Input.gamepad_left_stick` and `gamepad_right_stick` do. |
