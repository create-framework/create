from std.os import makedirs, remove
from std.os.path import exists
from std.reflection import call_location
from std.testing import (
    TestSuite,
    assert_equal,
    assert_true,
    assert_false,
    assert_raises,
)
from _saves import partial_files, remove_saved
from create.color.color import Color
from create.math.point import Point
from create._native import (
    DIFFERENT_VERSION,
    Slot,
    address,
    entry,
    layout_of,
)
from create.drawing.canvas import Canvas
from create.image._png import encode_png, write_png
from create.image.image import Image, _LoadImage, _SaveImage
from create.image.image_scaling import ImageScaling
from create.image.pixel_buffer import PixelBuffer


def test_solid_dimensions() raises -> None:
    var s = Image.solid(4, 3, Color(255, 0, 0))
    assert_equal(s.width(), 4)
    assert_equal(s.height(), 3)
    assert_equal(len(s._pixels[]), 4 * 3 * 4)


def test_solid_pixels_correct() raises -> None:
    var s = Image.solid(2, 2, Color(255, 0, 0))
    var ptr = s._pixels[].unsafe_ptr()
    for i in range(4):
        var off = i * 4
        assert_equal(Int(ptr[unsafe_offset=off]), 255)  # R
        assert_equal(Int(ptr[unsafe_offset=off + 1]), 0)  # G
        assert_equal(Int(ptr[unsafe_offset=off + 2]), 0)  # B
        assert_equal(Int(ptr[unsafe_offset=off + 3]), 255)  # A


def test_solid_blue() raises -> None:
    var s = Image.solid(1, 1, Color(0, 0, 255))
    var ptr = s._pixels[].unsafe_ptr()
    assert_equal(Int(ptr[unsafe_offset=0]), 0)  # R
    assert_equal(Int(ptr[unsafe_offset=1]), 0)  # G
    assert_equal(Int(ptr[unsafe_offset=2]), 255)  # B
    assert_equal(Int(ptr[unsafe_offset=3]), 255)  # A


def test_from_rgba_roundtrip() raises -> None:
    var data: List[UInt8] = [10, 20, 30, 128, 40, 50, 60, 200]
    var s = Image.from_rgba(2, 1, data)
    assert_equal(s.width(), 2)
    assert_equal(s.height(), 1)
    assert_equal(Int(s._pixels[][0]), 10)
    assert_equal(Int(s._pixels[][1]), 20)
    assert_equal(Int(s._pixels[][2]), 30)
    assert_equal(Int(s._pixels[][3]), 128)
    assert_equal(Int(s._pixels[][4]), 40)
    assert_equal(Int(s._pixels[][7]), 200)


def test_load_bmp_dimensions() raises -> None:
    var s = Image.load("../fixtures/test_2x2.bmp")
    assert_equal(s.width(), 2)
    assert_equal(s.height(), 2)
    assert_equal(len(s._pixels[]), 2 * 2 * 4)


def test_load_bmp_pixels() raises -> None:
    # test_2x2.bmp: top-left=red, top-right=white, bottom-left=blue, bottom-right=white
    var s = Image.load("../fixtures/test_2x2.bmp")
    var ptr = s._pixels[].unsafe_ptr()
    assert_equal(Int(ptr[unsafe_offset=0]), 255)  # (0,0) R
    assert_equal(Int(ptr[unsafe_offset=1]), 0)  # (0,0) G
    assert_equal(Int(ptr[unsafe_offset=2]), 0)  # (0,0) B
    assert_equal(Int(ptr[unsafe_offset=3]), 255)  # (0,0) A
    assert_equal(Int(ptr[unsafe_offset=4]), 255)  # (1,0) R — white
    assert_equal(Int(ptr[unsafe_offset=5]), 255)
    assert_equal(Int(ptr[unsafe_offset=6]), 255)
    assert_equal(Int(ptr[unsafe_offset=8]), 0)  # (0,1) R — blue
    assert_equal(Int(ptr[unsafe_offset=9]), 0)
    assert_equal(Int(ptr[unsafe_offset=10]), 255)


def test_load_bmp_32bit_pixels_and_alpha() raises -> None:
    # test_2x2_32bit.bmp: same colour layout as test_2x2.bmp (TL=red,
    # TR=white, BL=blue, BR=white) but 32-bit BI_RGB with four distinct
    # values in the fourth byte. One is non-zero, so the byte is alpha.
    var s = Image.load("../fixtures/test_2x2_32bit.bmp")
    assert_equal(s.width(), 2)
    assert_equal(s.height(), 2)
    var ptr = s._pixels[].unsafe_ptr()
    assert_equal(Int(ptr[unsafe_offset=0]), 255)  # (0,0) R -- red
    assert_equal(Int(ptr[unsafe_offset=1]), 0)
    assert_equal(Int(ptr[unsafe_offset=2]), 0)
    assert_equal(Int(ptr[unsafe_offset=3]), 0)  # (0,0) A
    assert_equal(Int(ptr[unsafe_offset=4]), 255)  # (1,0) -- white
    assert_equal(Int(ptr[unsafe_offset=5]), 255)
    assert_equal(Int(ptr[unsafe_offset=6]), 255)
    assert_equal(Int(ptr[unsafe_offset=7]), 85)  # (1,0) A
    assert_equal(Int(ptr[unsafe_offset=8]), 0)  # (0,1) -- blue
    assert_equal(Int(ptr[unsafe_offset=9]), 0)
    assert_equal(Int(ptr[unsafe_offset=10]), 255)
    assert_equal(Int(ptr[unsafe_offset=11]), 170)  # (0,1) A
    assert_equal(Int(ptr[unsafe_offset=12]), 255)  # (1,1) -- white
    assert_equal(Int(ptr[unsafe_offset=13]), 255)
    assert_equal(Int(ptr[unsafe_offset=14]), 255)
    assert_equal(Int(ptr[unsafe_offset=15]), 255)  # (1,1) A


def test_load_topdown_bmp_matches_bottom_up() raises -> None:
    # test_2x2_topdown.bmp carries a negative height and top-down row order,
    # but the same final image as test_2x2.bmp. Identical output here is the
    # only proof the row flip fires for one file and not the other.
    var top_down = Image.load("../fixtures/test_2x2_topdown.bmp")
    var bottom_up = Image.load("../fixtures/test_2x2.bmp")
    assert_equal(top_down.width(), bottom_up.width())
    assert_equal(top_down.height(), bottom_up.height())
    var a = top_down._pixels[].unsafe_ptr()
    var b = bottom_up._pixels[].unsafe_ptr()
    for i in range(2 * 2 * 4):
        assert_equal(Int(a[unsafe_offset=i]), Int(b[unsafe_offset=i]))


