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


def test_place_needs_a_size_and_a_live_handle() raises:
    assert_stops(
        "stops_ui.mojo",
        "empty-place",
        (
            "UI.place: width and height must be more than 0, got width=0.0,"
            " height=30.0"
        ),
    )
    assert_stops(
        "stops_ui.mojo",
        "removed-place",
        "UI.place: the WidgetHandle's widget was removed from the UI",
    )
    assert_stops(
        "stops_ui.mojo",
        "space-place",
        "UI.place: needs a widget with a rect: a Space has none",
    )


def test_a_slider_step_must_be_more_than_zero() raises:
    assert_stops(
        "stops_ui.mojo",
        "zero-slider-step",
        "Slider: step must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_ui.mojo",
        "negative-tree-slider-step",
        "Slider: step must be more than 0, got -2.0",
    )


def test_a_nan_slider_step_stops() raises:
    assert_stops(
        "stops_ui.mojo",
        "nan-slider-step",
        "Slider: step must be more than 0, got nan",
    )


def test_a_case_that_doesnt_stop_fails() raises:
    with assert_raises(contains="didn't stop the program"):
        assert_stops("stops_ui.mojo", "fine", "anything")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
