"""The calls in `app` that stop the program; the cases are in stops_app.mojo.
"""

from std.testing import TestSuite

from _stops import assert_stops


def test_time_scale_must_not_be_negative() raises:
    assert_stops(
        "stops_app.mojo",
        "time-scale",
        "Context.set_time_scale: scale must be 0 or more, got -1.0",
    )


def test_set_pixel_density_must_be_more_than_zero() raises:
    assert_stops(
        "stops_app.mojo",
        "pixel-density",
        "Context.set_pixel_density: density must be more than 0, got 0.0",
    )


def test_max_frame_rate_must_not_be_negative() raises:
    assert_stops(
        "stops_app.mojo",
        "max-frame-rate",
        "Context.set_max_frame_rate: fps must be 0 or more, got -5",
    )


def test_design_size_must_be_more_than_0() raises:
    assert_stops(
        "stops_app.mojo",
        "design-size",
        (
            "Context.set_design_size: width and height must be more than 0, got"
            " width=0, height=-10"
        ),
    )


def test_gamepad_player_must_not_be_negative() raises:
    assert_stops(
        "stops_app.mojo",
        "gamepad",
        "Context.gamepad: player must be 0 or more, got -1",
    )


def test_actions_player_must_not_be_negative() raises:
    assert_stops(
        "stops_app.mojo",
        "actions",
        "Context.actions: player must be 0 or more, got -1",
    )


def test_actions_of_a_missing_player_stop_through_an_immutable_context() raises:
    assert_stops(
        "stops_app.mojo",
        "actions-missing",
        (
            "Context.actions: player 1 has no actions yet; bind them first"
            " with ActionMap.bind"
        ),
    )


def test_run_needs_a_design_size() raises:
    assert_stops(
        "stops_app.mojo",
        "run-size",
        "run: width and height must be more than 0, got width=0, height=720",
    )


def test_run_headless_needs_sizes_and_frames() raises:
    assert_stops(
        "stops_app.mojo",
        "headless-size",
        (
            "run_headless: width and height must be more than 0, got"
            " width=640, height=0"
        ),
    )
    assert_stops(
        "stops_app.mojo",
        "headless-frames",
        "run_headless: frames must be more than 0, got 0",
    )
    assert_stops(
        "stops_app.mojo",
        "headless-window",
        (
            "run_headless: window_size's width and height must be more than 0,"
            " got window_size=(0, 5)"
        ),
    )


def test_a_nan_that_would_be_kept_stops() raises:
    assert_stops(
        "stops_app.mojo",
        "time-scale-nan",
        "Context.set_time_scale: scale must be 0 or more, got nan",
    )


def test_run_checks_its_settings() raises:
    assert_stops(
        "stops_app.mojo",
        "run-settings-size",
        "run: width and height must be more than 0, got width=1280, height=-1",
    )
    assert_stops(
        "stops_app.mojo",
        "run-frames",
        "run: frames must be more than 0, got -2",
    )
    assert_stops(
        "stops_app.mojo",
        "run-untitled-size",
        "run: width and height must be more than 0, got width=1280, height=-1",
    )
    assert_stops(
        "stops_app.mojo",
        "run-untitled-frames",
        "run: frames must be more than 0, got -2",
    )
    assert_stops(
        "stops_app.mojo",
        "headless-settings-frames",
        "run_headless: frames must be more than 0, got -1",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
