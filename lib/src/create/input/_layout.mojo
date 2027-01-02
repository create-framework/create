"""Internal: what the user's keyboard layout prints on each key, for
`Input.label`."""

from std.sys import CompilationTarget

from ._name import _words
from .key import Key, _us_character


struct _KeyboardLayout(Copyable, Movable):
    """The keycode the user's layout gives each key, by `Key.value`, as SDL
    numbers it: the character the key types unshifted. Empty for a US layout,
    which is what a headless run has."""

    var _keycodes: List[Int]

    def __init__(out self, var keycodes: List[Int] = []):
        self._keycodes = keycodes^

    def label(self, key: Key) -> String:
        """What the user's keyboard prints on `key`, or its name as words for
        a key without a character on it."""
        var has_character = key._has_label() or key == Key.NON_US_BACKSLASH
        if has_character and key.value < len(self._keycodes):
            var keycode = self._keycodes[key.value]
            if Key._is_character(keycode):
                return _character_label(keycode)
        return _us_label(key)


def _us_label(key: Key) -> String:
    """What a US keyboard prints on `key`, or its name as words for a key
    without a character on it."""
    if key._has_label():
        return _character_label(_us_character(key))
    if key == Key.NON_US_BACKSLASH:
        return "\\"
    comptime if CompilationTarget.is_macos():
        if key == Key.ALT:
            return "Option"
        if key == Key.LEFT_ALT:
            return "Left Option"
        if key == Key.RIGHT_ALT:
            return "Right Option"
        if key == Key.SUPER:
            return "Command"
        if key == Key.LEFT_SUPER:
            return "Left Command"
        if key == Key.RIGHT_SUPER:
            return "Right Command"
    if Key.NUMPAD_ONE.value <= key.value < Key.NUMPAD_ZERO.value:
        return String("Numpad ", key.value - Key.NUMPAD_ONE.value + 1)
    if key == Key.NUMPAD_ZERO:
        return "Numpad 0"
    return _words(key.name())


def _character_label(character: Int) -> String:
    """`character`, a code point, as a key's label: in upper case, unless that
    is more than one character, as the German sharp s is."""
    var text = String(chr(character))
    var upper = text.upper()
    return upper if upper.count_codepoints() == 1 else text
