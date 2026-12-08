# Keyboard

```mojo
struct Keyboard
```

The keyboard's state for one frame, read as `context.keyboard`.

`is_down` is true every frame a key is held. `just_pressed` and
`just_released` report the key going down or coming up in this frame.
`just_typed` also reports repeats while a key is held, so an editing
key like Backspace can keep acting at the system's repeat rate.

`text` is what those keys wrote, as characters rather than keys: shift,
the keyboard layout and any IME already applied. A text field appends
`text` and handles Backspace and the arrows through `just_typed`, as a
`text_field` does.

It is the loop's own `Keyboard`, not a copy: held keys persist in it
from frame to frame, and only the edges and `text` clear. So read it
and don't write it.

Implements `Copyable`, `Deinitable`, `Movable`, `Writable`.

## Fields

- `key: Key`: The most recent key pressed (`Key.NONE` before any). Kept until the next press; auto-repeat of a held key does not count as one.
- `text: String`: The text typed this frame, UTF-8: empty on most frames, several characters when typing outpaces the frame rate.

## Constructors

```mojo
@staticmethod
def __init__(out self)
```

## Methods

### `is_down`

```mojo
def is_down(self, key: Key) -> Bool
```

Whether `key` is held right now: true every frame it stays down.

### `just_pressed`

```mojo
def just_pressed(self, key: Key) -> Bool
```

Whether `key` went down this frame: true once per press.

### `just_released`

```mojo
def just_released(self, key: Key) -> Bool
```

Whether `key` came up this frame: true once per release.

### `just_typed`

```mojo
def just_typed(self, key: Key) -> Bool
```

Whether `key` went down or auto-repeated this frame: true once per press, then at the system's repeat rate while held.
