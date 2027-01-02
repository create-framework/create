# KeyboardEvent

```mojo
struct KeyboardEvent
```

One thing the keyboard did this frame: a key going down, repeating, or coming up, or text typed. `app.input.keyboard_events()` lists them in the order they came.

The keyboard's presses say where the frame ended, and the events keep
what the flags lose: a key tapped twice in one frame is two presses,
and of two keys pressed in one frame, the one that went down first
comes first in the list.

```mojo
# In `update`: count every tap of Space, however many came this frame.
for event in app.input.keyboard_events():
    if event.is_press(Key.SPACE):
        self.taps += 1
```

The `is_` methods say what happened. A field the event doesn't use holds
its empty value: `key` is `Key.NONE` for typed text, and `text` is empty
for the others.

Implements `Copyable`, `Deinitable`, `Movable`, `Writable`.

## Fields

- `key: Key`: The key that went down, repeated, or came up; `Key.NONE` for typed text.
- `text: String`: The text typed, UTF-8: usually one character, but an input method can type several at once. Empty for any other event.
- `ctrl: Bool`: Whether either Ctrl key was held at the time.
- `shift: Bool`: Whether either Shift key was held at the time.
- `alt: Bool`: Whether either Alt key was held at the time.
- `super_key: Bool`: Whether either Super key (Command on a Mac, the Windows key on a PC) was held at the time.
- `time: Float64`: When it happened, in seconds on the `app.time.real_elapsed()` clock: the moment the system saw it, not the moment the frame read it, so it is never later than the frame's `real_elapsed()`. It is unaffected by the time scale or pause. One typed while `__init__` was running comes before the clock started, and is negative.

## Methods

### `is_press`

```mojo
def is_press(self) -> Bool
```

Whether this is a key going down, whichever it is. A held key repeating is `is_repeat`.

```mojo
def is_press(self, key: Key, *, by_label: Bool = False) -> Bool
```

Whether this is `key` going down, not repeating. `Key.SHIFT` and the other either-side modifiers match each of their sides. Whether a key is held now is `Input.is_pressed`.

With `by_label`, `key` is the key with that label on the user's
keyboard, rather than the one in its place on a US keyboard.

### `is_repeat`

```mojo
def is_repeat(self) -> Bool
```

Whether this is a held key repeating, whichever it is, at the system's repeat rate.

```mojo
def is_repeat(self, key: Key, *, by_label: Bool = False) -> Bool
```

Whether this is `key` repeating while held, either side of an either-side modifier.

With `by_label`, `key` is the key with that label on the user's
keyboard, rather than the one in its place on a US keyboard.

### `is_release`

```mojo
def is_release(self) -> Bool
```

Whether this is a key coming up, whichever it is, or let go because the window lost focus.

```mojo
def is_release(self, key: Key, *, by_label: Bool = False) -> Bool
```

Whether this is `key` coming up, either side of an either-side modifier.

With `by_label`, `key` is the key with that label on the user's
keyboard, rather than the one in its place on a US keyboard,
as it was when the key went down.

### `is_text`

```mojo
def is_text(self) -> Bool
```

Whether this is text typed, which `text` holds.