def test_load_png() raises -> None:
    var s = Image.load("../assets/image.png")
    assert_equal(s.width(), 500)
    assert_equal(s.height(), 500)
    assert_equal(len(s._pixels[]), 500 * 500 * 4)


def test_load_jpeg() raises -> None:
    var s = Image.load("../assets/image.jpeg")
    assert_equal(s.width(), 500)
    assert_equal(s.height(), 500)
    assert_equal(len(s._pixels[]), 500 * 500 * 4)


def test_load_png_pixels() raises -> None:
    # test_2x2.png: top-left=red, top-right=green, bottom-left=blue,
    # bottom-right=white. Source has no alpha channel -- decoder must
    # synthesise 255.
    var s = Image.load("../fixtures/test_2x2.png")
    var ptr = s._pixels[].unsafe_ptr()
    assert_equal(Int(ptr[unsafe_offset=0]), 255)  # (0,0) R -- red
    assert_equal(Int(ptr[unsafe_offset=1]), 0)
    assert_equal(Int(ptr[unsafe_offset=2]), 0)
    assert_equal(Int(ptr[unsafe_offset=3]), 255)  # synthesised alpha
    assert_equal(Int(ptr[unsafe_offset=4]), 0)  # (1,0) -- green
    assert_equal(Int(ptr[unsafe_offset=5]), 255)
    assert_equal(Int(ptr[unsafe_offset=6]), 0)
    assert_equal(Int(ptr[unsafe_offset=8]), 0)  # (0,1) -- blue
    assert_equal(Int(ptr[unsafe_offset=9]), 0)
    assert_equal(Int(ptr[unsafe_offset=10]), 255)
    assert_equal(Int(ptr[unsafe_offset=12]), 255)  # (1,1) -- white
    assert_equal(Int(ptr[unsafe_offset=13]), 255)
    assert_equal(Int(ptr[unsafe_offset=14]), 255)


def _assert_close(got: Int, want: Int, tolerance: Int) raises:
    var diff = got - want if got > want else want - got
    assert_true(diff <= tolerance)


def test_load_jpeg_pixels() raises -> None:
    # test_2x2.jpeg: same layout as test_2x2.png, encoded at quality 100 with
    # no chroma subsampling. Lossy, so compare within a band far tighter than
    # the gap between any two of these colours -- a red/blue channel swap
    # would blow well past this tolerance.
    var s = Image.load("../fixtures/test_2x2.jpeg")
    var ptr = s._pixels[].unsafe_ptr()
    var tol = 16
    _assert_close(Int(ptr[unsafe_offset=0]), 255, tol)  # (0,0) -- red
    _assert_close(Int(ptr[unsafe_offset=1]), 0, tol)
    _assert_close(Int(ptr[unsafe_offset=2]), 0, tol)
    _assert_close(Int(ptr[unsafe_offset=4]), 0, tol)  # (1,0) -- green
    _assert_close(Int(ptr[unsafe_offset=5]), 255, tol)
    _assert_close(Int(ptr[unsafe_offset=6]), 0, tol)
    _assert_close(Int(ptr[unsafe_offset=8]), 0, tol)  # (0,1) -- blue
    _assert_close(Int(ptr[unsafe_offset=9]), 0, tol)
    _assert_close(Int(ptr[unsafe_offset=10]), 255, tol)
    _assert_close(Int(ptr[unsafe_offset=12]), 255, tol)  # (1,1) -- white
    _assert_close(Int(ptr[unsafe_offset=13]), 255, tol)
    _assert_close(Int(ptr[unsafe_offset=14]), 255, tol)


def _assert_load_error(name: String, reason: String) raises:
    var file = String(call_location().file_name())
    var path = String(
        file[byte = : file.rfind("/").or_else(-1) + 1], "../fixtures/", name
    )
    with assert_raises(contains=String("Image.load: ", reason, ": ", path)):
        _ = Image.load(String("../fixtures/", name))


def test_load_nonexistent_path_raises() raises:
    _assert_load_error(
        "does_not_exist.bmp", "cannot open the file (no such file or directory)"
    )


def test_load_unsupported_extension_raises() raises:
    _assert_load_error(
        "too_short.bin",
        "unsupported image extension, expected .bmp, .png, .jpg or .jpeg",
    )


def test_load_truncated_png_raises() raises:
    _assert_load_error("truncated.png", "cannot decode the PNG (corrupt data)")


def test_load_16bit_png_without_gamma_keeps_its_values() raises -> None:
    # One pixel of (128, 64, 32), each value stored in 16 bits, in a PNG that
    # doesn't say how they are encoded.
    assert_equal(
        Image.load("../fixtures/png_16bit.png").pixel(0, 0), Color(128, 64, 32)
    )


def test_load_16bit_png_follows_its_gamma() raises -> None:
    # The same pixel in a PNG that says its values are linear.
    var pixel = Image.load("../fixtures/png_16bit_linear.png").pixel(0, 0)
    _assert_close(Int(pixel.red), 188, 2)
    _assert_close(Int(pixel.green), 137, 2)
    _assert_close(Int(pixel.blue), 99, 2)


def test_load_png_claiming_a_huge_size_raises() raises:
    # A PNG of 70 bytes whose header says it is 1000000 x 1000000.
    _assert_load_error(
        "png_huge_size.png", "cannot decode the PNG (corrupt data)"
    )


def test_load_png_compressed_as_far_as_possible() raises -> None:
    # 4096 x 4096 black pixels of one bit each, in about 2 KB.
    var image = Image.load("../fixtures/png_dense.png")
    assert_equal(image.width(), 4096)
    assert_equal(image.height(), 4096)
    assert_equal(image.pixel(4095, 4095), Color.BLACK)


def test_load_jpeg_with_fill_byte_before_marker() raises -> None:
    # jpeg_fill_byte.jpeg is test_2x2.jpeg with one FF fill byte after the
    # start marker, which JPEG allows before any marker.
    var filled = Image.load("../fixtures/jpeg_fill_byte.jpeg")
    var plain = Image.load("../fixtures/test_2x2.jpeg")
    assert_equal(filled.width(), 2)
    assert_equal(filled.height(), 2)
    assert_true(filled._pixels[] == plain._pixels[])


