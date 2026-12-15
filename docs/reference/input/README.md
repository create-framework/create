# create.input

The input devices `Context` holds: `Keyboard`, `Mouse` and `Gamepad`, the `Key`, `MouseButton` and `GamepadButton` they are read with, and the events each keeps in the order they came (`KeyboardEvent`, `MouseEvent`, `GamepadEvent`); and the actions read from them: `Action`, `Binding` and each player's `ActionMap`.

## Types

| Type | Description |
|---|---|
| [`Keyboard`](keyboard.md) | The keyboard's state for one frame, read as `context.keyboard`. |
| [`KeyboardEvent`](keyboardevent.md) | One thing the keyboard did this frame: a key going down, repeating or coming up, or text typed. `context.keyboard.events()` lists them in the order they came. |
| [`KeyboardEventKind`](keyboardeventkind.md) | What happened in a `KeyboardEvent`: a key going down, repeating or coming up, or text typed. Compare kinds with `==`: `event.kind == KeyboardEventKind.TEXT`. |
| [`Key`](key.md) | A key by its position on the keyboard, what the `Keyboard` queries take: `context.keyboard.is_pressed(Key.UP)`. |
| [`Mouse`](mouse.md) | The mouse's state for one frame, read as `context.mouse`. |
| [`MouseEvent`](mouseevent.md) | One thing the mouse did this frame: the pointer moving, a button going down or coming up, or the wheel turning. `context.mouse.events()` lists them in the order they came. |
| [`MouseEventKind`](mouseeventkind.md) | What happened in a `MouseEvent`: the pointer moving, a button going down or coming up, or the wheel turning. Compare kinds with `==`: `event.kind == MouseEventKind.MOVE`. |
| [`MouseButton`](mousebutton.md) | A mouse button, for `Mouse.is_pressed`/`just_pressed`/`just_released`. |
| [`Gamepad`](gamepad.md) | One gamepad's state for one frame, read as `context.gamepad(player)`. |
| [`GamepadAxis`](gamepadaxis.md) | One of a gamepad's analogue axes: a stick's x or y, or a trigger. A `GamepadEvent` of kind `AXIS` names the axis that moved, and `ActionMap.bind_axis` takes one as what an axis action reads, from -1 to 1. |
| [`GamepadEvent`](gamepadevent.md) | One thing a gamepad did this frame: a button going down or coming up, or a stick or trigger moving. `context.gamepad(player).events()` lists that pad's events in the order they came. |
| [`GamepadEventKind`](gamepadeventkind.md) | What happened in a `GamepadEvent`: a button going down or coming up, or an axis moving. Compare kinds with `==`: `event.kind == GamepadEventKind.AXIS`. |
| [`GamepadButton`](gamepadbutton.md) | A gamepad button, for `Gamepad.is_pressed`/`just_pressed`/`just_released`. |
| [`Action`](action.md) | A name for something the player does, such as "jump", which keys and buttons are bound to with `context.actions().bind`. |
| [`Binding`](binding.md) | One key or button bound to an action: a `Key`, a `MouseButton` or a `GamepadButton`. Each converts to a `Binding`, so `bind` takes them as they are: `bind("jump", Key.SPACE, GamepadButton.SOUTH)`. |
| [`ActionMap`](actionmap.md) | One player's actions and the keys, buttons and sticks bound to them, read as `context.actions(player)`. |
| [`Stick`](stick.md) | One of a gamepad's two sticks, for `ActionMap.bind_vector`: the stick whose position the action reads, as `Gamepad.left_stick` and `right_stick` do. |
