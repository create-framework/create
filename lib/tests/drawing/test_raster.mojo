from std.math import abs, max, min
from std.testing import TestSuite, assert_equal, assert_true
from create.math import PI
from create.math.point import Point
from create.math.vector import Vector
from create.math.transform import Transform
from create.color.blend_mode import BlendMode
from create.color.color import Color, Color32
from create.drawing.gradient import Gradient, _DeviceMapping
from create.drawing._coverage import CoverageScratch, composite_coverage
from create.image._resample import _footprints
from create.drawing._raster import (
    FillPaint,
    _InsetShade,
    _PlacedShader,
    _over_lanes,
    _color_key,
    _kept,
    _silhouette,
    _tinted,
    _shade_span,
    blit_alpha,
    blit_alpha_mapped,
    blit_image_mapped,
    blend,
    blit_glyph,
    blit_image,
    fill_all,
    fill_convex,
    fill_pixels,
    fill_quad,
    fill_span,
    fill_triangle,
)
from create.text.font import _GlyphInfo
from create.drawing._clip import _ClipRows
from create.drawing._surface import MemorySurface, Surface
from create.drawing._image_mapping import image_mapping, mask_mapping
from create.image.image import Image
from create.image.pixel_buffer import PixelBuffer
from create.math.random import Random
from create.drawing._blur import BlurredMask, PlacedMask
from create.drawing._image_fill import _ImageFill, _TexelMapping
from create.image.image_scaling import ImageScaling
from create.color._lanes import _lanes_of_colors, _pixel
from create.drawing._shader_paint import _ShaderPaint
from create.image._source import _Source
from create.math._transform32 import _Transform32
from create.image.pixel import Pixel
from create.image.shader import Shader
from std.memory import ArcPointer


def _filled(width: Int, height: Int, c: Color) raises -> MemorySurface:
    var mem = MemorySurface(width, height)
    fill_all(mem.surface(), c)
    return mem^


def test_an_opaque_blend_stores_the_color_outright() raises -> None:
    var mem = _filled(2, 2, Color(10, 20, 30, 40))
    var surface = mem.surface()
    blend(surface, surface.offset(1, 1), Color(1, 2, 3, 255))
    assert_equal(mem.pixel(1, 1), Color(1, 2, 3, 255))


def test_a_fully_transparent_blend_is_a_no_op() raises -> None:
    var mem = _filled(2, 2, Color(10, 20, 30, 255))
    blend(mem.surface(), 0, Color(200, 200, 200, 0))
    assert_equal(mem.pixel(0, 0), Color(10, 20, 30, 255))


def test_a_partial_blend_composites_source_over() raises -> None:
    var dst = Color(0, 0, 0, 255)
    var src = Color(255, 100, 0, 128)
    var mem = _filled(1, 1, dst)
    blend(mem.surface(), 0, src)
    # Same arithmetic the raster path must not diverge from.
    assert_equal(mem.pixel(0, 0), src.over(dst))


def test_fill_all_covers_every_pixel() raises -> None:
    var mem = _filled(3, 2, Color.WHITE)
    for y in range(2):
        for x in range(3):
            assert_equal(
                mem.pixel(x, y),
                Color.WHITE,
                "pixel " + String(x) + "," + String(y),
            )


def test_fill_pixels_is_half_open() raises -> None:
    var mem = MemorySurface(4, 4)
    fill_pixels(mem.surface(), 1, 1, 3, 3, Color.WHITE)
    assert_equal(mem.pixel(1, 1), Color.WHITE)
    assert_equal(mem.pixel(2, 2), Color.WHITE)
    # x1/y1 are exclusive.
    assert_equal(mem.pixel(3, 3).alpha, 0)
    assert_equal(mem.pixel(0, 0).alpha, 0)


def test_fill_pixels_clips_at_every_edge() raises -> None:
    var mem = MemorySurface(4, 4)
    # Straddles all four edges at once; must neither crash nor wrap a row.
    fill_pixels(mem.surface(), -10, -10, 20, 20, Color.WHITE)
    for y in range(4):
        for x in range(4):
            assert_equal(
                mem.pixel(x, y),
                Color.WHITE,
                "pixel " + String(x) + "," + String(y),
            )

    var edge = MemorySurface(4, 4)
    fill_pixels(edge.surface(), -3, 0, 1, 4, Color.WHITE)
    for y in range(4):
        assert_equal(edge.pixel(0, y), Color.WHITE, "pixel 0," + String(y))
        # A wrapped row would light up the right-hand column.
        assert_equal(edge.pixel(3, y).alpha, 0, "pixel 3," + String(y))


def test_fill_pixels_wholly_outside_writes_nothing() raises -> None:
    var mem = MemorySurface(4, 4)
    fill_pixels(mem.surface(), 10, 10, 20, 20, Color.WHITE)
    fill_pixels(mem.surface(), -20, -20, -10, -10, Color.WHITE)
    for y in range(4):
        for x in range(4):
            assert_equal(
                mem.pixel(x, y).alpha, 0, "pixel " + String(x) + "," + String(y)
            )


def test_fill_triangle_covers_its_interior_not_its_outside() raises -> None:
    var mem = MemorySurface(8, 8)
    fill_triangle(mem.surface(), 0.0, 0.0, 6.0, 0.0, 0.0, 6.0, Color.WHITE)
    assert_equal(mem.pixel(1, 1), Color.WHITE)
    assert_equal(mem.pixel(0, 0), Color.WHITE)
    # Beyond the hypotenuse.
    assert_equal(mem.pixel(5, 5).alpha, 0)
    assert_equal(mem.pixel(7, 7).alpha, 0)


def test_fill_triangle_zero_height_paints_nothing() raises -> None:
    var mem = MemorySurface(8, 8)
    fill_triangle(mem.surface(), 1.0, 3.0, 6.0, 3.0, 2.0, 3.0, Color.WHITE)
    for row in range(8):
        for col in range(8):
            assert_equal(mem.pixel(col, row).alpha, 0)


def test_fill_triangle_zero_width_paints_nothing() raises -> None:
    var mem = MemorySurface(8, 8)
    fill_triangle(mem.surface(), 3.5, 1.0, 3.5, 6.0, 3.5, 3.0, Color.WHITE)
    for row in range(8):
        for col in range(8):
            assert_equal(mem.pixel(col, row).alpha, 0)


def test_triangles_sharing_an_edge_paint_each_pixel_once() raises -> None:
    # A square cut in four about its middle, its corners and its middle on
    # pixel corners and then on pixel centres, where every edge runs through
    # the centres of the pixels along it.
    var ink = Color(255, 255, 255, 128)
    for offset in [0.0, 0.5]:
        var lo = 2.0 + offset
        var hi = 12.0 + offset
        var middle = 7.0 + offset
        var xs: List[Float64] = [lo, hi, hi, lo]
        var ys: List[Float64] = [lo, lo, hi, hi]
        var mem = MemorySurface(16, 16)
        for i in range(4):
            var j = (i + 1) % 4
            fill_triangle(
                mem.surface(), xs[i], ys[i], xs[j], ys[j], middle, middle, ink
            )
        for row in range(16):
            for col in range(16):
                var inside = 2 <= row < 12 and 2 <= col < 12
                assert_equal(
                    mem.pixel(col, row).alpha,
                    UInt8(128 if inside else 0),
                    String("at ", col, ", ", row, " offset ", offset),
                )


def test_fill_triangle_collinear_vertices_do_not_crash() raises -> None:
    var mem = MemorySurface(8, 8)
    fill_triangle(mem.surface(), 0.0, 0.0, 3.0, 3.0, 6.0, 6.0, Color.WHITE)
    # A zero-area triangle: whatever it paints, it must not touch pixels far
    # off the line it degenerates to.
    assert_equal(mem.pixel(0, 7).alpha, 0)
    assert_equal(mem.pixel(7, 0).alpha, 0)


def test_fill_triangle_off_surface_vertices_clip_instead_of_crashing() raises -> (
    None
):
    var mem = MemorySurface(8, 8)
    # Left edge sits far off-surface at x = -20; the apex at (20, 4) is the
    # only row (y = 4) wide enough to reach all the way across the surface.
    fill_triangle(mem.surface(), -20.0, 2.0, 20.0, 4.0, -20.0, 6.0, Color.WHITE)
    assert_equal(mem.pixel(0, 4), Color.WHITE)
    assert_equal(mem.pixel(7, 4), Color.WHITE)
    assert_equal(mem.pixel(7, 7).alpha, 0)
    assert_equal(mem.pixel(0, 0).alpha, 0)


