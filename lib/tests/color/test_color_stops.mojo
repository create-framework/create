"""The calls in `color` that stop the program; the cases are in
stops_color.mojo."""

from std.testing import TestSuite

from _stops import assert_stops


def test_a_blend_mode_needs_a_number_of_a_mode() raises:
    assert_stops(
        "stops_color.mojo",
        "blend-mode",
        "BlendMode: value must be from 0 to 4, got 5",
    )
    assert_stops(
        "stops_color.mojo",
        "blend-mode-negative",
        "BlendMode: value must be from 0 to 4, got -1",
    )


def test_a_color_role_needs_a_number_of_a_role() raises:
    assert_stops(
        "stops_color.mojo",
        "color-role",
        "ColorRole: value must be from 0 to 30, got 31",
    )
    assert_stops(
        "stops_color.mojo",
        "color-role-negative",
        "ColorRole: value must be from 0 to 30, got -1",
    )


def test_resolve_needs_a_colour_or_a_role() raises:
    assert_stops(
        "stops_color.mojo",
        "no-color",
        "OptionalColor.resolve: needs a colour or a role: none was given",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
