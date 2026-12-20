from std.testing import TestSuite, assert_equal, assert_true

from create.color.color import Color
from create.image.image import Image
from create.image.pixel_buffer import PixelBuffer


def _dot(size: Int, color: Color, background: Color) -> Image:
    """A `size` x `size` image of `background` with one pixel of `color` at
    its centre."""
    var buffer = PixelBuffer(size, size)
    for y in range(size):
        for x in range(size):
            buffer.set(x, y, background)
    buffer.set(size // 2, size // 2, color)
    return Image(buffer^)


def _assert_same_pixels(a: Image, b: Image) raises:
    assert_equal(a.width(), b.width())
    assert_equal(a.height(), b.height())
    for y in range(a.height()):
        for x in range(a.width()):
            assert_equal(a.pixel(x, y), b.pixel(x, y))


def test_a_blur_of_zero_or_less_copies_the_image() raises -> None:
    var image = _dot(5, Color.WHITE, Color.BLACK)
    for radius in [0.0, -3.0, Float64(0.0) / 0.0]:
        var blurred = image.blur(radius)
        _assert_same_pixels(blurred, image)
        assert_true(blurred._id != image._id)


def test_a_blur_keeps_the_size() raises -> None:
    var blurred = Image.solid(7, 3, Color.RED).blur(10)
    assert_equal(blurred.width(), 7)
    assert_equal(blurred.height(), 3)


def test_an_empty_image_blurs_to_an_empty_image() raises -> None:
    var blurred = Image.solid(0, 4, Color.RED).blur(4)
    assert_equal(blurred.width(), 0)
    assert_equal(blurred.height(), 4)


def test_a_solid_image_blurs_to_itself_edges_included() raises -> None:
    var color = Color(200, 100, 50, 180)
    var image = Image.solid(9, 6, color)
    _assert_same_pixels(image.blur(6), image)


def test_a_blur_spreads_a_dot_evenly_and_keeps_its_brightness() raises -> None:
    var blurred = _dot(21, Color.WHITE, Color.BLACK).blur(4)
    var total = 0
    for y in range(21):
        for x in range(21):
            var c = blurred.pixel(x, y)
            total += Int(c.red)
            assert_equal(c.alpha, 255)
            # Mirror images of each other across both axes.
            assert_equal(c, blurred.pixel(20 - x, y))
            assert_equal(c, blurred.pixel(x, 20 - y))
    assert_true(blurred.pixel(10, 10).red < 255)
    assert_true(blurred.pixel(10, 12).red > 0)
    assert_true(abs(total - 255) <= 21 * 21 // 2)


def test_a_transparent_pixel_doesnt_tint_its_neighbours() raises -> None:
    var blurred = _dot(9, Color.RED, Color(0, 0, 255, 0)).blur(4)
    for y in range(9):
        for x in range(9):
            var c = blurred.pixel(x, y)
            if c.alpha > 0:
                assert_equal(c.blue, 0)
                assert_equal(c.red, 255)
    assert_true(blurred.pixel(4, 4).alpha < 255)


def test_a_huge_blur_is_finite_and_keeps_a_solid_image() raises -> None:
    var color = Color(200, 100, 50, 180)
    var image = Image.solid(5, 3, color)
    for radius in [1.0e6, Float64.MAX, Float64(1.0) / 0.0]:
        _assert_same_pixels(image.blur(radius), image)


def test_a_blur_wider_than_the_cap_blurs_no_further() raises -> None:
    var image = _dot(6, Color.WHITE, Color.BLACK)
    # 1024 times the longer side is the widest radius blurs tell apart.
    _assert_same_pixels(image.blur(6 * 1024), image.blur(1.0e9))


def test_a_blur_leaves_the_image_unchanged() raises -> None:
    var image = _dot(5, Color.WHITE, Color.BLACK)
    _ = image.blur(3)
    assert_equal(image.pixel(2, 2), Color.WHITE)
    assert_equal(image.pixel(1, 2), Color.BLACK)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
