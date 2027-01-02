from std.testing import TestSuite, assert_equal, assert_true

from create.color.blend_mode import BlendMode
from create.color.color import Color, _encode, _linear, _luminance
from create.drawing.canvas import Canvas
from create.image.image_scaling import ImageScaling
from create.image._filters import _byte, _pick, _sobel, gray_values
from create.image.image import Image
from create.math.point import Point
from create.math.random import Random
from create.image.pixel_buffer import PixelBuffer


def _dot(size: Int, color: Color, background: Color) -> Image:
    """A `size` x `size` image of `background` with one pixel of `color` at
    its centre."""
    var buffer = PixelBuffer(size, size)
    for y in range(size):
        for x in range(size):
            buffer.set_pixel(x, y, background)
    buffer.set_pixel(size // 2, size // 2, color)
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
    for radius in [1.0e6, Float64.max, Float64(1.0) / 0.0]:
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


def _swatches() -> Image:
    """A row of colours: black, white, a mid gray, the primaries, a muddy
    orange half transparent, and a clear pixel."""
    var colors = [
        Color.BLACK,
        Color.WHITE,
        Color.GRAY,
        Color.RED,
        Color.GREEN,
        Color.BLUE,
        Color(180, 120, 40, 128),
        Color(30, 200, 90, 0),
    ]
    var buffer = PixelBuffer(len(colors), 1)
    for i in range(len(colors)):
        buffer.set_pixel(i, 0, colors[i])
    return Image(buffer^)


def test_gray_keeps_luminance_and_alpha() raises -> None:
    var image = _swatches()
    var gray = image.gray()
    for x in range(image.width()):
        var before = image.pixel(x, 0)
        var after = gray.pixel(x, 0)
        assert_equal(after.red, after.green)
        assert_equal(after.green, after.blue)
        assert_equal(after.alpha, before.alpha)
        assert_true(abs(after.luminance() - before.luminance()) < 0.005)


def test_gray_leaves_grays_as_they_are() raises -> None:
    var image = _swatches()
    var gray = image.gray()
    for x in range(3):
        assert_equal(gray.pixel(x, 0), image.pixel(x, 0))


def test_invert_twice_gives_the_original() raises -> None:
    var image = _swatches()
    var inverted = image.invert()
    assert_equal(inverted.pixel(0, 0), Color.WHITE)
    assert_equal(inverted.pixel(3, 0), Color.CYAN)
    assert_equal(inverted.pixel(6, 0), Color(75, 135, 215, 128))
    _assert_same_pixels(inverted.invert(), image)


def test_threshold_splits_at_the_level() raises -> None:
    var image = _swatches()
    var gray = image.gray()
    for level in [0.1, 0.5, 0.9]:
        var cut = image.threshold(level)
        for x in range(image.width()):
            var c = cut.pixel(x, 0)
            assert_equal(c.alpha, image.pixel(x, 0).alpha)
            assert_true(c.red == 0 or c.red == 255)
            assert_equal(c.red, c.green)
            assert_equal(c.green, c.blue)
            # Away from the level, where `gray`'s rounding can't tip it,
            # the cut agrees with the gray.
            var value = Float64(gray.pixel(x, 0).red) / 255.0
            if abs(value - level) > 0.005:
                assert_equal(c.red == 255, value > level)
    # A mid gray is just above the default level, one shade darker below.
    assert_equal(
        Image.solid(1, 1, Color(0x80)).threshold().pixel(0, 0).red, 255
    )
    assert_equal(Image.solid(1, 1, Color(0x7F)).threshold().pixel(0, 0).red, 0)


def test_threshold_clamps_its_level() raises -> None:
    var image = _swatches()
    for x in range(image.width()):
        var white = x == 1
        assert_equal(image.threshold(2).pixel(x, 0).red == 255, white)
        assert_equal(image.threshold(-1).pixel(x, 0).red, 255)


def test_posterize_rounds_each_channel() raises -> None:
    var image = _swatches()
    var two = image.posterize(2)
    assert_equal(two.pixel(2, 0), Color.WHITE)
    assert_equal(two.pixel(6, 0), Color(255, 0, 0, 128))
    for x in range(image.width()):
        var c = two.pixel(x, 0)
        for channel in [c.red, c.green, c.blue]:
            assert_true(channel == 0 or channel == 255)
    var three = Image.solid(1, 1, Color(60, 70, 200)).posterize(3)
    assert_equal(three.pixel(0, 0), Color(0, 128, 255))
    _assert_same_pixels(image.posterize(256), image)


def _plus(size: Int) -> Image:
    """A `size` x `size` black image with a white plus of five pixels at its
    centre."""
    var buffer = PixelBuffer(size, size)
    var c = size // 2
    for y in range(size):
        for x in range(size):
            var on = (x == c and abs(y - c) <= 1) or (
                y == c and abs(x - c) <= 1
            )
            buffer.set_pixel(x, y, Color.WHITE if on else Color.BLACK)
    return Image(buffer^)


def test_dilate_grows_a_dot_into_a_plus() raises -> None:
    _assert_same_pixels(_dot(7, Color.WHITE, Color.BLACK).dilate(), _plus(7))


def test_erode_shrinks_a_plus_back_to_a_dot() raises -> None:
    _assert_same_pixels(_plus(7).erode(), _dot(7, Color.WHITE, Color.BLACK))


def test_erode_and_dilate_copy_whole_pixels() raises -> None:
    var image = _swatches()
    for picked in [image.erode(), image.dilate()]:
        for x in range(image.width()):
            var c = picked.pixel(x, 0)
            var found = False
            for other in range(image.width()):
                if c == image.pixel(other, 0):
                    found = True
            assert_true(found)


def test_a_radius_erodes_and_dilates_as_repeating_does() raises -> None:
    # Wide enough for the rows taken four pixels at a time.
    var image = _patterned(13, 6, 3, alpha=True)
    var eroded = image
    var dilated = image
    for radius in range(1, 5):
        eroded = eroded.erode()
        dilated = dilated.dilate()
        _assert_same_pixels(image.erode(radius), eroded)
        _assert_same_pixels(image.dilate(radius), dilated)


def test_a_radius_of_zero_or_less_changes_nothing() raises -> None:
    var image = _patterned(6, 3, 4, alpha=True)
    for radius in [0, -1, Int.min]:
        _assert_same_pixels(image.erode(radius), image)
        _assert_same_pixels(image.dilate(radius), image)


def test_a_radius_past_the_image_gives_one_colour() raises -> None:
    # The dot in a corner reaches the corner across from it.
    var buffer = PixelBuffer(6, 4)
    for y in range(4):
        for x in range(6):
            buffer.set_pixel(x, y, Color.BLACK)
    buffer.set_pixel(0, 0, Color.WHITE)
    var image = Image(buffer^)
    _assert_same_pixels(image.dilate(Int.max), _filled(6, 4, Color.WHITE))
    _assert_same_pixels(image.erode(Int.max), _filled(6, 4, Color.BLACK))
    assert_equal(image.dilate(7).pixel(5, 3), Color.BLACK)
    assert_equal(Image(PixelBuffer(0, 4)).dilate(3).height(), 4)


def _square(color: Color, background: Color) -> Image:
    """A 7 x 7 image of `background` with a 3 x 3 square of `color` at its
    centre."""
    var buffer = PixelBuffer(7, 7)
    for y in range(7):
        for x in range(7):
            var on = abs(x - 3) <= 1 and abs(y - 3) <= 1
            buffer.set_pixel(x, y, color if on else background)
    return Image(buffer^)


def test_a_sprite_on_clear_black_erodes_and_dilates_by_its_shape() raises -> (
    None
):
    var clear = Color(0, 0, 0, 0)
    var square = _square(Color.WHITE, clear)
    _assert_same_pixels(square.erode(), _dot(7, Color.WHITE, clear))
    var grown = square.dilate()
    for y in range(7):
        for x in range(7):
            var dx = abs(x - 3)
            var dy = abs(y - 3)
            var on = (dx <= 1 and dy <= 2) or (dx <= 2 and dy <= 1)
            assert_equal(grown.pixel(x, y), Color.WHITE if on else clear)


def test_a_clear_pixels_colour_doesnt_change_the_edges() raises -> None:
    var on_black = _square(Color.BLACK, Color(0, 0, 0, 0)).edges()
    var on_white = _square(Color.BLACK, Color(255, 255, 255, 0)).edges()
    _assert_same_pixels(on_black, on_white)
    # The square's own border is an edge, its opacity stepping to clear.
    assert_equal(on_black.pixel(2, 3), Color.WHITE)
    assert_equal(on_black.pixel(3, 3), Color.BLACK)


def test_a_solid_image_has_no_edges_and_doesnt_erode_or_dilate() raises -> None:
    var image = Image.solid(5, 4, Color(90, 160, 30, 200))
    _assert_same_pixels(image.erode(), image)
    _assert_same_pixels(image.dilate(), image)
    _assert_same_pixels(image.edges(), Image.solid(5, 4, Color(0, 0, 0, 200)))


def test_edges_are_white_along_a_step() raises -> None:
    var buffer = PixelBuffer(6, 3)
    for y in range(3):
        for x in range(6):
            buffer.set_pixel(x, y, Color.WHITE if x >= 3 else Color.BLACK)
    var edges = Image(buffer^).edges()
    for y in range(3):
        for x in range(6):
            var expected = Color.WHITE if x == 2 or x == 3 else Color.BLACK
            assert_equal(edges.pixel(x, y), expected)


def test_edges_keep_alpha() raises -> None:
    var image = _dot(3, Color(255, 255, 255, 40), Color(0, 0, 0, 90))
    var edges = image.edges()
    for y in range(3):
        for x in range(3):
            assert_equal(edges.pixel(x, y).alpha, image.pixel(x, y).alpha)


def _filled(width: Int, height: Int, color: Color) -> Image:
    """A `width` x `height` image of `color`, built pixel by pixel."""
    var buffer = PixelBuffer(width, height)
    for y in range(height):
        for x in range(width):
            buffer.set_pixel(x, y, color)
    return Image(buffer^)


def _rainbow() -> Image:
    """A 4x4 image of different colours and alphas."""
    var buffer = PixelBuffer(4, 4)
    for y in range(4):
        for x in range(4):
            buffer.set_pixel(
                x,
                y,
                Color(UInt8(x * 60), UInt8(y * 60), 200, UInt8(255 - x * 20)),
            )
    return Image(buffer^)


def test_a_white_opaque_mask_keeps_every_pixel() raises -> None:
    var image = _rainbow()
    _assert_same_pixels(image.mask(_filled(4, 4, Color.WHITE)), image)


def test_a_black_or_transparent_mask_removes_every_pixel() raises -> None:
    var image = _rainbow()
    for mask_color in [Color.BLACK, Color(255, 255, 255, 0)]:
        var masked = image.mask(_filled(4, 4, mask_color))
        for y in range(4):
            for x in range(4):
                assert_equal(masked.pixel(x, y).alpha, 0)


def test_a_mask_scales_alpha_and_keeps_the_colour() raises -> None:
    var image = _rainbow()
    # Mid gray, and white at half alpha, each keep half.
    for mask_color in [Color(128, 128, 128), Color(255, 255, 255, 128)]:
        var masked = image.mask(_filled(4, 4, mask_color))
        for y in range(4):
            for x in range(4):
                var before = image.pixel(x, y)
                var after = masked.pixel(x, y)
                assert_equal(after.red, before.red)
                assert_equal(after.green, before.green)
                assert_equal(after.blue, before.blue)
                var half = Int(before.alpha) * 128 // 255
                assert_true(
                    abs(Int(after.alpha) - half) <= 1,
                    String(after.alpha, " for ", before.alpha),
                )


def test_a_mask_of_another_size_is_stretched() raises -> None:
    # A 1x2 mask, white over black, keeps the top half of a 4x4 image.
    var buffer = PixelBuffer(1, 2)
    buffer.set_pixel(0, 0, Color.WHITE)
    buffer.set_pixel(0, 1, Color.BLACK)
    var masked = _rainbow().mask(Image(buffer^), scaling=ImageScaling.SHARP)
    for y in range(4):
        for x in range(4):
            var kept = masked.pixel(x, y).alpha
            if y < 2:
                assert_equal(kept, _rainbow().pixel(x, y).alpha)
            else:
                assert_equal(kept, 0)


def test_a_larger_mask_is_averaged_to_fit() raises -> None:
    # A mask of stripes finer than the image's pixels keeps half of each.
    var buffer = PixelBuffer(8, 8)
    for y in range(8):
        for x in range(8):
            buffer.set_pixel(x, y, Color.WHITE if x % 2 == 0 else Color.BLACK)
    var masked = _filled(4, 4, Color.RED).mask(Image(buffer^))
    for y in range(4):
        for x in range(4):
            assert_equal(masked.pixel(x, y), Color.RED.with(alpha=128))


def test_a_mask_is_a_new_image() raises -> None:
    var image = _rainbow()
    assert_true(image.mask(_filled(4, 4, Color.WHITE))._id != image._id)


def _patterned(width: Int, height: Int, seed: Int, alpha: Bool) -> Image:
    """A `width` x `height` image of varied colours; with `alpha`, its
    alphas vary too, 0 and 255 among them."""
    var buffer = PixelBuffer(width, height)
    for y in range(height):
        for x in range(width):
            var n = (x * 7 + y * 13 + seed * 31) % 256
            var a = 255
            if alpha:
                a = [0, 64, 128, 200, 255][(x + 2 * y + seed) % 5]
            buffer.set_pixel(
                x,
                y,
                Color(
                    UInt8(n),
                    UInt8((n * 3 + 50) % 256),
                    UInt8((255 - n) % 256),
                    UInt8(a),
                ),
            )
    return Image(buffer^)


def _drawn(
    base: Image,
    other: Image,
    mode: BlendMode,
    opacity: Float64,
    position: Point = Point(0, 0),
) raises -> Image:
    """`other` drawn over `base` on an offscreen canvas of `base`'s size,
    centred on `position`, with `mode` and `opacity`."""
    var canvas = Canvas(base.width(), base.height())
    canvas.image(base, (0, 0))
    with canvas.style(blend_mode=mode, opacity=opacity):
        canvas.image(other, position)
    return canvas.snapshot()


comptime MODES = [
    BlendMode.NORMAL,
    BlendMode.ADD,
    BlendMode.MULTIPLY,
    BlendMode.SUBTRACT,
    BlendMode.SCREEN,
]


def test_blend_gives_the_pixels_drawing_gives() raises -> None:
    var base = _patterned(6, 5, 1, alpha=False)
    var other = _patterned(6, 5, 2, alpha=True)
    for mode in materialize[MODES]():
        _assert_same_pixels(
            base.blend(other, mode), _drawn(base, other, mode, 1.0)
        )


def test_blend_fades_by_opacity_as_drawing_does() raises -> None:
    var base = _patterned(6, 5, 3, alpha=False)
    var other = _patterned(6, 5, 4, alpha=True)
    for mode in materialize[MODES]():
        for opacity in [0.5, 0.25]:
            _assert_same_pixels(
                base.blend(other, mode, opacity=opacity),
                _drawn(base, other, mode, opacity),
            )


def test_blend_at_opacity_zero_keeps_this_image() raises -> None:
    var base = _patterned(4, 4, 5, alpha=False)
    var other = _patterned(4, 4, 6, alpha=False)
    _assert_same_pixels(base.blend(other, BlendMode.SCREEN, opacity=0.0), base)
    var zero: Float64 = 0
    _assert_same_pixels(
        base.blend(other, BlendMode.SCREEN, opacity=zero / zero), base
    )


def test_blend_centres_the_other_image_as_drawing_does() raises -> None:
    # Smaller and larger, with even and odd differences in size.
    var sizes = [(5, 5, 2, 2), (4, 4, 1, 3), (6, 3, 3, 1), (4, 3, 7, 6)]
    for size in sizes:
        var base = _patterned(size[0], size[1], 7, alpha=False)
        var other = _patterned(size[2], size[3], 8, alpha=False)
        var blended = base.blend(other)
        _assert_same_pixels(blended, _drawn(base, other, BlendMode.NORMAL, 1.0))
        assert_equal(blended.width(), size[0])
        assert_equal(blended.height(), size[1])


def test_blend_places_the_other_image_as_drawing_does() raises -> None:
    var base = _patterned(9, 8, 7, alpha=False)
    var other = _patterned(4, 3, 8, alpha=True)
    for at in [
        Point(2, 1),
        Point(-2, -3),
        Point(0.5, 0.5),
        Point(-1.25, 2.75),
        Point(5, -4),
        Point(-6.5, 0),
        Point(40, 0),
    ]:
        for mode in [BlendMode.NORMAL, BlendMode.MULTIPLY]:
            _assert_same_pixels(
                base.blend(other, mode, position=at),
                _drawn(base, other, mode, 1.0, at),
            )


def test_blend_measures_its_position_up_from_the_centre() raises -> None:
    var base = _filled(5, 5, Color.BLACK)
    var blended = base.blend(_filled(1, 1, Color.RED), position=(2, 1))
    assert_equal(blended.pixel(4, 1), Color.RED)
    assert_equal(blended.pixel(2, 2), Color.BLACK)


def test_blend_at_no_place_keeps_this_image() raises -> None:
    var base = _patterned(5, 4, 9, alpha=False)
    var other = _filled(3, 3, Color.RED)
    var nan = Float64(0.0) / 0.0
    for at in [Point(nan, 0), Point(0, nan), Point(1e300, 0), Point(0, -1e300)]:
        _assert_same_pixels(base.blend(other, position=at), base)


def test_blend_outside_the_other_image_keeps_this_one() raises -> None:
    var base = _patterned(5, 5, 9, alpha=False)
    var blended = base.blend(_filled(1, 1, Color.RED))
    for y in range(5):
        for x in range(5):
            if x == 2 and y == 2:
                assert_equal(blended.pixel(x, y), Color.RED)
            else:
                assert_equal(blended.pixel(x, y), base.pixel(x, y))


def test_blend_fills_a_transparent_background_until_masked() raises -> None:
    var sprite = _patterned(6, 5, 1, alpha=True)
    var paper = _patterned(6, 5, 2, alpha=False)
    var blended = sprite.blend(paper, BlendMode.MULTIPLY)
    var masked = blended.mask(sprite.threshold(0))
    for y in range(5):
        for x in range(6):
            var alpha = sprite.pixel(x, y).alpha
            assert_equal(blended.pixel(x, y).alpha, 255)
            if alpha == 0:
                assert_equal(blended.pixel(x, y), paper.pixel(x, y))
            assert_equal(masked.pixel(x, y).alpha, alpha)


def test_blend_is_a_new_image() raises -> None:
    var base = _patterned(2, 2, 1, alpha=False)
    assert_true(base.blend(base)._id != base._id)


def test_gray_values_four_at_a_time_match_one_at_a_time() raises -> None:
    # Every colour, each at an alpha that changes from pixel to pixel,
    # against the one-pixel formula.
    var linear = List[Float64]()
    for v in range(256):
        linear.append(_linear(UInt8(v)))
    for red in range(256):
        var bytes = List[UInt8](capacity=256 * 256 * 4)
        for green in range(256):
            for blue in range(256):
                bytes.append(UInt8(red))
                bytes.append(UInt8(green))
                bytes.append(UInt8(blue))
                bytes.append(UInt8((red + green * 7 + blue * 13) % 256))
        var grays = gray_values[by_alpha=True](bytes.unsafe_ptr(), 256, 256)
        for i in range(256 * 256):
            var want = Float32(
                _encode(
                    _luminance(linear[red], linear[i // 256], linear[i % 256])
                )
            ) * (Float32(bytes[i * 4 + 3]) / 255.0)
            assert_equal(grays[i], want, String("colour ", red, " ", i))


def _noise(width: Int, height: Int) -> Image:
    """`width` x `height` random pixels, alpha included, with runs of
    repeated ones so that neighbours tie."""
    var rng = Random(1234)
    var buffer = PixelBuffer(width, height)
    for y in range(height):
        for x in range(width):
            var c = Color(
                UInt8(rng.int(0, 255)),
                UInt8(rng.int(0, 255)),
                UInt8(rng.int(0, 255)),
                UInt8(rng.int(0, 255)),
            )
            if x > 0 and rng.int(0, 3) == 0:
                c = buffer.pixel(x - 1, y)
            buffer.set_pixel(x, y, c)
    return Image(buffer^)


def _picked(image: Image, lightest: Bool) -> Image:
    """`erode` (or `dilate`), one pixel at a time by `_pick`."""
    var w = image.width()
    var h = image.height()
    var src = image._pixels[].unsafe_ptr()
    var grays = gray_values[by_alpha=True](src, w, h)
    var g = grays.unsafe_ptr()
    var out = PixelBuffer(w, h)
    for y in range(h):
        var up = max(y - 1, 0) * w
        var row = y * w
        var down = min(y + 1, h - 1) * w
        for x in range(w):
            var left = max(x - 1, 0)
            var right = min(x + 1, w - 1)
            var best = row + x
            for at in [row + left, row + right, up + x, down + x]:
                if lightest:
                    best = _pick[True](g, best, at)
                else:
                    best = _pick[False](g, best, at)
            out.set_pixel(x, y, image.pixel(best % w, best // w))
    return Image(out^)


def _edged(image: Image) -> Image:
    """`edges`, one pixel at a time by `_sobel`."""
    var w = image.width()
    var h = image.height()
    var src = image._pixels[].unsafe_ptr()
    var grays = gray_values[by_alpha=True](src, w, h)
    var alphas = List[Float32]()
    for i in range(w * h):
        alphas.append(Float32(src[unsafe_offset=i * 4 + 3]) / 255.0)
    var out = PixelBuffer(w, h)
    for y in range(h):
        var up = max(y - 1, 0) * w
        var row = y * w
        var down = min(y + 1, h - 1) * w
        for x in range(w):
            var left = max(x - 1, 0)
            var right = min(x + 1, w - 1)
            var level = _byte(
                max(
                    _sobel(grays.unsafe_ptr(), up, row, down, left, x, right),
                    _sobel(alphas.unsafe_ptr(), up, row, down, left, x, right),
                )
            )
            out.set_pixel(
                x, y, Color(level, level, level, image.pixel(x, y).alpha)
            )
    return Image(out^)


def test_the_neighbour_filters_four_at_a_time_match_one_at_a_time() raises -> (
    None
):
    # Widths that leave every number of columns after the groups of four,
    # and images too narrow for any group.
    for width in [1, 2, 3, 5, 6, 7, 8, 9, 13, 37]:
        var image = _noise(width, 11)
        _assert_same_pixels(image.erode(), _picked(image, False))
        _assert_same_pixels(image.dilate(), _picked(image, True))
        _assert_same_pixels(image.edges(), _edged(image))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
