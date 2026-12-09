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


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
