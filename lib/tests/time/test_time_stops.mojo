"""The calls in `time` that stop the program; the cases are in
stops_time.mojo."""

from std.testing import TestSuite

from _stops import assert_stops


def test_days_in_month_needs_a_month() raises:
    assert_stops(
        "stops_time.mojo",
        "days-in-month",
        "DateTime.days_in_month: month must be from 1 to 12, got 13",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
