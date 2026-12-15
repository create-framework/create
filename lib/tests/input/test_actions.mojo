from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)

from create import *


def _next_frame(mut context: Context):
    """Clear last frame's edges, as the loop does before a frame's events."""
    context._new_input_frame()


def _read(mut context: Context):
    """Read the actions, as `step` does before `update`."""
    context.input._read_actions()


def test_a_key_presses_holds_and_releases_an_action() raises:
    var context = Context()
    context.input.bind("jump", Key.SPACE)
    _read(context)
    assert_false(context.input.is_pressed("jump"))

    _next_frame(context)
    context.input._key_down(Key.SPACE)
    _read(context)
    assert_true(context.input.is_pressed("jump"))
    assert_true(context.input.just_pressed("jump"))
    assert_false(context.input.just_released("jump"))

    _next_frame(context)
    _read(context)
    assert_true(context.input.is_pressed("jump"))
    assert_false(context.input.just_pressed("jump"))

    _next_frame(context)
    context.input._key_up(Key.SPACE)
    _read(context)
    assert_false(context.input.is_pressed("jump"))
    assert_true(context.input.just_released("jump"))


def test_mouse_and_gamepad_buttons_bind_too() raises:
    var context = Context()
    context.input._gamepads._connect(1, "Test pad")
    context.input.bind("fire", MouseButton.LEFT)
    context.input.bind("jump", GamepadButton.SOUTH)
    context.input.bind("aim", GamepadButton.LEFT_TRIGGER)
    _next_frame(context)
    context.input._mouse_button_down(MouseButton.LEFT, Point(0, 0))
    context.input._gamepads._button_down(1, GamepadButton.SOUTH)
    context.input._gamepads._axis_moved(1, 4, 0.9)  # the left trigger, pulled
    _read(context)
    assert_true(context.input.just_pressed("fire"))
    assert_true(context.input.just_pressed("jump"))
    assert_true(context.input.is_pressed("aim"))


def test_a_second_binding_held_is_no_second_press() raises:
    var context = Context()
    context.input.bind("jump", Key.SPACE, Key.W)
    _next_frame(context)
    context.input._key_down(Key.W)
    _read(context)
    assert_true(context.input.just_pressed("jump"))

    _next_frame(context)
    context.input._key_down(Key.SPACE)
    _read(context)
    assert_false(context.input.just_pressed("jump"))

    _next_frame(context)
    context.input._key_up(Key.W)
    _read(context)
    assert_true(context.input.is_pressed("jump"))
    assert_false(context.input.just_released("jump"))

    _next_frame(context)
    context.input._key_up(Key.SPACE)
    _read(context)
    assert_true(context.input.just_released("jump"))


def test_one_binding_taking_over_from_another_is_no_new_press() raises:
    var context = Context()
    context.input.bind("jump", Key.W, Key.SPACE)
    _press(context, Key.W)
    _next_frame(context)
    context.input._key_up(Key.W)
    context.input._key_down(Key.SPACE)
    _read(context)
    assert_true(context.input.is_pressed("jump"))
    assert_false(context.input.just_pressed("jump"))
    assert_false(context.input.just_released("jump"))


def test_a_tap_within_one_frame_presses_and_releases() raises:
    var context = Context()
    context.input.bind("jump", Key.SPACE)
    _next_frame(context)
    context.input._key_down(Key.SPACE)
    context.input._key_up(Key.SPACE)
    _read(context)
    assert_true(context.input.just_pressed("jump"))
    assert_true(context.input.just_released("jump"))
    assert_false(context.input.is_pressed("jump"))

    _next_frame(context)
    _read(context)
    assert_false(context.input.just_pressed("jump"))
    assert_false(context.input.just_released("jump"))


def test_a_key_let_go_and_pressed_between_frames_presses_again() raises:
    var context = Context()
    context.input.bind("jump", Key.SPACE)
    _press(context, Key.SPACE)
    _next_frame(context)
    context.input._key_up(Key.SPACE)
    context.input._key_down(Key.SPACE)
    _read(context)
    assert_true(context.input.is_pressed("jump"))
    assert_true(context.input.just_released("jump"))
    assert_true(context.input.just_pressed("jump"))