def test_load_jpeg_with_harmless_oddities() raises -> None:
    # test_2x2.jpeg with one oddity each, all but the last of which the decoder
    # warns about: three stray bytes after the start marker, a JFIF version of
    # 9, an unknown Adobe colour transform, scan parameters that a sequential
    # JPEG can't have, and no end marker.
    var plain = Image.load("../fixtures/test_2x2.jpeg")
    for name in [
        "jpeg_extra_bytes.jpeg",
        "jpeg_jfif_version.jpeg",
        "jpeg_adobe_transform.jpeg",
        "jpeg_scan_parameters.jpeg",
        "jpeg_no_end_marker.jpeg",
    ]:
        var odd = Image.load(String("../fixtures/", name))
        assert_equal(odd.width(), 2)
        assert_equal(odd.height(), 2)
        assert_true(odd._pixels[] == plain._pixels[])


def test_load_jpeg_cut_short_in_its_pixels_raises() raises:
    # test_2x2.jpeg without its last 8 bytes: the end marker and some of the
    # pixels, which the decoder fills in with a warning.
    _assert_load_error(
        "jpeg_cut_short.jpeg", "cannot decode the JPEG (corrupt data)"
    )


def test_load_jpeg_with_an_oddity_and_cut_short_raises() raises:
    # jpeg_extra_bytes.jpeg without its last 8 bytes. The decoder's warning
    # about the stray bytes would hide the one about the missing pixels.
    _assert_load_error(
        "jpeg_extra_bytes_cut_short.jpeg",
        "cannot decode the JPEG (corrupt data)",
    )


def test_load_jpeg_with_damaged_pixels_raises() raises:
    # A 32 x 32 JPEG with one bit of its pixels flipped, so that the decoder
    # loses its place and finds bytes left over before the end marker.
    _assert_load_error(
        "jpeg_damaged_pixels.jpeg", "cannot decode the JPEG (corrupt data)"
    )


def test_load_progressive_jpeg_cut_between_scans() raises -> None:
    # A 32 x 32 progressive JPEG, black on the left and white on the right, cut
    # after its first scan. That scan holds the whole picture in 8 x 8 blocks,
    # so it loads with less detail.
    var image = Image.load("../fixtures/jpeg_progressive_cut.jpeg")
    assert_equal(image.width(), 32)
    assert_equal(image.height(), 32)
    _assert_close(Int(image.pixel(2, 16).red), 0, 8)
    _assert_close(Int(image.pixel(29, 16).red), 255, 8)


def test_load_cmyk_jpeg_raises() raises:
    _assert_load_error(
        "jpeg_cmyk.jpeg",
        "cannot decode the JPEG (CMYK colours are unsupported)",
    )


def test_load_truncated_jpeg_raises() raises:
    _assert_load_error(
        "truncated.jpeg", "cannot decode the JPEG (corrupt data)"
    )


def test_load_jpeg_zero_height_raises() raises:
    # test_2x2.jpeg with the frame header's height set to 0, which the
    # decoder refuses as it reads the size.
    _assert_load_error(
        "jpeg_zero_height.jpeg", "cannot decode the JPEG (corrupt data)"
    )


def test_load_truncated_bmp_pixels_raises() raises:
    _assert_load_error(
        "truncated.bmp", "cannot decode the BMP (truncated pixel data)"
    )


def test_load_bmp_too_small_raises() raises:
    _assert_load_error(
        "bmp_too_small.bmp", "cannot decode the BMP (truncated header)"
    )


def test_load_bmp_bad_magic_raises() raises:
    _assert_load_error(
        "bmp_bad_magic.bmp", "cannot decode the BMP (invalid signature)"
    )


def test_load_bmp_bad_dib_header_raises() raises:
    _assert_load_error(
        "bmp_bad_dib.bmp", "cannot decode the BMP (unsupported DIB header)"
    )


def test_load_bmp_bad_bpp_raises() raises:
    _assert_load_error(
        "bmp_bad_bpp.bmp",
        "cannot decode the BMP (expected 24 or 32 bits per pixel, got 16)",
    )


def test_load_bmp_rle_compression_raises() raises:
    _assert_load_error(
        "bmp_rle_compressed.bmp",
        "cannot decode the BMP (compression is unsupported)",
    )


def test_load_bmp_24bit_bitfields_raises() raises:
    _assert_load_error(
        "bmp_bitfields_compressed.bmp",
        "cannot decode the BMP (compression is unsupported)",
    )


def test_load_bmp_bitfields_bad_mask_raises() raises:
    _assert_load_error(
        "bmp_bitfields_bad_mask.bmp",
        "cannot decode the BMP (invalid bit masks)",
    )


def test_load_bmp_32bit_reserved_zero_is_opaque() raises -> None:
    # A 32-bit BI_RGB BMP whose fourth byte is 0 everywhere, as most tools
    # write it: the byte is reserved, not alpha.
    var s = Image.load("../fixtures/bmp_32bit_reserved_zero.bmp")
    assert_equal(s.pixel(0, 0), Color(255, 0, 0))
    assert_equal(s.pixel(1, 0), Color(0, 255, 0))


def test_load_bmp_bitfields_alpha() raises -> None:
    # A V4 header with BI_BITFIELDS and the usual masks, alpha included.
    var s = Image.load("../fixtures/bmp_bitfields_alpha.bmp")
    assert_equal(s.pixel(0, 0), Color(255, 0, 0, 128))
    assert_equal(s.pixel(1, 0), Color(0, 0, 255))


def test_load_bmp_bitfields_follows_masks() raises -> None:
    # Red in the low byte and blue in the third, with no alpha mask, so
    # the fourth byte, set to 7, is ignored.
    var s = Image.load("../fixtures/bmp_bitfields_rgbx.bmp")
    assert_equal(s.pixel(0, 0), Color(255, 0, 0))
    assert_equal(s.pixel(1, 0), Color(0, 0, 255))


def test_load_bmp_bitfields_truncated_masks_raises() raises:
    _assert_load_error(
        "bmp_bitfields_truncated_masks.bmp",
        "cannot decode the BMP (truncated header)",
    )


def test_load_bmp_bitfields_offset_in_masks_raises() raises:
    _assert_load_error(
        "bmp_bitfields_offset_in_masks.bmp",
        "cannot decode the BMP (invalid pixel offset)",
    )


def test_load_bmp_bitfields_alpha_zero_is_opaque() raises -> None:
    # A V4 header with an alpha mask, but alpha 0 in every pixel.
    var s = Image.load("../fixtures/bmp_bitfields_alpha_zero.bmp")
    assert_equal(s.pixel(0, 0), Color(255, 0, 0))
    assert_equal(s.pixel(1, 0), Color(0, 0, 255))


