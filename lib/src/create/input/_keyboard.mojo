from ._claim import _Claim
from .key import Key, _KeySet
from ._modifiers import _Modifiers
from .keyboard_event import KeyboardEvent, _KeyboardEventKind


@fieldwise_init
struct _HeldLabel(Copyable, ImplicitlyCopyable, Movable):
    """A held key, and the label it had as it went down."""

    var key: Key
    var label: Key


struct _KeyLabels(Copyable, Movable):
    """The keyboard's keys by what the user's layout prints on them, each
    named as the key a US layout labels so (`Key._labelled`): the same
    readings `_KeyboardState` keeps by position.

    A held key keeps the label it went down with, so its release matches its
    press when the layout changes in between. Two keys can have the same
    label, which then goes down with the first and comes up with the last, as
    an either-side modifier does."""

    var _held: List[_HeldLabel]
    var _just_pressed: _KeySet
    var _just_released: _KeySet
    var _typed: _KeySet

    def __init__(out self):
        self._held = []
        self._just_pressed = _KeySet()
        self._just_released = _KeySet()
        self._typed = _KeySet()

    def is_held(self, label: Key) -> Bool:
        for held in self._held:
            if held.label == label:
                return True
        return False

    def label_of(self, key: Key) -> Key:
        """The label of `key`, which is held."""
        for held in self._held:
            if held.key == key:
                return held.label
        return key

    def new_frame(mut self):
        self._just_pressed.clear_all()
        self._just_released.clear_all()
        self._typed.clear_all()

    def press(mut self, key: Key, label: Key):
        if not self.is_held(label):
            self._just_pressed.set(label)
            self._typed.set(label)
        self._held.append(_HeldLabel(key, label))

    def repeat(mut self, key: Key):
        self._typed.set(self.label_of(key))

    def release(mut self, key: Key):
        for i in range(len(self._held)):
            if self._held[i].key == key:
                var label = self._held.pop(i).label
                if not self.is_held(label):
                    self._just_released.set(label)
                return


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
    var _labels: _KeyLabels
    """The same readings by label, for `by_label`."""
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
        self._labels = _KeyLabels()
        self._events = []
        self._claim = _Claim()

    def is_pressed(self, key: Key, *, by_label: Bool = False) -> Bool:
        """Whether `key` is held right now: true every frame it stays down."""
        if by_label and key._has_label():
            return self._labels.is_held(key)
        return self._held.test(key)

    def just_pressed(self, key: Key, *, by_label: Bool = False) -> Bool:
        """Whether `key` went down this frame: true once per press."""
        if by_label and key._has_label():
            return self._labels._just_pressed.has(key)
        return key != Key.NONE and self._just_pressed.has(key)

    def just_released(self, key: Key, *, by_label: Bool = False) -> Bool:
        """Whether `key` came up this frame: true once per release."""
        if by_label and key._has_label():
            return self._labels._just_released.has(key)
        return key != Key.NONE and self._just_released.has(key)

    def just_typed(self, key: Key, *, by_label: Bool = False) -> Bool:
        """Whether `key` went down or auto-repeated this frame: true once
        per press, then at the system's repeat rate while held."""
        if by_label and key._has_label():
            return self._labels._typed.has(key)
        return key != Key.NONE and self._typed.has(key)

    def _modifiers(self) -> _Modifiers:
        """The modifiers held right now."""
        return _Modifiers(
            ctrl=self.is_pressed(Key.CTRL),
            shift=self.is_pressed(Key.SHIFT),
            alt=self.is_pressed(Key.ALT),
            super=self.is_pressed(Key.SUPER),
        )

    def _is_same_key(
        self, a: Key, b: Key, *, a_by_label: Bool, b_by_label: Bool
    ) -> Bool:
        """Whether one key, held or pressed this frame, is both `a` and `b`,
        each by its label or its position. On AZERTY, the key labelled Z is
        also `Key.W` by position."""
        if a == b and a_by_label == b_by_label:
            return True
        for ref event in self._events:
            if (
                event.is_press()
                and event._is_key(a, a_by_label)
                and event._is_key(b, b_by_label)
            ):
                return True
        for key in self._held._keys:
            var held = self._event(
                _KeyboardEventKind.PRESS, key, self._labels.label_of(key), "", 0
            )
            if held._is_key(a, a_by_label) and held._is_key(b, b_by_label):
                return True
        return False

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
        self._labels.new_frame()
        self._events.clear()  # keeps its storage for the next frame

    def _key_down(mut self, key: Key, keycode: Int = 0, time: Float64 = 0.0):
        # A KeyDown for a key already held is SDL's auto-repeat: typed, but
        # not a new press.
        var either = key._either_side()
        var kind = _KeyboardEventKind.REPEAT
        self._typed.set(key)
        if self._held.has(key):
            self._typed.set(either)
            self._labels.repeat(key)
        else:
            kind = _KeyboardEventKind.PRESS
            self._just_pressed.set(key)
            if not self.is_pressed(either):
                self._typed.set(either)
                self._just_pressed.set(either)
            self._held.set(key)
            self._labels.press(key, key._labelled(keycode))
        self._events.append(
            self._event(kind, key, self._labels.label_of(key), "", time)
        )

    def _key_up(mut self, key: Key, time: Float64 = 0.0):
        # Already up when focus loss let go of it, or held as the window
        # gained focus: no press to pair a release with.
        if not self._held.has(key):
            return
        var label = self._labels.label_of(key)
        self._labels.release(key)
        self._held.clear(key)
        self._just_released.set(key)
        var either = key._either_side()
        if not self.is_pressed(either):
            self._just_released.set(either)
        self._events.append(
            self._event(_KeyboardEventKind.RELEASE, key, label, "", time)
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
            var label = self._labels.label_of(key)
            self._labels.release(key)
            self._events.append(
                self._event(_KeyboardEventKind.RELEASE, key, label, "", time)
            )

    def _type_text(mut self, text: String, time: Float64 = 0.0):
        self._events.append(
            self._event(_KeyboardEventKind.TEXT, Key.NONE, Key.NONE, text, time)
        )

    def _event(
        self,
        kind: _KeyboardEventKind,
        key: Key,
        label: Key,
        text: String,
        time: Float64,
    ) -> KeyboardEvent:
        """An event, with the modifiers as they are held now."""
        return KeyboardEvent(
            _kind=kind,
            _key=key,
            _text=text,
            _modifiers=self._modifiers(),
            _time=time,
            _label=label,
        )
