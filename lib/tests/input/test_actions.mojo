from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)

from create import *


def _next_frame(mut app: App):
    """Clear last frame's edges, as the loop does before a frame's events."""
    app._new_input_frame()


def _read(mut app: App):
    """Read the actions, as `step` does before `update`."""
    app.input._read_actions()


def test_a_key_presses_holds_and_releases_an_action() raises:
    var app = App()
    app.input.bind("jump", Key.SPACE)
    _read(app)
    assert_false(app.input.is_pressed("jump"))

    _next_frame(app)
    app.input._key_down(Key.SPACE)
    _read(app)
    assert_true(app.input.is_pressed("jump"))
    assert_true(app.input.just_pressed("jump"))
    assert_false(app.input.just_released("jump"))

    _next_frame(app)
    _read(app)
    assert_true(app.input.is_pressed("jump"))
    assert_false(app.input.just_pressed("jump"))

    _next_frame(app)
    app.input._key_up(Key.SPACE)
    _read(app)
    assert_false(app.input.is_pressed("jump"))
    assert_true(app.input.just_released("jump"))


def test_a_player_nothing_has_bound_for_reads_the_built_in_actions() raises:
    """Player 2 has no bindings and no pad, so nothing has made their
    actions."""
    var app = App()
    assert_false(app.input.is_pressed(Action.UI_ACCEPT, player=2))
    assert_false(app.input.just_pressed(Action.QUIT, player=2))
    assert_false(app.input.just_released(Action.UI_NEXT, player=2))
    assert_equal(
        app.input.bindings(Action.UI_ACCEPT, player=2)[0],
        Binding(Gamepad.SOUTH),
    )
    assert_equal(len(app.input.bindings("jump", player=2)), 0)


def test_mouse_and_gamepad_buttons_bind_too() raises:
    var app = App()
    app.input._gamepads._connect(1, "Test pad")
    app.input.bind("fire", Mouse.LEFT)
    app.input.bind("jump", Gamepad.SOUTH)
    app.input.bind("aim", Gamepad.LEFT_TRIGGER)
    _next_frame(app)
    app.input._mouse_button_down(Mouse.LEFT, Point(0, 0))
    app.input._gamepads._button_down(1, Gamepad.SOUTH)
    app.input._gamepads._axis_moved(1, 4, 0.9)  # the left trigger, pulled
    _read(app)
    assert_true(app.input.just_pressed("fire"))
    assert_true(app.input.just_pressed("jump"))
    assert_true(app.input.is_pressed("aim"))


def test_a_second_binding_held_is_no_second_press() raises:
    var app = App()
    app.input.bind("jump", Key.SPACE, Key.W)
    _next_frame(app)
    app.input._key_down(Key.W)
    _read(app)
    assert_true(app.input.just_pressed("jump"))

    _next_frame(app)
    app.input._key_down(Key.SPACE)
    _read(app)
    assert_false(app.input.just_pressed("jump"))

    _next_frame(app)
    app.input._key_up(Key.W)
    _read(app)
    assert_true(app.input.is_pressed("jump"))
    assert_false(app.input.just_released("jump"))

    _next_frame(app)
    app.input._key_up(Key.SPACE)
    _read(app)
    assert_true(app.input.just_released("jump"))


def test_one_binding_taking_over_from_another_is_no_new_press() raises:
    var app = App()
    app.input.bind("jump", Key.W, Key.SPACE)
    _press(app, Key.W)
    _next_frame(app)
    app.input._key_up(Key.W)
    app.input._key_down(Key.SPACE)
    _read(app)
    assert_true(app.input.is_pressed("jump"))
    assert_false(app.input.just_pressed("jump"))
    assert_false(app.input.just_released("jump"))


def test_a_tap_within_one_frame_presses_and_releases() raises:
    var app = App()
    app.input.bind("jump", Key.SPACE)
    _next_frame(app)
    app.input._key_down(Key.SPACE)
    app.input._key_up(Key.SPACE)
    _read(app)
    assert_true(app.input.just_pressed("jump"))
    assert_true(app.input.just_released("jump"))
    assert_false(app.input.is_pressed("jump"))

    _next_frame(app)
    _read(app)
    assert_false(app.input.just_pressed("jump"))
    assert_false(app.input.just_released("jump"))