def test_load_bmp_alphabitfields() raises -> None:
    # BI_ALPHABITFIELDS after a 40-byte header: four masks follow it, alpha
    # in the low byte, red in the high one.
    var s = Image.load("../fixtures/bmp_alphabitfields.bmp")
    assert_equal(s.pixel(0, 0), Color(255, 0, 0, 64))
    assert_equal(s.pixel(1, 0), Color(0, 255, 0, 128))


def test_resize_dimensions() raises -> None:
    var s = Image.solid(4, 4, Color(255, 0, 0))
    s = s.resize(2, 2)
    assert_equal(s.width(), 2)
    assert_equal(s.height(), 2)
    assert_equal(len(s._pixels[]), 2 * 2 * 4)


def test_resize_uniform_image_stays_uniform() raises -> None:
    # A uniform-colour source can't reveal which source pixels were sampled,
    # only that averaging them gives the same colour everywhere.
    var s = Image.solid(4, 4, Color(255, 0, 0))
    s = s.resize(2, 2)
    var ptr = s._pixels[].unsafe_ptr()
    for i in range(4):  # 2×2 = 4 pixels
        var off = i * 4
        assert_equal(Int(ptr[unsafe_offset=off]), 255)  # R
        assert_equal(Int(ptr[unsafe_offset=off + 1]), 0)  # G
        assert_equal(Int(ptr[unsafe_offset=off + 2]), 0)  # B
        assert_equal(Int(ptr[unsafe_offset=off + 3]), 255)  # A


def test_resize_downscale_keeps_even_areas() raises -> None:
    # A 4x4 source with four distinct quadrant colours, downscaled to 2x2 --
    # each destination pixel must land in the matching source quadrant, which
    # a uniform-colour source could never prove.
    var buffer = PixelBuffer(4, 4)
    var ptr = buffer._data.unsafe_ptr()
    for row in range(4):
        for col in range(4):
            var off = (row * 4 + col) * 4
            if row < 2 and col < 2:
                ptr[unsafe_offset=off] = 255  # top-left red
            elif row < 2:
                ptr[unsafe_offset=off + 1] = 255  # top-right green
            elif col < 2:
                ptr[unsafe_offset=off + 2] = 255  # bottom-left blue
            else:
                ptr[unsafe_offset=off] = 255  # bottom-right white
                ptr[unsafe_offset=off + 1] = 255
                ptr[unsafe_offset=off + 2] = 255
            ptr[unsafe_offset=off + 3] = 255
    var s = Image(buffer^).resize(2, 2)
    var dst = s._pixels[].unsafe_ptr()
    assert_equal(Int(dst[unsafe_offset=0]), 255)  # (0,0) red
    assert_equal(Int(dst[unsafe_offset=1]), 0)
    assert_equal(Int(dst[unsafe_offset=4]), 0)  # (1,0) green
    assert_equal(Int(dst[unsafe_offset=5]), 255)
    assert_equal(Int(dst[unsafe_offset=8]), 0)  # (0,1) blue
    assert_equal(Int(dst[unsafe_offset=9]), 0)
    assert_equal(Int(dst[unsafe_offset=10]), 255)
    assert_equal(Int(dst[unsafe_offset=12]), 255)  # (1,1) white
    assert_equal(Int(dst[unsafe_offset=13]), 255)
    assert_equal(Int(dst[unsafe_offset=14]), 255)


def _assert_resizes_as_drawn(
    image: Image, width: Int, height: Int, scaling: ImageScaling
) raises:
    """`image` resized holds the pixels that drawing it at that size on an
    offscreen canvas gives."""
    var canvas = Canvas(width, height)
    canvas.image(image, (0, 0), width, height, scaling=scaling)
    var drawn = canvas.snapshot()
    var resized = image.resize(width, height, scaling=scaling)
    for y in range(height):
        for x in range(width):
            var got = resized.pixel(x, y)
            var want = drawn.pixel(x, y)
            # A clear pixel's colour can't be seen, and isn't drawn.
            if got.alpha != 0 or want.alpha != 0:
                assert_equal(got, want)


def test_resize_gives_the_pixels_drawing_gives() raises -> None:
    var buffer = PixelBuffer(11, 7)
    for y in range(7):
        for x in range(11):
            var n = x * 37 + y * 59
            buffer.set_pixel(
                x,
                y,
                Color(
                    UInt8(n % 256),
                    UInt8(n * 3 % 256),
                    UInt8(n * 7 % 256),
                    UInt8([0, 90, 255][(x + y) % 3]),
                ),
            )
    var image = Image(buffer^)
    # The same size, smaller, larger, and one of each.
    for size in [(11, 7), (4, 3), (1, 1), (25, 16), (5, 20), (30, 2)]:
        for scaling in [ImageScaling.SMOOTH, ImageScaling.SHARP]:
            _assert_resizes_as_drawn(image, size[0], size[1], scaling)


def test_resize_by_one_side_keeps_the_proportions() raises -> None:
    var image = Image.solid(40, 30, Color.RED)
    # Asked for, and given.
    var by_width = [(20, 15), (80, 60), (41, 31), (1, 1), (0, 0)]
    for size in by_width:
        var resized = image.resize(width=size[0])
        assert_equal(resized.width(), size[0])
        assert_equal(resized.height(), size[1])
    var by_height = [(15, 20), (60, 80), (31, 41), (1, 1), (0, 0)]
    for size in by_height:
        var resized = image.resize(height=size[0])
        assert_equal(resized.height(), size[0])
        assert_equal(resized.width(), size[1])


def test_resize_by_one_side_never_loses_the_other() raises -> None:
    var line = Image.solid(1000, 1, Color.RED).resize(width=10)
    assert_equal(line.width(), 10)
    assert_equal(line.height(), 1)
    assert_equal(line.pixel(5, 0), Color.RED)


def test_resize_by_neither_side_keeps_the_size() raises -> None:
    var image = Image.solid(3, 2, Color.RED).resize()
    assert_equal(image.width(), 3)
    assert_equal(image.height(), 2)


def test_resize_of_an_empty_image_by_one_side_is_empty() raises -> None:
    var image = Image(PixelBuffer(0, 4)).resize(width=5)
    assert_equal(image.width(), 5)
    assert_equal(image.height(), 0)


