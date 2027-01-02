"""Render argument checks that stop at the program's call."""

from std.testing import TestSuite

from _stops import assert_stops


def test_canvas_arguments() raises:
    assert_stops(
        "stops_drawing.mojo",
        "canvas-width",
        (
            "Canvas: width and height must be more than 0, got width=0.0,"
            " height=10.0"
        ),
    )
    assert_stops(
        "stops_drawing.mojo",
        "canvas-height",
        (
            "Canvas: width and height must be more than 0, got width=10.0,"
            " height=-1.0"
        ),
    )
    assert_stops(
        "stops_drawing.mojo",
        "canvas-scale",
        "Canvas: pixel_scale must be more than 0, got 0.0",
    )


def test_image_arguments() raises:
    assert_stops(
        "stops_drawing.mojo",
        "image-scale",
        "Canvas.save_image: pixel_scale must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_drawing.mojo",
        "image-region-scale",
        "Canvas.save_image: pixel_scale must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_drawing.mojo",
        "image-turned",
        (
            "Canvas.save_image: region must be upright, got"
            " Rectangle(position=Point(0.0, 0.0), width=2.0, height=3.0,"
            " rotation=1.0)"
        ),
    )
    assert_stops(
        "stops_drawing.mojo",
        "image-size",
        (
            "Canvas.save_image: region must cover at least one pixel, got"
            " region=Rectangle(position=Point(0.0, 0.0), width=1.0,"
            " height=2.0), pixel_scale=0.25"
        ),
    )


def test_a_capture_needs_its_own_extension() raises:
    assert_stops(
        "stops_drawing.mojo",
        "image-path",
        (
            "Canvas.save_image: path must end in .png:"
            " /tmp/create_test_capture.jpg"
        ),
    )
    assert_stops(
        "stops_drawing.mojo",
        "image-region-path",
        "Canvas.save_image: path must end in .png: /tmp/create_test_capture",
    )
    assert_stops(
        "stops_drawing.mojo",
        "screenshot-path",
        (
            "Canvas.save_screenshot: path must end in .png:"
            " /tmp/create_test_capture.gif"
        ),
    )
    assert_stops(
        "stops_drawing.mojo",
        "svg-path",
        "Canvas.save_svg: path must end in .svg: /tmp/create_test_capture.png",
    )


def test_svg_arguments() raises:
    assert_stops(
        "stops_drawing.mojo",
        "svg-offscreen",
        (
            "Canvas.save_svg: needs the frame canvas: an offscreen canvas has"
            " already turned its shapes into pixels"
        ),
    )
    assert_stops(
        "stops_drawing.mojo",
        "svg-turned",
        (
            "Canvas.save_svg: region must be upright, got"
            " Rectangle(position=Point(0.0, 0.0), width=2.0, height=3.0,"
            " rotation=1.0)"
        ),
    )
    assert_stops(
        "stops_drawing.mojo",
        "svg-size",
        (
            "Canvas.save_svg: region's width and height must be more than 0,"
            " got Rectangle(position=Point(0.0, 0.0), width=0.0, height=3.0)"
        ),
    )


def test_snapshot_arguments() raises:
    assert_stops(
        "stops_drawing.mojo",
        "snapshot-scale",
        "Canvas.snapshot: pixel_scale must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_drawing.mojo",
        "snapshot-turned",
        (
            "Canvas.snapshot: region must be upright, got"
            " Rectangle(position=Point(0.0, 0.0), width=2.0, height=3.0,"
            " rotation=1.0)"
        ),
    )
    assert_stops(
        "stops_drawing.mojo",
        "snapshot-size",
        (
            "Canvas.snapshot: region must cover at least one pixel, got"
            " region=Rectangle(position=Point(0.0, 0.0), width=1.0,"
            " height=2.0), pixel_scale=0.25"
        ),
    )