def test_focus_loss_releases_an_action() raises:
    var context = Context()
    context.input.bind("walk", Key.D)
    _next_frame(context)
    context.input._key_down(Key.D)
    _read(context)
    _next_frame(context)
    context.input._release_held()
    _read(context)
    assert_false(context.input.is_pressed("walk"))
    assert_true(context.input.just_released("walk"))


def test_a_gamepad_binding_reads_its_players_pad() raises:
    var context = Context()
    context.input._gamepads._connect(1, "Pad one")
    context.input._gamepads._connect(2, "Pad two")
    context.input.bind("jump", GamepadButton.SOUTH)
    context.input.bind("jump", GamepadButton.SOUTH, player=1)
    _next_frame(context)
    context.input._gamepads._button_down(2, GamepadButton.SOUTH)
    _read(context)
    assert_false(context.input.is_pressed("jump"))
    assert_true(context.input.is_pressed("jump", player=1))


def test_a_key_binding_reads_the_keyboard_in_any_players_map() raises:
    var context = Context()
    context.input.bind("jump", Key.UP, player=1)
    _next_frame(context)
    context.input._key_down(Key.UP)
    _read(context)
    assert_true(context.input.just_pressed("jump", player=1))


def _is_jumping(context: Context) -> Bool:
    """Read an action through an immutable `Context`."""
    return context.input.is_pressed("jump")


def test_actions_read_through_an_immutable_context() raises:
    var context = Context()
    context.input.bind("jump", Key.SPACE)
    _next_frame(context)
    context.input._key_down(Key.SPACE)
    _read(context)
    assert_true(_is_jumping(context))


def test_unbind_leaves_the_action_never_held() raises:
    var context = Context()
    context.input.bind("jump", Key.SPACE)
    context.input.unbind("jump")
    _next_frame(context)
    context.input._key_down(Key.SPACE)
    _read(context)
    assert_false(context.input.is_pressed("jump"))
    assert_equal(len(context.input.bindings("jump")), 0)

    context.input.bind("jump", Key.J)
    _read(context)
    assert_false(context.input.is_pressed("jump"))
    _next_frame(context)
    context.input._key_down(Key.J)
    _read(context)
    assert_true(context.input.just_pressed("jump"))


def test_binding_twice_adds_once() raises:
    var context = Context()
    context.input.bind("jump", Key.SPACE, Key.SPACE)
    context.input.bind("jump", Key.SPACE, Key.W)
    context.input.bind("jump", Binding(Key.SPACE, alt=True))
    var bindings = context.input.bindings("jump")
    assert_equal(len(bindings), 3)
    assert_true(bindings[0] == Key.SPACE)
    assert_true(bindings[1] == Key.W)


def test_an_action_in_a_constant_reads_as_its_name() raises:
    comptime JUMP = Action("jump")
    var context = Context()
    context.input.bind(JUMP, Key.SPACE)
    _next_frame(context)
    context.input._key_down(Key.SPACE)
    _read(context)
    assert_true(context.input.just_pressed("jump"))
    assert_true(JUMP == "jump")


def _press(mut context: Context, *keys: Key):
    """Hold `keys`, in order, in a new frame, and read the actions."""
    _next_frame(context)
    for key in keys:
        context.input._key_down(key)
    _read(context)


def test_the_binding_with_more_modifiers_wins() raises:
    var context = Context()
    context.input.bind("save", Binding(Key.S, ctrl=True))
    context.input.bind("down", Key.S)
    _press(context, Key.LEFT_CTRL, Key.S)
    assert_true(context.input.just_pressed("save"))
    assert_false(context.input.is_pressed("down"))


def test_a_key_alone_reads_as_its_plain_binding() raises:
    var context = Context()
    context.input.bind("save", Binding(Key.S, ctrl=True))
    context.input.bind("down", Key.S)
    _press(context, Key.S)
    assert_true(context.input.just_pressed("down"))
    assert_false(context.input.is_pressed("save"))


def test_a_modifier_nothing_binds_leaves_the_plain_binding() raises:
    var context = Context()
    context.input.bind("down", Key.S)
    _press(context, Key.RIGHT_CTRL, Key.S)
    assert_true(context.input.is_pressed("down"))


