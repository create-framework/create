"""Image size checks that stop at the program's call."""

from std.testing import TestSuite

from _stops import assert_stops


def test_buffer_sizes() raises:
    assert_stops(
        "stops_image.mojo",
        "buffer-size",
        (
            "PixelBuffer: width and height must be 0 or more, got width=-1,"
            " height=2"
        ),
    )
    assert_stops(
        "stops_image.mojo",
        "buffer-overflow",
        String(
            "PixelBuffer: the RGBA byte count must fit in an Int, got width=",
            Int.max,
            ", height=2",
        ),
    )


def test_image_sizes() raises:
    assert_stops(
        "stops_image.mojo",
        "solid-size",
        (
            "Image.solid: width and height must be 0 or more, got width=2,"
            " height=-1"
        ),
    )
    assert_stops(
        "stops_image.mojo",
        "resize",
        (
            "Image.resize: width and height must be 0 or more, got width=2,"
            " height=-1"
        ),
    )
    assert_stops(
        "stops_image.mojo",
        "resize-width",
        (
            "Image.resize: width and height must be 0 or more, got width=-2,"
            " height=0"
        ),
    )
    assert_stops(
        "stops_image.mojo",
        "resize-overflow",
        String(
            "Image.resize: the RGBA byte count must fit in an Int, got width=",
            Int.max,
            ", height=1000000000000000000",
        ),
    )
    assert_stops(
        "stops_image.mojo",
        "crop-size",
        (
            "Image.crop: width and height must be 0 or more, got width=2,"
            " height=-1"
        ),
    )
    assert_stops(
        "stops_image.mojo",
        "rgba-size",
        (
            "Image.from_rgba: width and height must be 0 or more, got width=-1,"
            " height=-1"
        ),
    )
    assert_stops(
        "stops_image.mojo",
        "rgba-data",
        "Image.from_rgba: data must hold at least 8 bytes, got 7",
    )


def test_posterize_levels() raises:
    assert_stops(
        "stops_image.mojo",
        "posterize-one-level",
        "Image.posterize: levels must be from 2 to 256, got 1",
    )
    assert_stops(
        "stops_image.mojo",
        "posterize-too-many-levels",
        "Image.posterize: levels must be from 2 to 256, got 257",
    )


def test_save_extension() raises:
    assert_stops(
        "stops_image.mojo",
        "save-extension",
        'Image.save: path must end in ".png", got "image.jpg"',
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