def test_resize_smaller_averages() raises -> None:
    # Black and white stripes a pixel wide turn gray, rather than all one or
    # the other.
    var buffer = PixelBuffer(4, 2)
    for y in range(2):
        for x in range(4):
            buffer.set_pixel(x, y, Color.WHITE if x % 2 == 0 else Color.BLACK)
    var small = Image(buffer^).resize(2, 1)
    assert_equal(small.pixel(0, 0), Color(128, 128, 128))
    assert_equal(small.pixel(1, 0), Color(128, 128, 128))


def test_resize_smaller_ignores_a_clear_pixels_colour() raises -> None:
    var image = Image.from_rgba(2, 1, [200, 0, 0, 255, 0, 255, 0, 0])
    assert_equal(image.resize(1, 1).pixel(0, 0), Color(200, 0, 0, 128))


def test_resize_to_the_same_size_keeps_every_byte() raises -> None:
    var image = Image.from_rgba(2, 1, [200, 1, 2, 255, 9, 255, 7, 0])
    assert_equal(image.resize(2, 1).pixel(1, 0), Color(9, 255, 7, 0))


def test_resize_larger_blends() raises -> None:
    # The new pixels' centres land a quarter and three quarters of the way
    # from black's to white's, and at the edges, where the edge's colour goes
    # on.
    var image = Image.from_rgba(2, 1, [0, 0, 0, 255, 255, 255, 255, 255])
    var large = image.resize(4, 1)
    for x, gray in enumerate([0, 64, 191, 255]):
        assert_equal(
            large.pixel(x, 0), Color(UInt8(gray), UInt8(gray), UInt8(gray))
        )


def test_resize_larger_ignores_a_clear_pixels_colour() raises -> None:
    var image = Image.from_rgba(2, 1, [200, 0, 0, 255, 0, 255, 0, 0])
    assert_equal(image.resize(4, 1).pixel(1, 0), Color(200, 0, 0, 191))


def test_resize_blends_along_the_enlarged_side_alone() raises -> None:
    # Twice as wide and half as tall: each column averages its two rows, then
    # blends with the column beside it.
    var image = Image.from_rgba(
        2,
        2,
        [
            0, 0, 0, 255,   200, 200, 200, 255,
            0, 0, 0, 255,   100, 100, 100, 255,
        ],
    )  # fmt: skip
    var smooth = image.resize(4, 1)
    var sharp = image.resize(4, 1, scaling=ImageScaling.SHARP)
    assert_equal(smooth.pixel(0, 0), Color(0, 0, 0))
    assert_equal(smooth.pixel(1, 0), Color(38, 38, 38))
    assert_equal(smooth.pixel(3, 0), Color(150, 150, 150))
    assert_equal(sharp.pixel(1, 0), Color(0, 0, 0))
    assert_equal(sharp.pixel(2, 0), Color(150, 150, 150))


def test_a_sharp_resize_takes_the_pixel_under_each_centre() raises -> None:
    var image = Image.from_rgba(
        3, 1, [1, 0, 0, 255, 2, 0, 0, 255, 3, 0, 0, 255]
    )
    var large = image.resize(5, 1, scaling=ImageScaling.SHARP)
    for x, red in enumerate([1, 1, 2, 3, 3]):
        assert_equal(Int(large.pixel(x, 0).red), red)


def test_an_enlarged_mask_is_soft_unless_sharp() raises -> None:
    var photo = Image.solid(4, 1, Color.RED)
    var mask = Image.from_rgba(2, 1, [0, 0, 0, 255, 255, 255, 255, 255])
    assert_equal(Int(photo.mask(mask).pixel(1, 0).alpha), 64)
    var sharp = photo.mask(mask, scaling=ImageScaling.SHARP)
    assert_equal(Int(sharp.pixel(1, 0).alpha), 0)
    assert_equal(Int(sharp.pixel(2, 0).alpha), 255)


def test_image_scaling_writes_its_name() raises -> None:
    assert_equal(String(ImageScaling.SMOOTH), "ImageScaling.SMOOTH")
    assert_equal(String(ImageScaling.SHARP), "ImageScaling.SHARP")
    assert_equal(String(ImageScaling(7)), "ImageScaling(7)")
    assert_true(ImageScaling.SMOOTH != ImageScaling.SHARP)


def test_a_sharp_resize_repeats_each_pixel_in_a_block() raises -> None:
    # Nearest-neighbour upscaling replicates each source pixel into a block --
    # a 2x2 source blown up to 4x4 must show each quadrant colour unchanged
    # across its whole 2x2 destination block, not blended or interpolated.
    var buffer = PixelBuffer(2, 2)
    var ptr = buffer._data.unsafe_ptr()
    ptr[unsafe_offset=0] = 255  # (0,0) red
    ptr[unsafe_offset=3] = 255
    ptr[unsafe_offset=5] = 255  # (1,0) green
    ptr[unsafe_offset=7] = 255
    ptr[unsafe_offset=10] = 255  # (0,1) blue
    ptr[unsafe_offset=11] = 255
    for i in range(4):
        ptr[unsafe_offset=12 + i] = 255  # (1,1) white
    var s = Image(buffer^).resize(4, 4, scaling=ImageScaling.SHARP)
    var dst = s._pixels[].unsafe_ptr()
    for row in range(2):
        for col in range(2):
            var off = (row * 4 + col) * 4
            assert_equal(Int(dst[unsafe_offset=off]), 255)  # red block
            assert_equal(Int(dst[unsafe_offset=off + 1]), 0)
            assert_equal(Int(dst[unsafe_offset=off + 2]), 0)
    for row in range(2):
        for col in range(2, 4):
            var off = (row * 4 + col) * 4
            assert_equal(Int(dst[unsafe_offset=off]), 0)  # green block
            assert_equal(Int(dst[unsafe_offset=off + 1]), 255)
            assert_equal(Int(dst[unsafe_offset=off + 2]), 0)
    for row in range(2, 4):
        for col in range(2, 4):
            var off = (row * 4 + col) * 4
            assert_equal(Int(dst[unsafe_offset=off]), 255)  # white block
            assert_equal(Int(dst[unsafe_offset=off + 1]), 255)
            assert_equal(Int(dst[unsafe_offset=off + 2]), 255)


def test_resize_upscale() raises -> None:
    var s = Image.solid(2, 2, Color(0, 255, 0))
    s = s.resize(4, 4)
    assert_equal(s.width(), 4)
    assert_equal(s.height(), 4)
    assert_equal(len(s._pixels[]), 4 * 4 * 4)


