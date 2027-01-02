"""The calls in `geometry` that stop the program; the cases are in
stops_geometry.mojo."""

from std.testing import TestSuite

from _stops import assert_stops


def test_an_align_outside_its_numbers_stops() raises:
    assert_stops(
        "stops_geometry.mojo",
        "align-low",
        "Align: value must be from 0 to 8, got -1",
    )
    assert_stops(
        "stops_geometry.mojo",
        "align-high",
        "Align: value must be from 0 to 8, got 9",
    )


def test_a_fill_rule_outside_its_numbers_stops() raises:
    assert_stops(
        "stops_geometry.mojo",
        "fill-rule-low",
        "FillRule: value must be from 0 to 1, got -1",
    )
    assert_stops(
        "stops_geometry.mojo",
        "fill-rule-high",
        "FillRule: value must be from 0 to 1, got 2",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
