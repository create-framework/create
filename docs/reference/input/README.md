# create.input

The run's input (`Input`), which `Context` holds, and the devices it gathers: `Keyboard`, `Mouse` and `Gamepad`, the `Key`, `MouseButton` and `GamepadButton` they are read with, and the events each keeps in the order they came (`KeyboardEvent`, `MouseEvent`, `GamepadEvent`); and the actions read from them: `Action`, `Binding` and each player's `ActionMap`.

## Types

| Type | Description |
|---|---|
| [`Keyboard`](keyboard.md) | The keyboard's state for one frame, read as `context.input.keyboard`. |
| [`KeyboardEvent`](keyboardevent.md) | One thing the keyboard did this frame: a key going down, repeating or coming up, or text typed. `context.input.keyboard.events()` lists them in the order they came. |
| [`KeyboardEventKind`](keyboardeventkind.md) | What happened in a `KeyboardEvent`: a key going down, repeating or coming up, or text typed. Compare kinds with `==`: `event.kind == KeyboardEventKind.TEXT`. |
| [`Key`](key.md) | A key by its position on the keyboard, what the `Keyboard` queries take: `context.input.keyboard.is_pressed(Key.UP)`. |
| [`Mouse`](mouse.md) | The mouse's state for one frame, read as `context.input.mouse`. |
| [`MouseEvent`](mouseevent.md) | One thing the mouse did this frame: the pointer moving, a button going down or coming up, or the wheel turning. `context.input.mouse.events()` lists them in the order they came. |
| [`MouseEventKind`](mouseeventkind.md) | What happened in a `MouseEvent`: the pointer moving, a button going down or coming up, or the wheel turning. Compare kinds with `==`: `event.kind == MouseEventKind.MOVE`. |
| [`MouseButton`](mousebutton.md) | A mouse button, for `Mouse.is_pressed`/`just_pressed`/`just_released`. |
| [`Gamepad`](gamepad.md) | One gamepad's state for one frame, read as `context.input.gamepad(player)`. |
| [`GamepadAxis`](gamepadaxis.md) | One of a gamepad's analogue axes: a stick's x or y, or a trigger. A `GamepadEvent` of kind `AXIS` names the axis that moved, and `ActionMap.bind_axis` takes one as what an axis action reads, from -1 to 1. |
| [`GamepadEvent`](gamepadevent.md) | One thing a gamepad did this frame: a button going down or coming up, or a stick or trigger moving. `context.input.gamepad(player).events()` lists that pad's events in the order they came. |
| [`GamepadEventKind`](gamepadeventkind.md) | What happened in a `GamepadEvent`: a button going down or coming up, or an axis moving. Compare kinds with `==`: `event.kind == GamepadEventKind.AXIS`. |
| [`GamepadButton`](gamepadbutton.md) | A gamepad button, for `Gamepad.is_pressed`/`just_pressed`/`just_released`. |
| [`Action`](action.md) | A name for something the player does, such as "jump", which keys and buttons are bound to with `context.input.actions().bind`. |
| [`Binding`](binding.md) | One key or button bound to an action: a `Key`, a `MouseButton` or a `GamepadButton`. Each converts to a `Binding`, so `bind` takes them as they are: `bind("jump", Key.SPACE, GamepadButton.SOUTH)`. |
| [`ActionMap`](actionmap.md) | One player's actions and the keys, buttons and sticks bound to them, read as `context.input.actions(player)`. |
| [`Stick`](stick.md) | One of a gamepad's two sticks, for `ActionMap.bind_vector`: the stick whose position the action reads, as `Gamepad.left_stick` and `right_stick` do. |
| [`Input`](input.md) | The run's input: the keyboard, the mouse, every player's gamepad and actions, and the input settings, such as the mouse lock, text input and the clipboard. |
