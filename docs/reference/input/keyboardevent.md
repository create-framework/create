# KeyboardEvent

```mojo
struct KeyboardEvent
```

One thing the keyboard did this frame: a key going down, repeating or coming up, or text typed. `context.input.keyboard.events()` lists them in the order they came.

The `Keyboard`'s flags say where the frame ended, and the events keep
what the flags lose: a key tapped twice in one frame is two `PRESS`es,
and of two keys pressed in one frame, the one that went down first
comes first in the list.

```mojo
# In `update`: count every tap of Space, however many came this frame.
for event in context.input.keyboard.events():
    if event.is_press(Key.SPACE):
        self.taps += 1
```

A field the kind doesn't use holds its empty value: `key` is
`Key.NONE` for `TEXT`, and `text` is empty for the others.

Implements `Copyable`, `Deinitable`, `Movable`, `Writable`.

## Fields

- `kind: KeyboardEventKind`: What happened: `PRESS`, `REPEAT`, `RELEASE` or `TEXT`.
- `key: Key`: The key that went down, repeated or came up; `Key.NONE` for `TEXT`.
- `text: String`: The text typed, UTF-8, for `TEXT`: usually one character, but an input method can type several at once. Empty for the other kinds.
- `ctrl: Bool`: Whether either Ctrl key was held at the time.
- `shift: Bool`: Whether either Shift key was held at the time.
- `alt: Bool`: Whether either Alt key was held at the time.
- `super_key: Bool`: Whether either Super key (Command on a Mac, the Windows key on a PC) was held at the time.
- `time: Float64`: When it happened, in seconds on the `context.time.real_elapsed` clock: the moment the system saw it, not the moment the frame read it, so it is never later than the frame's `real_elapsed`. It is unaffected by the time scale or pause. One typed while `create` was running comes before the clock started, and is negative.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    kind: KeyboardEventKind,
    key: Key = Key.NONE,
    text: String = "",
    *,
    ctrl: Bool = False,
    shift: Bool = False,
    alt: Bool = False,
    super_key: Bool = False,
    time: Number = SIMD(0),
    _label: Int = Int(0),
)
```

## Methods

### `is_press`

```mojo
def is_press(self, key: Key) -> Bool
```

Whether this is `key` going down: a `PRESS`, not a `REPEAT`. Whether a key is held now is `Keyboard.is_pressed`.

### `is_release`

```mojo
def is_release(self, key: Key) -> Bool
```

Whether this is `key` coming up.
