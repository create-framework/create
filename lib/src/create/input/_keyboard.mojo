from ._claim import _Claim
from .key import Key, _KeySet
from .keyboard_event import KeyboardEvent, _KeyboardEventKind


struct _KeyboardState(Copyable, Movable):
    """The keyboard's keys for `Input`: which are held, which went down,
    came up, or were typed this frame, and the frame's events in order.
    Held keys persist from frame to frame; the edges and the events clear.

    An either-side modifier, such as `Key.SHIFT`, goes down with the first of
    its sides and comes up with the last, so the edges hold it as a key of its
    own beside the side that moved.
    The most recent key and the typed text are `Input`'s own fields."""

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
        return key != Key.NONE and self._just_pressed.has(key)

    def just_released(self, key: Key) -> Bool:
        """Whether `key` came up this frame: true once per release."""
        return key != Key.NONE and self._just_released.has(key)

    def just_typed(self, key: Key) -> Bool:
        """Whether `key` went down or auto-repeated this frame: true once
        per press, then at the system's repeat rate while held."""
        return key != Key.NONE and self._typed.has(key)

    def events(self) -> ref[self._events] List[KeyboardEvent]:
        """This frame's events, in the order they came: every press, repeat,
        and release, and the text typed, each with its time. Empty on a
        frame nothing happened.

        The flags say where the frame ended; the events keep what they
        lose. Down, up, and down again in one frame are two presses,
        though `just_pressed` is true once, and two keys pressed in the
        same frame come in the order they went down.
        """
        return self._events

    def _new_frame(mut self):
        """Clear the edges and the events, keeping what is held. Called once
        a frame, before that frame's events."""
        self._just_pressed.clear_all()
        self._just_released.clear_all()
        self._typed.clear_all()
        self._events.clear()  # keeps its storage for the next frame

    def _key_down(mut self, key: Key, label: Int = 0, time: Float64 = 0.0):
        # A KeyDown for a key already held is SDL's auto-repeat: typed, but
        # not a new press.
        var either = key._either_side()
        var kind = _KeyboardEventKind.REPEAT
        self._typed.set(key)
        if self._held.has(key):
            self._typed.set(either)
        else:
            kind = _KeyboardEventKind.PRESS
            self._just_pressed.set(key)
            if not self.is_pressed(either):
                self._typed.set(either)
                self._just_pressed.set(either)
            self._held.set(key)
        self._events.append(self._event(kind, key, label, "", time))

    def _key_up(mut self, key: Key, time: Float64 = 0.0):
        # Already up when focus loss let go of it, or held as the window
        # gained focus: no press to pair a release with.
        if not self._held.has(key):
            return
        self._held.clear(key)
        self._just_released.set(key)
        var either = key._either_side()
        if not self.is_pressed(either):
            self._just_released.set(either)
        self._events.append(
            self._event(_KeyboardEventKind.RELEASE, key, 0, "", time)
        )

    def _release_all(mut self, time: Float64 = 0.0):
        """Let go of every held key, each with its released edge and a
        release event at `time`: the window lost focus, and keys let go
        while it is away send it nothing."""
        var held = self._held._keys.copy()
        self._held.clear_all()
        for key in held:
            self._just_released.set(key)
            self._just_released.set(key._either_side())
            self._events.append(
                self._event(_KeyboardEventKind.RELEASE, key, 0, "", time)
            )

    def _type_text(mut self, text: String, time: Float64 = 0.0):
        self._events.append(
            self._event(_KeyboardEventKind.TEXT, Key.NONE, 0, text, time)
        )

    def _event(
        self,
        kind: _KeyboardEventKind,
        key: Key,
        label: Int,
        text: String,
        time: Float64,
    ) -> KeyboardEvent:
        """An event, with the modifiers as they are held now."""
        return KeyboardEvent(
            _kind=kind,
            _key=key,
            _text=text,
            _ctrl=self.is_pressed(Key.CTRL),
            _shift=self.is_pressed(Key.SHIFT),
            _alt=self.is_pressed(Key.ALT),
            _super_key=self.is_pressed(Key.SUPER),
            _time=time,
            _label=label,
        )
