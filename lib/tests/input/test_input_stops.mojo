"""The calls in `input` that stop the program; the cases are in
stops_input.mojo."""

from std.testing import TestSuite

from _stops import assert_stops


def test_reading_an_action_never_bound_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "is-down",
        (
            'Input.is_pressed: no action is named "jupm"; bind it first with'
            " Input.bind"
        ),
    )
    assert_stops(
        "stops_input.mojo",
        "just-pressed",
        'Input.just_pressed: no action is named "jupm"',
    )
    assert_stops(
        "stops_input.mojo",
        "just-released",
        'Input.just_released: no action is named "jupm"',
    )


def test_reading_an_action_the_wrong_way_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "is-down-vector",
        (
            'Input.is_pressed: "move" is bound as a vector; read it with'
            " Input.vector"
        ),
    )
    assert_stops(
        "stops_input.mojo",
        "axis-of-buttons",
        (
            'Input.axis: "jump" is bound as buttons; read it with'
            " Input.is_pressed, just_pressed or just_released"
        ),
    )
    assert_stops(
        "stops_input.mojo",
        "vector-of-axis",
        'Input.vector: "turn" is bound as an axis; read it with Input.axis',
    )
    assert_stops(
        "stops_input.mojo",
        "axis-unbound",
        'Input.axis: no action is named "nothing"',
    )
    assert_stops(
        "stops_input.mojo",
        "vector-unbound",
        'Input.vector: no action is named "nothing"',
    )


def test_binding_an_action_another_way_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "bind-vector",
        (
            'Input.bind: "move" is bound as a vector; unbind it first with'
            " Input.unbind"
        ),
    )
    assert_stops(
        "stops_input.mojo",
        "bind-axis-buttons",
        'Input.bind_axis: "jump" is bound as buttons',
    )
    assert_stops(
        "stops_input.mojo",
        "bind-vector-axis",
        'Input.bind_vector: "turn" is bound as an axis',
    )


def test_binding_a_built_in_action_but_as_buttons_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "bind-vector-built-in",
        (
            'Input.bind_vector: "quit" is a built-in action, bound as'
            " buttons; bind it with Input.bind"
        ),
    )
    assert_stops(
        "stops_input.mojo",
        "bind-axis-built-in",
        'Input.bind_axis: "fullscreen" is a built-in action',
    )


def test_gamepad_player_must_not_be_negative() raises:
    assert_stops(
        "stops_input.mojo",
        "gamepad",
        "Input.gamepad_left_stick: player must be 0 or more, got -1",
    )


def test_actions_player_must_not_be_negative() raises:
    assert_stops(
        "stops_input.mojo",
        "actions",
        "Input.bindings: player must be 0 or more, got -1",
    )


def test_actions_of_a_missing_player_stop_through_an_immutable_input() raises:
    assert_stops(
        "stops_input.mojo",
        "actions-missing",
        (
            "Input.is_pressed: player 1 has no actions yet; bind them first"
            " with Input.bind"
        ),
    )


def test_every_gamepad_reading_stops_on_a_negative_player() raises:
    assert_stops(
        "stops_input.mojo",
        "gamepad-events",
        "Input.gamepad_events: player must be 0 or more, got -1",
    )
    assert_stops(
        "stops_input.mojo",
        "is-gamepad-connected",
        "Input.is_gamepad_connected: player must be 0 or more, got -1",
    )
    assert_stops(
        "stops_input.mojo",
        "gamepad-just-connected",
        "Input.gamepad_just_connected: player must be 0 or more, got -1",
    )
    assert_stops(
        "stops_input.mojo",
        "gamepad-just-disconnected",
        "Input.gamepad_just_disconnected: player must be 0 or more, got -1",
    )
    assert_stops(
        "stops_input.mojo",
        "gamepad-name",
        "Input.gamepad_name: player must be 0 or more, got -1",
    )
    assert_stops(
        "stops_input.mojo",
        "gamepad-right-stick",
        "Input.gamepad_right_stick: player must be 0 or more, got -1",
    )
    assert_stops(
        "stops_input.mojo",
        "gamepad-left-trigger",
        "Input.gamepad_left_trigger: player must be 0 or more, got -1",
    )
    assert_stops(
        "stops_input.mojo",
        "gamepad-right-trigger",
        "Input.gamepad_right_trigger: player must be 0 or more, got -1",
    )
    assert_stops(
        "stops_input.mojo",
        "gamepad-button",
        "Input.gamepad_button: player must be 0 or more, got -1",
    )
    assert_stops(
        "stops_input.mojo",
        "rumble",
        "Input.rumble: player must be 0 or more, got -1",
    )
    assert_stops(
        "stops_input.mojo",
        "unbind",
        "Input.unbind: player must be 0 or more, got -1",
    )
    assert_stops(
        "stops_input.mojo",
        "is-down-gamepad",
        "Input.is_pressed: player must be 0 or more, got -1",
    )


def test_a_key_outside_its_numbers_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "key-low",
        "Key: value must be from -4 to 511, got -5",
    )
    assert_stops(
        "stops_input.mojo",
        "key-high",
        "Key: value must be from -4 to 511, got 512",
    )


def test_a_mouse_outside_its_numbers_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "mouse-low",
        "Mouse: value must be from 0 to 255, got -1",
    )
    assert_stops(
        "stops_input.mojo",
        "mouse-high",
        "Mouse: value must be from 0 to 255, got 256",
    )


def test_a_gamepad_outside_its_numbers_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "gamepad-low",
        "Gamepad: value must be from -1 to 27, got -2",
    )
    assert_stops(
        "stops_input.mojo",
        "gamepad-high",
        "Gamepad: value must be from -1 to 27, got 28",
    )


def test_a_gamepad_axis_outside_its_numbers_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "gamepad-axis-low",
        "GamepadAxis: value must be from -1 to 5, got -2",
    )
    assert_stops(
        "stops_input.mojo",
        "gamepad-axis-high",
        "GamepadAxis: value must be from -1 to 5, got 6",
    )


def test_a_stick_outside_its_numbers_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "stick-low",
        "Stick: value must be from 0 to 1, got -1",
    )
    assert_stops(
        "stops_input.mojo",
        "stick-high",
        "Stick: value must be from 0 to 1, got 2",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
