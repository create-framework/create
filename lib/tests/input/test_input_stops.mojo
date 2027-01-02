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
            " Input.is_pressed, just_pressed, just_released, or just_typed"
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


def test_an_action_bound_for_another_player_only_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "actions-missing",
        (
            'Input.is_pressed: player 1 has no action named "jump"; bind it'
            " first with Input.bind, with player=1"
        ),
    )


def test_reading_an_action_no_player_has_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "is-down-anyone",
        'Input.is_pressed: no action is named "jupm"; bind it first with',
    )
    assert_stops(
        "stops_input.mojo",
        "axis-anyone",
        'Input.axis: "jump" is bound as buttons',
    )


def test_a_dead_zone_out_of_range_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "dead-zone",
        (
            "Input.set_gamepad_stick_dead_zone: dead_zone must be 0 or more"
            " and less than 1, got 1.0"
        ),
    )
    assert_stops(
        "stops_input.mojo",
        "dead-zone-nan",
        (
            "Input.set_gamepad_stick_dead_zone: dead_zone must be 0 or more"
            " and less than 1, got nan"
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
        "gamepad-stick",
        "Input.gamepad_stick: player must be 0 or more, got -1",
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


def test_just_typed_of_an_unbound_action_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "typed-unbound",
        'Input.just_typed: no action is named "jupm"; bind it first with',
    )


def test_a_shortcut_of_a_negative_player_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "shortcut-player",
        "Input.is_pressed: player must be 0 or more, got -1",
    )
    assert_stops(
        "stops_input.mojo",
        "shortcut-player-pressed",
        "Input.just_pressed: player must be 0 or more, got -1",
    )
    assert_stops(
        "stops_input.mojo",
        "shortcut-player-typed",
        "Input.just_typed: player must be 0 or more, got -1",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
