from std.bit import pop_count

from .key import Key
from ._keyboard import _KeyboardState
from .keyboard_event import KeyboardEvent
from ._mouse import _MouseState
from .mouse import Mouse
from ._gamepad import _GamepadState
from .gamepad import Gamepad

# What a binding reads.
comptime _KEY = 0
comptime _MOUSE_BUTTON = 1
comptime _GAMEPAD_BUTTON = 2

# A key binding's modifiers, one bit each.
comptime _CTRL = 1
comptime _SHIFT = 2
comptime _ALT = 4
comptime _SUPER = 8


struct Binding(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """One key or button bound to an action: a `Key`, a `Mouse`, or a
    `Gamepad`. Each converts to a `Binding`, so `bind` takes them as
    they are: `bind("jump", Key.SPACE, Gamepad.SOUTH)`.

    A trigger is bound as its button, `Gamepad.RIGHT_TRIGGER`, which
    is held while the trigger is pulled past `Input.GAMEPAD_TRIGGER_PRESS`.

    A key binding can need modifiers held with it, a shortcut such as
    Ctrl+S: `Binding(Key.S, ctrl=True, by_label=True)`. Each modifier is
    either side of the keyboard, as `Key.CTRL` is. When several of a map's
    bindings on the same key match, only those needing the most modifiers
    count, so Ctrl+S held reads as the action bound to Ctrl+S and not as the
    one bound to S.

    With `by_label=True`, the key is the one with that label on the user's
    keyboard, rather than the one in its place on a US keyboard, as people
    expect of a shortcut they know by its letter. It makes no difference to a
    key whose label isn't a character, such as `Key.F1`.

    It prints as it is written in a `bind`: `Key.SPACE`, or
    `Binding(Key.S, ctrl=True)` with modifiers or `by_label`.
    """

    var _kind: Int
    var _code: Int
    var _modifiers: Int
    var _by_label: Bool
    """Whether its key is found by its label; never set for a key that is
    the same key either way, so two equal bindings compare equal."""

    @implicit
    def __init__(
        out self,
        key: Key,
        *,
        ctrl: Bool = False,
        shift: Bool = False,
        alt: Bool = False,
        super: Bool = False,
        by_label: Bool = False,
    ):
        """A binding to `key`, held with the modifiers given as `True`:
        `ctrl`, `shift`, `alt`, and `super` (the Windows key on a PC,
        Command on a Mac). With `by_label`, `key` is the key with that
        label on the user's keyboard, rather than the one in its place on a
        US keyboard."""
        self._kind = _KEY
        self._code = key._value
        self._modifiers = (
            (_CTRL if ctrl else 0)
            | (_SHIFT if shift else 0)
            | (_ALT if alt else 0)
            | (_SUPER if super else 0)
        )
        self._by_label = by_label and key._has_label()

    @implicit
    def __init__(out self, button: Mouse):
        """A binding to a mouse button."""
        self._kind = _MOUSE_BUTTON
        self._code = button._value
        self._modifiers = 0
        self._by_label = False

    @implicit
    def __init__(out self, button: Gamepad):
        """A binding to a gamepad button, on the pad of the player whose
        map holds it."""
        self._kind = _GAMEPAD_BUTTON
        self._code = button._value
        self._modifiers = 0
        self._by_label = False

    def __eq__(self, other: Binding) -> Bool:
        return (
            self._kind == other._kind
            and self._code == other._code
            and self._modifiers == other._modifiers
            and self._by_label == other._by_label
        )

    def __ne__(self, other: Binding) -> Bool:
        return not self == other

    def write_to[W: Writer](self, mut writer: W):
        if self._kind == _KEY and (self._modifiers != 0 or self._by_label):
            writer.write("Binding(", Key(self._code))
            if self._modifiers & _CTRL:
                writer.write(", ctrl=True")
            if self._modifiers & _SHIFT:
                writer.write(", shift=True")
            if self._modifiers & _ALT:
                writer.write(", alt=True")
            if self._modifiers & _SUPER:
                writer.write(", super=True")
            if self._by_label:
                writer.write(", by_label=True")
            writer.write(")")
        elif self._kind == _KEY:
            writer.write(Key(self._code))
        elif self._kind == _MOUSE_BUTTON:
            writer.write(Mouse(self._code))
        else:
            writer.write(Gamepad(self._code))

    def _is_key(self) -> Bool:
        return self._kind == _KEY

    def _modifier_count(self) -> Int:
        """How many modifiers it needs: what makes one key binding more
        specific than another."""
        return pop_count(self._modifiers)

    def _modifiers_match(self, keyboard: _KeyboardState) -> Bool:
        """Whether every modifier it needs is held, or was as its key went
        down this frame: a shortcut tapped within one frame has let go of
        them by the end of it."""
        if self._allows(
            ctrl=keyboard.is_pressed(Key.CTRL),
            shift=keyboard.is_pressed(Key.SHIFT),
            alt=keyboard.is_pressed(Key.ALT),
            super=keyboard.is_pressed(Key.SUPER),
        ):
            return True
        var key = Key(self._code)
        if not keyboard.just_pressed(key, by_label=self._by_label):
            return False
        for ref event in keyboard.events():
            if event.is_press(key, by_label=self._by_label) and self._allows(
                ctrl=event.ctrl,
                shift=event.shift,
                alt=event.alt,
                super=event.super_key,
            ):
                return True
        return False

    def _allows(
        self, *, ctrl: Bool, shift: Bool, alt: Bool, super: Bool
    ) -> Bool:
        """Whether the modifiers given as `True` include all it needs."""
        return (
            (ctrl or not (self._modifiers & _CTRL))
            and (shift or not (self._modifiers & _SHIFT))
            and (alt or not (self._modifiers & _ALT))
            and (super or not (self._modifiers & _SUPER))
        )

    def _key_matches(self, keyboard: _KeyboardState) -> Bool:
        """Whether its key is held or went down this frame, with its
        modifiers; for a key binding."""
        var key = Key(self._code)
        return (
            keyboard.is_pressed(key, by_label=self._by_label)
            or keyboard.just_pressed(key, by_label=self._by_label)
        ) and self._modifiers_match(keyboard)

    def _shares_key(self, other: Binding, keyboard: _KeyboardState) -> Bool:
        """Whether one key, held or pressed this frame, is both this
        binding's and `other`'s, whichever way each names it; for two key
        bindings."""
        return keyboard._is_same_key(
            Key(self._code),
            Key(other._code),
            a_by_label=self._by_label,
            b_by_label=other._by_label,
        )

    def _is_pressed(
        self, keyboard: _KeyboardState, mouse: _MouseState, pad: _GamepadState
    ) -> Bool:
        """Whether its key or button is held, a key with its modifiers. A
        shortcut whose modifier came up in the frame its key went down is held
        for that frame, so an action also bound to the key alone carries on
        into the next."""
        if self._kind == _KEY:
            return keyboard.is_pressed(
                Key(self._code), by_label=self._by_label
            ) and self._modifiers_match(keyboard)
        if self._kind == _MOUSE_BUTTON:
            return mouse.is_pressed(Mouse(self._code))
        return pad.is_pressed(Gamepad(self._code))

    def _is_gamepad(self) -> Bool:
        return self._kind == _GAMEPAD_BUTTON

    def _just_typed(self, keyboard: _KeyboardState) -> Bool:
        """Whether its key went down or auto-repeated this frame, with its
        modifiers; never, for a button."""
        return (
            self._kind == _KEY
            and keyboard.just_typed(Key(self._code), by_label=self._by_label)
            and self._modifiers_match(keyboard)
        )

    def _pressed_by(self, event: KeyboardEvent) -> Bool:
        """Whether `event` is its key going down or repeating, with its
        modifiers; never, for a button."""
        var key = Key(self._code)
        return (
            self._kind == _KEY
            and (
                event.is_press(key, by_label=self._by_label)
                or event.is_repeat(key, by_label=self._by_label)
            )
            and self._allows(
                ctrl=event.ctrl,
                shift=event.shift,
                alt=event.alt,
                super=event.super_key,
            )
        )

    def _just_released(
        self, keyboard: _KeyboardState, mouse: _MouseState, pad: _GamepadState
    ) -> Bool:
        """Whether its key or button came up this frame, whatever the
        modifiers."""
        if self._kind == _KEY:
            return keyboard.just_released(
                Key(self._code), by_label=self._by_label
            )
        if self._kind == _MOUSE_BUTTON:
            return mouse.just_released(Mouse(self._code))
        return pad.just_released(Gamepad(self._code))

    def _just_pressed(
        self, keyboard: _KeyboardState, mouse: _MouseState, pad: _GamepadState
    ) -> Bool:
        if self._kind == _KEY:
            return keyboard.just_pressed(
                Key(self._code), by_label=self._by_label
            ) and self._modifiers_match(keyboard)
        if self._kind == _MOUSE_BUTTON:
            return mouse.just_pressed(Mouse(self._code))
        return pad.just_pressed(Gamepad(self._code))
