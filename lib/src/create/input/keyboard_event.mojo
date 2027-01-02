from .key import Key
from ._modifiers import _Modifiers


struct _KeyboardEventKind(Equatable, ImplicitlyCopyable, Movable, Writable):
    """What happened in a `KeyboardEvent`."""

    var value: Int

    comptime PRESS = _KeyboardEventKind(0)
    """A key went down."""
    comptime REPEAT = _KeyboardEventKind(1)
    """A held key repeated, at the system's repeat rate."""
    comptime RELEASE = _KeyboardEventKind(2)
    """A key came up, or was let go because the window lost focus."""
    comptime TEXT = _KeyboardEventKind(3)
    """Text was typed: the event's `text` holds it."""

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: _KeyboardEventKind) -> Bool:
        return self.value == other.value

    def write_to[W: Writer](self, mut writer: W):
        """The kind as its event prints it, named as its `is_` method is."""
        if self == _KeyboardEventKind.PRESS:
            writer.write("press")
        elif self == _KeyboardEventKind.REPEAT:
            writer.write("repeat")
        elif self == _KeyboardEventKind.RELEASE:
            writer.write("release")
        else:
            writer.write("text")


struct KeyboardEvent(Copyable, Movable, Writable):
    """One thing the keyboard did this frame: a key going down, repeating, or
    coming up, or text typed. `app.input.keyboard_events()` lists them in the
    order they came.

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
    """

    var _kind: _KeyboardEventKind
    var key: Key
    """The key that went down, repeated, or came up; `Key.NONE` for
    typed text."""
    var text: String
    """The text typed, UTF-8: usually one character, but an
    input method can type several at once. Empty for any other event."""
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
    """When it happened, in seconds on the `app.time.real_elapsed`
    clock: the moment the system saw it, not the moment the frame read it,
    so it is never later than the frame's `real_elapsed`. It is unaffected
    by the time scale or pause. One typed while `__init__` was running comes
    before the clock started, and is negative."""
    var _label: Key
    """The key whose US label is the one `key` had as it went down (see
    `Key._labelled`); `Key.NONE` for typed text."""

    def __init__(
        out self,
        *,
        _kind: _KeyboardEventKind,
        _key: Key = Key.NONE,
        _text: String = "",
        _modifiers: _Modifiers = _Modifiers(),
        _time: Float64 = 0.0,
        _label: Key = Key.NONE,
    ):
        self._kind = _kind
        self.key = _key
        self.text = _text
        self.ctrl = _modifiers.ctrl()
        self.shift = _modifiers.shift()
        self.alt = _modifiers.alt()
        self.super_key = _modifiers.super()
        self.time = _time
        self._label = _label

    def is_press(self) -> Bool:
        """Whether this is a key going down, whichever it is. A held key
        repeating is `is_repeat`."""
        return self._kind == _KeyboardEventKind.PRESS

    def is_press(self, key: Key, *, by_label: Bool = False) -> Bool:
        """Whether this is `key` going down, not repeating. `Key.SHIFT` and
        the other either-side modifiers match each of their sides. Whether a
        key is held now is `Input.is_pressed`.

        With `by_label`, `key` is the key with that label on the user's
        keyboard, rather than the one in its place on a US keyboard."""
        return self._kind == _KeyboardEventKind.PRESS and self._is_key(
            key, by_label
        )

    def is_repeat(self) -> Bool:
        """Whether this is a held key repeating, whichever it is, at the
        system's repeat rate."""
        return self._kind == _KeyboardEventKind.REPEAT

    def is_repeat(self, key: Key, *, by_label: Bool = False) -> Bool:
        """Whether this is `key` repeating while held, either side of an
        either-side modifier.

        With `by_label`, `key` is the key with that label on the user's
        keyboard, rather than the one in its place on a US keyboard."""
        return self._kind == _KeyboardEventKind.REPEAT and self._is_key(
            key, by_label
        )

    def is_release(self) -> Bool:
        """Whether this is a key coming up, whichever it is, or let go
        because the window lost focus."""
        return self._kind == _KeyboardEventKind.RELEASE

    def is_release(self, key: Key, *, by_label: Bool = False) -> Bool:
        """Whether this is `key` coming up, either side of an either-side
        modifier.

        With `by_label`, `key` is the key with that label on the user's
        keyboard, rather than the one in its place on a US keyboard,
        as it was when the key went down."""
        return self._kind == _KeyboardEventKind.RELEASE and self._is_key(
            key, by_label
        )

    def is_text(self) -> Bool:
        """Whether this is text typed, which `text` holds."""
        return self._kind == _KeyboardEventKind.TEXT

    def _modifiers(self) -> _Modifiers:
        """The modifiers held at the time."""
        return _Modifiers(
            ctrl=self.ctrl,
            shift=self.shift,
            alt=self.alt,
            super=self.super_key,
        )

    def _is_key(self, key: Key, by_label: Bool) -> Bool:
        """Whether the event is `key`'s, either side of an either-side
        modifier, by its label or its position."""
        if by_label and key._has_label():
            return self._label == key
        return key._matches(self.key)

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "KeyboardEvent(",
            self._kind,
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