def test_resize_to_1x1() raises -> None:
    var s = Image.solid(100, 100, Color(255, 255, 255))
    s = s.resize(1, 1)
    assert_equal(s.width(), 1)
    assert_equal(s.height(), 1)
    assert_equal(len(s._pixels[]), 4)


def test_solid_1x1() raises -> None:
    var s = Image.solid(1, 1, Color(0, 255, 0))
    assert_equal(s.width(), 1)
    assert_equal(s.height(), 1)
    assert_equal(len(s._pixels[]), 4)
    var ptr = s._pixels[].unsafe_ptr()
    assert_equal(Int(ptr[unsafe_offset=0]), 0)  # R
    assert_equal(Int(ptr[unsafe_offset=1]), 255)  # G
    assert_equal(Int(ptr[unsafe_offset=2]), 0)  # B
    assert_equal(Int(ptr[unsafe_offset=3]), 255)  # A


def test_from_rgba_ignores_trailing_bytes() raises -> None:
    # from_rgba copies exactly width*height*4 bytes -- extra bytes past that
    # must be ignored, not appended.
    var data: List[UInt8] = [1, 2, 3, 4, 99, 99, 99, 99]
    var s = Image.from_rgba(1, 1, data)
    assert_equal(len(s._pixels[]), 4)
    assert_equal(Int(s._pixels[][0]), 1)
    assert_equal(Int(s._pixels[][1]), 2)
    assert_equal(Int(s._pixels[][2]), 3)
    assert_equal(Int(s._pixels[][3]), 4)


def test_image_zero_dimensions() raises -> None:
    var s = Image(PixelBuffer(0, 0))
    assert_equal(s.width(), 0)
    assert_equal(s.height(), 0)
    assert_equal(len(s._pixels[]), 0)


def test_resize_to_zero_dimension() raises -> None:
    var s = Image.solid(4, 4, Color(255, 0, 0))
    s = s.resize(0, 4)
    assert_equal(s.width(), 0)
    assert_equal(s.height(), 4)
    assert_equal(len(s._pixels[]), 0)


def test_resize_from_zero_width_stays_blank() raises -> None:
    # A zero-width source has no pixel to sample -- the guard must skip the
    # offset arithmetic entirely rather than dividing by/indexing an empty
    # buffer, and leave the destination zero-filled.
    var s = Image(PixelBuffer(0, 4))
    s = s.resize(2, 2)
    assert_equal(s.width(), 2)
    assert_equal(s.height(), 2)
    assert_equal(len(s._pixels[]), 2 * 2 * 4)
    var ptr = s._pixels[].unsafe_ptr()
    for i in range(2 * 2 * 4):
        assert_equal(Int(ptr[unsafe_offset=i]), 0)


def test_extension_simple() raises -> None:
    assert_equal(Image._extension("image.png"), "png")


def test_extension_uppercase_is_lowercased() raises -> None:
    assert_equal(Image._extension("IMAGE.PNG"), "png")


def test_extension_no_dot() raises -> None:
    assert_equal(Image._extension("image"), "")


def test_extension_trailing_dot() raises -> None:
    assert_equal(Image._extension("image."), "")


def test_extension_dot_in_directory_no_file_extension() raises -> None:
    assert_equal(Image._extension("assets/v1.2/image"), "2/image")


def test_extension_double_extension() raises -> None:
    assert_equal(Image._extension("archive.tar.gz"), "gz")


def test_load_bmp_alpha_channel() raises -> None:
    var s = Image.load("../fixtures/test_2x2.bmp")
    var ptr = s._pixels[].unsafe_ptr()
    # BMP has no alpha — loader should set alpha=255 for all pixels
    assert_equal(Int(ptr[unsafe_offset=3]), 255)  # (0,0) A
    assert_equal(Int(ptr[unsafe_offset=7]), 255)  # (1,0) A
    assert_equal(Int(ptr[unsafe_offset=11]), 255)  # (0,1) A
    assert_equal(Int(ptr[unsafe_offset=15]), 255)  # (1,1) A


def test_supports_extension_accepts_every_decoded_format() raises -> None:
    assert_true(Image._supports_extension("png"))
    assert_true(Image._supports_extension("jpg"))
    assert_true(Image._supports_extension("jpeg"))
    assert_true(Image._supports_extension("bmp"))


def test_supports_extension_rejects_other_formats() raises -> None:
    assert_false(Image._supports_extension("gif"))
    assert_false(Image._supports_extension("txt"))
    assert_false(Image._supports_extension(""))


def test_supports_extension_pairs_with_extension() raises -> None:
    # The two are used together -- `_extension` lowercases, so the list needs
    # no uppercase spellings of its own.
    assert_true(Image._supports_extension(Image._extension("frame_01.PNG")))
    assert_false(Image._supports_extension(Image._extension("notes.md")))


def test_stem_end_finds_the_last_dot() raises -> None:
    assert_equal(Image._stem_end("image.png"), 5)
    assert_equal(Image._stem_end("archive.tar.gz"), 11)


def test_stem_end_without_a_dot_is_the_length() raises -> None:
    # No dot means the stem is the whole name -- what the frame-number scan
    # needs so it can walk back from the end.
    assert_equal(Image._stem_end("image"), 5)
    assert_equal(Image._stem_end(""), 0)


def test_every_image_gets_its_own_identity() raises -> None:
    # A backend caches one image per id, so two images sharing one would make
    # the second render the first's pixels.
    var a = Image(PixelBuffer(2, 2))
    var b = Image(PixelBuffer(2, 2))
    var c = Image.solid(1, 1, Color(255, 0, 0))
    var d = Image.from_rgba(1, 1, List[UInt8](length=4, fill=255))
    assert_true(a._id != b._id)
    assert_true(b._id != c._id)
    assert_true(c._id != d._id)
    assert_true(a._id > 0, "0 is reserved for no image")


def test_a_copied_image_shares_its_identity_and_pixels() raises -> None:
    var a = Image.solid(2, 2, Color(255, 0, 0))
    var b = a.copy()
    assert_equal(b._id, a._id)
    assert_equal(Int(b._pixels[].unsafe_ptr()), Int(a._pixels[].unsafe_ptr()))
    # Implicitly copyable like every shared asset: a plain assignment
    # shares too.
    var c = a
    assert_equal(c._id, a._id)
    assert_equal(Int(c._pixels[].unsafe_ptr()), Int(a._pixels[].unsafe_ptr()))


def test_a_moved_image_keeps_its_identity() raises -> None:
    var a = Image(PixelBuffer(2, 2))
    var want = a._id
    var moved = a^
    assert_equal(moved._id, want)


