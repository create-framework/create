from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *


def _next_frame(mut context: Context):
    """Clear last frame's edges, as the loop does before a frame's events."""
    context._new_input_frame()


def _read(mut context: Context):
    """Read the actions, as `step` does before `update`."""
    context._read_actions()


def test_a_key_presses_holds_and_releases_an_action() raises:
    var context = Context()
    context.actions().bind("jump", Key.SPACE)
    _read(context)
    assert_false(context.actions().is_down("jump"))

    _next_frame(context)
    context.keyboard._key_down(Key.SPACE)
    _read(context)
    assert_true(context.actions().is_down("jump"))
    assert_true(context.actions().just_pressed("jump"))
    assert_false(context.actions().just_released("jump"))

    _next_frame(context)
    _read(context)
    assert_true(context.actions().is_down("jump"))
    assert_false(context.actions().just_pressed("jump"))

    _next_frame(context)
    context.keyboard._key_up(Key.SPACE)
    _read(context)
    assert_false(context.actions().is_down("jump"))
    assert_true(context.actions().just_released("jump"))


def test_mouse_and_gamepad_buttons_bind_too() raises:
    var context = Context()
    context._gamepads._connect(1, "Test pad")
    context.actions().bind("fire", MouseButton.LEFT)
    context.actions().bind("jump", GamepadButton.SOUTH)
    context.actions().bind("aim", GamepadButton.LEFT_TRIGGER)
    _next_frame(context)
    context.mouse._button_down(MouseButton.LEFT, Point(0, 0))
    context._gamepads._button_down(1, GamepadButton.SOUTH)
    context._gamepads._axis_moved(1, 4, 0.9)  # the left trigger, pulled
    _read(context)
    assert_true(context.actions().just_pressed("fire"))
    assert_true(context.actions().just_pressed("jump"))
    assert_true(context.actions().is_down("aim"))


def test_a_second_binding_held_is_no_second_press() raises:
    var context = Context()
    context.actions().bind("jump", Key.SPACE, Key.W)
    _next_frame(context)
    context.keyboard._key_down(Key.W)
    _read(context)
    assert_true(context.actions().just_pressed("jump"))

    _next_frame(context)
    context.keyboard._key_down(Key.SPACE)
    _read(context)
    assert_false(context.actions().just_pressed("jump"))

    _next_frame(context)
    context.keyboard._key_up(Key.W)
    _read(context)
    assert_true(context.actions().is_down("jump"))
    assert_false(context.actions().just_released("jump"))

    _next_frame(context)
    context.keyboard._key_up(Key.SPACE)
    _read(context)
    assert_true(context.actions().just_released("jump"))


def test_a_tap_within_one_frame_presses_and_releases() raises:
    var context = Context()
    context.actions().bind("jump", Key.SPACE)
    _next_frame(context)
    context.keyboard._key_down(Key.SPACE)
    context.keyboard._key_up(Key.SPACE)
    _read(context)
    assert_true(context.actions().just_pressed("jump"))
    assert_true(context.actions().just_released("jump"))
    assert_false(context.actions().is_down("jump"))

    _next_frame(context)
    _read(context)
    assert_false(context.actions().just_pressed("jump"))
    assert_false(context.actions().just_released("jump"))


def test_focus_loss_releases_an_action() raises:
    var context = Context()
    context.actions().bind("walk", Key.D)
    _next_frame(context)
    context.keyboard._key_down(Key.D)
    _read(context)
    _next_frame(context)
    context._release_held()
    _read(context)
    assert_false(context.actions().is_down("walk"))
    assert_true(context.actions().just_released("walk"))


def test_a_gamepad_binding_reads_its_players_pad() raises:
    var context = Context()
    context._gamepads._connect(1, "Pad one")
    context._gamepads._connect(2, "Pad two")
    context.actions(0).bind("jump", GamepadButton.SOUTH)
    context.actions(1).bind("jump", GamepadButton.SOUTH)
    _next_frame(context)
    context._gamepads._button_down(2, GamepadButton.SOUTH)
    _read(context)
    assert_false(context.actions(0).is_down("jump"))
    assert_true(context.actions(1).is_down("jump"))


def test_a_key_binding_reads_the_keyboard_in_any_players_map() raises:
    var context = Context()
    context.actions(1).bind("jump", Key.UP)
    _next_frame(context)
    context.keyboard._key_down(Key.UP)
    _read(context)
    assert_true(context.actions(1).just_pressed("jump"))


def test_unbind_leaves_the_action_never_down() raises:
    var context = Context()
    context.actions().bind("jump", Key.SPACE)
    context.actions().unbind("jump")
    _next_frame(context)
    context.keyboard._key_down(Key.SPACE)
    _read(context)
    assert_false(context.actions().is_down("jump"))
    assert_equal(len(context.actions().bindings("jump")), 0)

    context.actions().bind("jump", Key.J)
    _read(context)
    assert_false(context.actions().is_down("jump"))
    _next_frame(context)
    context.keyboard._key_down(Key.J)
    _read(context)
    assert_true(context.actions().just_pressed("jump"))


def test_binding_twice_adds_once() raises:
    var context = Context()
    context.actions().bind("jump", Key.SPACE, Key.SPACE)
    context.actions().bind("jump", Key.SPACE, Key.W)
    var bindings = context.actions().bindings("jump")
    assert_equal(len(bindings), 2)
    assert_true(bindings[0] == Key.SPACE)
    assert_true(bindings[1] == Key.W)


def test_an_action_in_a_constant_reads_as_its_name() raises:
    comptime JUMP = Action("jump")
    var context = Context()
    context.actions().bind(JUMP, Key.SPACE)
    _next_frame(context)
    context.keyboard._key_down(Key.SPACE)
    _read(context)
    assert_true(context.actions().just_pressed("jump"))
    assert_true(JUMP == "jump")


def test_printing() raises:
    assert_equal(String(Action("jump")), 'Action("jump")')
    assert_equal(String(Binding(Key.SPACE)), "Key.SPACE")
    assert_equal(String(Binding(MouseButton.RIGHT)), "MouseButton.RIGHT")
    assert_equal(String(Binding(GamepadButton.SOUTH)), "GamepadButton.SOUTH")
    var map = ActionMap()
    map.bind("jump", Key.SPACE, GamepadButton.SOUTH)
    map.bind("fire", MouseButton.LEFT)
    assert_equal(
        String(map),
        (
            "ActionMap(jump=[Key.SPACE, GamepadButton.SOUTH],"
            " fire=[MouseButton.LEFT])"
        ),
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
