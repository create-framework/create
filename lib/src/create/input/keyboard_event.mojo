from create.math.number import Number

from .key import Key
from .keyboard_event_kind import KeyboardEventKind


struct KeyboardEvent(Copyable, Movable, Writable):
    """One thing the keyboard did this frame: a key going down, repeating or
    coming up, or text typed. `context.input.keyboard.events()` lists them in the
    order they came.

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
    """

    var kind: KeyboardEventKind
    """What happened: `PRESS`, `REPEAT`, `RELEASE` or `TEXT`."""
    var key: Key
    """The key that went down, repeated or came up; `Key.NONE` for
    `TEXT`."""
    var text: String
    """The text typed, UTF-8, for `TEXT`: usually one character, but an
    input method can type several at once. Empty for the other kinds."""
    var ctrl: Bool
    """Whether either Ctrl key was held at the time."""
    var shift: Bool
    """Whether either Shift key was held at the time."""
    var alt: Bool
    """Whether either Alt key was held at the time."""
    var super_key: Bool
    """Whether either Super key (Command on a Mac, the Windows key on a PC)
    was held at the time."""
    var time: Float64
    """When it happened, in seconds on the `context.time.real_elapsed`
    clock: the moment the system saw it, not the moment the frame read it,
    so it is never later than the frame's `real_elapsed`. It is unaffected
    by the time scale or pause. One typed while `create` was running comes
    before the clock started, and is negative."""
    var _label: Int
    """The layout's keycode for `key` (what is printed on it, lowercase for
    a letter), so a shortcut follows the label as the system's do; 0 where
    nothing said."""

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
        time: Number = 0.0,
        _label: Int = 0,
    ):
        self.kind = kind
        self.key = key
        self.text = text
        self.ctrl = ctrl
        self.shift = shift
        self.alt = alt
        self.super_key = super_key
        self.time = Float64(time)
        self._label = _label

    def is_press(self, key: Key) -> Bool:
        """Whether this is `key` going down: a `PRESS`, not a `REPEAT`.
        Whether a key is held now is `Keyboard.is_pressed`."""
        return self.kind == KeyboardEventKind.PRESS and self.key == key

    def is_release(self, key: Key) -> Bool:
        """Whether this is `key` coming up."""
        return self.kind == KeyboardEventKind.RELEASE and self.key == key

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "KeyboardEvent(kind=",
            self.kind,
            ", key=",
            self.key,
            ", text=",
            repr(self.text),
            ", ctrl=",
            self.ctrl,
            ", shift=",
            self.shift,
            ", alt=",
            self.alt,
            ", super_key=",
            self.super_key,
            ", time=",
            self.time,
            ")",
        )