def _brute_triangle[
    o: Origin[mut=True]
](
    s: Surface[o],
    x1: Float64,
    y1: Float64,
    x2: Float64,
    y2: Float64,
    x3: Float64,
    y3: Float64,
    c: Color,
):
    """A per-pixel half-plane test, sampled at pixel centres: the reference
    `fill_triangle` is bounded against."""
    var W = s.width
    var H = s.height
    var min_x = max(Int(min(x1, min(x2, x3))), 0)
    var max_x = min(Int(max(x1, max(x2, x3))), W - 1)
    var min_y = max(Int(min(y1, min(y2, y3))), 0)
    var max_y = min(Int(max(y1, max(y2, y3))), H - 1)
    for row in range(min_y, max_y + 1):
        for col in range(min_x, max_x + 1):
            var x = Float64(col) + 0.5
            var y = Float64(row) + 0.5
            var d1 = (x2 - x1) * (y - y1) - (y2 - y1) * (x - x1)
            var d2 = (x3 - x2) * (y - y2) - (y3 - y2) * (x - x2)
            var d3 = (x1 - x3) * (y - y3) - (y1 - y3) * (x - x3)
            var has_neg = (d1 < 0.0) or (d2 < 0.0) or (d3 < 0.0)
            var has_pos = (d1 > 0.0) or (d2 > 0.0) or (d3 > 0.0)
            if not (has_neg and has_pos):
                blend(s, (row * W + col) * 4, c)


def _assert_dilation_bound(
    a: MemorySurface, b: MemorySurface, bound: Int
) raises:
    """Every ink pixel in `a` has an ink pixel in `b` within `bound` in
    Chebyshev distance, and vice versa: the same tolerance
    `test_gpu_parity.mojo` applies across backends."""
    var W = a.width
    var H = a.height
    for row in range(H):
        for col in range(W):
            if a.pixel(col, row).alpha > 0:
                var found = False
                for dy in range(-bound, bound + 1):
                    for dx in range(-bound, bound + 1):
                        var nx = col + dx
                        var ny = row + dy
                        if 0 <= nx < W and 0 <= ny < H:
                            if b.pixel(nx, ny).alpha > 0:
                                found = True
                assert_true(found)
            if b.pixel(col, row).alpha > 0:
                var found = False
                for dy in range(-bound, bound + 1):
                    for dx in range(-bound, bound + 1):
                        var nx = col + dx
                        var ny = row + dy
                        if 0 <= nx < W and 0 <= ny < H:
                            if a.pixel(nx, ny).alpha > 0:
                                found = True
                assert_true(found)


def test_fill_triangle_matches_a_half_plane_test_within_one_pixel() raises -> (
    None
):
    var triangles = List[
        Tuple[Float64, Float64, Float64, Float64, Float64, Float64]
    ]()
    triangles.append((2.0, 1.0, 15.0, 3.0, 5.0, 18.0))
    triangles.append((0.0, 0.0, 6.0, 0.0, 0.0, 6.0))
    triangles.append((3.0, 17.0, 19.0, 2.0, 1.0, 9.0))
    triangles.append((10.0, 10.0, 10.5, 20.0, 25.0, 15.0))
    triangles.append((-5.0, -5.0, 30.0, 4.0, -5.0, 30.0))
    for t in triangles:
        var got = MemorySurface(20, 20)
        var want = MemorySurface(20, 20)
        fill_triangle(
            got.surface(), t[0], t[1], t[2], t[3], t[4], t[5], Color.WHITE
        )
        _brute_triangle(
            want.surface(), t[0], t[1], t[2], t[3], t[4], t[5], Color.WHITE
        )
        _assert_dilation_bound(got, want, 1)


def test_blit_image_one_to_one() raises -> None:
    var sp = Image.solid(2, 2, Color(255, 0, 0))
    var mem = MemorySurface(4, 4)
    blit_image(
        mem.surface(),
        sp._pixels[].unsafe_ptr(),
        sp.width(),
        sp.height(),
        1,
        1,
        2,
        2,
    )
    assert_equal(mem.pixel(1, 1), Color(255, 0, 0, 255))
    assert_equal(mem.pixel(2, 2), Color(255, 0, 0, 255))
    assert_equal(mem.pixel(0, 0).alpha, 0)
    assert_equal(mem.pixel(3, 3).alpha, 0)


def _turned_blit(grid: Int) raises -> MemorySurface:
    """A solid white 20x20 image turned half a radian, centred on a 40x40
    transparent surface, its edges sampled on a `grid` x `grid` grid."""
    var sp = Image.solid(2, 2, Color.WHITE)
    var mem = MemorySurface(40, 40)
    blit_image_mapped(
        mem.surface(),
        sp._pixels[].unsafe_ptr(),
        sp.width(),
        sp.height(),
        image_mapping(
            Transform(translation=Vector(20.0, 20.0)) @ Transform(rotation=0.5),
            0.0,
            0.0,
            20.0,
            20.0,
            2,
            2,
        ),
        grid=grid,
    )
    return mem^


def test_a_turned_image_is_hard_edged_without_antialiasing() raises -> None:
    var mem = _turned_blit(1)
    for y in range(40):
        for x in range(40):
            var a = mem.pixel(x, y).alpha
            assert_true(a == 0 or a == 255, "a partly covered pixel")