def test_a_key_let_go_and_pressed_between_frames_presses_again() raises:
    var app = App()
    app.input.bind("jump", Key.SPACE)
    _press(app, Key.SPACE)
    _next_frame(app)
    app.input._key_up(Key.SPACE)
    app.input._key_down(Key.SPACE)
    _read(app)
    assert_true(app.input.is_pressed("jump"))
    assert_true(app.input.just_released("jump"))
    assert_true(app.input.just_pressed("jump"))


def test_focus_loss_releases_an_action() raises:
    var app = App()
    app.input.bind("walk", Key.D)
    _next_frame(app)
    app.input._key_down(Key.D)
    _read(app)
    _next_frame(app)
    app.input._release_held()
    _read(app)
    assert_false(app.input.is_pressed("walk"))
    assert_true(app.input.just_released("walk"))


def test_a_gamepad_binding_reads_its_players_pad() raises:
    var app = App()
    app.input._gamepads._connect(1, "Pad one")
    app.input._gamepads._connect(2, "Pad two")
    app.input.bind("jump", Gamepad.SOUTH)
    app.input.bind("jump", Gamepad.SOUTH, player=1)
    _next_frame(app)
    app.input._gamepads._button_down(2, Gamepad.SOUTH)
    _read(app)
    assert_false(app.input.is_pressed("jump"))
    assert_true(app.input.is_pressed("jump", player=1))


def test_a_key_binding_reads_the_keyboard_in_any_players_map() raises:
    var app = App()
    app.input.bind("jump", Key.UP, player=1)
    _next_frame(app)
    app.input._key_down(Key.UP)
    _read(app)
    assert_true(app.input.just_pressed("jump", player=1))


def test_every_player_can_read_the_built_in_actions() raises:
    var app = App()
    app.input._gamepads._connect(1, "Pad one")
    app.input._gamepads._connect(2, "Pad two")
    _read(app)
    var built_in: List[Action] = [
        Action.FULLSCREEN,
        Action.QUIT,
        Action.UI_UP,
        Action.UI_DOWN,
        Action.UI_LEFT,
        Action.UI_RIGHT,
        Action.UI_ACCEPT,
        Action.UI_BACK,
        Action.UI_NEXT,
        Action.UI_PREVIOUS,
    ]
    for player in range(2):
        for action in built_in:
            assert_false(app.input.is_pressed(action, player=player))
    # The keys are player 0's alone.
    assert_equal(len(app.input.bindings(Action.FULLSCREEN, player=1)), 0)


def _is_jumping(app: App) -> Bool:
    """Read an action through an immutable `App`."""
    return app.input.is_pressed("jump")


def test_actions_read_through_an_immutable_app() raises:
    var app = App()
    app.input.bind("jump", Key.SPACE)
    _next_frame(app)
    app.input._key_down(Key.SPACE)
    _read(app)
    assert_true(_is_jumping(app))


def test_unbind_leaves_the_action_never_held() raises:
    var app = App()
    app.input.bind("jump", Key.SPACE)
    app.input.unbind("jump")
    _next_frame(app)
    app.input._key_down(Key.SPACE)
    _read(app)
    assert_false(app.input.is_pressed("jump"))
    assert_equal(len(app.input.bindings("jump")), 0)

    app.input.bind("jump", Key.J)
    _read(app)
    assert_false(app.input.is_pressed("jump"))
    _next_frame(app)
    app.input._key_down(Key.J)
    _read(app)
    assert_true(app.input.just_pressed("jump"))


def test_binding_twice_adds_once() raises:
    var app = App()
    app.input.bind("jump", Key.SPACE, Key.SPACE)
    app.input.bind("jump", Key.SPACE, Key.W)
    app.input.bind("jump", Binding(Key.SPACE, alt=True))
    var bindings = app.input.bindings("jump")
    assert_equal(len(bindings), 3)
    assert_true(bindings[0] == Key.SPACE)
    assert_true(bindings[1] == Key.W)


