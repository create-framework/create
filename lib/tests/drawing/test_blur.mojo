from std.testing import TestSuite, assert_equal, assert_true

from create.image.image_scaling import ImageScaling
from create.drawing._blur import (
    SHADOW_MASK_LIMIT,
    ShadowPart,
    blur_alpha,
    blur_image_alpha,
    shadow_mask_key,
)
from create.drawing._image_mapping import UprightRect
from create.drawing._pixel_box import PixelBox
from create.drawing._shadow_cache import ShadowCache
from create.image._blur import box_widths


def _block(
    width: Int, height: Int, x0: Int, y0: Int, x1: Int, y1: Int
) -> List[UInt8]:
    """A `width` x `height` mask, opaque over `[x0, x1) x [y0, y1)`."""
    var a = List[UInt8](length=width * height, fill=0)
    for y in range(y0, y1):
        for x in range(x0, x1):
            a[y * width + x] = 255
    return a^


def _mass(a: List[UInt8]) -> Int:
    var total = 0
    for v in a:
        total += Int(v)
    return total


def test_zero_sigma_returns_the_mask_unchanged() raises -> None:
    var a = _block(6, 5, 1, 1, 4, 3)
    var m = blur_alpha(a, 6, 5, 0.0)
    assert_equal(m.pad, 0)
    assert_equal(m.width, 6)
    assert_equal(m.height, 5)
    for i in range(30):
        assert_equal(m.pixels[i], a[i])


def test_the_mask_grows_by_the_kernel_reach() raises -> None:
    var m = blur_alpha(_block(10, 8, 0, 0, 10, 8), 10, 8, 4.0)
    var w = box_widths(4.0)
    var reach = (w[0] - 1) // 2 + (w[1] - 1) // 2 + (w[2] - 1) // 2
    assert_equal(m.pad, reach)
    assert_equal(m.width, 10 + 2 * reach)
    assert_equal(m.height, 8 + 2 * reach)
    # Ink reaches all but the last pixel of the reach, whose share of the
    # kernel rounds away — so the pad cuts nothing off.
    var edge = 0
    for x in range(m.width):
        edge += Int(m.pixels[m.width + x])
    assert_true(edge > 0)


