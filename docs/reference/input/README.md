# create.input

The run's input, `Input`, which `App` holds: every key, mouse button, gamepad button, and action, read with one call whatever the device, the devices' readings, and the input settings. Beside it, the `Key`, `Mouse`, and `Gamepad` presses are read with, the events each device keeps in the order they came (`KeyboardEvent`, `MouseEvent`, `GamepadEvent`), and what actions are bound with: `Action`, `Binding`, `GamepadAxis`, and `Stick`.

## Types

| Type | Description |
|---|---|
| [`Input`](input.md) | The run's input: every key, mouse button, gamepad button, and action, the mouse's and the gamepads' readings, the typed text, and the input settings, such as the mouse lock, text input, and the clipboard. Read as `app.input`. |
| [`KeyboardEvent`](keyboardevent.md) | One thing the keyboard did this frame: a key going down, repeating, or coming up, or text typed. `app.input.keyboard_events()` lists them in the order they came. |
| [`Key`](key.md) | A key by its position on the keyboard, what `Input`'s presses take: `app.input.is_pressed(Key.UP)`. |
| [`MouseEvent`](mouseevent.md) | One thing the mouse did this frame: the pointer moving, a button going down or coming up, or the wheel turning. `app.input.mouse_events()` lists them in the order they came. |
| [`Mouse`](mouse.md) | A mouse button, for `Input.is_pressed`/`just_pressed`/`just_released`. |
| [`GamepadAxis`](gamepadaxis.md) | One of a gamepad's analogue axes: a stick's x or y, or a trigger. A `GamepadEvent` for an axis names the one that moved, and `Input.bind_axis` takes one as what an axis action reads, from -1 to 1. |
| [`GamepadEvent`](gamepadevent.md) | One thing a gamepad did this frame: a button going down or coming up, a stick or trigger moving, or the pad connecting or disconnecting. `app.input.gamepad_events(player=player)` lists that pad's events in the order they came. |
| [`Gamepad`](gamepad.md) | A gamepad button, for `Input.is_pressed`/`just_pressed`/`just_released`. |
| [`Action`](action.md) | A name for something the player does, such as "jump", which keys and buttons are bound to with `app.input.bind`. |
| [`Binding`](binding.md) | One key or button bound to an action: a `Key`, a `Mouse`, or a `Gamepad`. Each converts to a `Binding`, so `bind` takes them as they are: `bind("jump", Key.SPACE, Gamepad.SOUTH)`. |
| [`Stick`](stick.md) | One of a gamepad's two sticks, for `Input.bind_vector`: the stick whose position the action reads, as `Input.gamepad_left_stick` and `gamepad_right_stick` do. |
