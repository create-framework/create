# Where an image fill lies over a shape, and how it is sampled: the sums both
# replays share (`_image_fill.mojo`), checked without rendering.
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from create.color.color import Color
from create.drawing._image_fill import _ImageFill
from create.image.image import Image
from create.image.image_scaling import ImageScaling
from create.image.pixel_buffer import PixelBuffer
from create.math.point import Point
from create.math.transform import Transform
from create.math.vector import Vector


comptime CENTER = Point(0.0, 0.0)


def _checker() -> Image:
    """2x2: red, green on the top row; blue, white on the bottom one."""
    var bytes: List[UInt8] = [
        255, 0, 0, 255,
        0, 255, 0, 255,
        0, 0, 255, 255,
        255, 255, 255, 255,
    ]  # fmt: skip
    return Image.from_rgba(2, 2, bytes)


def _tiled(image: Image, width: Float64, height: Float64) -> _ImageFill:
    return _ImageFill(
        image, 0, width, height, False, Color.WHITE, ImageScaling.SMOOTH
    )


def _covering(image: Image) -> _ImageFill:
    return _ImageFill(
        image, 0, 0.0, 0.0, True, Color.WHITE, ImageScaling.SMOOTH
    )


def test_a_tile_starts_at_the_local_origin() raises -> None:
    var f = _tiled(_checker(), 20.0, 20.0)
    var at = f._texel_at(Point(0.0, 0.0), CENTER, Vector(50.0, 50.0))
    assert_almost_equal(at[0], 0.0)
    assert_almost_equal(at[1], 0.0)


def test_a_tile_ignores_the_bounding_box() raises -> None:
    var f = _tiled(_checker(), 20.0, 20.0)
    var a = f._texel_at(Point(5.0, -5.0), CENTER, Vector(50.0, 50.0))
    var b = f._texel_at(Point(5.0, -5.0), Point(30.0, 7.0), Vector(3.0, 9.0))
    assert_almost_equal(a[0], b[0])
    assert_almost_equal(a[1], b[1])


def test_a_tile_is_upright() raises -> None:
    # Up in local units is towards the image's top row, row 0.
    var f = _tiled(_checker(), 20.0, 20.0)
    var below = f._texel_at(Point(0.0, -15.0), CENTER, Vector(1.0, 1.0))
    var above = f._texel_at(Point(0.0, -5.0), CENTER, Vector(1.0, 1.0))
    assert_true(above[1] < below[1])
    assert_almost_equal(below[1], 1.5)


def test_a_tile_scales_the_image_to_its_size() raises -> None:
    var f = _tiled(_checker(), 40.0, 10.0)
    var at = f._texel_at(Point(10.0, -5.0), CENTER, Vector(1.0, 1.0))
    assert_almost_equal(at[0], 0.5)
    assert_almost_equal(at[1], 1.0)


def test_a_tile_repeats() raises -> None:
    var f = _tiled(_checker(), 20.0, 20.0)
    var here = f._texel_at(Point(5.0, -5.0), CENTER, Vector(1.0, 1.0))
    var next = f._texel_at(Point(25.0, -45.0), CENTER, Vector(1.0, 1.0))
    var a = f._sample(here[0], here[1])
    var b = f._sample(next[0], next[1])
    assert_equal(a, b)
    assert_equal(a, Color.RED)


def test_a_cover_fills_a_wide_box_and_crops_its_height() raises -> None:
    # A square image on a box twice as wide as tall: the image is as wide as
    # the box, so its top and bottom quarters overhang.
    var f = _covering(_checker())
    var half = Vector(20.0, 10.0)
    var left = f._texel_at(Point(-20.0, 0.0), CENTER, half)
    var right = f._texel_at(Point(20.0, 0.0), CENTER, half)
    var top = f._texel_at(Point(0.0, 10.0), CENTER, half)
    assert_almost_equal(left[0], 0.0)
    assert_almost_equal(right[0], 2.0)
    assert_almost_equal(top[1], 0.5)


def test_a_cover_fills_a_tall_box_and_crops_its_width() raises -> None:
    var f = _covering(_checker())
    var half = Vector(10.0, 20.0)
    var top = f._texel_at(Point(0.0, 20.0), CENTER, half)
    var bottom = f._texel_at(Point(0.0, -20.0), CENTER, half)
    var left = f._texel_at(Point(-10.0, 0.0), CENTER, half)
    assert_almost_equal(top[1], 0.0)
    assert_almost_equal(bottom[1], 2.0)
    assert_almost_equal(left[0], 0.5)


def test_a_cover_is_centred_on_the_box() raises -> None:
    var f = _covering(_checker())
    var at = f._texel_at(Point(30.0, -4.0), Point(30.0, -4.0), Vector(5.0, 5.0))
    assert_almost_equal(at[0], 1.0)
    assert_almost_equal(at[1], 1.0)