def test_the_kernel_preserves_mass() raises -> None:
    var a = _block(24, 24, 6, 6, 18, 18)
    var m = blur_alpha(a, 24, 24, 3.0)
    var before = _mass(a)
    var after = _mass(m.pixels)
    # Rounding each pixel once costs at most half a level per pixel.
    assert_true(abs(after - before) <= m.width * m.height // 2)
    assert_true(abs(after - before) * 100 <= before)


def test_a_blur_is_symmetric_and_peaks_in_the_middle() raises -> None:
    var m = blur_alpha(_block(9, 9, 3, 3, 6, 6), 9, 9, 2.0)
    var mid = m.height // 2
    var row = mid * m.width
    for x in range(m.width):
        assert_equal(m.pixels[row + x], m.pixels[row + m.width - 1 - x])
    var peak = m.pixels[row + m.width // 2]
    for x in range(m.width):
        assert_true(m.pixels[row + x] <= peak)
    # A 3x3 block spread by sigma 2 no longer reaches full alpha.
    assert_true(peak < 255)


def test_a_image_is_resampled_before_blurring() raises -> None:
    # 2x1 RGBA, left texel transparent, right opaque, drawn 8x4: the opaque
    # half covers device columns 4..7, so the unblurred mask splits there.
    var src = List[UInt8](length=8, fill=0)
    src[7] = 255
    var m = blur_image_alpha(
        src.unsafe_ptr(),
        2,
        1,
        ShadowPart(8, 4, PixelBox(0, 0, 8, 4)),
        0.0,
        ImageScaling.SHARP,
    )
    assert_equal(m.width, 8)
    assert_equal(m.height, 4)
    for y in range(4):
        for x in range(8):
            assert_equal(m.pixels[y * 8 + x], UInt8(255 if x >= 4 else 0))


def test_a_shadow_is_resampled_as_its_image_is_scaled() raises -> None:
    var src = List[UInt8](length=8, fill=0)
    src[7] = 255
    var part = ShadowPart(4, 1, PixelBox(0, 0, 4, 1))
    var m = blur_image_alpha(
        src.unsafe_ptr(), 2, 1, part, 0.0, ImageScaling.SMOOTH
    )
    for x, alpha in enumerate([0, 64, 191, 255]):
        assert_equal(Int(m.pixels[x]), alpha)
    assert_true(
        shadow_mask_key(3, 4, 1, 2, ImageScaling.SMOOTH)
        != shadow_mask_key(3, 4, 1, 2, ImageScaling.SHARP)
    )


def test_a_part_is_needed_only_where_its_blur_reaches() raises -> None:
    var surface = PixelBox(0, 0, 60, 40)
    # An ordinary image is kept whole, even partly off the surface.
    var small = ShadowPart.around(UprightRect(-10, 5, 20, 20), surface, 8)
    assert_true(small.box == PixelBox(0, 0, 20, 20))
    # So is one a few surfaces long, whichever end of it is on the surface.
    for x in [-240, 0]:
        var strip = ShadowPart.around(UprightRect(x, 0, 300, 40), surface, 8)
        assert_true(strip.box == PixelBox(0, 0, 300, 40))
    # A long, thin one is not: the blur would make its mask far larger.
    var line = ShadowPart.around(UprightRect(0, 0, 10000, 1), surface, 8)
    assert_true(line.box.width() < 200)
    # A huge one is kept near the surface, and serves it as it moves a little.
    var huge = ShadowPart.around(
        UprightRect(-5000, -5000, 10000, 10000), surface, 8
    )
    assert_true(huge.box.width() < 200 and huge.box.height() < 200)
    var near = UprightRect(-5010, -5005, 10000, 10000)
    assert_true(huge.serves(ShadowPart.needed(near, surface, 8)))
    var far = UprightRect(-5200, -5000, 10000, 10000)
    assert_true(not huge.serves(ShadowPart.needed(far, surface, 8)))
    # Another size is another silhouette.
    var wider = UprightRect(-5000, -5000, 10001, 10000)
    assert_true(not huge.serves(ShadowPart.needed(wider, surface, 8)))
    # Past the blur's reach, nothing is needed.
    var gone = UprightRect(200, 0, 50, 50)
    assert_true(ShadowPart.needed(gone, surface, 8).box.is_empty())


def _huge_part(x: Int) -> ShadowPart:
    """What a 10,000-pixel image with its left edge at `x` needs."""
    return ShadowPart.needed(
        UprightRect(x, 0, 10000, 10000), PixelBox(0, 0, 60, 40), 8
    )


def test_the_cache_keeps_the_parts_recent_frames_drew() raises -> None:
    var cache = ShadowCache[Int]()
    cache.begin_frame()
    assert_true(not cache.find(7, _huge_part(-1000)))
    assert_equal(len(cache.add(7, _huge_part(-1000), 1)), 0)
    # A second place in the same frame adds to the first.
    assert_true(not cache.find(7, _huge_part(-5000)))
    assert_equal(len(cache.add(7, _huge_part(-5000), 2)), 0)
    cache.begin_frame()
    assert_equal(cache.find(7, _huge_part(-1000)).value().mask, 1)
    assert_equal(cache.find(7, _huge_part(-5000)).value().mask, 2)
    # Only the first is drawn from here on, so a new part drops the second.
    for _ in range(2):
        cache.begin_frame()
        assert_equal(cache.find(7, _huge_part(-1000)).value().mask, 1)
    var dropped = cache.add(7, _huge_part(-8000), 3)
    assert_equal(len(dropped), 1)
    assert_equal(dropped[0], 2)
    assert_equal(cache.count, 2)


def test_a_full_cache_drops_every_shadow() raises -> None:
    var cache = ShadowCache[Int]()
    cache.begin_frame()
    for i in range(SHADOW_MASK_LIMIT):
        assert_equal(len(cache.add(i, _huge_part(0), i)), 0)
    assert_equal(len(cache.add(-1, _huge_part(0), -1)), SHADOW_MASK_LIMIT)
    assert_equal(cache.count, 1)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
