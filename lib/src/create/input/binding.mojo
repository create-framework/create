from std.bit import pop_count

from .key import Key
from ._keyboard import _KeyboardState
from ._mouse import _MouseState
from .mouse_button import MouseButton
from ._gamepad import _GamepadState
from .gamepad_button import GamepadButton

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
    """One key or button bound to an action: a `Key`, a `MouseButton` or a
    `GamepadButton`. Each converts to a `Binding`, so `bind` takes them as
    they are: `bind("jump", Key.SPACE, GamepadButton.SOUTH)`.

    A trigger is bound as its button, `GamepadButton.RIGHT_TRIGGER`, which
    is held while the trigger is pulled past `Input.GAMEPAD_TRIGGER_PRESS`.

    A key binding can need modifiers held with it, a shortcut such as
    Ctrl+S: `Binding(Key.S, ctrl=True)`. Each modifier is either side of
    the keyboard, as `Key.CTRL` is. When several of a map's bindings on the
    same key match, only those needing the most modifiers count, so Ctrl+S
    held reads as the action bound to Ctrl+S and not as the one bound to S.

    It prints as it is written in a `bind`: `Key.SPACE`, or
    `Binding(Key.S, ctrl=True)` with modifiers.
    """

    var _kind: Int
    var _code: Int
    var _modifiers: Int

    @implicit
    def __init__(
        out self,
        key: Key,
        *,
        ctrl: Bool = False,
        shift: Bool = False,
        alt: Bool = False,
        super: Bool = False,
    ):
        """A binding to `key`, held with the modifiers given as `True`:
        `ctrl`, `shift`, `alt` and `super` (the Windows key on a PC,
        Command on a Mac)."""
        self._kind = _KEY
        self._code = key.value
        self._modifiers = (
            (_CTRL if ctrl else 0)
            | (_SHIFT if shift else 0)
            | (_ALT if alt else 0)
            | (_SUPER if super else 0)
        )

    @implicit
    def __init__(out self, button: MouseButton):
        """A binding to a mouse button."""
        self._kind = _MOUSE_BUTTON
        self._code = button.value
        self._modifiers = 0

    @implicit
    def __init__(out self, button: GamepadButton):
        """A binding to a gamepad button, on the pad of the player whose
        map holds it."""
        self._kind = _GAMEPAD_BUTTON
        self._code = button.value
        self._modifiers = 0

    def __eq__(self, other: Binding) -> Bool:
        return (
            self._kind == other._kind
            and self._code == other._code
            and self._modifiers == other._modifiers
        )

    def __ne__(self, other: Binding) -> Bool:
        return not self == other

    def write_to[W: Writer](self, mut writer: W):
        if self._kind == _KEY and self._modifiers != 0:
            writer.write("Binding(", Key(self._code))
            if self._modifiers & _CTRL:
                writer.write(", ctrl=True")
            if self._modifiers & _SHIFT:
                writer.write(", shift=True")
            if self._modifiers & _ALT:
                writer.write(", alt=True")
            if self._modifiers & _SUPER:
                writer.write(", super=True")
            writer.write(")")
        elif self._kind == _KEY:
            writer.write(Key(self._code))
        elif self._kind == _MOUSE_BUTTON:
            writer.write(MouseButton(self._code))
        else:
            writer.write(GamepadButton(self._code))

    def _is_key(self) -> Bool:
        return self._kind == _KEY

    def _modifier_count(self) -> Int:
        """How many modifiers it needs: what makes one key binding more
        specific than another."""
        return pop_count(self._modifiers)

    def _modifiers_held(self, keyboard: _KeyboardState) -> Bool:
        """Whether every modifier it needs is held."""
        return (
            (not (self._modifiers & _CTRL) or keyboard.is_pressed(Key.CTRL))
            and (
                not (self._modifiers & _SHIFT) or keyboard.is_pressed(Key.SHIFT)
            )
            and (not (self._modifiers & _ALT) or keyboard.is_pressed(Key.ALT))
            and (
                not (self._modifiers & _SUPER) or keyboard.is_pressed(Key.SUPER)
            )
        )

    def _key_matches(self, keyboard: _KeyboardState) -> Bool:
        """Whether its key is held or went down this frame, with its
        modifiers held; for a key binding."""
        var key = Key(self._code)
        return (
            keyboard.is_pressed(key) or keyboard.just_pressed(key)
        ) and self._modifiers_held(keyboard)

    def _is_pressed(
        self, keyboard: _KeyboardState, mouse: _MouseState, pad: _GamepadState
    ) -> Bool:
        if self._kind == _KEY:
            return keyboard.is_pressed(
                Key(self._code)
            ) and self._modifiers_held(keyboard)
        if self._kind == _MOUSE_BUTTON:
            return mouse.is_pressed(MouseButton(self._code))
        return pad.is_pressed(GamepadButton(self._code))

    def _is_gamepad(self) -> Bool:
        return self._kind == _GAMEPAD_BUTTON

    def _just_typed(self, keyboard: _KeyboardState) -> Bool:
        """Whether its key went down or auto-repeated this frame, with its
        modifiers held; never, for a button."""
        return (
            self._kind == _KEY
            and keyboard.just_typed(Key(self._code))
            and self._modifiers_held(keyboard)
        )

    def _just_released(
        self, keyboard: _KeyboardState, mouse: _MouseState, pad: _GamepadState
    ) -> Bool:
        """Whether its key or button came up this frame, whatever the
        modifiers."""
        if self._kind == _KEY:
            return keyboard.just_released(Key(self._code))
        if self._kind == _MOUSE_BUTTON:
            return mouse.just_released(MouseButton(self._code))
        return pad.just_released(GamepadButton(self._code))

    def _just_pressed(
        self, keyboard: _KeyboardState, mouse: _MouseState, pad: _GamepadState
    ) -> Bool:
        if self._kind == _KEY:
            return keyboard.just_pressed(
                Key(self._code)
            ) and self._modifiers_held(keyboard)
        if self._kind == _MOUSE_BUTTON:
            return mouse.just_pressed(MouseButton(self._code))
        return pad.just_pressed(GamepadButton(self._code))
