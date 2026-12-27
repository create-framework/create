from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)

from create import *
from create.input._input_state import _input
from create.app._run_state import _reset_run, _new_input_frame


def _next_frame():
    """Clear last frame's edges, as the loop does before a frame's events."""
    _new_input_frame()


def _read():
    """Read the actions, as `step` does before `update`."""
    _input()[]._read_actions()


def test_a_key_presses_holds_and_releases_an_action() raises:
    _reset_run()
    Input.bind("jump", Key.SPACE)
    _read()
    assert_false(Input.is_pressed("jump"))

    _next_frame()
    _input()[]._key_down(Key.SPACE)
    _read()
    assert_true(Input.is_pressed("jump"))
    assert_true(Input.just_pressed("jump"))
    assert_false(Input.just_released("jump"))

    _next_frame()
    _read()
    assert_true(Input.is_pressed("jump"))
    assert_false(Input.just_pressed("jump"))

    _next_frame()
    _input()[]._key_up(Key.SPACE)
    _read()
    assert_false(Input.is_pressed("jump"))
    assert_true(Input.just_released("jump"))


def test_mouse_and_gamepad_buttons_bind_too() raises:
    _reset_run()
    _input()[]._gamepads._connect(1, "Test pad")
    Input.bind("fire", Mouse.LEFT)
    Input.bind("jump", Gamepad.SOUTH)
    Input.bind("aim", Gamepad.LEFT_TRIGGER)
    _next_frame()
    _input()[]._mouse_button_down(Mouse.LEFT, Point(0, 0))
    _input()[]._gamepads._button_down(1, Gamepad.SOUTH)
    _input()[]._gamepads._axis_moved(1, 4, 0.9)  # the left trigger, pulled
    _read()
    assert_true(Input.just_pressed("fire"))
    assert_true(Input.just_pressed("jump"))
    assert_true(Input.is_pressed("aim"))


def test_a_second_binding_held_is_no_second_press() raises:
    _reset_run()
    Input.bind("jump", Key.SPACE, Key.W)
    _next_frame()
    _input()[]._key_down(Key.W)
    _read()
    assert_true(Input.just_pressed("jump"))

    _next_frame()
    _input()[]._key_down(Key.SPACE)
    _read()
    assert_false(Input.just_pressed("jump"))

    _next_frame()
    _input()[]._key_up(Key.W)
    _read()
    assert_true(Input.is_pressed("jump"))
    assert_false(Input.just_released("jump"))

    _next_frame()
    _input()[]._key_up(Key.SPACE)
    _read()
    assert_true(Input.just_released("jump"))


def test_one_binding_taking_over_from_another_is_no_new_press() raises:
    _reset_run()
    Input.bind("jump", Key.W, Key.SPACE)
    _press(Key.W)
    _next_frame()
    _input()[]._key_up(Key.W)
    _input()[]._key_down(Key.SPACE)
    _read()
    assert_true(Input.is_pressed("jump"))
    assert_false(Input.just_pressed("jump"))
    assert_false(Input.just_released("jump"))


def test_a_tap_within_one_frame_presses_and_releases() raises:
    _reset_run()
    Input.bind("jump", Key.SPACE)
    _next_frame()
    _input()[]._key_down(Key.SPACE)
    _input()[]._key_up(Key.SPACE)
    _read()
    assert_true(Input.just_pressed("jump"))
    assert_true(Input.just_released("jump"))
    assert_false(Input.is_pressed("jump"))

    _next_frame()
    _read()
    assert_false(Input.just_pressed("jump"))
    assert_false(Input.just_released("jump"))


def test_a_key_let_go_and_pressed_between_frames_presses_again() raises:
    _reset_run()
    Input.bind("jump", Key.SPACE)
    _press(Key.SPACE)
    _next_frame()
    _input()[]._key_up(Key.SPACE)
    _input()[]._key_down(Key.SPACE)
    _read()
    assert_true(Input.is_pressed("jump"))
    assert_true(Input.just_released("jump"))
    assert_true(Input.just_pressed("jump"))


def test_focus_loss_releases_an_action() raises:
    _reset_run()
    Input.bind("walk", Key.D)
    _next_frame()
    _input()[]._key_down(Key.D)
    _read()
    _next_frame()
    _input()[]._release_held()
    _read()
    assert_false(Input.is_pressed("walk"))
    assert_true(Input.just_released("walk"))


