"""The calls in `animation` that stop the program; the cases are in
stops_animation.mojo."""

from std.testing import TestSuite

from _stops import assert_stops


def test_a_tween_needs_a_duration() raises:
    assert_stops(
        "stops_animation.mojo",
        "tween-duration",
        "Tween: duration must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_animation.mojo",
        "tween-fraction-duration",
        "Tween: duration must be more than 0, got -1.0",
    )


def test_a_tweens_duration_stays_above_0() raises:
    assert_stops(
        "stops_animation.mojo",
        "tween-set-duration",
        "Tween.set_duration: duration must be more than 0, got 0.0",
    )


def test_a_tweens_delay_is_not_below_0() raises:
    assert_stops(
        "stops_animation.mojo",
        "tween-delay",
        "Tween: delay must be 0 or more, got -1.0",
    )
    assert_stops(
        "stops_animation.mojo",
        "tween-fraction-delay",
        "Tween: delay must be 0 or more, got -0.5",
    )
    assert_stops(
        "stops_animation.mojo",
        "tween-set-delay",
        "Tween.set_delay: delay must be 0 or more, got -1.0",
    )


def test_an_animation_needs_frames() raises:
    assert_stops(
        "stops_animation.mojo",
        "no-frames",
        "Animation: frames must not be empty",
    )


def test_an_animation_needs_a_frame_rate() raises:
    assert_stops(
        "stops_animation.mojo",
        "fps",
        "Animation: fps must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_animation.mojo",
        "sheet-fps",
        "Animation.from_sheet: fps must be more than 0, got -12.0",
    )
    assert_stops(
        "stops_animation.mojo",
        "folder-fps",
        "Animation.from_folder: fps must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_animation.mojo",
        "with-fps",
        "Animation.with: fps must be more than 0, got -1.0",
    )


def test_a_sheet_needs_frames_of_a_size() raises:
    assert_stops(
        "stops_animation.mojo",
        "sheet-frame-size",
        (
            "Animation.from_sheet: frame_width and frame_height must be more"
            " than 0, got frame_width=0, frame_height=2"
        ),
    )


def test_a_sheet_needs_a_start_of_0_or_more() raises:
    assert_stops(
        "stops_animation.mojo",
        "sheet-start",
        (
            "Animation.from_sheet: start and count must be 0 or more, got"
            " start=-1, count=0"
        ),
    )


def test_a_frame_index_must_name_a_frame() raises:
    assert_stops(
        "stops_animation.mojo",
        "frame-index",
        "Animation.frame: index must be from 0 to 1, got 5",
    )
    assert_stops(
        "stops_animation.mojo",
        "negative-frame-index",
        "Animation.frame: index must be from 0 to 1, got -1",
    )


def test_a_nan_that_would_be_kept_stops() raises:
    assert_stops(
        "stops_animation.mojo",
        "tween-nan-duration",
        "Tween.set_duration: duration must be more than 0, got nan",
    )
    assert_stops(
        "stops_animation.mojo",
        "nan-fps",
        "Animation.with: fps must be more than 0, got nan",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