def test_record_arguments() raises:
    assert_stops(
        "stops_drawing.mojo",
        "record-offscreen",
        (
            "Canvas.start_recording: needs the frame canvas: an offscreen"
            " canvas has no frames"
        ),
    )
    assert_stops(
        "stops_drawing.mojo",
        "record-path",
        (
            "Canvas.start_recording: path must end in .gif:"
            " /tmp/create_test_record.png"
        ),
    )
    assert_stops(
        "stops_drawing.mojo",
        "record-limits",
        (
            "Canvas.start_recording: give either seconds or frames, got"
            " seconds=1.0, frames=10"
        ),
    )
    assert_stops(
        "stops_drawing.mojo",
        "record-seconds",
        "Canvas.start_recording: seconds must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_drawing.mojo",
        "record-frames",
        "Canvas.start_recording: frames must be more than 0, got 0",
    )
    assert_stops(
        "stops_drawing.mojo",
        "record-fps",
        (
            "Canvas.start_recording: fps must be more than 0 and at most 50,"
            " got 60.0"
        ),
    )
    assert_stops(
        "stops_drawing.mojo",
        "record-zero-fps",
        (
            "Canvas.start_recording: fps must be more than 0 and at most 50,"
            " got 0.0"
        ),
    )
    assert_stops(
        "stops_drawing.mojo",
        "record-scale",
        "Canvas.start_recording: pixel_scale must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_drawing.mojo",
        "record-region-scale",
        "Canvas.start_recording: pixel_scale must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_drawing.mojo",
        "record-turned",
        (
            "Canvas.start_recording: region must be upright, got"
            " Rectangle(position=Point(0.0, 0.0), width=2.0, height=3.0,"
            " rotation=1.0)"
        ),
    )
    assert_stops(
        "stops_drawing.mojo",
        "record-size",
        (
            "Canvas.start_recording: region must cover at least one pixel,"
            " got region=Rectangle(position=Point(0.0, 0.0), width=1.0,"
            " height=2.0), pixel_scale=0.25"
        ),
    )


def test_pattern_arguments() raises:
    assert_stops(
        "stops_drawing.mojo",
        "pattern-width",
        (
            "Pattern: width and height must be more than 0, got width=0.0,"
            " height=0.0"
        ),
    )
    assert_stops(
        "stops_drawing.mojo",
        "pattern-height",
        (
            "Pattern: width and height must be more than 0, got width=4.0,"
            " height=-1.0"
        ),
    )
    assert_stops(
        "stops_drawing.mojo",
        "pattern-empty-image",
        "Pattern: image must not be empty, got width=0, height=5",
    )


def test_dash_arguments() raises:
    assert_stops(
        "stops_drawing.mojo",
        "dash-odd",
        "StrokeDash: the number of lengths must be even, got 3",
    )
    assert_stops(
        "stops_drawing.mojo",
        "dash-long",
        "StrokeDash: the number of on/off pairs must be at most 4, got 5",
    )


def test_camera_arguments() raises:
    assert_stops(
        "stops_drawing.mojo",
        "camera-zoom",
        "Camera: zoom must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_drawing.mojo",
        "camera-set-zoom",
        "Camera.set_zoom: zoom must be more than 0, got -2.0",
    )
    assert_stops(
        "stops_drawing.mojo",
        "camera-set-zoom-about",
        "Camera.set_zoom: zoom must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_drawing.mojo",
        "camera-follow-half-life",
        "Camera.follow: half_life must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_drawing.mojo",
        "camera-follow-delta",
        "Camera.follow: delta must be 0 or more, got -0.1",
    )
    assert_stops(
        "stops_drawing.mojo",
        "camera-keep-inside-turned",
        "Camera.keep_inside: world must not be turned, got rotation=1.0",
    )
    assert_stops(
        "stops_drawing.mojo",
        "camera-shake-strength",
        "Camera.shake: strength must be 0 or more, got -1.0",
    )
    assert_stops(
        "stops_drawing.mojo",
        "camera-shake-seconds",
        "Camera.shake: seconds must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_drawing.mojo",
        "canvas-parallax",
        "Canvas.parallax: factor must be 0 or more, got -1.0",
    )


def test_a_nan_that_would_be_kept_stops() raises:
    assert_stops(
        "stops_drawing.mojo",
        "canvas-nan",
        "Canvas: width and height must be more than 0, got width=nan",
    )
    assert_stops(
        "stops_drawing.mojo",
        "canvas-nan-scale",
        "Canvas: pixel_scale must be more than 0, got nan",
    )
    assert_stops(
        "stops_drawing.mojo",
        "record-nan-seconds",
        "Canvas.start_recording: seconds must be more than 0, got nan",
    )
    assert_stops(
        "stops_drawing.mojo",
        "camera-nan-zoom",
        "Camera.set_zoom: zoom must be more than 0, got nan",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
