from .key import Key
from ._keyboard import _KeyboardState
from ._layout import _KeyboardLayout, _us_label
from ._modifiers import _Modifiers
from ._name import _words
from .keyboard_event import KeyboardEvent
from ._mouse import _MouseState
from .mouse import Mouse
from ._gamepad import _GamepadState
from .gamepad import Gamepad

# What a binding reads.
comptime _KEY = 0
comptime _MOUSE_BUTTON = 1
comptime _GAMEPAD_BUTTON = 2


struct Binding(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """One key or button bound to an action: a `Key`, a `Mouse`, or a
    `Gamepad`. Each converts to a `Binding`, so `bind` takes them as
    they are: `bind("jump", Key.SPACE, Gamepad.SOUTH)`.

    A trigger is bound as its button, `Gamepad.RIGHT_TRIGGER`, which
    is held while the trigger is pulled past `Input.GAMEPAD_TRIGGER_PRESS`,
    and the wheel as `Mouse.WHEEL_UP` and the other ways it turns. In an axis
    or a vector, both pull by how far they are pulled or turned.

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

    To keep one in a settings file, save its `name`, such as `"ctrl+s"` or
    `"gamepad_south"`, and read it back with `from_name`. To show one to the
    player, use `Input.label`, which knows their keyboard.

    It prints as it is written in a `bind`: `Key.SPACE`, or
    `Binding(Key.S, ctrl=True)` with modifiers or `by_label`.
    """

    var _kind: Int
    var _code: Int
    var _modifiers: _Modifiers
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
        self._code = key.value
        self._modifiers = _Modifiers(
            ctrl=ctrl, shift=shift, alt=alt, super=super
        )
        self._by_label = by_label and key._has_label()

    @implicit
    def __init__(out self, button: Mouse):
        """A binding to a mouse button."""
        self._kind = _MOUSE_BUTTON
        self._code = button.value
        self._modifiers = _Modifiers()
        self._by_label = False

    @implicit
    def __init__(out self, button: Gamepad):
        """A binding to a gamepad button, on the pad of the player whose
        map holds it."""
        self._kind = _GAMEPAD_BUTTON
        self._code = button.value
        self._modifiers = _Modifiers()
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
        if self._kind == _KEY and (
            self._modifiers.count() > 0 or self._by_label
        ):
            writer.write("Binding(", Key(self._code))
            if self._modifiers.ctrl():
                writer.write(", ctrl=True")
            if self._modifiers.shift():
                writer.write(", shift=True")
            if self._modifiers.alt():
                writer.write(", alt=True")
            if self._modifiers.super():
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

    @staticmethod
    def from_name(name: String) -> Optional[Binding]:
        """The binding called `name`, as `name()` gives it, case folded: a
        key's name, such as `"space"`, `"page_up"`, or `"/"`, a mouse
        button's after `mouse_`, such as `"mouse_left"`, or a gamepad
        button's after `gamepad_`, such as `"gamepad_south"`. A key's
        modifiers come before it, each followed by a `+`, and `label_` just
        before the key finds it by its label: `"ctrl+shift+s"`,
        `"ctrl+label_z"`. Spaces around a part are ignored. `None` for a name
        that is none of these.
        """
        var parts = name.lower().split("+")
        var last = String(parts[len(parts) - 1].strip())
        if len(parts) == 1:
            if last.startswith("mouse_"):
                var button = Mouse.from_name(String(last[byte=6:]))
                if button:
                    return Binding(button.value())
                return None
            if last.startswith("gamepad_"):
                var button = Gamepad.from_name(String(last[byte=8:]))
                if button:
                    return Binding(button.value())
                return None
        var ctrl = False
        var shift = False
        var alt = False
        var super = False
        for i in range(len(parts) - 1):
            var modifier = String(parts[i].strip())
            if modifier == "ctrl":
                ctrl = True
            elif modifier == "shift":
                shift = True
            elif modifier == "alt":
                alt = True
            elif modifier == "super":
                super = True
            else:
                return None
        var by_label = last.startswith("label_")
        var key = Key.from_name(String(last[byte=6:]) if by_label else last)
        if not key:
            return None
        return Binding(
            key.value(),
            ctrl=ctrl,
            shift=shift,
            alt=alt,
            super=super,
            by_label=by_label,
        )

    def name(self) -> String:
        """The binding's name, for saving, which `from_name` reads back:
        `"space"`, `"ctrl+shift+s"`, `"ctrl+label_z"` for a key found by its
        label, `"mouse_left"`, or `"gamepad_south"`."""
        if self._kind == _MOUSE_BUTTON:
            return "mouse_" + Mouse(self._code).name()
        if self._kind == _GAMEPAD_BUTTON:
            return "gamepad_" + Gamepad(self._code).name()
        var name = String()
        if self._modifiers.ctrl():
            name += "ctrl+"
        if self._modifiers.shift():
            name += "shift+"
        if self._modifiers.alt():
            name += "alt+"
        if self._modifiers.super():
            name += "super+"
        if self._by_label:
            name += "label_"
        return name + Key(self._code).name()

    def _label(self, layout: _KeyboardLayout) -> String:
        """What to call it on a screen; see `Input.label`."""
        if self._kind == _MOUSE_BUTTON:
            var button = Mouse(self._code)
            if button == Mouse.NONE:
                return "None"
            if Mouse.LEFT.value <= button.value <= Mouse.FORWARD.value:
                return _words(button.name()) + " Mouse Button"
            return "Mouse " + _words(button.name())
        if self._kind == _GAMEPAD_BUTTON:
            var button = Gamepad(self._code)
            if button == Gamepad.NONE:
                return "None"
            return "Gamepad " + _words(button.name()).replace("Dpad", "D-pad")
        var label = String()
        if self._modifiers.ctrl():
            label += "Ctrl+"
        if self._modifiers.shift():
            label += "Shift+"
        if self._modifiers.alt():
            label += _us_label(Key.ALT) + "+"
        if self._modifiers.super():
            label += _us_label(Key.SUPER) + "+"
        var key = Key(self._code)
        return label + (_us_label(key) if self._by_label else layout.label(key))

    def _is_none(self) -> Bool:
        """Whether it is no key or button at all, which binds nothing."""
        return (
            self == Binding(Key.NONE)
            or self == Binding(Mouse.NONE)
            or self == Binding(Gamepad.NONE)
        )

    def _is_key(self) -> Bool:
        return self._kind == _KEY

    def _modifier_count(self) -> Int:
        """How many modifiers it needs: what makes one key binding more
        specific than another."""
        return self._modifiers.count()

    def _modifiers_match(self, keyboard: _KeyboardState) -> Bool:
        """Whether every modifier it needs is held, or was as its key went
        down this frame: a shortcut tapped within one frame has let go of
        them by the end of it."""
        if keyboard._modifiers().include(self._modifiers):
            return True
        var key = Key(self._code)
        if not keyboard.just_pressed(key, by_label=self._by_label):
            return False
        for ref event in keyboard.events():
            if event.is_press(
                key, by_label=self._by_label
            ) and event._modifiers().include(self._modifiers):
                return True
        return False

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

    def _pull(
        self, keyboard: _KeyboardState, mouse: _MouseState, pad: _GamepadState
    ) -> Float64:
        """How hard it pulls an axis or a vector: how far a trigger is pulled
        or the wheel turned this frame, and 1 for anything else held."""
        if self == Binding(Gamepad.LEFT_TRIGGER):
            return pad.left_trigger
        if self == Binding(Gamepad.RIGHT_TRIGGER):
            return pad.right_trigger
        if self._kind == _MOUSE_BUTTON and Mouse(self._code)._is_wheel():
            return mouse.wheel_turn(Mouse(self._code))
        return 1.0 if self._is_pressed(keyboard, mouse, pad) else 0.0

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

    def _needs_exactly(self, modifiers: _Modifiers) -> Bool:
        """Whether `modifiers` are the ones it needs and no others, leaving
        out the one its key is."""
        return modifiers.without(
            _Modifiers.of(Key(self._code))
        ) == self._modifiers.without(_Modifiers.of(Key(self._code)))

    def _is_pressed_alone(
        self, keyboard: _KeyboardState, mouse: _MouseState, pad: _GamepadState
    ) -> Bool:
        """Whether its key or button is held, a key with exactly its
        modifiers: read with no action to say which of several shortcuts on
        a key is meant."""
        return self._is_pressed(keyboard, mouse, pad) and (
            self._kind != _KEY or self._needs_exactly(keyboard._modifiers())
        )

    def _just_pressed_alone(
        self,
        keyboard: _KeyboardState,
        mouse: _MouseState,
        pad: _GamepadState,
        *,
        repeats: Bool,
    ) -> Bool:
        """Whether its key or button went down this frame, a key with
        exactly its modifiers held at the time, or repeated, with
        `repeats`."""
        if self._kind != _KEY:
            return self._just_pressed(keyboard, mouse, pad)
        var key = Key(self._code)
        for ref event in keyboard.events():
            if (
                event.is_press(key, by_label=self._by_label)
                or (repeats and event.is_repeat(key, by_label=self._by_label))
            ) and self._needs_exactly(event._modifiers()):
                return True
        return False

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
            and event._modifiers().include(self._modifiers)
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
