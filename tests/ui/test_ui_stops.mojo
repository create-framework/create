"""The calls in `ui` that stop the program; the cases are in stops_ui.mojo."""

from std.testing import TestSuite, assert_raises

from _stops import assert_stops


def test_a_negative_grow_stops() raises:
    assert_stops(
        "stops_ui.mojo",
        "negative-grow",
        "UI.add: grow, width and height must be 0 or more, got grow=-1",
    )


def test_a_removed_handle_stops() raises:
    assert_stops(
        "stops_ui.mojo",
        "removed-handle",
        "UI.remove: the WidgetHandle's widget was removed from the UI",
    )


def test_a_case_that_doesnt_stop_fails() raises:
    with assert_raises(contains="didn't stop the program"):
        assert_stops("stops_ui.mojo", "fine", "anything")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