def test_a_gamepad_binding_reads_its_players_pad() raises:
    _reset_run()
    _input()[]._gamepads._connect(1, "Pad one")
    _input()[]._gamepads._connect(2, "Pad two")
    Input.bind("jump", Gamepad.SOUTH)
    Input.bind("jump", Gamepad.SOUTH, player=1)
    _next_frame()
    _input()[]._gamepads._button_down(2, Gamepad.SOUTH)
    _read()
    assert_false(Input.is_pressed("jump"))
    assert_true(Input.is_pressed("jump", player=1))


def test_a_key_binding_reads_the_keyboard_in_any_players_map() raises:
    _reset_run()
    Input.bind("jump", Key.UP, player=1)
    _next_frame()
    _input()[]._key_down(Key.UP)
    _read()
    assert_true(Input.just_pressed("jump", player=1))


def _is_jumping() -> Bool:
    """Read an action through `Input`."""
    return Input.is_pressed("jump")


def test_actions_read_through_an_immutable_app() raises:
    _reset_run()
    Input.bind("jump", Key.SPACE)
    _next_frame()
    _input()[]._key_down(Key.SPACE)
    _read()
    assert_true(_is_jumping())


def test_unbind_leaves_the_action_never_held() raises:
    _reset_run()
    Input.bind("jump", Key.SPACE)
    Input.unbind("jump")
    _next_frame()
    _input()[]._key_down(Key.SPACE)
    _read()
    assert_false(Input.is_pressed("jump"))
    assert_equal(len(Input.bindings("jump")), 0)

    Input.bind("jump", Key.J)
    _read()
    assert_false(Input.is_pressed("jump"))
    _next_frame()
    _input()[]._key_down(Key.J)
    _read()
    assert_true(Input.just_pressed("jump"))


def test_binding_twice_adds_once() raises:
    _reset_run()
    Input.bind("jump", Key.SPACE, Key.SPACE)
    Input.bind("jump", Key.SPACE, Key.W)
    Input.bind("jump", Binding(Key.SPACE, alt=True))
    var bindings = Input.bindings("jump")
    assert_equal(len(bindings), 3)
    assert_true(bindings[0] == Key.SPACE)
    assert_true(bindings[1] == Key.W)


def test_an_action_in_a_constant_reads_as_its_name() raises:
    comptime JUMP = Action("jump")
    _reset_run()
    Input.bind(JUMP, Key.SPACE)
    _next_frame()
    _input()[]._key_down(Key.SPACE)
    _read()
    assert_true(Input.just_pressed("jump"))
    assert_true(JUMP == "jump")


def _press(*keys: Key):
    """Hold `keys`, in order, in a new frame, and read the actions."""
    _next_frame()
    for key in keys:
        _input()[]._key_down(key)
    _read()


def test_the_binding_with_more_modifiers_wins() raises:
    _reset_run()
    Input.bind("save", Binding(Key.S, ctrl=True))
    Input.bind("down", Key.S)
    _press(Key.LEFT_CTRL, Key.S)
    assert_true(Input.just_pressed("save"))
    assert_false(Input.is_pressed("down"))


def test_a_key_alone_reads_as_its_plain_binding() raises:
    _reset_run()
    Input.bind("save", Binding(Key.S, ctrl=True))
    Input.bind("down", Key.S)
    _press(Key.S)
    assert_true(Input.just_pressed("down"))
    assert_false(Input.is_pressed("save"))


def test_a_modifier_nothing_binds_leaves_the_plain_binding() raises:
    _reset_run()
    Input.bind("down", Key.S)
    _press(Key.RIGHT_CTRL, Key.S)
    assert_true(Input.is_pressed("down"))


def test_shift_tab_beats_tab() raises:
    _reset_run()
    Input.bind("next", Key.TAB)
    Input.bind("previous", Binding(Key.TAB, shift=True))
    _press(Key.LEFT_SHIFT, Key.TAB)
    assert_true(Input.just_pressed("previous"))
    assert_false(Input.is_pressed("next"))


def test_a_binding_needs_all_its_modifiers() raises:
    _reset_run()
    Input.bind("redo", Binding(Key.Z, ctrl=True, shift=True))
    _press(Key.LEFT_CTRL, Key.Z)
    assert_false(Input.is_pressed("redo"))
    _press(Key.RIGHT_SHIFT)
    assert_true(Input.just_pressed("redo"))


