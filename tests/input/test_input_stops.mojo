"""The calls in `input` that stop the program; the cases are in
stops_input.mojo."""

from std.testing import TestSuite

from _stops import assert_stops


def test_reading_an_action_never_bound_stops() raises:
    assert_stops(
        "stops_input.mojo",
        "is-down",
        (
            'ActionMap.is_down: no action is named "jupm"; bind it first with'
            " ActionMap.bind"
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
            'ActionMap.is_down: "move" is bound as a vector; read it with'
            " ActionMap.vector"
        ),
    )
    assert_stops(
        "stops_input.mojo",
        "axis-of-buttons",
        (
            'ActionMap.axis: "jump" is bound as buttons; read it with'
            " ActionMap.is_down, just_pressed or just_released"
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


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