def test_a_turned_image_antialiases_its_edge() raises -> None:
    var mem = _turned_blit(4)
    var partial = 0
    var mass = 0
    for y in range(40):
        for x in range(40):
            var a = Int(mem.pixel(x, y).alpha)
            mass += a
            if a != 0 and a != 255:
                partial += 1
    assert_true(partial > 40, "the edge isn't antialiased")
    assert_equal(mem.pixel(20, 20), Color.WHITE)
    # The covered area is the image's 400 pixels, within the grid's
    # rounding along its 80-pixel rim.
    assert_true(abs(mass - 400 * 255) < 80 * 255 // 4, "wrong coverage")


def test_blit_image_downscale_keeps_both_halves() raises -> None:
    var sp = PixelBuffer(4, 4)
    var ptr = sp._data.unsafe_ptr()
    # Left half red, right half blue — a downscale must keep both halves.
    for row in range(4):
        for col in range(4):
            var off = (row * 4 + col) * 4
            ptr[unsafe_offset=off] = 255 if col < 2 else 0
            ptr[unsafe_offset=off + 1] = 0
            ptr[unsafe_offset=off + 2] = 0 if col < 2 else 255
            ptr[unsafe_offset=off + 3] = 255
    var mem = MemorySurface(4, 4)
    blit_image(
        mem.surface(),
        sp._data.unsafe_ptr(),
        sp.width(),
        sp.height(),
        0,
        0,
        2,
        2,
    )
    assert_equal(mem.pixel(0, 0), Color(255, 0, 0, 255))
    assert_equal(mem.pixel(1, 0), Color(0, 0, 255, 255))
    assert_equal(mem.pixel(0, 2).alpha, 0)


def _stripes(width: Int, height: Int) raises -> PixelBuffer:
    """Opaque red and blue columns in turn, starting with red."""
    var sp = PixelBuffer(width, height)
    var ptr = sp._data.unsafe_ptr()
    for row in range(height):
        for col in range(width):
            var off = (row * width + col) * 4
            ptr[unsafe_offset=off] = 255 if col % 2 == 0 else 0
            ptr[unsafe_offset=off + 2] = 0 if col % 2 == 0 else 255
            ptr[unsafe_offset=off + 3] = 255
    return sp^


def test_blit_image_downscale_averages_the_texels_a_pixel_covers() raises -> (
    None
):
    # Each pixel covers one red and one blue column: it shows their mix,
    # rather than whichever column its corner lands on.
    var sp = _stripes(8, 2)
    var mem = MemorySurface(4, 1)
    blit_image(
        mem.surface(),
        sp._data.unsafe_ptr(),
        sp.width(),
        sp.height(),
        0,
        0,
        4,
        1,
    )
    for x in range(4):
        assert_equal(mem.pixel(x, 0), Color(128, 0, 128, 255))


def test_blit_image_downscale_averages_alpha_without_darkening() raises -> None:
    # Opaque white beside transparent black: half as opaque, still white.
    var sp = PixelBuffer(2, 1)
    var ptr = sp._data.unsafe_ptr()
    for i in range(4):
        ptr[unsafe_offset=i] = 255
    var mem = MemorySurface(1, 1)
    blit_image(mem.surface(), sp._data.unsafe_ptr(), 2, 1, 0, 0, 1, 1)
    assert_equal(mem.pixel(0, 0), Color(255, 255, 255, 128))


def test_a_mirrored_downscale_averages_too() raises -> None:
    var sp = _stripes(8, 2)
    var mem = MemorySurface(4, 1)
    blit_image_mapped(
        mem.surface(),
        sp._data.unsafe_ptr(),
        sp.width(),
        sp.height(),
        image_mapping(
            Transform(translation=Vector(2.0, 0.5), scale_x=-1.0, scale_y=1.0),
            0.0,
            0.0,
            4.0,
            1.0,
            8,
            2,
        ),
    )
    for x in range(4):
        assert_equal(mem.pixel(x, 0), Color(128, 0, 128, 255))


def test_a_turned_image_at_its_size_keeps_one_texel_a_pixel() raises -> None:
    var mem = _turned_blit(1)
    # Solid white inside, untouched by any averaging.
    assert_equal(mem.pixel(20, 20), Color.WHITE)


def test_blit_image_skips_transparent_source_pixels() raises -> None:
    var sp = PixelBuffer(2, 1)
    var ptr = sp._data.unsafe_ptr()
    ptr[unsafe_offset=0] = 255
    ptr[unsafe_offset=3] = 255  # opaque red
    ptr[unsafe_offset=7] = 0  # fully transparent
    var mem = _filled(2, 1, Color(9, 9, 9, 255))
    blit_image(
        mem.surface(),
        sp._data.unsafe_ptr(),
        sp.width(),
        sp.height(),
        0,
        0,
        2,
        1,
    )
    assert_equal(mem.pixel(0, 0), Color(255, 0, 0, 255))
    assert_equal(mem.pixel(1, 0), Color(9, 9, 9, 255))


def test_blit_image_silhouette_paints_its_colour() raises -> None:
    var sp = PixelBuffer(3, 1)
    var ptr = sp._data.unsafe_ptr()
    ptr[unsafe_offset=0] = 255
    ptr[unsafe_offset=3] = 255  # opaque red
    ptr[unsafe_offset=5] = 255
    ptr[unsafe_offset=7] = 128  # half-transparent green
    ptr[unsafe_offset=11] = 0  # fully transparent
    var mem = _filled(3, 1, Color(0, 0, 0, 255))
    blit_image(
        mem.surface(),
        sp._data.unsafe_ptr(),
        sp.width(),
        sp.height(),
        0,
        0,
        3,
        1,
        silhouette=Color(0, 0, 200, 255),
    )
    # The silhouette's colour, never the texel's; its alpha scaled by the
    # texel's.
    assert_equal(mem.pixel(0, 0), Color(0, 0, 200, 255))
    assert_equal(mem.pixel(1, 0).red, 0)
    assert_equal(mem.pixel(1, 0).green, 0)
    assert_true(mem.pixel(1, 0).blue >= 99 and mem.pixel(1, 0).blue <= 101)
    assert_equal(mem.pixel(2, 0), Color(0, 0, 0, 255))


def test_blit_image_multiplies_every_texel_by_the_tint() raises -> None:
    var sp = Image.solid(1, 1, Color(200, 100, 255))
    var mem = _filled(1, 1, Color(0, 0, 0, 255))
    blit_image(
        mem.surface(),
        sp._pixels[].unsafe_ptr(),
        1,
        1,
        0,
        0,
        1,
        1,
        tint=Color(255, 128, 0, 255),
    )
    assert_equal(mem.pixel(0, 0), Color(200, 50, 0, 255))


def test_blit_image_clips_against_every_edge() raises -> None:
    var sp = Image.solid(4, 4, Color(255, 255, 255))
    var mem = MemorySurface(4, 4)
    # Anchored off the top-left: only the bottom-right quarter lands.
    blit_image(
        mem.surface(),
        sp._pixels[].unsafe_ptr(),
        sp.width(),
        sp.height(),
        -2,
        -2,
        4,
        4,
    )
    assert_equal(mem.pixel(0, 0), Color.WHITE)
    assert_equal(mem.pixel(1, 1), Color.WHITE)
    assert_equal(mem.pixel(2, 2).alpha, 0)

    var far = MemorySurface(4, 4)
    blit_image(
        far.surface(),
        sp._pixels[].unsafe_ptr(),
        sp.width(),
        sp.height(),
        3,
        3,
        4,
        4,
    )
    assert_equal(far.pixel(3, 3), Color.WHITE)
    # A wrapped row would light up column 0.
    assert_equal(far.pixel(0, 3).alpha, 0)


def _glyph(width: Int, height: Int, coverage: UInt8) raises -> _GlyphInfo:
    var g = _GlyphInfo(width, height, 0, 0, width)
    var p = g.pixels.unsafe_ptr()
    for i in range(width * height):
        p[unsafe_offset=i] = coverage
    return g^


def test_blit_glyph_scales_the_fill_alpha_by_coverage() raises -> None:
    var g = _glyph(2, 2, 128)
    var mem = _filled(4, 4, Color(0, 0, 0, 255))
    blit_glyph(mem.surface(), g, 1, 1, Color(255, 255, 255, 255))
    # cov 128 of an opaque white fill: half-strength, composited over black.
    var expected = Color(255, 255, 255, UInt8(128 * 255 // 255)).over(
        Color(0, 0, 0, 255)
    )
    assert_equal(mem.pixel(1, 1), expected)
    assert_equal(mem.pixel(0, 0), Color(0, 0, 0, 255))


def test_blit_glyph_skips_zero_coverage() raises -> None:
    var g = _glyph(2, 2, 0)
    var mem = _filled(2, 2, Color(7, 7, 7, 255))
    blit_glyph(mem.surface(), g, 0, 0, Color.WHITE)
    assert_equal(mem.pixel(0, 0), Color(7, 7, 7, 255))


def test_blit_glyph_clips_against_the_surface() raises -> None:
    var g = _glyph(4, 4, 255)
    var mem = MemorySurface(4, 4)
    blit_glyph(mem.surface(), g, -2, -2, Color.WHITE)
    assert_equal(mem.pixel(0, 0), Color.WHITE)
    assert_equal(mem.pixel(1, 1), Color.WHITE)
    assert_equal(mem.pixel(2, 2).alpha, 0)

    var far = MemorySurface(4, 4)
    blit_glyph(far.surface(), g, 3, 3, Color.WHITE)
    assert_equal(far.pixel(3, 3), Color.WHITE)
    assert_equal(far.pixel(0, 3).alpha, 0)


def _blend_span_reference(
    mut mem: MemorySurface, x0: Int, count: Int, y: Int, c: Color
) raises:
    """The per-pixel loop `fill_span` replaces, kept here as the ground truth
    its output must still match byte-for-byte."""
    var s = mem.surface()
    for i in range(count):
        blend(s, (y * mem.width + x0 + i) * 4, c)


def test_fill_span_is_half_open() raises -> None:
    var mem = MemorySurface(4, 4)
    fill_span(mem.surface(), (1 * 4 + 1) * 4, 2, Color.WHITE)
    assert_equal(mem.pixel(1, 1), Color.WHITE)
    assert_equal(mem.pixel(2, 1), Color.WHITE)
    assert_equal(mem.pixel(3, 1).alpha, 0)
    assert_equal(mem.pixel(0, 1).alpha, 0)


def test_fill_span_opaque_matches_blend() raises -> None:
    var mem = MemorySurface(6, 1)
    var expected = MemorySurface(6, 1)
    fill_span(mem.surface(), 4, 4, Color(10, 20, 30, 255))
    _blend_span_reference(expected, 1, 4, 0, Color(10, 20, 30, 255))
    for x in range(6):
        assert_equal(
            mem.pixel(x, 0), expected.pixel(x, 0), "pixel " + String(x)
        )


def test_fill_span_alpha_matches_blend() raises -> None:
    var mem = _filled(6, 1, Color(5, 6, 7, 255))
    var expected = _filled(6, 1, Color(5, 6, 7, 255))
    fill_span(mem.surface(), 4, 4, Color(200, 100, 0, 128))
    _blend_span_reference(expected, 1, 4, 0, Color(200, 100, 0, 128))
    for x in range(6):
        assert_equal(
            mem.pixel(x, 0), expected.pixel(x, 0), "pixel " + String(x)
        )


def test_fill_span_with_zero_alpha_is_a_no_op() raises -> None:
    var mem = _filled(3, 1, Color(1, 2, 3, 255))
    fill_span(mem.surface(), 0, 3, Color(200, 200, 200, 0))
    for x in range(3):
        assert_equal(mem.pixel(x, 0), Color(1, 2, 3, 255))


def test_fill_span_alpha_matches_over_exhaustively() raises -> None:
    """Every 8-bit alpha value must blend identically through the SIMD span
    path and through `Color.over` — not just the handful of values the other
    tests happen to exercise. `fill_span` widens to `uint32` lanes with the
    source alpha lane set to 255 rather than `c.alpha`; this is the test that
    the resulting `(src*a + dst*ia) // 255` agrees with `Color.over`'s
    scalar formula at every value, including the a=0 and a=255 edges routed
    through different branches entirely.
    """
    var dst = Color(200, 150, 50, 255)
    var src_rgb = Color(10, 90, 180, 0)
    for a in range(256):
        var c = Color(src_rgb.red, src_rgb.green, src_rgb.blue, UInt8(a))
        var expected = c.over(dst)
        var mem = _filled(4, 1, dst)
        fill_span(mem.surface(), 0, 4, c)
        for x in range(4):
            assert_equal(mem.pixel(x, 0), expected, "alpha " + String(a))


def test_fill_span_over_translucent_pixels_matches_over() raises -> None:
    # Opaque, transparent, and translucent pixels in one run of four and a
    # tail: each must take what `Color.over` gives it.
    var under = [
        Color(200, 150, 50, 255),
        Color(0, 0, 0, 0),
        Color(10, 200, 90, 255),
        Color(90, 10, 200, 100),
        Color(0, 0, 0, 0),
        Color(30, 60, 90, 255),
    ]
    var c = Color(255, 255, 255, 128)
    var mem = MemorySurface(len(under), 1)
    for x in range(len(under)):
        blend(mem.surface(), x * 4, under[x])
    fill_span(mem.surface(), 0, len(under), c)
    for x in range(len(under)):
        assert_equal(mem.pixel(x, 0), c.over(under[x]), "pixel " + String(x))
    # Over transparent, the colour is kept rather than darkened.
    assert_equal(mem.pixel(1, 0), c)


def test_fill_all_matches_the_reference_blend_loop() raises -> None:
    var opaque = _filled(5, 5, Color(9, 8, 7, 255))
    var ref_opaque = MemorySurface(5, 5)
    _blend_span_reference(ref_opaque, 0, 25, 0, Color(9, 8, 7, 255))
    for i in range(25):
        assert_equal(
            opaque.pixel(i % 5, i // 5), ref_opaque.pixel(i % 5, i // 5)
        )

    var alpha = _filled(5, 5, Color(9, 8, 7, 128))
    var ref_alpha = MemorySurface(5, 5)
    _blend_span_reference(ref_alpha, 0, 25, 0, Color(9, 8, 7, 128))
    for i in range(25):
        assert_equal(alpha.pixel(i % 5, i // 5), ref_alpha.pixel(i % 5, i // 5))


def test_fill_pixels_matches_the_reference_blend_loop() raises -> None:
    var mem = MemorySurface(8, 8)
    var expected = MemorySurface(8, 8)
    var c = Color(50, 60, 70, 90)
    fill_pixels(mem.surface(), 2, 2, 6, 6, c)
    for y in range(2, 6):
        _blend_span_reference(expected, 2, 4, y, c)
    for y in range(8):
        for x in range(8):
            assert_equal(
                mem.pixel(x, y),
                expected.pixel(x, y),
                "pixel " + String(x) + "," + String(y),
            )


def _assert_rows(
    mem: MemorySurface, painted: List[Bool], c: Color, other: Color
) raises:
    """Every pixel of each row is `c` where `painted` says so, else
    `other`."""
    for y in range(mem.height):
        for x in range(mem.width):
            assert_equal(
                mem.pixel(x, y),
                c if painted[y] else other,
                "pixel " + String(x) + "," + String(y),
            )


def test_a_window_cuts_a_run_across_its_edges() raises -> None:
    # One run from the first pixel through every row: only rows 1 and 2
    # are in the window.
    var mem = _filled(4, 4, Color.BLACK)
    fill_span(mem.surface()._within_rows(1, 3), 0, 16, Color.WHITE)
    _assert_rows(mem, [False, True, True, False], Color.WHITE, Color.BLACK)


def test_a_window_cuts_a_run_starting_inside_it() raises -> None:
    # From the middle of row 1 to the middle of row 3, with rows [1, 3)
    # in the window: the run's head and its tail beyond row 2 are dropped.
    var mem = _filled(4, 4, Color.BLACK)
    fill_span(mem.surface()._within_rows(1, 3), (4 + 2) * 4, 8, Color.WHITE)
    for x in range(4):
        assert_equal(mem.pixel(x, 0), Color.BLACK)
        assert_equal(mem.pixel(x, 1), Color.WHITE if x >= 2 else Color.BLACK)
        assert_equal(mem.pixel(x, 2), Color.WHITE)
        assert_equal(mem.pixel(x, 3), Color.BLACK)


def test_fill_all_on_a_window_fills_only_its_rows() raises -> None:
    var mem = _filled(3, 5, Color.BLACK)
    fill_all(mem.surface()._within_rows(2, 4), Color(200, 100, 0, 128))
    _assert_rows(
        mem,
        [False, False, True, True, False],
        Color(200, 100, 0, 128).over(Color.BLACK),
        Color.BLACK,
    )


def test_a_blend_outside_the_window_writes_nothing() raises -> None:
    var mem = _filled(2, 4, Color.BLACK)
    var s = mem.surface()._within_rows(1, 3)
    for y in range(4):
        for x in range(2):
            blend(s, s.offset(x, y), Color.WHITE)
    _assert_rows(mem, [False, True, True, False], Color.WHITE, Color.BLACK)


def test_a_windowed_clipped_surface_honours_both() raises -> None:
    # The clip keeps columns 0 and 1 of every row; the window rows 1 and 2.
    var runs = List[Int]()
    for row in range(4):
        runs.extend([row, 0, 2, 0])
    var rows = _ClipRows(runs, 4, 4, invert=False)
    var mem = _filled(4, 4, Color.BLACK)
    var s = (
        mem.surface()
        ._with_clip(Pointer(to=rows).unsafe_origin_cast[MutUntrackedOrigin]())
        ._within_rows(1, 3)
    )
    fill_all(s, Color.WHITE)
    for y in range(4):
        blend(s, s.offset(3, y), Color.RED)  # clipped away in every row
    for y in range(4):
        for x in range(4):
            var kept = y >= 1 and y < 3 and x < 2
            assert_equal(
                mem.pixel(x, y),
                Color.WHITE if kept else Color.BLACK,
                "pixel " + String(x) + "," + String(y),
            )
    _ = rows^


def test_a_window_is_cut_to_the_surface() raises -> None:
    var mem = MemorySurface(3, 4)
    var whole = mem.surface()._within_rows(-5, 100)
    assert_equal(whole._row_lo, 0)
    assert_equal(whole._row_hi, 4)
    var empty = mem.surface()._within_rows(3, 1)
    assert_equal(empty._row_lo, 3)
    assert_equal(empty._row_hi, 3)
    fill_all(empty, Color.WHITE)
    for i in range(12):
        assert_equal(mem.pixel(i % 3, i // 3).alpha, 0)


def test_a_window_of_the_whole_surface_changes_nothing() raises -> None:
    var plain = _filled(5, 5, Color(9, 8, 7, 255))
    var windowed = _filled(5, 5, Color(9, 8, 7, 255))
    var c = Color(50, 60, 70, 90)
    fill_all(plain.surface(), c)
    fill_all(windowed.surface()._within_rows(0, 5), c)
    fill_pixels(plain.surface(), 1, 1, 4, 4, Color.WHITE)
    fill_pixels(windowed.surface()._within_rows(0, 5), 1, 1, 4, 4, Color.WHITE)
    for i in range(25):
        assert_equal(windowed.pixel(i % 5, i // 5), plain.pixel(i % 5, i // 5))


def _assert_window(
    whole: MemorySurface, part: MemorySurface, lo: Int, hi: Int
) raises:
    """`part`, drawn through the window of rows `[lo, hi)`, is `whole`
    inside it and untouched (transparent) outside it."""
    var inside = 0
    for y in range(whole.height):
        for x in range(whole.width):
            var at = "pixel " + String(x) + "," + String(y)
            if y >= lo and y < hi:
                assert_equal(part.pixel(x, y), whole.pixel(x, y), at)
                if whole.pixel(x, y).alpha > 0:
                    inside += 1
            else:
                assert_equal(part.pixel(x, y).alpha, 0, at)
    assert_true(inside > 0, "nothing drawn inside the window")


def test_an_image_blit_keeps_to_the_window() raises -> None:
    var sp = Image.solid(8, 8, Color(255, 0, 0))
    # One to one, and drawn smaller, which averages texels.
    for size in [8, 3]:
        var whole = MemorySurface(10, 10)
        var part = MemorySurface(10, 10)
        for i in range(2):
            ref mem = whole if i == 0 else part
            var s = mem.surface()
            if i == 1:
                s = s._within_rows(3, 6)
            blit_image(s, sp._pixels[].unsafe_ptr(), 8, 8, 1, 1, size, size)
        _assert_window(whole, part, 3, 6)


def test_a_turned_image_blit_keeps_to_the_window() raises -> None:
    var sp = Image.solid(2, 2, Color.WHITE)
    var mapping = image_mapping(
        Transform(translation=Vector(20.0, 20.0)) @ Transform(rotation=0.5),
        0.0,
        0.0,
        20.0,
        20.0,
        2,
        2,
    )
    var whole = MemorySurface(40, 40)
    var part = MemorySurface(40, 40)
    blit_image_mapped(
        whole.surface(), sp._pixels[].unsafe_ptr(), 2, 2, mapping, grid=4
    )
    blit_image_mapped(
        part.surface()._within_rows(13, 27),
        sp._pixels[].unsafe_ptr(),
        2,
        2,
        mapping,
        grid=4,
    )
    _assert_window(whole, part, 13, 27)


def test_a_glyph_keeps_to_the_window() raises -> None:
    var g = _glyph(6, 6, 200)
    var whole = MemorySurface(8, 8)
    var part = MemorySurface(8, 8)
    blit_glyph(whole.surface(), g, 1, 1, Color.WHITE)
    blit_glyph(part.surface()._within_rows(2, 5), g, 1, 1, Color.WHITE)
    _assert_window(whole, part, 2, 5)


def test_a_turned_glyph_keeps_to_the_window() raises -> None:
    var g = _glyph(6, 6, 200)
    var mapping = mask_mapping(
        Transform(translation=Vector(10.0, 10.0)) @ Transform(rotation=0.7),
        -3,
        -3,
        6,
        6,
    )
    var whole = MemorySurface(20, 20)
    var part = MemorySurface(20, 20)
    blit_alpha_mapped(
        whole.surface(), g.pixels.unsafe_ptr(), 6, 6, mapping, Color.WHITE
    )
    blit_alpha_mapped(
        part.surface()._within_rows(8, 12),
        g.pixels.unsafe_ptr(),
        6,
        6,
        mapping,
        Color.WHITE,
    )
    _assert_window(whole, part, 8, 12)


def _clip_in_runs(width: Int, height: Int, run: Int, cover: Int) -> _ClipRows:
    """A clip that keeps `cover` of every pixel, each row cut into runs `run`
    pixels long. A blit paints a run of fewer than four pixels one at a time,
    so runs of 1 are what a run of any other length must match."""
    var clip = _ClipRows(height)
    clip.starts.clear()
    for _ in range(height):
        clip.starts.append(len(clip.covers))
        for x in range(0, width, run):
            clip.spans.extend([x, min(x + run, width)])
            clip.covers.append(cover)
    clip.starts.append(len(clip.covers))
    return clip^


def test_turned_blits_four_at_a_time_match_one_at_a_time() raises -> None:
    # Unclipped, a turned image or glyph composites four pixels at a time;
    # through a clip in runs of one pixel, one at a time. Both paint the
    # same pixels, over opaque, translucent, and transparent ones, in every
    # mode, for an image drawn larger and smaller than its size, tinted, as
    # a silhouette, and with its edge antialiased.
    var bytes: List[UInt8] = [
        255, 0, 0, 255,   0, 255, 0, 128,   0, 0, 255, 0,
        255, 255, 255, 200,   10, 200, 90, 255,   250, 128, 3, 60,
    ]  # fmt: skip
    var image = Image.from_rgba(3, 2, bytes)
    var src = image._pixels[].unsafe_ptr()
    var glyph = _glyph(6, 5, 0)
    for i in range(6 * 5):
        glyph.pixels[i] = UInt8(i * 37 % 256)
    var width = 24
    var height = 20
    var clip = _clip_in_runs(width, height, run=1, cover=255)
    var turn = Transform(translation=Vector(12.0, 10.0)) @ Transform(
        rotation=0.5
    )
    var images = [
        image_mapping(turn, 0.0, 0.0, 16.0, 11.0, 3, 2),
        image_mapping(turn, 0.0, 0.0, 2.0, 1.5, 3, 2),
    ]
    for mode in _modes():
        for m in range(len(images)):
            for grid in [1, 4]:
                for look in range(4):
                    var scaling = ImageScaling.SMOOTH
                    if look == 3:
                        scaling = ImageScaling.SHARP
                    var silhouette = Optional[Color](None)
                    var tint = Color.WHITE
                    if look == 1:
                        tint = Color(255, 128, 60, 170)
                    elif look == 2:
                        silhouette = Color(20, 40, 250, 200)
                    var got = _mixed_under(width, height)
                    var want = _mixed_under(width, height)
                    blit_image_mapped(
                        got.surface()._with_blend_mode(mode),
                        src,
                        3,
                        2,
                        images[m],
                        silhouette,
                        tint,
                        grid,
                        scaling,
                    )
                    blit_image_mapped(
                        want.surface()
                        ._with_blend_mode(mode)
                        ._with_clip(
                            Pointer(to=clip).unsafe_origin_cast[
                                MutUntrackedOrigin
                            ]()
                        ),
                        src,
                        3,
                        2,
                        images[m],
                        silhouette,
                        tint,
                        grid,
                        scaling,
                    )
                    _assert_same(got, want, String("image ", m, " ", mode))
        var got = _mixed_under(width, height)
        var want = _mixed_under(width, height)
        var mask = mask_mapping(turn, -3, -2, 6, 5)
        var c = Color(240, 200, 30, 210)
        blit_alpha_mapped(
            got.surface()._with_blend_mode(mode),
            glyph.pixels.unsafe_ptr(),
            6,
            5,
            mask,
            c,
        )
        blit_alpha_mapped(
            want.surface()
            ._with_blend_mode(mode)
            ._with_clip(
                Pointer(to=clip).unsafe_origin_cast[MutUntrackedOrigin]()
            ),
            glyph.pixels.unsafe_ptr(),
            6,
            5,
            mask,
            c,
        )
        _assert_same(got, want, String("glyph ", mode))
    _ = clip^


def test_blits_through_a_clip_match_one_pixel_at_a_time() raises -> None:
    # Each blit through a clip that keeps all of a pixel or a part of it, in
    # runs of 1, 7, and 24 pixels: the image at its size, enlarged, shrunk, and
    # turned, and a mask upright and turned. A run is painted four pixels at a
    # time, and must give what one at a time does, in every mode.
    var bytes = List[UInt8]()
    for i in range(9 * 7):
        bytes.extend(
            [
                UInt8(i * 41 % 256),
                UInt8(i * 97 % 256),
                UInt8(i * 13 % 256),
                UInt8(255 if i % 3 else i * 29 % 256),
            ]
        )
    var image = Image.from_rgba(9, 7, bytes)
    var src = image._pixels[].unsafe_ptr()
    var glyph = _glyph(9, 7, 0)
    for i in range(9 * 7):
        glyph.pixels[i] = UInt8(i * 37 % 256)
    var width = 24
    var height = 20
    var turn = Transform(translation=Vector(12.0, 10.0)) @ Transform(
        rotation=0.5
    )

    def paint(kind: Int, s: Surface[_]) {imm}:
        var tint = Color(255, 200, 90, 220)
        if kind == 0:
            blit_image(s, src, 9, 7, 5, 4, 9, 7)
        elif kind == 1:
            blit_image(s, src, 9, 7, -3, 2, 25, 15, tint=tint)
        elif kind == 2:
            blit_image(s, src, 9, 7, 6, 5, 7, 5, silhouette=tint)
        elif kind == 3:
            var at = image_mapping(turn, 0.0, 0.0, 18.0, 14.0, 9, 7)
            blit_image_mapped(s, src, 9, 7, at, grid=4)
        elif kind == 4:
            blit_alpha(s, glyph.pixels.unsafe_ptr(), 9, 7, 5, 4, tint)
        elif kind == 5:
            blit_image(s, src, 9, 7, -3, 2, 25, 15, scaling=ImageScaling.SHARP)
        elif kind == 6:
            blit_image(s, src, 9, 7, -3, 5, 25, 5, tint=tint)
        else:
            var at = mask_mapping(turn, -4, -3, 9, 7)
            blit_alpha_mapped(s, glyph.pixels.unsafe_ptr(), 9, 7, at, tint)

    for cover in [255, 90]:
        var single = _clip_in_runs(width, height, run=1, cover=cover)
        for run in [7, 24]:
            var clip = _clip_in_runs(width, height, run=run, cover=cover)
            for mode in _modes():
                for kind in range(8):
                    var got = _mixed_under(width, height)
                    var want = _mixed_under(width, height)
                    paint(
                        kind,
                        got.surface()
                        ._with_blend_mode(mode)
                        ._with_clip(
                            Pointer(to=clip).unsafe_origin_cast[
                                MutUntrackedOrigin
                            ]()
                        ),
                    )
                    paint(
                        kind,
                        want.surface()
                        ._with_blend_mode(mode)
                        ._with_clip(
                            Pointer(to=single).unsafe_origin_cast[
                                MutUntrackedOrigin
                            ]()
                        ),
                    )
                    _assert_same(
                        got,
                        want,
                        String("blit ", kind, " ", mode, " cover ", cover),
                    )
            _ = clip^
        _ = single^


def test_a_blit_leaves_what_its_clip_drops() raises -> None:
    # Two runs a row, with a gap of 6 pixels between them that no blit paints.
    var clip = _ClipRows(8)
    clip.starts.clear()
    for _ in range(8):
        clip.starts.append(len(clip.covers))
        clip.spans.extend([2, 7, 13, 18])
        clip.covers.extend([255, 255])
    clip.starts.append(len(clip.covers))
    var bytes = List[UInt8](length=20 * 8 * 4, fill=255)
    for turned in [False, True]:
        var got = MemorySurface(20, 8)
        var s = got.surface()._with_clip(
            Pointer(to=clip).unsafe_origin_cast[MutUntrackedOrigin]()
        )
        if turned:
            var half = Transform(translation=Vector(10.0, 4.0)) @ Transform(
                rotation=PI
            )
            var at = image_mapping(half, 0.0, 0.0, 20.0, 8.0, 20, 8)
            blit_image_mapped(s, bytes.unsafe_ptr(), 20, 8, at)
        else:
            blit_image(s, bytes.unsafe_ptr(), 20, 8, 0, 0, 20, 8)
        for y in range(8):
            for x in range(20):
                var kept = (x >= 2 and x < 7) or (x >= 13 and x < 18)
                assert_equal(
                    got.pixel(x, y),
                    Color.WHITE if kept else Color.TRANSPARENT,
                    String("pixel (", x, ", ", y, "), turned ", turned),
                )
    _ = clip^


def _assert_same(
    got: MemorySurface, want: MemorySurface, label: String
) raises -> None:
    for y in range(got.height):
        for x in range(got.width):
            assert_equal(
                got.pixel(x, y),
                want.pixel(x, y),
                String(label, " pixel ", x, ",", y),
            )


def _recorded_rows(runs: List[Int]) -> List[Int]:
    """The distinct rows of `runs`, `(row, lo, hi, key)` quadruples, in the
    order first recorded."""
    var rows = List[Int]()
    for i in range(0, len(runs), 4):
        if runs[i] not in rows:
            rows.append(runs[i])
    return rows^


def test_the_rasterisers_record_only_the_windows_rows() raises -> None:
    # A shape antialiased in a window is recorded on a finer surface
    # windowed likewise, so its rows outside the window cost nothing.
    var mem = MemorySurface(8, 8)
    var runs = List[Int]()
    var recorder = Pointer(to=runs).unsafe_origin_cast[MutUntrackedOrigin]()
    var s = mem.surface()._recording_into(recorder)._within_rows(2, 5)
    var window: List[Int] = [2, 3, 4]
    # A gradient, which is recorded as it comes rather than cut to the
    # window as a colour is, so only the rasteriser's own rows count.
    var zero = SIMD[DType.float64, 4](0)
    var paint = FillPaint(
        Gradient.linear(Color.RED, Color.BLUE),
        _DeviceMapping(zero, zero, False),
    )
    fill_pixels(s, 0, 0, 8, 8, paint)
    assert_equal(_recorded_rows(runs), window, "fill_pixels")
    runs.clear()
    var qx = Array[Float64, 4](fill=0.0)
    var qy = Array[Float64, 4](fill=0.0)
    qx[1] = 8.0
    qx[2] = 8.0
    qy[2] = 8.0
    qy[3] = 8.0
    fill_quad(s, qx, qy, paint)
    assert_equal(_recorded_rows(runs), window, "fill_quad")
    runs.clear()
    var corners: List[Point] = [Point(0, 0), Point(8, 0), Point(4, 8)]
    fill_convex(s, corners, paint)
    assert_equal(_recorded_rows(runs), window, "fill_convex")
    runs.clear()
    fill_triangle(s, 0, 0, 8, 0, 4, 8, paint)
    assert_equal(_recorded_rows(runs), window, "fill_triangle")
    _ = runs^


def _covered_corner(with_blue_below: Bool) raises -> Color:
    """Pixel (0, 0) with 2 of its 16 samples covered in red, on a grid of
    4, and a blue run two pixel rows down when `with_blue_below`."""
    var mem = MemorySurface(4, 4)
    var runs: List[Int] = [0, 0, 2, _color_key(Color.RED)]
    if with_blue_below:
        runs += [8, 0, 16, _color_key(Color.BLUE)]
    var scratch = CoverageScratch()
    composite_coverage(
        mem.surface(), runs, 4, FillPaint(Color.TRANSPARENT), scratch
    )
    return mem.pixel(0, 0)


def test_a_pixel_one_paint_covers_ignores_the_shapes_other_paints() raises -> (
    None
):
    # So a window of rows that leaves out the blue row draws it the same.
    var red = Color(255, 0, 0, 32)  # 255 * 2 / 16, rounded
    assert_equal(_covered_corner(False), red)
    assert_equal(_covered_corner(True), red)


def _modes() -> List[BlendMode]:
    return [
        BlendMode.NORMAL,
        BlendMode.ADD,
        BlendMode.MULTIPLY,
        BlendMode.SUBTRACT,
        BlendMode.SCREEN,
    ]


def _mixed_under(width: Int, height: Int = 1) raises -> MemorySurface:
    """`width` by `height` pixels, opaque, translucent, and transparent mixed,
    so a group of four is sometimes all opaque and sometimes not."""
    var under = [
        Color(200, 150, 50, 255),
        Color(10, 200, 90, 255),
        Color(30, 60, 90, 255),
        Color(90, 10, 200, 255),
        Color(0, 0, 0, 0),
        Color(90, 10, 200, 100),
        Color(220, 220, 20, 255),
        Color(5, 5, 5, 255),
        Color(60, 120, 180, 255),
        Color(250, 128, 3, 200),
        Color(128, 128, 128, 255),
        Color(40, 40, 240, 255),
    ]
    var mem = MemorySurface(width, height)
    for i in range(width * height):
        blend(mem.surface(), i * 4, under[i % len(under)])
    return mem^


def test_fill_span_matches_blend_in_every_mode() raises -> None:
    # Runs of four and their tails, over opaque and translucent pixels,
    # composite as `blend` does one pixel at a time.
    var colors = [Color(10, 90, 180, 128), Color(250, 30, 60, 255)]
    for mode in _modes():
        for c in colors:
            var got = _mixed_under(11)
            var want = _mixed_under(11)
            fill_span(got.surface()._with_blend_mode(mode), 4, 9, c)
            for x in range(1, 10):
                blend(want.surface()._with_blend_mode(mode), x * 4, c)
            for x in range(11):
                assert_equal(
                    got.pixel(x, 0),
                    want.pixel(x, 0),
                    String(mode, " ", c, " pixel ", x),
                )


def test_a_gradient_span_paints_what_each_pixel_samples() raises -> None:
    # Shaded four pixels at a time, a run gives each pixel the colour
    # `Gradient._sample` gives it at its centre, composited as `blend`
    # composites it: from every column a group can start at, for runs
    # with and without a tail, under every mode and a clip's cover. A cover
    # of 0 leaves every pixel alone, the transparent ones included.
    var gradients = [
        Gradient.linear(Color.ORANGE, Color.BLUE),
        Gradient.linear(
            Color(255, 200, 60, 220),
            Color(0, 0, 0, 0),
            Color(60, 120, 255, 90),
        ),
        Gradient.radial(Color.WHITE, Color(20, 200, 90, 40)),
    ]
    # Steep enough that a row of 16 runs past both ends of the ramp.
    var u = SIMD[DType.float64, 4](0.083, 0.011, -0.31, 0.0)
    var v = SIMD[DType.float64, 4](0.007, 0.061, -0.42, 0.0)
    var width = 16
    var row = 1
    for g in gradients:
        var mapping = _DeviceMapping(u, v, g._kind == 1)
        var paint = FillPaint(g, mapping)
        for mode in _modes():
            for cover in [255, 97, 1, 0]:
                for start in range(5):
                    for count in range(1, 10):
                        var got = _mixed_under(width, 3)
                        var want = _mixed_under(width, 3)
                        # The run on the middle row of a 16-wide surface.
                        var off = (row * width + start) * 4
                        _shade_span(
                            got.surface()._with_blend_mode(mode),
                            off,
                            count,
                            paint,
                            cover,
                        )
                        for i in range(count):
                            var x = start + i
                            var c = g._sample(
                                mapping.t(Float64(x) + 0.5, Float64(row) + 0.5),
                                x,
                                row,
                            )
                            blend(
                                want.surface()._with_blend_mode(mode),
                                off + i * 4,
                                _kept(c, cover),
                            )
                        for x in range(width * 3):
                            assert_equal(
                                got.pixel(x % width, x // width),
                                want.pixel(x % width, x // width),
                                String(
                                    g,
                                    " ",
                                    mode,
                                    " cover ",
                                    cover,
                                    " start ",
                                    start,
                                    " count ",
                                    count,
                                    " pixel ",
                                    x,
                                ),
                            )


@fieldwise_init
struct _Speckles(Shader):
    """A colour and an alpha of its own for each pixel, some of them opaque
    and some fully transparent."""

    def color(self, pixel: Pixel) -> Color32:
        var n = Int(pixel.position.x) * 53 + Int(pixel.position.y) * 97
        var alphas: Array[UInt8, 4] = [255, 0, 140, 33]
        return Color32(
            UInt8(n % 256),
            UInt8(n * 7 % 256),
            UInt8(pixel.local.x * 100.0),
            alphas[n % 4],
        )


def _paints_per_pixel() -> List[FillPaint]:
    """A paint of every kind whose colour changes per pixel: a gradient, a
    tiled and a covering image, translucent and tinted, and each of those
    and a solid colour under an inset shadow whose mask starts and ends
    partway along a row, so groups of four straddle its edges."""
    var bytes: List[UInt8] = [
        255, 0, 0, 255,
        0, 255, 0, 128,
        0, 0, 255, 0,
        255, 255, 255, 200,
        10, 200, 90, 255,
        250, 128, 3, 60,
    ]  # fmt: skip
    var image = Image.from_rgba(3, 2, bytes)
    var mapping = _TexelMapping(
        SIMD[DType.float64, 4](0.37, 0.05, -0.2, 0.0),
        SIMD[DType.float64, 4](-0.04, 0.29, 0.9, 0.0),
    )
    var gradient = Gradient.linear(
        Color(255, 200, 60, 220), Color(0, 0, 0, 0), Color(60, 120, 255, 90)
    )
    var u = SIMD[DType.float64, 4](0.083, 0.011, -0.31, 0.0)
    var v = SIMD[DType.float64, 4](0.007, 0.061, -0.42, 0.0)
    var bases: List[FillPaint] = [
        FillPaint(gradient, _DeviceMapping(u, v, False)),
        FillPaint(
            _ImageFill(
                image, 0, 1.0, 1.0, False, Color.WHITE, ImageScaling.SMOOTH
            ),
            mapping,
        ),
        FillPaint(
            _ImageFill(
                image,
                0,
                0.0,
                0.0,
                True,
                Color(255, 128, 60, 170),
                ImageScaling.SHARP,
            ),
            mapping,
        ),
        FillPaint(
            _PlacedShader(
                _ShaderPaint.of(_Speckles()),
                _Transform32(Transform(scale=1.0)),
                _Transform32(Transform(scale=0.1)),
                _Source.none(),
                Color(255, 200, 90, 230),
            )
        ),
    ]
    var mask: List[UInt8] = [
        0, 40, 255, 128, 7, 250, 99, 0, 180,
        255, 0, 31, 64, 200, 13, 255, 77, 2,
        90, 90, 0, 255, 255, 1, 140, 66, 254,
    ]  # fmt: skip
    var placed = ArcPointer(PlacedMask(BlurredMask(mask^, 9, 3, 0), 3, 0))
    var paints = bases.copy()
    paints.append(FillPaint(Color(200, 60, 60)))
    for i in range(len(paints)):
        for shadow in [Color(0, 0, 0, 160), Color(20, 40, 250, 255)]:
            bases.append(FillPaint(paints[i], _InsetShade(shadow, placed)))
    return bases^


def test_every_per_pixel_paint_matches_its_pixels() raises -> None:
    # Shaded four pixels at a time, a run gives each pixel the colour
    # `FillPaint._at` gives it, composited as `blend` composites it: from
    # every column a group can start at, for runs with and without a tail,
    # under every mode and a clip's cover.
    var width = 16
    var row = 1
    var paints = _paints_per_pixel()
    for p in range(len(paints)):
        ref paint = paints[p]
        for mode in _modes():
            for cover in [255, 97, 0]:
                for start in range(5):
                    for count in range(1, 10):
                        var got = _mixed_under(width, 3)
                        var want = _mixed_under(width, 3)
                        var off = (row * width + start) * 4
                        _shade_span(
                            got.surface()._with_blend_mode(mode),
                            off,
                            count,
                            paint,
                            cover,
                        )
                        for i in range(count):
                            blend(
                                want.surface()._with_blend_mode(mode),
                                off + i * 4,
                                _kept(paint._at(start + i, row), cover),
                            )
                        for x in range(width * 3):
                            assert_equal(
                                got.pixel(x % width, x // width),
                                want.pixel(x % width, x // width),
                                String(
                                    "paint ",
                                    p,
                                    " ",
                                    mode,
                                    " cover ",
                                    cover,
                                    " start ",
                                    start,
                                    " count ",
                                    count,
                                    " pixel ",
                                    x,
                                ),
                            )


def test_colours_over_colours_four_at_a_time_match_over() raises -> None:
    # Every alpha over every alpha, with channels that change from one pair
    # to the next.
    var rng = Random(1234)
    for top_alpha in range(256):
        for under_alpha in range(0, 256, 4):
            var tops = List[Color]()
            var unders = List[Color]()
            for k in range(4):
                tops.append(
                    Color(
                        UInt8(rng.int(0, 255)),
                        UInt8(rng.int(0, 255)),
                        UInt8(rng.int(0, 255)),
                        UInt8(top_alpha),
                    )
                )
                unders.append(
                    Color(
                        UInt8(rng.int(0, 255)),
                        UInt8(rng.int(0, 255)),
                        UInt8(rng.int(0, 255)),
                        UInt8(min(255, under_alpha + k)),
                    )
                )
            var got = _over_lanes(
                _lanes_of_colors(tops[0], tops[1], tops[2], tops[3]),
                _lanes_of_colors(unders[0], unders[1], unders[2], unders[3]),
            )
            for k in range(4):
                assert_equal(_pixel(got, k), tops[k].over(unders[k]))


def _under(opaque: Bool) raises -> MemorySurface:
    """16x5 pixels, all opaque or `_mixed_under`'s mix."""
    if opaque:
        return _filled(16, 5, Color(200, 150, 50))
    return _mixed_under(16, 5)


def _reference_texel(
    src: List[UInt8], sw: Int, sh: Int, dw: Int, dh: Int, x: Int, y: Int
) -> Color:
    """Device pixel `(x, y)`'s texel in an `sw` x `sh` image drawn `dw` x
    `dh`, worked out one channel at a time: the nearest texel, or the
    alpha-weighted average of a shrunk image's footprint."""
    if dw >= sw and dh >= sh:
        var row = (2 * y + 1) * sh // (2 * dh)
        var i = (row * sw + (2 * x + 1) * sw // (2 * dw)) * 4
        return Color(src[i], src[i + 1], src[i + 2], src[i + 3])
    var columns = _footprints(sw, dw)
    var rows = _footprints(sh, dh)
    var r = 0
    var g = 0
    var b = 0
    var a = 0
    for ty in range(rows[y * 2], rows[y * 2 + 1]):
        for tx in range(columns[x * 2], columns[x * 2 + 1]):
            var i = (ty * sw + tx) * 4
            var ta = Int(src[i + 3])
            r += Int(src[i]) * ta
            g += Int(src[i + 1]) * ta
            b += Int(src[i + 2]) * ta
            a += ta
    if a == 0:
        return Color(0, 0, 0, 0)
    var n = (columns[x * 2 + 1] - columns[x * 2]) * (
        rows[y * 2 + 1] - rows[y * 2]
    )
    return Color(
        UInt8((r + a // 2) // a),
        UInt8((g + a // 2) // a),
        UInt8((b + a // 2) // a),
        UInt8((a + n // 2) // n),
    )


def test_blit_image_matches_blend() raises -> None:
    # An 11x3 image drawn 1:1, enlarged, and shrunk, so rows split into
    # groups of four and a tail: each pixel must come out as `blend` gives
    # it, under every blend mode, tint, and silhouette, over opaque and
    # translucent pixels.
    comptime SW = 11
    comptime SH = 3
    var rng = Random(5)
    var src = List[UInt8](length=SW * SH * 4, fill=0)
    for i in range(SW * SH * 4):
        src[i] = UInt8(rng.int(0, 255))
    for i in range(0, SW * SH, 3):
        src[i * 4 + 3] = 0 if i % 2 == 0 else 255
    var tints = [
        Color.WHITE,
        Color(200, 100, 50),
        Color(255, 255, 255, 128),
        Color(90, 200, 160, 77),
    ]
    var sizes: List[Tuple[Int, Int]] = [(SW, SH), (14, 4), (5, 2), (3, 1)]
    for size in sizes:
        var dw = size[0]
        var dh = size[1]
        for mode in _modes():
            for opaque in [True, False]:
                for kind in range(len(tints) + 1):
                    var silhouette: Optional[Color] = None
                    var tint = Color.WHITE
                    if kind == len(tints):
                        silhouette = Color(20, 30, 40, 150)
                    else:
                        tint = tints[kind]
                    var recolored = (
                        tint.red != 255 or tint.green != 255 or tint.blue != 255
                    )
                    var got = _under(opaque)
                    blit_image(
                        got.surface()._with_blend_mode(mode),
                        src.unsafe_ptr(),
                        SW,
                        SH,
                        1,
                        1,
                        dw,
                        dh,
                        silhouette,
                        tint,
                        ImageScaling.SHARP,
                    )
                    var want = _under(opaque)
                    for y in range(dh):
                        for x in range(dw):
                            var texel = _reference_texel(
                                src, SW, SH, dw, dh, x, y
                            )
                            if texel.alpha == 0:
                                continue
                            blend(
                                want.surface()._with_blend_mode(mode),
                                ((y + 1) * 16 + x + 1) * 4,
                                _silhouette(
                                    silhouette.value(), texel.alpha
                                ) if silhouette else _tinted(
                                    texel, tint, recolored
                                ),
                            )
                    for y in range(5):
                        for x in range(16):
                            assert_equal(
                                got.pixel(x, y),
                                want.pixel(x, y),
                                String(
                                    dw,
                                    "x",
                                    dh,
                                    " ",
                                    mode,
                                    " case ",
                                    kind,
                                    " at ",
                                    x,
                                    ",",
                                    y,
                                ),
                            )


def test_blit_image_shrunk_to_a_pixel_averages_every_texel() raises -> None:
    # 40,000 bright, nearly opaque texels under one pixel: their sums pass
    # what `Int32` lanes hold, so the average goes through the wider sums,
    # and must still be exact.
    comptime SIZE = 200
    var rng = Random(8)
    var src = List[UInt8](length=SIZE * SIZE * 4, fill=0)
    for i in range(SIZE * SIZE * 4):
        src[i] = UInt8(rng.int(240, 255))
    var got = MemorySurface(1, 1)
    blit_image(got.surface(), src.unsafe_ptr(), SIZE, SIZE, 0, 0, 1, 1)
    var want = MemorySurface(1, 1)
    blend(want.surface(), 0, _reference_texel(src, SIZE, SIZE, 1, 1, 0, 0))
    assert_equal(got.pixel(0, 0), want.pixel(0, 0))


def test_blit_image_shrunk_sums_without_wrapping() raises -> None:
    # A row of white, opaque texels under one pixel, at the most `Int32`
    # lanes sum and just past it: the sums with their rounding term must
    # not wrap.
    for count in [32960, 32961, 33025]:
        var src = List[UInt8](length=count * 4, fill=255)
        var got = MemorySurface(1, 1)
        blit_image(got.surface(), src.unsafe_ptr(), count, 1, 0, 0, 1, 1)
        assert_equal(got.pixel(0, 0), Color.WHITE, String(count))


def test_blit_alpha_matches_blend() raises -> None:
    # As `test_blit_image_one_to_one_matches_blend`, for a coverage mask.
    comptime W = 11
    comptime H = 3
    var rng = Random(6)
    var mask = List[UInt8](length=W * H, fill=0)
    for i in range(W * H):
        mask[i] = UInt8([0, 255, rng.int(1, 254)][rng.int(0, 2)])
    for mode in _modes():
        for opaque in [True, False]:
            for c in [Color(240, 200, 30), Color(30, 90, 250, 140)]:
                var got = _under(opaque)
                blit_alpha(
                    got.surface()._with_blend_mode(mode),
                    mask.unsafe_ptr(),
                    W,
                    H,
                    1,
                    1,
                    c,
                )
                var want = _under(opaque)
                for y in range(H):
                    for x in range(W):
                        var cov = Int(mask[y * W + x])
                        if cov == 0:
                            continue
                        blend(
                            want.surface()._with_blend_mode(mode),
                            ((y + 1) * 16 + x + 1) * 4,
                            Color(
                                c.red,
                                c.green,
                                c.blue,
                                UInt8(cov * Int(c.alpha) // 255),
                            ),
                        )
                for y in range(5):
                    for x in range(16):
                        assert_equal(
                            got.pixel(x, y),
                            want.pixel(x, y),
                            String(mode, " ", c, " at ", x, ",", y),
                        )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
