"""The calls in `app` that stop the program; the cases are in stops_app.mojo.
"""

from std.testing import TestSuite

from _stops import assert_stops


def test_time_scale_must_not_be_negative() raises:
    assert_stops(
        "stops_app.mojo",
        "time-scale",
        "Time.set_scale: scale must be 0 or more, got -1.0",
    )


def test_set_pixel_density_must_be_more_than_zero() raises:
    assert_stops(
        "stops_app.mojo",
        "pixel-density",
        "Window.set_pixel_density: density must be more than 0, got 0.0",
    )


def test_max_frame_rate_must_not_be_negative() raises:
    assert_stops(
        "stops_app.mojo",
        "max-frame-rate",
        "Time.set_max_frame_rate: fps must be 0 or more, got -5",
    )


def test_design_size_must_be_more_than_0() raises:
    assert_stops(
        "stops_app.mojo",
        "design-size",
        (
            "Window.set_design_size: width and height must be more than 0, got"
            " width=0, height=-10"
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


def test_test_run_needs_sizes() raises:
    assert_stops(
        "stops_app.mojo",
        "test-run-size",
        "TestRun: width and height must be more than 0, got width=0, height=5",
    )
    assert_stops(
        "stops_app.mojo",
        "test-run-settings-size",
        (
            "TestRun: width and height must be more than 0, got width=1280,"
            " height=-1"
        ),
    )
    assert_stops(
        "stops_app.mojo",
        "test-run-window",
        (
            "TestRun: window_size's width and height must be more than 0, got"
            " window_size=(0, 5)"
        ),
    )


def test_a_step_needs_frames_a_delta_and_a_run_that_goes_on() raises:
    assert_stops(
        "stops_app.mojo",
        "test-run-frames",
        "TestRun.step: frames must be more than 0, got 0",
    )
    assert_stops(
        "stops_app.mojo",
        "test-run-delta",
        "TestRun.step: delta must be 0 or more, got -1.0",
    )
    assert_stops(
        "stops_app.mojo",
        "test-run-delta-nan",
        "TestRun.step: delta must be 0 or more, got nan",
    )
    assert_stops(
        "stops_app.mojo",
        "test-run-ended",
        "TestRun.step: the run has ended",
    )


def test_a_press_and_a_release_need_a_key_or_a_button() raises:
    assert_stops(
        "stops_app.mojo",
        "test-run-press-key",
        "TestRun.press: key must be a single key, such as Key.LEFT_CTRL,",
    )
    assert_stops(
        "stops_app.mojo",
        "test-run-press-mouse",
        "TestRun.press: button must be a mouse button, got Mouse.NONE",
    )
    assert_stops(
        "stops_app.mojo",
        "test-run-press-button",
        "TestRun.press: button must be a gamepad button, got",
    )
    assert_stops(
        "stops_app.mojo",
        "test-run-release-key",
        "TestRun.release: key must be a single key, such as",
    )
    assert_stops(
        "stops_app.mojo",
        "test-run-release-mouse",
        "TestRun.release: button must be a mouse button, got",
    )
    assert_stops(
        "stops_app.mojo",
        "test-run-release-button",
        "TestRun.release: button must be a gamepad button, got",
    )


def test_a_gamepad_must_be_connected_to_be_used() raises:
    assert_stops(
        "stops_app.mojo",
        "test-run-press-player",
        "TestRun.press: player 0 has no gamepad; connect one first",
    )
    assert_stops(
        "stops_app.mojo",
        "test-run-release-player",
        "TestRun.release: player -1 has no gamepad; connect one first",
    )
    assert_stops(
        "stops_app.mojo",
        "test-run-disconnect",
        (
            "TestRun.disconnect_gamepad: player 1 has no gamepad; connect one"
            " first"
        ),
    )
    assert_stops(
        "stops_app.mojo",
        "test-run-stick-player",
        "TestRun.move_stick: player 0 has no gamepad; connect one first",
    )
    assert_stops(
        "stops_app.mojo",
        "test-run-trigger-player",
        "TestRun.pull_trigger: player 0 has no gamepad; connect one first",
    )


def test_a_stick_and_a_trigger_have_limits() raises:
    assert_stops(
        "stops_app.mojo",
        "test-run-stick-position",
        "TestRun.move_stick: position must be from -1 to 1 each way, got",
    )
    assert_stops(
        "stops_app.mojo",
        "test-run-trigger-button",
        "TestRun.pull_trigger: trigger must be Gamepad.LEFT_TRIGGER or",
    )
    assert_stops(
        "stops_app.mojo",
        "test-run-trigger-amount",
        "TestRun.pull_trigger: amount must be from 0 to 1, got -0.5",
    )


def test_a_nan_that_would_be_kept_stops() raises:
    assert_stops(
        "stops_app.mojo",
        "time-scale-nan",
        "Time.set_scale: scale must be 0 or more, got nan",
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


def test_changing_the_time_outside_a_run_stops() raises:
    assert_stops(
        "stops_app.mojo",
        "outside-time-set-scale",
        (
            "Time.set_scale: needs a running program: call it in __init__ or"
            " update"
        ),
    )
    assert_stops(
        "stops_app.mojo",
        "outside-time-set-paused",
        (
            "Time.set_paused: needs a running program: call it in __init__ or"
            " update"
        ),
    )
    assert_stops(
        "stops_app.mojo",
        "outside-time-pause",
        "Time.pause: needs a running program: call it in __init__ or update",
    )
    assert_stops(
        "stops_app.mojo",
        "outside-time-resume",
        "Time.resume: needs a running program: call it in __init__ or update",
    )
    assert_stops(
        "stops_app.mojo",
        "outside-time-set-frame-mode",
        (
            "Time.set_frame_mode: needs a running program: call it in __init__"
            " or update"
        ),
    )
    assert_stops(
        "stops_app.mojo",
        "outside-time-set-max-frame-rate",
        (
            "Time.set_max_frame_rate: needs a running program: call it in"
            " __init__ or update"
        ),
    )
    assert_stops(
        "stops_app.mojo",
        "outside-time-request-frame",
        (
            "Time.request_frame: needs a running program: call it in __init__"
            " or update"
        ),
    )


def test_the_window_outside_a_run_stops() raises:
    assert_stops(
        "stops_app.mojo",
        "outside-window-main",
        "Window.main: needs a running program: call it in __init__ or update",
    )
    assert_stops(
        "stops_app.mojo",
        "outside-after-run",
        "Window.main: needs a running program",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