def test_resizing_takes_a_fresh_identity() raises -> None:
    # A new image, so nothing cached under the old id can stand in for it.
    var s = Image.solid(2, 2, Color(255, 0, 0))
    var resized = s.resize(4, 4)
    assert_true(resized._id != s._id)


def test_resize_leaves_the_original_unchanged() raises -> None:
    var s = Image.solid(2, 2, Color(255, 0, 0))
    var before = s._id
    _ = s.resize(4, 4)
    assert_equal(s.width(), 2)
    assert_equal(s.height(), 2)
    assert_equal(s._id, before)
    assert_equal(s.pixel(1, 1), Color(255, 0, 0))


def test_a_load_from_another_layout_is_refused() raises -> None:
    # The library reads and decodes the file, and refuses a program whose
    # `Image` is laid out differently from its own rather than write one.
    var path = String("/nonexistent/a.png")
    var image = Slot(Optional[Image]())
    var error = Slot(String())
    var ok = entry[_LoadImage, "create_image_load"]()(
        address(path), image.address(), layout_of[Image]() + 1, error.address()
    )
    assert_false(ok)
    assert_equal(error^.take(), DIFFERENT_VERSION)
    assert_false(Bool(image^.take()))
    _ = path^


def _quarters() raises -> Image:
    """A 2 by 2 image: red, green on the top row; blue, white below."""
    var buffer = PixelBuffer(2, 2)
    buffer.set_pixel(0, 0, Color(255, 0, 0))
    buffer.set_pixel(1, 0, Color(0, 255, 0))
    buffer.set_pixel(0, 1, Color(0, 0, 255))
    buffer.set_pixel(1, 1, Color(255, 255, 255))
    return Image(buffer^)


def test_pixel_under_a_point_at_its_own_size() raises -> None:
    # Drawn centred on (10, 20), it covers x 9 to 11 and y 19 to 21, y up.
    var image = _quarters()
    var at = Point(10, 20)
    assert_equal(image.pixel(Point(9.5, 20.5), drawn_at=at), Color(255, 0, 0))
    assert_equal(image.pixel(Point(10.5, 20.5), drawn_at=at), Color(0, 255, 0))
    assert_equal(image.pixel(Point(9.5, 19.5), drawn_at=at), Color(0, 0, 255))
    assert_equal(
        image.pixel(Point(10.5, 19.5), drawn_at=at), Color(255, 255, 255)
    )


def test_pixel_under_a_point_when_stretched() raises -> None:
    # Drawn 20 by 40 at the origin, each pixel is 10 by 20.
    var image = _quarters()
    var at = Point(0, 0)
    assert_equal(
        image.pixel(Point(-5, 10), drawn_at=at, width=20, height=40),
        Color(255, 0, 0),
    )
    assert_equal(
        image.pixel(Point(9, -19), drawn_at=at, width=20, height=40),
        Color(255, 255, 255),
    )


def test_pixel_under_a_point_covers_the_left_and_top_edges() raises -> None:
    var image = _quarters()
    var at = Point(0, 0)
    assert_equal(
        image.pixel(Point(-10, 20), drawn_at=at, width=20, height=40),
        Color(255, 0, 0),
    )
    assert_equal(
        image.pixel(Point(10, 0), drawn_at=at, width=20, height=40),
        Color.TRANSPARENT,
    )
    assert_equal(
        image.pixel(Point(0, -20), drawn_at=at, width=20, height=40),
        Color.TRANSPARENT,
    )


def test_pixel_under_a_point_outside_is_transparent() raises -> None:
    var image = _quarters()
    var at = Point(0, 0)
    assert_equal(image.pixel(Point(-1.5, 0), drawn_at=at), Color.TRANSPARENT)
    assert_equal(image.pixel(Point(0, 1.5), drawn_at=at), Color.TRANSPARENT)
    var nan = Float64(0.0) / 0.0
    assert_equal(image.pixel(Point(nan, 0), drawn_at=at), Color.TRANSPARENT)


def test_pixel_under_a_point_with_no_size_is_transparent() raises -> None:
    var image = _quarters()
    var at = Point(0, 0)
    assert_equal(
        image.pixel(Point(0, 0), drawn_at=at, width=0, height=2),
        Color.TRANSPARENT,
    )
    assert_equal(
        image.pixel(Point(0, 0), drawn_at=at, width=2, height=-1),
        Color.TRANSPARENT,
    )


def _assert_index(got: Tuple[Int, Int], column: Int, row: Int) raises:
    assert_equal(got[0], column)
    assert_equal(got[1], row)


def test_pixel_index_counts_on_outside_the_image() raises -> None:
    # Drawn 20 by 40 at (100, 0), each pixel is 10 by 20: x 90 to 110, and
    # y 20 down to -20.
    var image = _quarters()
    var at = Point(100, 0)
    for probe in [
        (Point(95, 10), 0, 0),
        (Point(105, -10), 1, 1),
        (Point(90, 20), 0, 0),
        (Point(110, -20), 2, 2),
        (Point(89, 21), -1, -1),
        (Point(75, 70), -2, -3),
        (Point(135, -50), 4, 3),
    ]:
        _assert_index(
            image.pixel_index(probe[0], drawn_at=at, width=20, height=40),
            probe[1],
            probe[2],
        )
    _assert_index(
        image.pixel_index(Point(100.5, -0.5), drawn_at=at),
        1,
        1,
    )


def test_pixel_index_a_rounding_error_from_an_edge() raises -> None:
    var image = _quarters()
    var tiny = 1e-320
    _assert_index(
        image.pixel_index(
            Point(-tiny, tiny), drawn_at=(1, -1), width=2, height=2
        ),
        0,
        0,
    )
    # Just short of the right and bottom edges, still the last pixel.
    _assert_index(
        image.pixel_index(
            Point(0.4999999999999999, -0.4999999999999999),
            drawn_at=(0, 0),
            width=1,
            height=1,
        ),
        1,
        1,
    )


def test_pixel_index_with_nothing_under_the_point() raises -> None:
    var image = _quarters()
    var at = Point(0, 0)
    var nan = Float64(0.0) / 0.0
    _assert_index(
        image.pixel_index(Point(0, 0), drawn_at=at, width=0, height=2), -1, -1
    )
    _assert_index(
        image.pixel_index(Point(0, 0), drawn_at=at, width=2, height=nan), -1, -1
    )
    _assert_index(image.pixel_index(Point(nan, 0), drawn_at=at), -1, -1)
    # Infinitely far is outside, and fits an `Int`.
    var far = image.pixel_index(Point(1 / Float64(0.0), 0), drawn_at=at)
    assert_true(far[0] >= 2)
    # An image with no pixels has none under any point.
    var empty = Image(PixelBuffer(0, 0))
    var none = empty.pixel_index(Point(0, 0), drawn_at=at, width=4, height=4)
    assert_equal(empty.pixel(none[0], none[1]), Color.TRANSPARENT)