def test_an_action_in_a_constant_reads_as_its_name() raises:
    comptime JUMP = Action("jump")
    var app = App()
    app.input.bind(JUMP, Key.SPACE)
    _next_frame(app)
    app.input._key_down(Key.SPACE)
    _read(app)
    assert_true(app.input.just_pressed("jump"))
    assert_true(JUMP == "jump")


def _press(mut app: App, *keys: Key):
    """Hold `keys`, in order, in a new frame, and read the actions."""
    _next_frame(app)
    for key in keys:
        app.input._key_down(key)
    _read(app)


def test_the_binding_with_more_modifiers_wins() raises:
    var app = App()
    app.input.bind("save", Binding(Key.S, ctrl=True))
    app.input.bind("down", Key.S)
    _press(app, Key.LEFT_CTRL, Key.S)
    assert_true(app.input.just_pressed("save"))
    assert_false(app.input.is_pressed("down"))


def test_a_key_alone_reads_as_its_plain_binding() raises:
    var app = App()
    app.input.bind("save", Binding(Key.S, ctrl=True))
    app.input.bind("down", Key.S)
    _press(app, Key.S)
    assert_true(app.input.just_pressed("down"))
    assert_false(app.input.is_pressed("save"))


def test_a_modifier_nothing_binds_leaves_the_plain_binding() raises:
    var app = App()
    app.input.bind("down", Key.S)
    _press(app, Key.RIGHT_CTRL, Key.S)
    assert_true(app.input.is_pressed("down"))


def test_shift_tab_beats_tab() raises:
    var app = App()
    app.input.bind("next", Key.TAB)
    app.input.bind("previous", Binding(Key.TAB, shift=True))
    _press(app, Key.LEFT_SHIFT, Key.TAB)
    assert_true(app.input.just_pressed("previous"))
    assert_false(app.input.is_pressed("next"))


def test_a_binding_needs_all_its_modifiers() raises:
    var app = App()
    app.input.bind("redo", Binding(Key.Z, ctrl=True, shift=True))
    _press(app, Key.LEFT_CTRL, Key.Z)
    assert_false(app.input.is_pressed("redo"))
    _press(app, Key.RIGHT_SHIFT)
    assert_true(app.input.just_pressed("redo"))


def test_letting_go_of_a_modifier_moves_the_hold() raises:
    var app = App()
    app.input.bind("save", Binding(Key.S, ctrl=True))
    app.input.bind("down", Key.S)
    _press(app, Key.LEFT_CTRL, Key.S)
    _next_frame(app)
    app.input._key_up(Key.LEFT_CTRL)
    _read(app)
    assert_true(app.input.just_released("save"))
    assert_true(app.input.just_pressed("down"))


def test_a_shortcut_tapped_within_one_frame_wins() raises:
    var app = App()
    app.input.bind("save", Binding(Key.S, ctrl=True))
    app.input.bind("down", Key.S)
    _next_frame(app)
    app.input._key_down(Key.LEFT_CTRL)
    app.input._key_down(Key.S)
    app.input._key_up(Key.S)
    app.input._key_up(Key.LEFT_CTRL)
    _read(app)
    assert_true(app.input.just_pressed("save"))
    assert_true(app.input.just_released("save"))
    assert_false(app.input.is_pressed("save"))
    assert_false(app.input.just_pressed("down"))
    assert_false(app.input.just_released("down"))
    var live = app.input._actions[0]._keyboard_reading(
        "down", app.input._keyboard, app.input._mouse
    )
    assert_false(live.just_pressed or live.typed)

    _next_frame(app)
    _read(app)
    assert_false(app.input.just_pressed("save"))
    assert_false(app.input.just_released("save"))


