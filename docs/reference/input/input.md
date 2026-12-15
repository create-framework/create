# Input

```mojo
struct Input
```

The run's input: the keyboard, the mouse, every player's gamepad and actions, and the input settings, such as the mouse lock, text input and the clipboard.

Before each `update`, the loop folds the frame's events into the
devices and reads every player's actions from them, so all of it is
settled for the whole frame.

Implements `Copyable`, `Deinitable`, `Movable`.

## Fields

- `keyboard: Keyboard`: The keyboard: keys and typed text. The run loop folds each frame's events into it before `update`, so it is settled for the whole frame. Read it, don't write it: the loop carries it into the next frame.
- `mouse: Mouse`: The mouse: position, buttons and wheel, in screen space. Settled before `update` and carried between frames, like `keyboard`.

## Constructors

```mojo
@staticmethod
def __init__(out self)
```

## Methods

### `gamepad`

```mojo
def gamepad(self, player: Int = Int(0)) -> Gamepad
```

Player `player`'s gamepad, a copy of its state this frame: player one is 0, the default, so a one-player program needs no argument.

Each pad takes the lowest free slot as it connects and keeps it until
it disconnects. A slot no pad holds reads as a disconnected
`Gamepad()`, all zero and nothing down, so a program needs no check
first. A negative `player` stops the program.

### `actions`

```mojo
def actions[mut: Bool, origin: Origin[mut=mut], //](
    ref[origin] self,
    player: Int = Int(0),
) -> ref[origin._actions["element"]] ActionMap
```

Player `player`'s actions, to bind keys and buttons to and to read: player one is 0, the default, so a one-player program needs no argument.

```mojo
# In `create`:
context.input.actions().bind("jump", Key.SPACE, GamepadButton.SOUTH)

# In `update`:
if context.input.actions().just_pressed("jump"):
    self.jump()
```

A gamepad binding reads this player's pad, `gamepad(player)`; a key
or mouse button reads the keyboard or the mouse. Every player
starts with the built-in actions (see `Action`): player 0's with
their keys, and every player's with their gamepad buttons.

It reads through any `Input`, so a function that takes the input
without `mut` can read actions too; binding needs `mut`. A `mut`
input makes a player's actions the first time they are asked for.
One without `mut` can't, so asking it for a player's actions that
nothing has made yet stops the program, as a negative `player`
does.

### `rumble`

```mojo
def rumble(
    mut self,
    seconds: Number,
    low_frequency: Number = SIMD(1),
    high_frequency: Number = SIMD(1),
    player: Int = Int(0),
)
```

Shake player `player`'s gamepad for `seconds`.

Most pads have two motors: `low_frequency` is the heavy one, a thud
or an engine, and `high_frequency` the light buzz; each is 0 (off) to
1 (full). Both at full by default, so `context.input.rumble(0.2)` is
a short jolt. A new rumble replaces the one running, so
`context.input.rumble(0, 0, 0)` stops it early. Sent after `update`
returns; a pad without motors, an empty slot and a headless run
ignore it.

### `is_mouse_locked`

```mojo
def is_mouse_locked(self) -> Bool
```

Whether the program has asked to lock the mouse pointer. Starts off and reads back as soon as `set_mouse_locked` returns. The loop applies the request to the window with the frame it was made in.

### `set_mouse_locked`

```mojo
def set_mouse_locked(mut self, enabled: Bool)
```

Lock the pointer to the window, for a first-person camera or an endless drag: it is hidden and held in place, and the mouse reports only `mouse.movement`, which keeps counting where a free pointer would stop at the screen's edge. `False` lets it go.

Applied with the frame it is set in. Unlock it for a pause menu,
where the pointer is needed again. A headless run, and a video
driver without a pointer, ignore it. For a fixed choice,
`lock_mouse()` and `unlock_mouse()` read better.

### `lock_mouse`

```mojo
def lock_mouse(mut self)
```

Lock the pointer to the window: it is hidden and held in place, and the mouse reports only `mouse.movement`. Applied with the frame it is set in. See `set_mouse_locked`.

### `unlock_mouse`

```mojo
def unlock_mouse(mut self)
```

Let the pointer go again, as it is by default: shown, and free to leave the window. Applied with the frame it is set in.

### `is_text_input_enabled`

```mojo
def is_text_input_enabled(self) -> Bool
```

Whether the window is asked to take typed text. Starts off.

### `set_text_input_enabled`

```mojo
def set_text_input_enabled(mut self, enabled: Bool)
```

Take typed text, or stop.

Off by default. Switch it on to read `keyboard.text` in a windowed
run. A `TextField` with focus takes typed text whatever this says,
and leaves it as the program set it when focus moves away. While
text input is on, the system may show an input method's composition
window or an on-screen keyboard.

Applied with the frame it is set in. A headless run ignores it:
there, text is whatever the program feeds in. For a fixed choice,
`enable_text_input()` and `disable_text_input()` read better.

### `enable_text_input`

```mojo
def enable_text_input(mut self)
```

Take typed text, to read `keyboard.text` in a windowed run. Applied with the frame it is set in. See `set_text_input_enabled`.

### `disable_text_input`

```mojo
def disable_text_input(mut self)
```

Stop taking typed text, as by default. A `TextField` with focus still takes it. Applied with the frame it is set in.

### `clipboard`

```mojo
def clipboard(self) -> String
```

The system clipboard's text, empty when it holds none.

Read as it changes, so this costs nothing and is the same all frame:
another program's copy shows from the next frame. A headless run has
a clipboard of its own, empty to start.

### `set_clipboard`

```mojo
def set_clipboard(mut self, text: String)
```

Put `text` on the system clipboard, for pasting anywhere.

Reads back at once; the windowed loops hand it to the system with
the frame it is set in.
