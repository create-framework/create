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
    context.input.actions().bind("jump", Key.SPACE)
    _read(context)
    assert_false(context.input.actions().is_pressed("jump"))

    _next_frame(context)
    context.input.keyboard._key_down(Key.SPACE)
    _read(context)
    assert_true(context.input.actions().is_pressed("jump"))
    assert_true(context.input.actions().just_pressed("jump"))
    assert_false(context.input.actions().just_released("jump"))

    _next_frame(context)
    _read(context)
    assert_true(context.input.actions().is_pressed("jump"))
    assert_false(context.input.actions().just_pressed("jump"))

    _next_frame(context)
    context.input.keyboard._key_up(Key.SPACE)
    _read(context)
    assert_false(context.input.actions().is_pressed("jump"))
    assert_true(context.input.actions().just_released("jump"))


def test_mouse_and_gamepad_buttons_bind_too() raises:
    var context = Context()
    context.input._gamepads._connect(1, "Test pad")
    context.input.actions().bind("fire", MouseButton.LEFT)
    context.input.actions().bind("jump", GamepadButton.SOUTH)
    context.input.actions().bind("aim", GamepadButton.LEFT_TRIGGER)
    _next_frame(context)
    context.input.mouse._button_down(MouseButton.LEFT, Point(0, 0))
    context.input._gamepads._button_down(1, GamepadButton.SOUTH)
    context.input._gamepads._axis_moved(1, 4, 0.9)  # the left trigger, pulled
    _read(context)
    assert_true(context.input.actions().just_pressed("fire"))
    assert_true(context.input.actions().just_pressed("jump"))
    assert_true(context.input.actions().is_pressed("aim"))


def test_a_second_binding_held_is_no_second_press() raises:
    var context = Context()
    context.input.actions().bind("jump", Key.SPACE, Key.W)
    _next_frame(context)
    context.input.keyboard._key_down(Key.W)
    _read(context)
    assert_true(context.input.actions().just_pressed("jump"))

    _next_frame(context)
    context.input.keyboard._key_down(Key.SPACE)
    _read(context)
    assert_false(context.input.actions().just_pressed("jump"))

    _next_frame(context)
    context.input.keyboard._key_up(Key.W)
    _read(context)
    assert_true(context.input.actions().is_pressed("jump"))
    assert_false(context.input.actions().just_released("jump"))

    _next_frame(context)
    context.input.keyboard._key_up(Key.SPACE)
    _read(context)
    assert_true(context.input.actions().just_released("jump"))


def test_one_binding_taking_over_from_another_is_no_new_press() raises:
    var context = Context()
    context.input.actions().bind("jump", Key.W, Key.SPACE)
    _press(context, Key.W)
    _next_frame(context)
    context.input.keyboard._key_up(Key.W)
    context.input.keyboard._key_down(Key.SPACE)
    _read(context)
    assert_true(context.input.actions().is_pressed("jump"))
    assert_false(context.input.actions().just_pressed("jump"))
    assert_false(context.input.actions().just_released("jump"))


def test_a_tap_within_one_frame_presses_and_releases() raises:
    var context = Context()
    context.input.actions().bind("jump", Key.SPACE)
    _next_frame(context)
    context.input.keyboard._key_down(Key.SPACE)
    context.input.keyboard._key_up(Key.SPACE)
    _read(context)
    assert_true(context.input.actions().just_pressed("jump"))
    assert_true(context.input.actions().just_released("jump"))
    assert_false(context.input.actions().is_pressed("jump"))

    _next_frame(context)
    _read(context)
    assert_false(context.input.actions().just_pressed("jump"))
    assert_false(context.input.actions().just_released("jump"))


def test_a_key_let_go_and_pressed_between_frames_presses_again() raises:
    var context = Context()
    context.input.actions().bind("jump", Key.SPACE)
    _press(context, Key.SPACE)
    _next_frame(context)
    context.input.keyboard._key_up(Key.SPACE)
    context.input.keyboard._key_down(Key.SPACE)
    _read(context)
    assert_true(context.input.actions().is_pressed("jump"))
    assert_true(context.input.actions().just_released("jump"))
    assert_true(context.input.actions().just_pressed("jump"))


def test_focus_loss_releases_an_action() raises:
    var context = Context()
    context.input.actions().bind("walk", Key.D)
    _next_frame(context)
    context.input.keyboard._key_down(Key.D)
    _read(context)
    _next_frame(context)
    context.input._release_held()
    _read(context)
    assert_false(context.input.actions().is_pressed("walk"))
    assert_true(context.input.actions().just_released("walk"))