def test_a_modifier_let_go_before_the_frame_ends_still_counts() raises:
    var app = App()
    app.input.bind("save", Binding(Key.S, ctrl=True))
    app.input.bind("down", Key.S)
    _press(app, Key.LEFT_CTRL)
    _next_frame(app)
    app.input._key_down(Key.S)
    app.input._key_up(Key.LEFT_CTRL)
    _read(app)
    assert_true(app.input.just_pressed("save"))
    assert_true(app.input.is_pressed("save"))
    assert_false(app.input.just_released("save"))
    assert_false(app.input.is_pressed("down"))
    # S is still held, on its own from here.
    _next_frame(app)
    _read(app)
    assert_true(app.input.just_pressed("down"))
    assert_false(app.input.just_pressed("save"))
    assert_true(app.input.just_released("save"))


def test_a_key_bound_with_and_without_a_modifier_presses_once() raises:
    var app = App()
    app.input.bind("fire", Key.S, Binding(Key.S, ctrl=True))
    _press(app, Key.LEFT_CTRL)
    _next_frame(app)
    app.input._key_down(Key.S)
    app.input._key_up(Key.LEFT_CTRL)
    _read(app)
    assert_true(app.input.just_pressed("fire"))
    assert_true(app.input.is_pressed("fire"))
    assert_false(app.input.just_released("fire"))

    _next_frame(app)
    _read(app)
    assert_false(app.input.just_pressed("fire"))
    assert_true(app.input.is_pressed("fire"))
    assert_false(app.input.just_released("fire"))


def _bind_move(mut app: App):
    app.input.bind_vector(
        "move", left=Key.A, right=Key.D, down=Key.S, up=Key.W, stick=Stick.LEFT
    )


def test_keys_pull_a_vector() raises:
    var app = App()
    _bind_move(app)
    _read(app)
    assert_equal(app.input.vector("move"), Vector.ZERO)
    _press(app, Key.D)
    assert_equal(app.input.vector("move"), Vector.RIGHT)
    _press(app, Key.W)
    var diagonal = app.input.vector("move")
    assert_almost_equal(diagonal.magnitude(), 1.0)
    assert_almost_equal(diagonal.x, diagonal.y)


def test_opposite_keys_cancel() raises:
    var app = App()
    _bind_move(app)
    _press(app, Key.A, Key.D)
    assert_equal(app.input.vector("move"), Vector.ZERO)


def test_a_stick_adds_to_the_keys_within_the_unit_circle() raises:
    var app = App()
    app.input._gamepads._connect(1, "Test pad")
    _bind_move(app)
    _next_frame(app)
    app.input._gamepads._axis_moved(1, 0, 1.0)  # the left stick, right
    _read(app)
    assert_almost_equal(app.input.vector("move").x, 1.0)
    _press(app, Key.W)
    var both = app.input.vector("move")
    assert_almost_equal(both.magnitude(), 1.0)
    assert_true(both.x > 0 and both.y > 0)


def test_a_second_call_binds_more_keys() raises:
    var app = App()
    _bind_move(app)
    app.input.bind_vector(
        "move", left=Key.LEFT, right=Key.RIGHT, down=Key.DOWN, up=Key.UP
    )
    _press(app, Key.UP)
    assert_equal(app.input.vector("move"), Vector.UP)
    assert_equal(len(app.input.bindings("move")), 8)


def test_keys_and_a_trigger_pull_an_axis() raises:
    var app = App()
    app.input._gamepads._connect(1, "Test pad")
    app.input.bind_axis(
        "throttle",
        negative=Key.Q,
        positive=Key.E,
        gamepad_axis=GamepadAxis.RIGHT_TRIGGER,
    )
    _press(app, Key.Q)
    assert_equal(app.input.axis("throttle"), -1.0)
    _next_frame(app)
    app.input._key_up(Key.Q)
    app.input._gamepads._axis_moved(1, 5, 0.25)  # the right trigger
    _read(app)
    assert_almost_equal(app.input.axis("throttle"), 0.25)
    _press(app, Key.E)
    assert_equal(app.input.axis("throttle"), 1.0)


def test_a_stick_axis_reads_its_direction() raises:
    var app = App()
    app.input._gamepads._connect(1, "Test pad")
    app.input.bind_axis("turn", gamepad_axis=GamepadAxis.LEFT_Y)
    _next_frame(app)
    app.input._gamepads._axis_moved(1, 1, -1.0)  # the left stick, pushed up
    _read(app)
    assert_almost_equal(app.input.axis("turn"), 1.0)