def test_shift_tab_beats_tab() raises:
    var context = Context()
    context.input.bind("next", Key.TAB)
    context.input.bind("previous", Binding(Key.TAB, shift=True))
    _press(context, Key.LEFT_SHIFT, Key.TAB)
    assert_true(context.input.just_pressed("previous"))
    assert_false(context.input.is_pressed("next"))


def test_a_binding_needs_all_its_modifiers() raises:
    var context = Context()
    context.input.bind("redo", Binding(Key.Z, ctrl=True, shift=True))
    _press(context, Key.LEFT_CTRL, Key.Z)
    assert_false(context.input.is_pressed("redo"))
    _press(context, Key.RIGHT_SHIFT)
    assert_true(context.input.just_pressed("redo"))


def test_letting_go_of_a_modifier_moves_the_hold() raises:
    var context = Context()
    context.input.bind("save", Binding(Key.S, ctrl=True))
    context.input.bind("down", Key.S)
    _press(context, Key.LEFT_CTRL, Key.S)
    _next_frame(context)
    context.input._key_up(Key.LEFT_CTRL)
    _read(context)
    assert_true(context.input.just_released("save"))
    assert_true(context.input.just_pressed("down"))


def _bind_move(mut context: Context):
    context.input.bind_vector(
        "move", left=Key.A, right=Key.D, down=Key.S, up=Key.W, stick=Stick.LEFT
    )


def test_keys_pull_a_vector() raises:
    var context = Context()
    _bind_move(context)
    _read(context)
    assert_equal(context.input.vector("move"), Vector.ZERO)
    _press(context, Key.D)
    assert_equal(context.input.vector("move"), Vector.RIGHT)
    _press(context, Key.W)
    var diagonal = context.input.vector("move")
    assert_almost_equal(diagonal.magnitude(), 1.0)
    assert_almost_equal(diagonal.x, diagonal.y)


def test_opposite_keys_cancel() raises:
    var context = Context()
    _bind_move(context)
    _press(context, Key.A, Key.D)
    assert_equal(context.input.vector("move"), Vector.ZERO)


def test_a_stick_adds_to_the_keys_within_the_unit_circle() raises:
    var context = Context()
    context.input._gamepads._connect(1, "Test pad")
    _bind_move(context)
    _next_frame(context)
    context.input._gamepads._axis_moved(1, 0, 1.0)  # the left stick, right
    _read(context)
    assert_almost_equal(context.input.vector("move").x, 1.0)
    _press(context, Key.W)
    var both = context.input.vector("move")
    assert_almost_equal(both.magnitude(), 1.0)
    assert_true(both.x > 0 and both.y > 0)


def test_a_second_call_binds_more_keys() raises:
    var context = Context()
    _bind_move(context)
    context.input.bind_vector(
        "move", left=Key.LEFT, right=Key.RIGHT, down=Key.DOWN, up=Key.UP
    )
    _press(context, Key.UP)
    assert_equal(context.input.vector("move"), Vector.UP)
    assert_equal(len(context.input.bindings("move")), 8)


def test_keys_and_a_trigger_pull_an_axis() raises:
    var context = Context()
    context.input._gamepads._connect(1, "Test pad")
    context.input.bind_axis(
        "throttle",
        negative=Key.Q,
        positive=Key.E,
        gamepad_axis=GamepadAxis.RIGHT_TRIGGER,
    )
    _press(context, Key.Q)
    assert_equal(context.input.axis("throttle"), -1.0)
    _next_frame(context)
    context.input._key_up(Key.Q)
    context.input._gamepads._axis_moved(1, 5, 0.25)  # the right trigger
    _read(context)
    assert_almost_equal(context.input.axis("throttle"), 0.25)
    _press(context, Key.E)
    assert_equal(context.input.axis("throttle"), 1.0)


def test_a_stick_axis_reads_its_direction() raises:
    var context = Context()
    context.input._gamepads._connect(1, "Test pad")
    context.input.bind_axis("turn", gamepad_axis=GamepadAxis.LEFT_Y)
    _next_frame(context)
    context.input._gamepads._axis_moved(1, 1, -1.0)  # the left stick, pushed up
    _read(context)
    assert_almost_equal(context.input.axis("turn"), 1.0)