def test_a_gamepad_binding_reads_its_players_pad() raises:
    var context = Context()
    context.input._gamepads._connect(1, "Pad one")
    context.input._gamepads._connect(2, "Pad two")
    context.input.actions(0).bind("jump", GamepadButton.SOUTH)
    context.input.actions(1).bind("jump", GamepadButton.SOUTH)
    _next_frame(context)
    context.input._gamepads._button_down(2, GamepadButton.SOUTH)
    _read(context)
    assert_false(context.input.actions(0).is_pressed("jump"))
    assert_true(context.input.actions(1).is_pressed("jump"))


def test_a_key_binding_reads_the_keyboard_in_any_players_map() raises:
    var context = Context()
    context.input.actions(1).bind("jump", Key.UP)
    _next_frame(context)
    context.input.keyboard._key_down(Key.UP)
    _read(context)
    assert_true(context.input.actions(1).just_pressed("jump"))


def _is_jumping(context: Context) -> Bool:
    """Read an action through an immutable `Context`."""
    return context.input.actions().is_pressed("jump")


def test_actions_read_through_an_immutable_context() raises:
    var context = Context()
    context.input.actions().bind("jump", Key.SPACE)
    _next_frame(context)
    context.input.keyboard._key_down(Key.SPACE)
    _read(context)
    assert_true(_is_jumping(context))


def test_unbind_leaves_the_action_never_held() raises:
    var context = Context()
    context.input.actions().bind("jump", Key.SPACE)
    context.input.actions().unbind("jump")
    _next_frame(context)
    context.input.keyboard._key_down(Key.SPACE)
    _read(context)
    assert_false(context.input.actions().is_pressed("jump"))
    assert_equal(len(context.input.actions().bindings("jump")), 0)

    context.input.actions().bind("jump", Key.J)
    _read(context)
    assert_false(context.input.actions().is_pressed("jump"))
    _next_frame(context)
    context.input.keyboard._key_down(Key.J)
    _read(context)
    assert_true(context.input.actions().just_pressed("jump"))


def test_binding_twice_adds_once() raises:
    var context = Context()
    context.input.actions().bind("jump", Key.SPACE, Key.SPACE)
    context.input.actions().bind("jump", Key.SPACE, Key.W)
    context.input.actions().bind("jump", Binding(Key.SPACE, alt=True))
    var bindings = context.input.actions().bindings("jump")
    assert_equal(len(bindings), 3)
    assert_true(bindings[0] == Key.SPACE)
    assert_true(bindings[1] == Key.W)


def test_an_action_in_a_constant_reads_as_its_name() raises:
    comptime JUMP = Action("jump")
    var context = Context()
    context.input.actions().bind(JUMP, Key.SPACE)
    _next_frame(context)
    context.input.keyboard._key_down(Key.SPACE)
    _read(context)
    assert_true(context.input.actions().just_pressed("jump"))
    assert_true(JUMP == "jump")


def _press(mut context: Context, *keys: Key):
    """Hold `keys`, in order, in a new frame, and read the actions."""
    _next_frame(context)
    for key in keys:
        context.input.keyboard._key_down(key)
    _read(context)


def test_the_binding_with_more_modifiers_wins() raises:
    var context = Context()
    context.input.actions().bind("save", Binding(Key.S, ctrl=True))
    context.input.actions().bind("down", Key.S)
    _press(context, Key.LEFT_CTRL, Key.S)
    assert_true(context.input.actions().just_pressed("save"))
    assert_false(context.input.actions().is_pressed("down"))


def test_a_key_alone_reads_as_its_plain_binding() raises:
    var context = Context()
    context.input.actions().bind("save", Binding(Key.S, ctrl=True))
    context.input.actions().bind("down", Key.S)
    _press(context, Key.S)
    assert_true(context.input.actions().just_pressed("down"))
    assert_false(context.input.actions().is_pressed("save"))


def test_a_modifier_nothing_binds_leaves_the_plain_binding() raises:
    var context = Context()
    context.input.actions().bind("down", Key.S)
    _press(context, Key.RIGHT_CTRL, Key.S)
    assert_true(context.input.actions().is_pressed("down"))