def test_an_axis_reads_its_players_pad() raises:
    var app = App()
    app.input._gamepads._connect(1, "Pad one")
    app.input._gamepads._connect(2, "Pad two")
    app.input.bind_vector("move", stick=Stick.RIGHT, player=1)
    _next_frame(app)
    app.input._gamepads._axis_moved(1, 2, 1.0)  # pad one's right stick
    _read(app)
    assert_equal(app.input.vector("move", player=1), Vector.ZERO)
    _next_frame(app)
    app.input._gamepads._axis_moved(2, 2, 1.0)  # pad two's
    _read(app)
    assert_almost_equal(app.input.vector("move", player=1).x, 1.0)


def test_an_unbound_action_can_be_bound_another_way() raises:
    var app = App()
    app.input.bind("move", Key.D)
    app.input.unbind("move")
    _bind_move(app)
    _press(app, Key.D)
    assert_equal(app.input.vector("move"), Vector.RIGHT)


def test_a_shortcut_wins_over_a_direction() raises:
    var app = App()
    _bind_move(app)
    app.input.bind("save", Binding(Key.S, ctrl=True))
    _press(app, Key.LEFT_CTRL, Key.S)
    assert_true(app.input.is_pressed("save"))
    assert_equal(app.input.vector("move"), Vector.ZERO)


def test_sticks_and_axes_by_name() raises:
    assert_true(Stick.from_name("left").value() == Stick.LEFT)
    assert_false(Stick.from_name("middle"))
    assert_true(
        GamepadAxis.from_name("right_trigger").value()
        == GamepadAxis.RIGHT_TRIGGER
    )
    assert_false(GamepadAxis.from_name("z"))
    assert_true(GamepadAxis.from_name("none").value() == GamepadAxis.NONE)


def test_a_live_reading_tells_the_keyboard_from_a_gamepad() raises:
    var app = App()
    app.input._gamepads._connect(1, "Test pad")
    app.input.bind("accept", Key.ENTER, Gamepad.SOUTH)
    _next_frame(app)
    app.input._gamepads._button_down(1, Gamepad.SOUTH)
    var keys = app.input._actions[0]._keyboard_reading(
        "accept", app.input._keyboard, app.input._mouse
    )
    var buttons = app.input._actions[0]._gamepad_reading(
        "accept", app.input._keyboard, app.input._gamepads._slots[0]
    )
    assert_false(keys.just_pressed)
    assert_true(buttons.just_pressed)
    assert_true(buttons.held)


def test_a_live_reading_needs_no_read_by_the_loop() raises:
    var app = App()
    app.input.bind("next", Key.TAB)
    _next_frame(app)
    app.input._key_down(Key.TAB)  # no `_read_actions` after it
    var reading = app.input._actions[0]._keyboard_reading(
        "next", app.input._keyboard, app.input._mouse
    )
    assert_true(reading.just_pressed)
    assert_true(reading.typed)
    assert_true(reading.held)


def test_a_live_reading_repeats_with_a_held_key() raises:
    var app = App()
    app.input.bind("next", Key.TAB)
    _press(app, Key.TAB)
    _next_frame(app)
    app.input._key_down(Key.TAB)  # the system's auto-repeat
    var reading = app.input._actions[0]._keyboard_reading(
        "next", app.input._keyboard, app.input._mouse
    )
    assert_false(reading.just_pressed)
    assert_true(reading.typed)


def test_a_live_reading_keeps_the_most_specific_binding() raises:
    var app = App()
    app.input.bind("next", Key.TAB)
    app.input.bind("previous", Binding(Key.TAB, shift=True))
    _next_frame(app)
    app.input._key_down(Key.LEFT_SHIFT)
    app.input._key_down(Key.TAB)
    var next = app.input._actions[0]._keyboard_reading(
        "next", app.input._keyboard, app.input._mouse
    )
    var previous = app.input._actions[0]._keyboard_reading(
        "previous", app.input._keyboard, app.input._mouse
    )
    assert_false(next.typed)
    assert_true(previous.typed)


