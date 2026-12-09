from .key import Key
from .keyboard import Keyboard
from .mouse import Mouse
from .mouse_button import MouseButton
from .gamepad import Gamepad
from .gamepad_button import GamepadButton

# What a binding reads.
comptime _KEY = 0
comptime _MOUSE_BUTTON = 1
comptime _GAMEPAD_BUTTON = 2


struct Binding(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """One key or button bound to an action: a `Key`, a `MouseButton` or a
    `GamepadButton`. Each converts to a `Binding`, so `bind` takes them as
    they are: `bind("jump", Key.SPACE, GamepadButton.SOUTH)`.

    A trigger is bound as its button, `GamepadButton.RIGHT_TRIGGER`, which
    is down while the trigger is pulled past `Gamepad.TRIGGER_PRESS`.

    It prints as the key or button it reads, as it is written in a `bind`.
    """

    var _kind: Int
    var _code: Int

    @implicit
    def __init__(out self, key: Key):
        """A binding to `key`."""
        self._kind = _KEY
        self._code = key.value

    @implicit
    def __init__(out self, button: MouseButton):
        """A binding to a mouse button."""
        self._kind = _MOUSE_BUTTON
        self._code = button.value

    @implicit
    def __init__(out self, button: GamepadButton):
        """A binding to a gamepad button, on the pad of the player whose
        map holds it."""
        self._kind = _GAMEPAD_BUTTON
        self._code = button.value

    def __eq__(self, other: Binding) -> Bool:
        return self._kind == other._kind and self._code == other._code

    def __ne__(self, other: Binding) -> Bool:
        return not self == other

    def write_to[W: Writer](self, mut writer: W):
        if self._kind == _KEY:
            writer.write(Key(self._code))
        elif self._kind == _MOUSE_BUTTON:
            writer.write(MouseButton(self._code))
        else:
            writer.write(GamepadButton(self._code))

    def _is_down(self, keyboard: Keyboard, mouse: Mouse, pad: Gamepad) -> Bool:
        if self._kind == _KEY:
            return keyboard.is_down(Key(self._code))
        if self._kind == _MOUSE_BUTTON:
            return mouse.is_down(MouseButton(self._code))
        return pad.is_down(GamepadButton(self._code))

    def _just_pressed(
        self, keyboard: Keyboard, mouse: Mouse, pad: Gamepad
    ) -> Bool:
        if self._kind == _KEY:
            return keyboard.just_pressed(Key(self._code))
        if self._kind == _MOUSE_BUTTON:
            return mouse.just_pressed(MouseButton(self._code))
        return pad.just_pressed(GamepadButton(self._code))
