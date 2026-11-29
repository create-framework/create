"""The calls in `ui` that stop the program; the cases are in stops_ui.mojo."""

from std.testing import TestSuite, assert_raises

from _stops import assert_stops


def test_a_negative_grow_stops() raises:
    assert_stops(
        "stops_ui.mojo",
        "negative-grow",
        "ui.add given a negative grow, width or height",
    )


def test_a_removed_handle_stops() raises:
    assert_stops(
        "stops_ui.mojo",
        "removed-handle",
        "a WidgetHandle used after its widget was removed",
    )


def test_a_case_that_doesnt_stop_fails() raises:
    with assert_raises(contains="didn't stop the program"):
        assert_stops("stops_ui.mojo", "fine", "anything")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