def test_letting_go_of_a_modifier_moves_the_hold() raises:
    _reset_run()
    Input.bind("save", Binding(Key.S, ctrl=True))
    Input.bind("down", Key.S)
    _press(Key.LEFT_CTRL, Key.S)
    _next_frame()
    _input()[]._key_up(Key.LEFT_CTRL)
    _read()
    assert_true(Input.just_released("save"))
    assert_true(Input.just_pressed("down"))


def _bind_move():
    Input.bind_vector(
        "move", left=Key.A, right=Key.D, down=Key.S, up=Key.W, stick=Stick.LEFT
    )


def test_keys_pull_a_vector() raises:
    _reset_run()
    _bind_move()
    _read()
    assert_equal(Input.vector("move"), Vector.ZERO)
    _press(Key.D)
    assert_equal(Input.vector("move"), Vector.RIGHT)
    _press(Key.W)
    var diagonal = Input.vector("move")
    assert_almost_equal(diagonal.magnitude(), 1.0)
    assert_almost_equal(diagonal.x, diagonal.y)


def test_opposite_keys_cancel() raises:
    _reset_run()
    _bind_move()
    _press(Key.A, Key.D)
    assert_equal(Input.vector("move"), Vector.ZERO)


def test_a_stick_adds_to_the_keys_within_the_unit_circle() raises:
    _reset_run()
    _input()[]._gamepads._connect(1, "Test pad")
    _bind_move()
    _next_frame()
    _input()[]._gamepads._axis_moved(1, 0, 1.0)  # the left stick, right
    _read()
    assert_almost_equal(Input.vector("move").x, 1.0)
    _press(Key.W)
    var both = Input.vector("move")
    assert_almost_equal(both.magnitude(), 1.0)
    assert_true(both.x > 0 and both.y > 0)


def test_a_second_call_binds_more_keys() raises:
    _reset_run()
    _bind_move()
    Input.bind_vector(
        "move", left=Key.LEFT, right=Key.RIGHT, down=Key.DOWN, up=Key.UP
    )
    _press(Key.UP)
    assert_equal(Input.vector("move"), Vector.UP)
    assert_equal(len(Input.bindings("move")), 8)


def test_keys_and_a_trigger_pull_an_axis() raises:
    _reset_run()
    _input()[]._gamepads._connect(1, "Test pad")
    Input.bind_axis(
        "throttle",
        negative=Key.Q,
        positive=Key.E,
        gamepad_axis=GamepadAxis.RIGHT_TRIGGER,
    )
    _press(Key.Q)
    assert_equal(Input.axis("throttle"), -1.0)
    _next_frame()
    _input()[]._key_up(Key.Q)
    _input()[]._gamepads._axis_moved(1, 5, 0.25)  # the right trigger
    _read()
    assert_almost_equal(Input.axis("throttle"), 0.25)
    _press(Key.E)
    assert_equal(Input.axis("throttle"), 1.0)


def test_a_stick_axis_reads_its_direction() raises:
    _reset_run()
    _input()[]._gamepads._connect(1, "Test pad")
    Input.bind_axis("turn", gamepad_axis=GamepadAxis.LEFT_Y)
    _next_frame()
    _input()[]._gamepads._axis_moved(1, 1, -1.0)  # the left stick, pushed up
    _read()
    assert_almost_equal(Input.axis("turn"), 1.0)


def test_an_axis_reads_its_players_pad() raises:
    _reset_run()
    _input()[]._gamepads._connect(1, "Pad one")
    _input()[]._gamepads._connect(2, "Pad two")
    Input.bind_vector("move", stick=Stick.RIGHT, player=1)
    _next_frame()
    _input()[]._gamepads._axis_moved(1, 2, 1.0)  # pad one's right stick
    _read()
    assert_equal(Input.vector("move", player=1), Vector.ZERO)
    _next_frame()
    _input()[]._gamepads._axis_moved(2, 2, 1.0)  # pad two's
    _read()
    assert_almost_equal(Input.vector("move", player=1).x, 1.0)


def test_an_unbound_action_can_be_bound_another_way() raises:
    _reset_run()
    Input.bind("move", Key.D)
    Input.unbind("move")
    _bind_move()
    _press(Key.D)
    assert_equal(Input.vector("move"), Vector.RIGHT)


