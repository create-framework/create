from ._claim import _Claim
from .key import Key, _KeySet
from .keyboard_event import KeyboardEvent
from .keyboard_event_kind import KeyboardEventKind


struct Keyboard(Copyable, Movable, Writable):
    """The keyboard's state for one frame, read as `context.input.keyboard`.

    `is_pressed` is true every frame a key is held. `just_pressed` and
    `just_released` report the key going down or coming up in this frame.
    `just_typed` also reports repeats while a key is held, so an editing
    key like Backspace can keep acting at the system's repeat rate.

    `text` is what those keys wrote, as characters rather than keys: shift,
    the keyboard layout and any IME already applied. A text field appends
    `text` and handles Backspace and the arrows through `just_typed`, as a
    `text_field` does.

    `events()` lists the frame's presses, repeats, releases and text in
    the order they came, each with its time, for what the flags lose: a key
    tapped twice in one frame, or which of two keys went down first.

    It is the loop's own `Keyboard`, not a copy: held keys persist in it
    from frame to frame, and only the edges, `text` and the events clear.
    So read it and don't write it.
    """

    var key: Key
    """The most recent key pressed (`Key.NONE` before any). Kept until the
    next press; auto-repeat of a held key does not count as one."""
    var text: String
    """The text typed this frame, UTF-8: empty on most frames, several
    characters when typing outpaces the frame rate."""
    var _held: _KeySet
    var _just_pressed: _KeySet
    var _just_released: _KeySet
    var _typed: _KeySet
    var _events: List[KeyboardEvent]
    """The frame's events in order: also what a `TextField` replays, so
    "type, Left, type" in one frame lands where it was typed."""
    var _claim: _Claim
    """Which of several readers, such as two `UI`s, has the keyboard."""

    def __init__(out self):
        self.key = Key.NONE
        self.text = ""
        self._held = _KeySet()
        self._just_pressed = _KeySet()
        self._just_released = _KeySet()
        self._typed = _KeySet()
        self._events = []
        self._claim = _Claim()

    def is_pressed(self, key: Key) -> Bool:
        """Whether `key` is held right now: true every frame it stays down."""
        return self._held.test(key)

    def just_pressed(self, key: Key) -> Bool:
        """Whether `key` went down this frame: true once per press."""
        return self._just_pressed.test(key)

    def just_released(self, key: Key) -> Bool:
        """Whether `key` came up this frame: true once per release."""
        return self._just_released.test(key)

    def just_typed(self, key: Key) -> Bool:
        """Whether `key` went down or auto-repeated this frame: true once
        per press, then at the system's repeat rate while held."""
        return self._typed.test(key)

    def events(self) -> ref[self._events] List[KeyboardEvent]:
        """This frame's events, in the order they came: every press, repeat
        and release, and the text typed, each with its time. Empty on a
        frame nothing happened.

        The flags say where the frame ended; the events keep what they
        lose. Down, up and down again in one frame are two `PRESS`es,
        though `just_pressed` is true once, and two keys pressed in the
        same frame come in the order they went down.
        """
        return self._events

    def write_to[W: Writer](self, mut writer: W):
        writer.write("Keyboard(key=", self.key, ", text=", repr(self.text), ")")

    def _new_frame(mut self):
        """Clear the edges and the typed text, keeping what is held. Called
        once a frame, before that frame's events."""
        self._just_pressed.clear_all()
        self._just_released.clear_all()
        self._typed.clear_all()
        self._events.clear()  # keeps its storage for the next frame
        self.text = ""

    def _key_down(mut self, key: Key, label: Int = 0, time: Float64 = 0.0):
        # A KeyDown for a key already held is SDL's auto-repeat: typed, but
        # not a new press.
        self._typed.set(key)
        var kind = KeyboardEventKind.REPEAT
        if not self.is_pressed(key):
            kind = KeyboardEventKind.PRESS
            self.key = key
            self._held.set(key)
            self._just_pressed.set(key)
        self._events.append(self._event(kind, key, label, "", time))

    def _key_up(mut self, key: Key, time: Float64 = 0.0):
        # Already up when focus loss let go of it, or held as the window
        # gained focus: no press to pair a release with.
        if not self.is_pressed(key):
            return
        self._held.clear(key)
        self._just_released.set(key)
        self._events.append(
            self._event(KeyboardEventKind.RELEASE, key, 0, "", time)
        )

    def _release_all(mut self, time: Float64 = 0.0):
        """Let go of every held key, each with its released edge and a
        `RELEASE` event at `time`: the window lost focus, and keys let go
        while it is away send it nothing."""
        var held = self._held._keys.copy()
        self._held.clear_all()
        for key in held:
            self._just_released.set(key)
            self._events.append(
                self._event(KeyboardEventKind.RELEASE, key, 0, "", time)
            )

    def _type_text(mut self, text: String, time: Float64 = 0.0):
        self.text += text
        self._events.append(
            self._event(KeyboardEventKind.TEXT, Key.NONE, 0, text, time)
        )

    def _event(
        self,
        kind: KeyboardEventKind,
        key: Key,
        label: Int,
        text: String,
        time: Float64,
    ) -> KeyboardEvent:
        """An event, with the modifiers as they are held now."""
        return KeyboardEvent(
            kind,
            key,
            text,
            ctrl=self.is_pressed(Key.CTRL),
            shift=self.is_pressed(Key.SHIFT),
            alt=self.is_pressed(Key.ALT),
            super_key=self.is_pressed(Key.SUPER),
            time=time,
            _label=label,
        )
