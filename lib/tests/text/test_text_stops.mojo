"""The calls in `text` that stop the program; the cases are in
stops_text.mojo."""

from std.testing import TestSuite

from _stops import assert_stops


def test_a_font_weight_outside_its_numbers_stops() raises:
    assert_stops(
        "stops_text.mojo",
        "font-weight-low",
        "FontWeight: value must be from 100 to 900, got 99",
    )
    assert_stops(
        "stops_text.mojo",
        "font-weight-high",
        "FontWeight: value must be from 100 to 900, got 901",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
