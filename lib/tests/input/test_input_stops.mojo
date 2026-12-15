"""The calls in `input` that stop the program; the cases are in
stops_input.mojo."""

from std.testing import TestSuite

from _stops import assert_stops


def test_reading_an_action_never_bound_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "is-down",
        (
            'ActionMap.is_pressed: no action is named "jupm"; bind it first'
            " with ActionMap.bind"
        ),
    )
    assert_stops(
        "stops_input.mojo",
        "just-pressed",
        'ActionMap.just_pressed: no action is named "jupm"',
    )
    assert_stops(
        "stops_input.mojo",
        "just-released",
        'ActionMap.just_released: no action is named "jupm"',
    )


def test_reading_an_action_the_wrong_way_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "is-down-vector",
        (
            'ActionMap.is_pressed: "move" is bound as a vector; read it with'
            " ActionMap.vector"
        ),
    )
    assert_stops(
        "stops_input.mojo",
        "axis-of-buttons",
        (
            'ActionMap.axis: "jump" is bound as buttons; read it with'
            " ActionMap.is_pressed, just_pressed or just_released"
        ),
    )
    assert_stops(
        "stops_input.mojo",
        "vector-of-axis",
        (
            'ActionMap.vector: "turn" is bound as an axis; read it with'
            " ActionMap.axis"
        ),
    )
    assert_stops(
        "stops_input.mojo",
        "axis-unbound",
        'ActionMap.axis: no action is named "nothing"',
    )
    assert_stops(
        "stops_input.mojo",
        "vector-unbound",
        'ActionMap.vector: no action is named "nothing"',
    )


def test_binding_an_action_another_way_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "bind-vector",
        (
            'ActionMap.bind: "move" is bound as a vector; unbind it first with'
            " ActionMap.unbind"
        ),
    )
    assert_stops(
        "stops_input.mojo",
        "bind-axis-buttons",
        'ActionMap.bind_axis: "jump" is bound as buttons',
    )
    assert_stops(
        "stops_input.mojo",
        "bind-vector-axis",
        'ActionMap.bind_vector: "turn" is bound as an axis',
    )


def test_binding_a_built_in_action_but_as_buttons_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "bind-vector-built-in",
        (
            'ActionMap.bind_vector: "quit" is a built-in action, bound as'
            " buttons; bind it with ActionMap.bind"
        ),
    )
    assert_stops(
        "stops_input.mojo",
        "bind-axis-built-in",
        'ActionMap.bind_axis: "fullscreen" is a built-in action',
    )


def test_gamepad_player_must_not_be_negative() raises:
    assert_stops(
        "stops_input.mojo",
        "gamepad",
        "Input.gamepad: player must be 0 or more, got -1",
    )


def test_actions_player_must_not_be_negative() raises:
    assert_stops(
        "stops_input.mojo",
        "actions",
        "Input.actions: player must be 0 or more, got -1",
    )


def test_actions_of_a_missing_player_stop_through_an_immutable_input() raises:
    assert_stops(
        "stops_input.mojo",
        "actions-missing",
        (
            "Input.actions: player 1 has no actions yet; bind them first"
            " with ActionMap.bind"
        ),
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