def test_shift_tab_beats_tab() raises:
    var context = Context()
    context.input.actions().bind("next", Key.TAB)
    context.input.actions().bind("previous", Binding(Key.TAB, shift=True))
    _press(context, Key.LEFT_SHIFT, Key.TAB)
    assert_true(context.input.actions().just_pressed("previous"))
    assert_false(context.input.actions().is_pressed("next"))


def test_a_binding_needs_all_its_modifiers() raises:
    var context = Context()
    context.input.actions().bind("redo", Binding(Key.Z, ctrl=True, shift=True))
    _press(context, Key.LEFT_CTRL, Key.Z)
    assert_false(context.input.actions().is_pressed("redo"))
    _press(context, Key.RIGHT_SHIFT)
    assert_true(context.input.actions().just_pressed("redo"))


def test_letting_go_of_a_modifier_moves_the_hold() raises:
    var context = Context()
    context.input.actions().bind("save", Binding(Key.S, ctrl=True))
    context.input.actions().bind("down", Key.S)
    _press(context, Key.LEFT_CTRL, Key.S)
    _next_frame(context)
    context.input.keyboard._key_up(Key.LEFT_CTRL)
    _read(context)
    assert_true(context.input.actions().just_released("save"))
    assert_true(context.input.actions().just_pressed("down"))


def _bind_move(mut context: Context):
    context.input.actions().bind_vector(
        "move", left=Key.A, right=Key.D, down=Key.S, up=Key.W, stick=Stick.LEFT
    )


def test_keys_pull_a_vector() raises:
    var context = Context()
    _bind_move(context)
    _read(context)
    assert_equal(context.input.actions().vector("move"), Vector.ZERO)
    _press(context, Key.D)
    assert_equal(context.input.actions().vector("move"), Vector.RIGHT)
    _press(context, Key.W)
    var diagonal = context.input.actions().vector("move")
    assert_almost_equal(diagonal.magnitude(), 1.0)
    assert_almost_equal(diagonal.x, diagonal.y)


def test_opposite_keys_cancel() raises:
    var context = Context()
    _bind_move(context)
    _press(context, Key.A, Key.D)
    assert_equal(context.input.actions().vector("move"), Vector.ZERO)


def test_a_stick_adds_to_the_keys_within_the_unit_circle() raises:
    var context = Context()
    context.input._gamepads._connect(1, "Test pad")
    _bind_move(context)
    _next_frame(context)
    context.input._gamepads._axis_moved(1, 0, 1.0)  # the left stick, right
    _read(context)
    assert_almost_equal(context.input.actions().vector("move").x, 1.0)
    _press(context, Key.W)
    var both = context.input.actions().vector("move")
    assert_almost_equal(both.magnitude(), 1.0)
    assert_true(both.x > 0 and both.y > 0)


def test_a_second_call_binds_more_keys() raises:
    var context = Context()
    _bind_move(context)
    context.input.actions().bind_vector(
        "move", left=Key.LEFT, right=Key.RIGHT, down=Key.DOWN, up=Key.UP
    )
    _press(context, Key.UP)
    assert_equal(context.input.actions().vector("move"), Vector.UP)
    assert_equal(len(context.input.actions().bindings("move")), 8)


def test_keys_and_a_trigger_pull_an_axis() raises:
    var context = Context()
    context.input._gamepads._connect(1, "Test pad")
    context.input.actions().bind_axis(
        "throttle",
        negative=Key.Q,
        positive=Key.E,
        gamepad_axis=GamepadAxis.RIGHT_TRIGGER,
    )
    _press(context, Key.Q)
    assert_equal(context.input.actions().axis("throttle"), -1.0)
    _next_frame(context)
    context.input.keyboard._key_up(Key.Q)
    context.input._gamepads._axis_moved(1, 5, 0.25)  # the right trigger
    _read(context)
    assert_almost_equal(context.input.actions().axis("throttle"), 0.25)
    _press(context, Key.E)
    assert_equal(context.input.actions().axis("throttle"), 1.0)


def test_a_stick_axis_reads_its_direction() raises:
    var context = Context()
    context.input._gamepads._connect(1, "Test pad")
    context.input.actions().bind_axis("turn", gamepad_axis=GamepadAxis.LEFT_Y)
    _next_frame(context)
    context.input._gamepads._axis_moved(1, 1, -1.0)  # the left stick, pushed up
    _read(context)
    assert_almost_equal(context.input.actions().axis("turn"), 1.0)