def test_a_live_reading_of_an_unknown_action_reads_nothing() raises:
    var app = App()
    var reading = app.input._actions[0]._keyboard_reading(
        "nothing", app.input._keyboard, app.input._mouse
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


def test_a_shortcut_follows_the_label() raises:
    var app = App()
    app.input.bind("undo", Binding(Key.Z, ctrl=True, by_label=True))
    _next_frame(app)
    app.input._key_down(Key.LEFT_CTRL)
    app.input._key_down(Key.Z, ord("w"))  # AZERTY: labelled W
    _read(app)
    assert_false(app.input.is_pressed("undo"))

    _next_frame(app)
    app.input._key_down(Key.W, ord("z"))
    _read(app)
    assert_true(app.input.just_pressed("undo"))

    _next_frame(app)
    app.input._key_up(Key.W)
    _read(app)
    assert_true(app.input.just_released("undo"))


def test_a_shortcut_by_label_wins_over_the_same_key_by_position() raises:
    var app = App()
    app.input.bind("undo", Binding(Key.Z, ctrl=True, by_label=True))
    app.input.bind("forward", Key.W)
    app.input.bind("zoom", Key.Z)
    _next_frame(app)
    app.input._key_down(Key.LEFT_CTRL)
    app.input._key_down(Key.W, ord("z"))  # AZERTY: labelled Z
    _read(app)
    assert_true(app.input.is_pressed("undo"))
    assert_false(app.input.is_pressed("forward"))

    # Another key, whose place is Z's, is still its own.
    _next_frame(app)
    app.input._key_down(Key.Z, ord("w"))
    _read(app)
    assert_true(app.input.is_pressed("zoom"))
    assert_true(app.input.is_pressed("undo"))


def test_a_shortcut_by_label_tapped_within_one_frame_wins() raises:
    var app = App()
    app.input.bind("undo", Binding(Key.Z, ctrl=True, by_label=True))
    app.input.bind("forward", Key.W)
    _next_frame(app)
    app.input._key_down(Key.LEFT_CTRL)
    app.input._key_down(Key.W, ord("z"))
    app.input._key_up(Key.W)
    app.input._key_up(Key.LEFT_CTRL)
    _read(app)
    assert_true(app.input.just_pressed("undo"))
    assert_true(app.input.just_released("undo"))
    assert_false(app.input.just_pressed("forward"))


def test_an_event_presses_a_shortcut_by_its_label() raises:
    # What a `UI` reads from the event log.
    var app = App()
    app.input.bind(Action.UI_DOWN, Binding(Key.Z, ctrl=True, by_label=True))
    app.input.bind(Action.UI_UP, Key.W)
    app.input._key_down(Key.LEFT_CTRL)
    app.input._key_down(Key.W, ord("z"))  # AZERTY: labelled Z
    app.input._key_down(Key.W, ord("z"))  # repeats
    app.input._key_down(Key.Z, ord("w"))
    ref actions = app.input._actions[0]
    ref log = app.input.keyboard_events()
    for i in range(1, 3):
        assert_true(actions._pressed_by(Action.UI_DOWN, log[i]))
        # Ctrl+Z needs more modifiers, and is the same key.
        assert_false(actions._pressed_by(Action.UI_UP, log[i]))
    assert_false(actions._pressed_by(Action.UI_DOWN, log[3]))


def test_by_label_is_part_of_a_binding() raises:
    var by_label = Binding(Key.Z, by_label=True)
    assert_true(by_label != Binding(Key.Z))
    assert_equal(String(by_label), "Binding(Key.Z, by_label=True)")
    assert_equal(
        String(Binding(Key.Z, ctrl=True, by_label=True)),
        "Binding(Key.Z, ctrl=True, by_label=True)",
    )
    # A key without a character on it is the same key either way.
    assert_true(Binding(Key.F1, by_label=True) == Binding(Key.F1))


def test_binding_no_gamepad_axis_binds_nothing() raises:
    var app = App()
    app.input.bind_axis("turn", positive=Key.E, gamepad_axis=GamepadAxis.NONE)
    assert_equal(len(app.input._actions[0]._declare("turn").analogs), 0)
    app.input.bind("jump", Mouse.NONE, Gamepad.NONE)
    assert_equal(len(app.input.bindings("jump")), 0)


def test_bindings_lists_one_direction() raises:
    var app = App()
    app.input.bind_vector("move", left=Key.A, right=Key.D, up=Key.W)
    app.input.bind_vector("move", left=Key.LEFT, stick=Stick.LEFT)
    var left = app.input.bindings("move", direction=Vector.LEFT)
    assert_equal(len(left), 2)
    assert_equal(left[0], Binding(Key.A))
    assert_equal(left[1], Binding(Key.LEFT))
    assert_equal(len(app.input.bindings("move", direction=Vector.DOWN)), 0)

    app.input.bind_axis("turn", negative=Key.Q, positive=Key.E)
    var positive = app.input.bindings("turn", direction=Vector.RIGHT)
    assert_equal(len(positive), 1)
    assert_equal(positive[0], Binding(Key.E))
    assert_equal(len(app.input.bindings("unheard", direction=Vector.UP)), 0)


def test_no_player_reads_everyones_actions() raises:
    """Player 0 has no "jump" and player 1 does, and both have "move"."""
    var app = App()
    app.input.bind("jump", Key.SPACE, player=1)
    app.input.bind_vector("move", left=Key.A)
    app.input.bind_vector("move", stick=Stick.LEFT, player=1)
    app.input.bind_axis("turn", positive=Key.E, player=1)
    app.input._gamepads._connect(1, "Pad 1")
    app.input._gamepads._connect(2, "Pad 2")
    _next_frame(app)
    app.input._key_down(Key.SPACE)
    app.input._key_down(Key.E)
    app.input._gamepads._axis_moved(2, GamepadAxis.LEFT_Y.value, -1.0)
    _read(app)
    assert_true(app.input.is_pressed("jump", player=None))
    assert_true(app.input.just_pressed("jump", player=None))
    assert_equal(app.input.vector("move"), Vector.ZERO)
    assert_equal(app.input.vector("move", player=None), Vector.UP)
    assert_equal(app.input.axis("turn", player=None), 1.0)

    _next_frame(app)
    app.input._key_up(Key.SPACE)
    _read(app)
    assert_true(app.input.just_released("jump", player=None))


def test_opposite_triggers_pull_an_axis_by_how_far() raises:
    var app = App()
    app.input._gamepads._connect(1, "Pad 1")
    app.input.bind_axis(
        "drive", negative=Gamepad.LEFT_TRIGGER, positive=Gamepad.RIGHT_TRIGGER
    )
    _next_frame(app)
    app.input._gamepads._axis_moved(1, GamepadAxis.RIGHT_TRIGGER.value, 0.25)
    _read(app)
    assert_equal(app.input.axis("drive"), 0.25)

    _next_frame(app)
    app.input._gamepads._axis_moved(1, GamepadAxis.LEFT_TRIGGER.value, 1.0)
    _read(app)
    assert_equal(app.input.axis("drive"), -0.75)


def test_the_wheel_binds_to_buttons_and_axes() raises:
    var app = App()
    app.input.bind("next", Mouse.WHEEL_DOWN)
    app.input.bind_axis(
        "zoom", negative=Mouse.WHEEL_DOWN, positive=Mouse.WHEEL_UP
    )
    _next_frame(app)
    app.input._mouse_scroll(Vector(0, -0.5))
    _read(app)
    assert_false(app.input.just_pressed("next"))
    assert_equal(app.input.axis("zoom"), -0.5)

    _next_frame(app)
    app.input._mouse_scroll(Vector(0, -0.5))
    _read(app)
    assert_true(app.input.just_pressed("next"))
    assert_true(app.input.just_released("next"))
    assert_false(app.input.is_pressed("next"))

    _next_frame(app)
    _read(app)
    assert_false(app.input.just_pressed("next"))
    assert_equal(app.input.axis("zoom"), 0.0)


def _read_at(mut app: App, now: Float64):
    """Start a frame with no events, and read the actions at `now`."""
    _next_frame(app)
    app.input._read_actions(now)


def test_a_held_button_repeats_an_action() raises:
    var app = App()
    app.input.bind("next", Gamepad.DPAD_DOWN)
    app.input._gamepads._connect(1, "Pad 1")
    _next_frame(app)
    app.input._gamepads._button_down(1, Gamepad.DPAD_DOWN)
    app.input._read_actions(1.0)
    assert_true(app.input.just_typed("next"))
    _read_at(app, 1.3)
    assert_false(app.input.just_typed("next"))
    _read_at(app, 1.45)
    assert_true(app.input.just_typed("next"))
    assert_false(app.input.just_pressed("next"))
    assert_true(app.input.just_typed("next", player=None))
    _read_at(app, 1.5)
    assert_false(app.input.just_typed("next"))
    _read_at(app, 1.6)
    assert_true(app.input.just_typed("next"))

    _next_frame(app)
    app.input._gamepads._button_up(1, Gamepad.DPAD_DOWN)
    app.input._read_actions(2.0)
    assert_false(app.input.just_typed("next"))


def test_a_held_key_repeats_an_action_as_the_system_does() raises:
    var app = App()
    app.input.bind("next", Key.DOWN)
    _press(app, Key.DOWN)
    assert_true(app.input.just_typed("next"))
    _read_at(app, 10.0)
    assert_false(app.input.just_typed("next"))
    _next_frame(app)
    app.input._key_down(Key.DOWN)  # SDL's repeat
    _read(app)
    assert_true(app.input.just_typed("next"))
    assert_false(app.input.just_pressed("next"))


def test_a_shortcut_reads_without_an_action() raises:
    var app = App()
    var save = Binding(Key.S, ctrl=True)
    _press(app, Key.S)
    assert_false(app.input.just_pressed(save))
    assert_false(app.input.is_pressed(save))
    assert_true(app.input.just_pressed(Binding(Key.S)))

    app = App()
    _press(app, Key.LEFT_CTRL, Key.S)
    assert_true(app.input.just_pressed(save))
    assert_true(app.input.is_pressed(save))
    assert_true(app.input.just_typed(save))
    # Exactly its modifiers.
    assert_false(app.input.just_pressed(Binding(Key.S)))

    _next_frame(app)
    app.input._key_down(Key.S)  # SDL's repeat
    assert_false(app.input.just_pressed(save))
    assert_true(app.input.just_typed(save))

    _press(app, Key.LEFT_SHIFT)
    assert_false(app.input.is_pressed(save))
    assert_true(app.input.is_pressed(Binding(Key.S, ctrl=True, shift=True)))


def test_a_shortcut_tapped_within_a_frame_reads() raises:
    """It reads the modifiers as they were when its key went down."""
    var app = App()
    _next_frame(app)
    app.input._key_down(Key.LEFT_CTRL)
    app.input._key_down(Key.S)
    app.input._key_up(Key.S)
    app.input._key_up(Key.LEFT_CTRL)
    assert_true(app.input.just_pressed(Binding(Key.S, ctrl=True)))
    assert_false(app.input.just_pressed(Binding(Key.S)))


def test_a_modifier_or_a_button_reads_as_a_shortcut() raises:
    var app = App()
    app.input._gamepads._connect(1, "Pad 1")
    app.input._gamepads._connect(2, "Pad 2")
    _next_frame(app)
    app.input._key_down(Key.LEFT_SHIFT)
    app.input._mouse_button_down(Mouse.LEFT, (0, 0))
    app.input._gamepads._button_down(2, Gamepad.SOUTH)
    # Shift doesn't need itself held with it.
    assert_true(app.input.just_pressed(Binding(Key.SHIFT)))
    assert_true(app.input.is_pressed(Binding(Key.LEFT_SHIFT)))
    assert_true(app.input.just_pressed(Binding(Mouse.LEFT)))
    assert_false(app.input.just_pressed(Binding(Gamepad.SOUTH)))
    assert_true(app.input.just_pressed(Binding(Gamepad.SOUTH), player=1))
    assert_true(app.input.is_pressed(Binding(Gamepad.SOUTH), player=None))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
