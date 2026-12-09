# create.input

The input devices `Context` holds: `Keyboard`, `Mouse` and `Gamepad`, the `Key`, `MouseButton` and `GamepadButton` they are read with, and the events each keeps in the order they came (`KeyboardEvent`, `MouseEvent`).

## Types

| Type | Description |
|---|---|
| [`Keyboard`](keyboard.md) | The keyboard's state for one frame, read as `context.keyboard`. |
| [`KeyboardEvent`](keyboardevent.md) | One thing the keyboard did this frame: a key going down, repeating or coming up, or text typed. `context.keyboard.events()` lists them in the order they came. |
| [`KeyboardEventKind`](keyboardeventkind.md) | What happened in a `KeyboardEvent`: a key going down, repeating or coming up, or text typed. Compare kinds with `==`: `event.kind == KeyboardEventKind.TEXT`. |
| [`Key`](key.md) | A key by its position on the keyboard, what the `Keyboard` queries take: `context.keyboard.is_down(Key.UP)`. |
| [`Mouse`](mouse.md) | The mouse's state for one frame, read as `context.mouse`. |
| [`MouseEvent`](mouseevent.md) | One thing the mouse did this frame: the pointer moving, a button going down or coming up, or the wheel turning. `context.mouse.events()` lists them in the order they came. |
| [`MouseEventKind`](mouseeventkind.md) | What happened in a `MouseEvent`: the pointer moving, a button going down or coming up, or the wheel turning. Compare kinds with `==`: `event.kind == MouseEventKind.MOVE`. |
| [`MouseButton`](mousebutton.md) | A mouse button, for `Mouse.is_down`/`just_pressed`/`just_released`. |
| [`Gamepad`](gamepad.md) | One gamepad's state for one frame, read as `context.gamepad(player)`. |
| [`GamepadButton`](gamepadbutton.md) | A gamepad button, for `Gamepad.is_down`/`just_pressed`/`just_released`. |
