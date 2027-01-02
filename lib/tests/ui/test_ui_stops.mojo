"""The calls in `ui` that stop the program; the cases are in stops_ui.mojo."""

from std.testing import TestSuite, assert_raises

from _stops import assert_stops


def test_a_negative_grow_stops() raises:
    assert_stops(
        "stops_ui.mojo",
        "negative-grow",
        "UI.add: grow, width and height must be 0 or more, got grow=-1",
    )


def test_a_nan_width_stops() raises:
    assert_stops(
        "stops_ui.mojo",
        "nan-width",
        (
            "UI.add: grow, width and height must be 0 or more, got grow=0.0,"
            " width=nan"
        ),
    )


def test_a_page_of_tabs_stops_without_a_tab_or_outside_tabs() raises:
    assert_stops(
        "stops_ui.mojo",
        "tabs-without-page",
        "UI.add: a widget added to Tabs needs page=, the tab it shows under",
    )
    assert_stops(
        "stops_ui.mojo",
        "page-outside-tabs",
        "UI.add: page= is for a widget added to Tabs only",
    )
    assert_stops(
        "stops_ui.mojo",
        "negative-page",
        "UI.add: page must be 0 or more, got -1",
    )


def test_the_settings_stop_on_a_value_they_cannot_use() raises:
    assert_stops(
        "stops_ui.mojo",
        "corner-radius",
        "UI.set_corner_radius: radius must be 0 or more, got -1.0",
    )
    assert_stops(
        "stops_ui.mojo",
        "nan-spacing",
        "UI.set_spacing: spacing must be 0 or more, got nan",
    )
    assert_stops(
        "stops_ui.mojo",
        "control-height",
        "UI.set_control_height: height must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_ui.mojo",
        "focus-ring",
        "UI.set_focus_ring: gap must be 0 or more, got nan",
    )
    assert_stops(
        "stops_ui.mojo",
        "state-layers",
        "UI.set_state_layers: pressed must be a number, got nan",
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


def test_every_handle_method_stops_on_a_removed_widget() raises:
    assert_stops(
        "stops_ui.mojo",
        "stale-getitem",
        "UI.__getitem__: the WidgetHandle's widget was removed from the UI",
    )
    assert_stops(
        "stops_ui.mojo",
        "stale-get",
        "UI.get: the WidgetHandle's widget was removed from the UI",
    )
    assert_stops(
        "stops_ui.mojo",
        "stale-visible",
        "UI.is_visible: the WidgetHandle's widget was removed from the UI",
    )
    assert_stops(
        "stops_ui.mojo",
        "stale-set-visible",
        "UI.set_visible: the WidgetHandle's widget was removed from the UI",
    )
    assert_stops(
        "stops_ui.mojo",
        "stale-enabled",
        "UI.is_enabled: the WidgetHandle's widget was removed from the UI",
    )
    assert_stops(
        "stops_ui.mojo",
        "stale-set-enabled",
        "UI.set_enabled: the WidgetHandle's widget was removed from the UI",
    )
    assert_stops(
        "stops_ui.mojo",
        "stale-show",
        "UI.show: the WidgetHandle's widget was removed from the UI",
    )
    assert_stops(
        "stops_ui.mojo",
        "stale-hide",
        "UI.hide: the WidgetHandle's widget was removed from the UI",
    )
    assert_stops(
        "stops_ui.mojo",
        "stale-enable",
        "UI.enable: the WidgetHandle's widget was removed from the UI",
    )
    assert_stops(
        "stops_ui.mojo",
        "stale-disable",
        "UI.disable: the WidgetHandle's widget was removed from the UI",
    )
    assert_stops(
        "stops_ui.mojo",
        "stale-tooltip",
        "UI.tooltip: the WidgetHandle's widget was removed from the UI",
    )
    assert_stops(
        "stops_ui.mojo",
        "stale-set-tooltip",
        "UI.set_tooltip: the WidgetHandle's widget was removed from the UI",
    )
    assert_stops(
        "stops_ui.mojo",
        "stale-scroll-to",
        "UI.scroll_to: the WidgetHandle's widget was removed from the UI",
    )
    assert_stops(
        "stops_ui.mojo",
        "stale-focus",
        "UI.focus: the WidgetHandle's widget was removed from the UI",
    )
    assert_stops(
        "stops_ui.mojo",
        "stale-has-focus",
        "UI.is_focused: the WidgetHandle's widget was removed from the UI",
    )


def test_a_slider_step_must_be_more_than_zero() raises:
    assert_stops(
        "stops_ui.mojo",
        "zero-slider-step",
        "Slider: step must be finite and more than 0, got 0.0",
    )
    assert_stops(
        "stops_ui.mojo",
        "negative-tree-slider-step",
        "Slider: step must be finite and more than 0, got -2.0",
    )


def test_a_nan_slider_step_stops() raises:
    assert_stops(
        "stops_ui.mojo",
        "nan-slider-step",
        "Slider: step must be finite and more than 0, got nan",
    )


def test_a_slider_range_must_be_finite() raises:
    assert_stops(
        "stops_ui.mojo",
        "infinite-slider-range",
        (
            "Slider: minimum and maximum must be finite, got minimum=0.0,"
            " maximum=inf"
        ),
    )


def test_a_number_field_stops_on_a_step_or_range_it_cannot_use() raises:
    assert_stops(
        "stops_ui.mojo",
        "zero-number-step",
        "NumberField: step must be finite and more than 0, got 0.0",
    )
    assert_stops(
        "stops_ui.mojo",
        "nan-number-range",
        (
            "NumberField: minimum and maximum must be numbers, got minimum=0.0,"
            " maximum=nan"
        ),
    )
    assert_stops(
        "stops_ui.mojo",
        "small-number-step",
        (
            "NumberField: step must be at least 1 in the last decimal place,"
            " got step=0.05, decimals=1"
        ),
    )


def test_layout_keywords_with_a_rect_stop() raises:
    for stop in ["grow-by-hand", "align-by-hand"]:
        assert_stops(
            "stops_ui.mojo",
            stop,
            (
                "UI.add: grow, width, height, and align are for a widget the UI"
                " places, and this one has a rect of its own"
            ),
        )


def test_a_widget_used_on_its_own_without_a_rect_stops() raises:
    for stop in [
        ("no-rect-button", "Button"),
        ("no-rect-panel", "Panel"),
        ("no-rect-dropdown", "Dropdown"),
        ("no-rect-number", "NumberField"),
    ]:
        assert_stops(
            "stops_ui.mojo",
            stop[0],
            String(
                stop[1],
                ": needs a rect to be used on its own: only a UI gives one to",
                " a widget added without it",
            ),
        )


def test_a_case_that_doesnt_stop_fails() raises:
    with assert_raises(contains="didn't stop the program"):
        assert_stops("stops_ui.mojo", "fine", "anything")


def test_a_handle_from_a_dropped_ui_stops() raises:
    assert_stops(
        "stops_ui.mojo",
        "dropped-ui-handle",
        "UI.__getitem__: the WidgetHandle belongs to another UI",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