def test_a_cover_of_an_empty_box_reads_the_centre() raises -> None:
    var f = _covering(_checker())
    var at = f._texel_at(Point(3.0, 3.0), CENTER, Vector(0.0, 0.0))
    assert_almost_equal(at[0], 1.0)
    assert_almost_equal(at[1], 1.0)


def test_the_device_mapping_follows_the_transform() raises -> None:
    var f = _tiled(_checker(), 20.0, 20.0)
    var m = Transform(translation=Vector(100.0, 50.0), rotation=0.5)
    var device = m.apply(Point(7.0, -3.0))
    var mapping = f._device_mapping(m.inverse(), CENTER, Vector(1.0, 1.0))
    var got = mapping.at(device.x, device.y)
    var want = f._texel_at(Point(7.0, -3.0), CENTER, Vector(1.0, 1.0))
    assert_almost_equal(got[0], want[0])
    assert_almost_equal(got[1], want[1])


def test_a_texel_centre_reads_that_texel() raises -> None:
    var f = _tiled(_checker(), 2.0, 2.0)
    assert_equal(f._sample(0.5, 0.5), Color.RED)
    assert_equal(f._sample(1.5, 0.5), Color.GREEN)
    assert_equal(f._sample(0.5, 1.5), Color.BLUE)
    assert_equal(f._sample(1.5, 1.5), Color.WHITE)


def test_between_two_texels_reads_their_mean() raises -> None:
    var f = _tiled(_checker(), 2.0, 2.0)
    assert_equal(f._sample(1.0, 0.5), Color(128, 128, 0))


def test_the_mean_is_premultiplied() raises -> None:
    # Halfway from opaque red to transparent black is half-transparent red,
    # not dark red.
    var bytes: List[UInt8] = [255, 0, 0, 255, 0, 0, 0, 0]
    var f = _tiled(Image.from_rgba(2, 1, bytes), 2.0, 1.0)
    var c = f._sample(1.0, 0.5)
    assert_equal(c.red, 255)
    assert_equal(c.alpha, 128)


def _snaps_at(scale_x: Float64, scale_y: Float64) -> Tuple[Bool, Bool]:
    """Which axes of a sharp fill of 2 x 2 tiles read whole texels, drawn
    `scale_x` by `scale_y` times its size."""
    var f = _tiled(_checker(), 2.0, 2.0)
    f.scaling = ImageScaling.SHARP
    var m = Transform(scale_x=scale_x, scale_y=scale_y)
    return f._snaps(f._device_mapping(m.inverse(), CENTER, Vector(1.0, 1.0)))


def test_a_sharp_fill_reads_whole_texels_where_enlarged() raises -> None:
    var both = _snaps_at(4.0, 4.0)
    assert_true(both[0] and both[1])
    var across = _snaps_at(4.0, 0.5)
    assert_true(across[0])
    assert_false(across[1])
    var f = _tiled(_checker(), 2.0, 2.0)
    assert_equal(f._sample(0.95, 0.5, both), Color.RED)
    assert_equal(f._sample(1.05, 0.5, both), Color.GREEN)
    # Between two texels, the later one, and wrapped past the last.
    assert_equal(f._sample(1.0, 0.5, both), Color.GREEN)
    assert_equal(f._sample(2.0, 0.5, both), Color.RED)


def test_a_tile_wraps_across_its_edge() raises -> None:
    # Between the last column and the first.
    var f = _tiled(_checker(), 2.0, 2.0)
    assert_equal(f._sample(2.0, 0.5), Color(128, 128, 0))
    assert_equal(f._sample(0.0, 0.5), Color(128, 128, 0))


def test_a_cover_clamps_at_its_edge() raises -> None:
    var f = _covering(_checker())
    assert_equal(f._sample(2.0, 0.5), Color.GREEN)
    assert_equal(f._sample(0.0, 0.5), Color.RED)


def test_the_tint_multiplies_the_sample() raises -> None:
    var f = _ImageFill(
        _checker(),
        0,
        2.0,
        2.0,
        False,
        Color(255, 255, 255, 128),
        ImageScaling.SMOOTH,
    )
    var c = f._sample(1.5, 1.5)
    assert_equal(c.red, 255)
    assert_equal(c.alpha, 128)
    f.tint = Color(255, 0, 0)
    assert_equal(f._sample(1.5, 1.5), Color.RED)


def test_a_transparent_tint_paints_nothing() raises -> None:
    var f = _tiled(_checker(), 2.0, 2.0)
    assert_true(f._visible())
    f.tint = Color.TRANSPARENT
    assert_false(f._visible())


def test_an_empty_image_paints_nothing() raises -> None:
    assert_false(_covering(Image(PixelBuffer(0, 0)))._visible())
    assert_false(_covering(Image(PixelBuffer(0, 5)))._visible())
    assert_false(_covering(Image(PixelBuffer(5, 0)))._visible())


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