def test_an_axis_reads_its_players_pad() raises:
    var context = Context()
    context.input._gamepads._connect(1, "Pad one")
    context.input._gamepads._connect(2, "Pad two")
    context.input.bind_vector("move", stick=Stick.RIGHT, player=1)
    _next_frame(context)
    context.input._gamepads._axis_moved(1, 2, 1.0)  # pad one's right stick
    _read(context)
    assert_equal(context.input.vector("move", player=1), Vector.ZERO)
    _next_frame(context)
    context.input._gamepads._axis_moved(2, 2, 1.0)  # pad two's
    _read(context)
    assert_almost_equal(context.input.vector("move", player=1).x, 1.0)


def test_an_unbound_action_can_be_bound_another_way() raises:
    var context = Context()
    context.input.bind("move", Key.D)
    context.input.unbind("move")
    _bind_move(context)
    _press(context, Key.D)
    assert_equal(context.input.vector("move"), Vector.RIGHT)


def test_a_shortcut_wins_over_a_direction() raises:
    var context = Context()
    _bind_move(context)
    context.input.bind("save", Binding(Key.S, ctrl=True))
    _press(context, Key.LEFT_CTRL, Key.S)
    assert_true(context.input.is_pressed("save"))
    assert_equal(context.input.vector("move"), Vector.ZERO)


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
    var context = Context()
    context.input._gamepads._connect(1, "Test pad")
    context.input.bind("accept", Key.ENTER, GamepadButton.SOUTH)
    _next_frame(context)
    context.input._gamepads._button_down(1, GamepadButton.SOUTH)
    var keys = context.input._actions[0]._keyboard_reading(
        "accept", context.input._keyboard, context.input._mouse
    )
    var buttons = context.input._actions[0]._gamepad_reading(
        "accept", context.input._keyboard, context.input._gamepads._slots[0]
    )
    assert_false(keys.just_pressed)
    assert_true(buttons.just_pressed)
    assert_true(buttons.held)


def test_a_live_reading_needs_no_read_by_the_loop() raises:
    var context = Context()
    context.input.bind("next", Key.TAB)
    _next_frame(context)
    context.input._key_down(Key.TAB)  # no `_read_actions` after it
    var reading = context.input._actions[0]._keyboard_reading(
        "next", context.input._keyboard, context.input._mouse
    )
    assert_true(reading.just_pressed)
    assert_true(reading.typed)
    assert_true(reading.held)


def test_a_live_reading_repeats_with_a_held_key() raises:
    var context = Context()
    context.input.bind("next", Key.TAB)
    _press(context, Key.TAB)
    _next_frame(context)
    context.input._key_down(Key.TAB)  # the system's auto-repeat
    var reading = context.input._actions[0]._keyboard_reading(
        "next", context.input._keyboard, context.input._mouse
    )
    assert_false(reading.just_pressed)
    assert_true(reading.typed)


def test_a_live_reading_keeps_the_most_specific_binding() raises:
    var context = Context()
    context.input.bind("next", Key.TAB)
    context.input.bind("previous", Binding(Key.TAB, shift=True))
    _next_frame(context)
    context.input._key_down(Key.LEFT_SHIFT)
    context.input._key_down(Key.TAB)
    var next = context.input._actions[0]._keyboard_reading(
        "next", context.input._keyboard, context.input._mouse
    )
    var previous = context.input._actions[0]._keyboard_reading(
        "previous", context.input._keyboard, context.input._mouse
    )
    assert_false(next.typed)
    assert_true(previous.typed)


def test_a_live_reading_of_an_unknown_action_reads_nothing() raises:
    var context = Context()
    var reading = context.input._actions[0]._keyboard_reading(
        "nothing", context.input._keyboard, context.input._mouse
    )
    assert_false(reading.held or reading.just_pressed or reading.typed)


def test_printing() raises:
    assert_equal(String(Action("jump")), 'Action("jump")')
    assert_equal(String(Binding(Key.SPACE)), "Key.SPACE")
    assert_equal(String(Binding(MouseButton.RIGHT)), "MouseButton.RIGHT")
    assert_equal(String(Binding(GamepadButton.SOUTH)), "GamepadButton.SOUTH")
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