def test_a_shortcut_wins_over_a_direction() raises:
    _reset_run()
    _bind_move()
    Input.bind("save", Binding(Key.S, ctrl=True))
    _press(Key.LEFT_CTRL, Key.S)
    assert_true(Input.is_pressed("save"))
    assert_equal(Input.vector("move"), Vector.ZERO)


def test_sticks_and_axes_by_name() raises:
    assert_true(Stick.from_name("left").value() == Stick.LEFT)
    assert_false(Stick.from_name("middle"))
    assert_true(
        GamepadAxis.from_name("right_trigger").value()
        == GamepadAxis.RIGHT_TRIGGER
    )
    assert_false(GamepadAxis.from_name("z"))
    assert_false(GamepadAxis.from_name("none"))  # names no axis


def test_a_live_reading_tells_the_keyboard_from_a_gamepad() raises:
    _reset_run()
    _input()[]._gamepads._connect(1, "Test pad")
    Input.bind("accept", Key.ENTER, Gamepad.SOUTH)
    _next_frame()
    _input()[]._gamepads._button_down(1, Gamepad.SOUTH)
    var keys = (
        _input()[]
        ._actions[0]
        ._keyboard_reading("accept", _input()[]._keyboard, _input()[]._mouse)
    )
    var buttons = (
        _input()[]
        ._actions[0]
        ._gamepad_reading(
            "accept", _input()[]._keyboard, _input()[]._gamepads._slots[0]
        )
    )
    assert_false(keys.just_pressed)
    assert_true(buttons.just_pressed)
    assert_true(buttons.held)


def test_a_live_reading_needs_no_read_by_the_loop() raises:
    _reset_run()
    Input.bind("next", Key.TAB)
    _next_frame()
    _input()[]._key_down(Key.TAB)  # no `_read_actions` after it
    var reading = (
        _input()[]
        ._actions[0]
        ._keyboard_reading("next", _input()[]._keyboard, _input()[]._mouse)
    )
    assert_true(reading.just_pressed)
    assert_true(reading.typed)
    assert_true(reading.held)


def test_a_live_reading_repeats_with_a_held_key() raises:
    _reset_run()
    Input.bind("next", Key.TAB)
    _press(Key.TAB)
    _next_frame()
    _input()[]._key_down(Key.TAB)  # the system's auto-repeat
    var reading = (
        _input()[]
        ._actions[0]
        ._keyboard_reading("next", _input()[]._keyboard, _input()[]._mouse)
    )
    assert_false(reading.just_pressed)
    assert_true(reading.typed)


def test_a_live_reading_keeps_the_most_specific_binding() raises:
    _reset_run()
    Input.bind("next", Key.TAB)
    Input.bind("previous", Binding(Key.TAB, shift=True))
    _next_frame()
    _input()[]._key_down(Key.LEFT_SHIFT)
    _input()[]._key_down(Key.TAB)
    var next = (
        _input()[]
        ._actions[0]
        ._keyboard_reading("next", _input()[]._keyboard, _input()[]._mouse)
    )
    var previous = (
        _input()[]
        ._actions[0]
        ._keyboard_reading("previous", _input()[]._keyboard, _input()[]._mouse)
    )
    assert_false(next.typed)
    assert_true(previous.typed)


def test_a_live_reading_of_an_unknown_action_reads_nothing() raises:
    _reset_run()
    var reading = (
        _input()[]
        ._actions[0]
        ._keyboard_reading("nothing", _input()[]._keyboard, _input()[]._mouse)
    )
    assert_false(reading.held or reading.just_pressed or reading.typed)


def test_printing() raises:
    assert_equal(String(Action("jump")), 'Action("jump")')
    assert_equal(String(Binding(Key.SPACE)), "Key.SPACE")
    assert_equal(String(Binding(Mouse.RIGHT)), "Mouse.RIGHT")
    assert_equal(String(Binding(Gamepad.SOUTH)), "Gamepad.SOUTH")
    assert_equal(
        String(Binding(Key.Z, ctrl=True, shift=True)),
        "Binding(Key.Z, ctrl=True, shift=True)",
    )
    assert_equal(
        String(Binding(Key.Q, alt=True, super=True)),
        "Binding(Key.Q, alt=True, super=True)",
    )
    assert_equal(String(Stick.RIGHT), "Stick.RIGHT")
    assert_equal(String(GamepadAxis.LEFT_Y), "GamepadAxis.LEFT_Y")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