def test_an_axis_reads_its_players_pad() raises:
    var context = Context()
    context.input._gamepads._connect(1, "Pad one")
    context.input._gamepads._connect(2, "Pad two")
    context.input.actions(1).bind_vector("move", stick=Stick.RIGHT)
    _next_frame(context)
    context.input._gamepads._axis_moved(1, 2, 1.0)  # pad one's right stick
    _read(context)
    assert_equal(context.input.actions(1).vector("move"), Vector.ZERO)
    _next_frame(context)
    context.input._gamepads._axis_moved(2, 2, 1.0)  # pad two's
    _read(context)
    assert_almost_equal(context.input.actions(1).vector("move").x, 1.0)


def test_an_unbound_action_can_be_bound_another_way() raises:
    var context = Context()
    context.input.actions().bind("move", Key.D)
    context.input.actions().unbind("move")
    _bind_move(context)
    _press(context, Key.D)
    assert_equal(context.input.actions().vector("move"), Vector.RIGHT)


def test_a_shortcut_wins_over_a_direction() raises:
    var context = Context()
    _bind_move(context)
    context.input.actions().bind("save", Binding(Key.S, ctrl=True))
    _press(context, Key.LEFT_CTRL, Key.S)
    assert_true(context.input.actions().is_pressed("save"))
    assert_equal(context.input.actions().vector("move"), Vector.ZERO)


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
    context.input.actions().bind("accept", Key.ENTER, GamepadButton.SOUTH)
    _next_frame(context)
    context.input._gamepads._button_down(1, GamepadButton.SOUTH)
    var pad = context.input.gamepad()
    var keys = context.input.actions()._keyboard_reading(
        "accept", context.input.keyboard, context.input.mouse
    )
    var buttons = context.input.actions()._gamepad_reading(
        "accept", context.input.keyboard, pad
    )
    assert_false(keys.just_pressed)
    assert_true(buttons.just_pressed)
    assert_true(buttons.held)


def test_a_live_reading_needs_no_read_by_the_loop() raises:
    var context = Context()
    context.input.actions().bind("next", Key.TAB)
    _next_frame(context)
    context.input.keyboard._key_down(Key.TAB)  # no `_read_actions` after it
    var reading = context.input.actions()._keyboard_reading(
        "next", context.input.keyboard, context.input.mouse
    )
    assert_true(reading.just_pressed)
    assert_true(reading.typed)
    assert_true(reading.held)


def test_a_live_reading_repeats_with_a_held_key() raises:
    var context = Context()
    context.input.actions().bind("next", Key.TAB)
    _press(context, Key.TAB)
    _next_frame(context)
    context.input.keyboard._key_down(Key.TAB)  # the system's auto-repeat
    var reading = context.input.actions()._keyboard_reading(
        "next", context.input.keyboard, context.input.mouse
    )
    assert_false(reading.just_pressed)
    assert_true(reading.typed)


def test_a_live_reading_keeps_the_most_specific_binding() raises:
    var context = Context()
    context.input.actions().bind("next", Key.TAB)
    context.input.actions().bind("previous", Binding(Key.TAB, shift=True))
    _next_frame(context)
    context.input.keyboard._key_down(Key.LEFT_SHIFT)
    context.input.keyboard._key_down(Key.TAB)
    var next = context.input.actions()._keyboard_reading(
        "next", context.input.keyboard, context.input.mouse
    )
    var previous = context.input.actions()._keyboard_reading(
        "previous", context.input.keyboard, context.input.mouse
    )
    assert_false(next.typed)
    assert_true(previous.typed)


def test_a_live_reading_of_an_unknown_action_reads_nothing() raises:
    var context = Context()
    var reading = context.input.actions()._keyboard_reading(
        "nothing", context.input.keyboard, context.input.mouse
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
    var vectors = ActionMap()
    vectors.bind_vector("move", left=Key.A, up=Key.W, stick=Stick.LEFT)
    vectors.bind_axis("turn", positive=Key.E, gamepad_axis=GamepadAxis.RIGHT_X)
    assert_equal(
        String(vectors),
        (
            "ActionMap(move=vector(left=[Key.A], right=[], down=[], up=[Key.W],"
            " stick=[Stick.LEFT]), turn=axis(negative=[], positive=[Key.E],"
            " gamepad_axis=[GamepadAxis.RIGHT_X]))"
        ),
    )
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