def _at(x: Int, y: Int) -> Color:
    """The colour `_numbered` gives the pixel in column `x` of row `y`."""
    return Color(UInt8(x), UInt8(y), 7)


def _numbered(width: Int, height: Int) -> Image:
    """An image whose pixel in column `x` of row `y` is `(x, y, 7, 255)`,
    so each pixel says where it came from."""
    var buffer = PixelBuffer(width, height)
    for y in range(height):
        for x in range(width):
            buffer.set_pixel(x, y, _at(x, y))
    return Image(buffer^)


def test_crop_copies_the_region() raises -> None:
    var crop = _numbered(6, 5).crop(2, 1, 3, 2)
    assert_equal(crop.width(), 3)
    assert_equal(crop.height(), 2)
    for y in range(2):
        for x in range(3):
            assert_true(crop.pixel(x, y) == _at(x + 2, y + 1))


def test_crop_past_the_edge_is_transparent_there() raises -> None:
    var image = _numbered(4, 4)
    # One column and one row before the image, and one after it.
    var crop = image.crop(-1, -1, 6, 6)
    for y in range(6):
        for x in range(6):
            var inside = 1 <= x <= 4 and 1 <= y <= 4
            var expected = _at(x - 1, y - 1) if inside else Color.TRANSPARENT
            assert_true(crop.pixel(x, y) == expected, String(x, ", ", y))


def test_crop_wholly_outside_is_transparent() raises -> None:
    var image = _numbered(4, 4)
    for origin in [(4, 0), (0, 4), (-3, 0), (0, -3), (Int.max, Int.max)]:
        var crop = image.crop(origin[0], origin[1], 3, 3)
        assert_equal(crop.width(), 3)
        for y in range(3):
            for x in range(3):
                assert_true(crop.pixel(x, y) == Color.TRANSPARENT)


def test_crop_of_no_area_is_empty() raises -> None:
    var crop = _numbered(4, 4).crop(1, 1, 0, 2)
    assert_equal(crop.width(), 0)
    assert_equal(crop.height(), 2)
    assert_equal(len(crop._pixels[]), 0)


def test_crop_is_a_new_image() raises -> None:
    var image = _numbered(4, 4)
    var crop = image.crop(0, 0, 4, 4)
    assert_true(crop._id != image._id)
    _assert_same_pixels(crop, image)


comptime SCRATCH = "/tmp/create_test_image/"


def _scratch(name: String) raises -> String:
    makedirs(SCRATCH, exist_ok=True)
    var path = SCRATCH + name
    remove_saved(path)
    return path


def _four_colours() -> Image:
    """A 3x2 image of different colours, one of them half transparent."""
    var buffer = PixelBuffer(3, 2)
    buffer.set_pixel(0, 0, Color(255, 0, 0))
    buffer.set_pixel(1, 0, Color(0, 255, 0))
    buffer.set_pixel(2, 0, Color(0, 0, 255, 128))
    buffer.set_pixel(0, 1, Color(10, 20, 30))
    buffer.set_pixel(1, 1, Color(255, 255, 255, 0))
    buffer.set_pixel(2, 1, Color(200, 100, 50))
    return Image(buffer^)


def _assert_same_pixels(a: Image, b: Image) raises:
    assert_equal(a.width(), b.width())
    assert_equal(a.height(), b.height())
    for i in range(len(a._pixels[])):
        assert_equal(a._pixels[][i], b._pixels[][i], String("byte ", i))


def test_save_keeps_every_pixel_alpha_included() raises -> None:
    var image = _four_colours()
    for name in ["saved.png", "upper.PNG"]:
        var path = _scratch(name)
        image.save(path)
        _assert_same_pixels(Image.load(path), image)


def test_an_encoded_png_is_the_file_write_png_writes() raises -> None:
    var path = "/tmp/create_test_image_encoded.png"
    # Noise, which barely compresses, needs the most room.
    var width = 120
    var height = 90
    var pixels = List[UInt8](capacity=width * height * 4)
    var state: UInt32 = 1
    for _ in range(width * height * 4):
        state = state * 1664525 + 1013904223
        pixels.append(UInt8(state >> 24))
    write_png(pixels, width, height, path)
    assert_equal(
        encode_png(pixels, width, height), open(path, "r").read_bytes()
    )
    remove(path)


def test_encoding_a_png_with_no_area_raises() raises -> None:
    with assert_raises(contains="cannot write a PNG with no area"):
        _ = encode_png(List[UInt8](), 0, 4)


def test_save_replaces_a_file_and_leaves_nothing_beside_it() raises -> None:
    var path = _scratch("replaced.png")
    with open(path, "w") as file:
        file.write("not an image")
    _four_colours().save(path)
    assert_equal(Image.load(path).width(), 3)
    assert_equal(len(partial_files(path)), 0)


def test_save_creates_missing_folders() raises -> None:
    var path = _scratch("new/folder/image.png")
    _four_colours().save(path)
    assert_equal(Image.load(path).height(), 2)


def test_save_to_a_folder_raises_naming_the_file() raises -> None:
    var path = String(SCRATCH, "a-folder.png")
    makedirs(path, exist_ok=True)
    with assert_raises(
        contains=String(
            "Image.save: cannot replace the file (is a directory): ", path
        )
    ):
        _four_colours().save(path)
    assert_equal(len(partial_files(path)), 0)


def test_save_of_an_empty_image_raises() raises -> None:
    var path = _scratch("empty.png")
    with assert_raises(
        contains=String("Image.save: cannot write a PNG with no area: ", path)
    ):
        Image.solid(0, 3, Color.RED).save(path)
    assert_false(exists(path))
    assert_equal(len(partial_files(path)), 0)


def test_a_save_from_another_layout_is_refused() raises -> None:
    var image = _four_colours()
    var path = String("/nonexistent/a.png")
    var error = Slot(String())
    var ok = entry[_SaveImage, "create_image_save"]()(
        address(image), address(path), layout_of[Image]() + 1, error.address()
    )
    assert_false(ok)
    assert_equal(error^.take(), DIFFERENT_VERSION)
    _ = image^
    _ = path^


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
