"""Names of keys, buttons, and bindings, for saving, and labels, for showing."""

from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create.app._events import apply_events
from create.app._platform.event import Event, KeyboardLayoutChanged
from create.drawing._viewport import Viewport
from create.input._layout import _KeyboardLayout
from create.input.gamepad import _NAMED_BUTTONS
from create.input.gamepad_axis import _NAMED_AXES
from create.input.key import _NAMED_KEYS
from create.input.mouse import _NAMED_MOUSE_BUTTONS


def _check_round_trip(binding: Binding) raises:
    var name = binding.name()
    var back = Binding.from_name(name)
    assert_true(back, name)
    assert_equal(back.value(), binding)


def test_every_constant_reads_back_from_its_name() raises:
    comptime for i in range(len(_NAMED_KEYS)):
        comptime key = _NAMED_KEYS[i][0]
        assert_equal(Key.from_name(key.name()).value(), key)
        _check_round_trip(key)
    comptime for i in range(len(_NAMED_MOUSE_BUTTONS)):
        comptime button = _NAMED_MOUSE_BUTTONS[i][0]
        assert_equal(Mouse.from_name(button.name()).value(), button)
        _check_round_trip(button)
    comptime for i in range(len(_NAMED_BUTTONS)):
        comptime button = _NAMED_BUTTONS[i][0]
        assert_equal(Gamepad.from_name(button.name()).value(), button)
        _check_round_trip(button)
    comptime for i in range(len(_NAMED_AXES)):
        comptime axis = _NAMED_AXES[i][0]
        assert_true(GamepadAxis.from_name(axis.name()).value() == axis)
    assert_true(Stick.from_name(Stick.LEFT.name()).value() == Stick.LEFT)
    assert_true(Stick.from_name(Stick.RIGHT.name()).value() == Stick.RIGHT)


def test_a_key_or_button_without_a_constant_is_its_number() raises:
    assert_equal(Key(300).name(), "key_300")
    assert_equal(Mouse(8).name(), "button_8")
    assert_equal(Gamepad(30).name(), "button_30")
    _check_round_trip(Key(300))
    _check_round_trip(Mouse(8))
    _check_round_trip(Gamepad(30))
    # A number of a key with a constant is that key.
    assert_equal(Key.from_name("key_4").value(), Key.A)
    for name in ["key_", "key_x", "key_-1", "key_99999", "button_8"]:
        assert_false(Key.from_name(String(name)), String(name))


def test_binding_names() raises:
    assert_equal(Binding(Key.SPACE).name(), "space")
    assert_equal(Binding(Key.S, ctrl=True, shift=True).name(), "ctrl+shift+s")
    assert_equal(
        Binding(Key.Z, ctrl=True, by_label=True).name(), "ctrl+label_z"
    )
    assert_equal(Binding(Mouse.LEFT).name(), "mouse_left")
    assert_equal(Binding(Gamepad.SOUTH).name(), "gamepad_south")
    _check_round_trip(
        Binding(Key.UP, ctrl=True, shift=True, alt=True, super=True)
    )
    _check_round_trip(Binding(Key.SLASH, by_label=True))


def test_binding_from_name() raises:
    assert_equal(
        Binding.from_name(" Ctrl + Shift + Label_Z ").value(),
        Binding(Key.Z, ctrl=True, shift=True, by_label=True),
    )
    assert_equal(
        Binding.from_name("ctrl+/").value(), Binding(Key.SLASH, ctrl=True)
    )
    for name in [
        "",
        "+",
        "ctrl+",
        "jmup",
        "ctrl+jmup",
        "hyper+s",
        "ctrl+mouse_left",
        "mouse_south",
        "gamepad_left_ctrl",
        "label_",
    ]:
        assert_false(Binding.from_name(String(name)), String(name))


def _layout(changes: List[Tuple[Key, Int]]) -> _KeyboardLayout:
    """A layout with a US one's labels but for `changes`, each a key and its
    keycode."""
    var keycodes = List[Int](length=101, fill=0)
    for change in changes:
        keycodes[change[0].value] = change[1]
    return _KeyboardLayout(keycodes^)


def test_labels_without_a_layout_are_a_us_keyboards() raises:
    var input = Input()
    assert_equal(input.label(Key.W), "W")
    assert_equal(input.label(Key.ONE), "1")
    assert_equal(input.label(Key.ZERO), "0")
    assert_equal(input.label(Key.SLASH), "/")
    assert_equal(input.label(Key.NON_US_BACKSLASH), "\\")
    assert_equal(input.label(Key.PAGE_UP), "Page Up")
    assert_equal(input.label(Key.F11), "F11")
    assert_equal(input.label(Key.NUMPAD_EIGHT), "Numpad 8")
    assert_equal(input.label(Key.NUMPAD_ZERO), "Numpad 0")
    assert_equal(input.label(Key(300)), "Key 300")
    assert_equal(
        input.label(Binding(Key.S, ctrl=True, shift=True)), "Ctrl+Shift+S"
    )


def test_labels_of_buttons() raises:
    var input = Input()
    assert_equal(input.label(Mouse.LEFT), "Left Mouse Button")
    assert_equal(input.label(Mouse(8)), "Mouse Button 8")
    assert_equal(input.label(Mouse.WHEEL_UP), "Mouse Wheel Up")
    assert_equal(input.label(Gamepad.SOUTH), "Gamepad South")
    assert_equal(input.label(Gamepad.DPAD_LEFT), "Gamepad D-pad Left")
    assert_equal(input.label(Key.NONE), "None")
    assert_equal(input.label(Mouse.NONE), "None")
    assert_equal(input.label(Gamepad.NONE), "None")


def test_labels_follow_the_users_layout() raises:
    var input = Input()
    # French: W is where a US keyboard has Z.
    input._layout = _layout(
        [(Key.W, ord("z")), (Key.Z, ord("w")), (Key.SEMICOLON, ord("m"))]
    )
    assert_equal(input.label(Key.W), "Z")
    assert_equal(input.label(Key.SEMICOLON), "M")
    assert_equal(input.label(Key.PAGE_UP), "Page Up")
    # A key by its label is called by it.
    assert_equal(
        input.label(Binding(Key.Z, ctrl=True, by_label=True)), "Ctrl+Z"
    )
    # The name, for saving, stays the same.
    assert_equal(Key.W.name(), "w")

    # German: the sharp s has no upper case of one letter.
    input._layout = _layout(
        [
            (Key.MINUS, 0xDF),
            (Key.LEFT_BRACKET, 0xFC),
            (Key.NON_US_BACKSLASH, ord("<")),
        ]
    )
    assert_equal(input.label(Key.MINUS), "ß")
    assert_equal(input.label(Key.LEFT_BRACKET), "Ü")
    assert_equal(input.label(Key.NON_US_BACKSLASH), "<")
    assert_equal(input.label(Key.W), "W")


def test_changing_the_layout_changes_the_labels() raises:
    var app = App()
    var keycodes = List[Int](length=101, fill=0)
    keycodes[Key.Q.value] = ord("a")
    var events: List[Event] = [Event(KeyboardLayoutChanged(keycodes^))]
    _ = apply_events(events, Viewport(), app)
    assert_equal(app.input.label(Key.Q), "A")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
