from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_true,
    assert_almost_equal,
    assert_raises,
)
from create.color import Alpha
from create.color.color import Color, Color32


def test_rgba_constructor() raises -> None:
    var c = Color(10, 20, 30, 40)
    assert_equal(c.red, UInt8(10))
    assert_equal(c.green, UInt8(20))
    assert_equal(c.blue, UInt8(30))
    assert_equal(c.alpha, UInt8(40))


def test_rgb_default_alpha() raises -> None:
    var c = Color(1, 2, 3)
    assert_equal(c.alpha, UInt8(255))


def test_gray_constructor() raises -> None:
    var c = Color(UInt8(128))
    assert_equal(c.red, UInt8(128))
    assert_equal(c.green, UInt8(128))
    assert_equal(c.blue, UInt8(128))
    assert_equal(c.alpha, UInt8(255))


def test_black() raises -> None:
    var c = Color.BLACK
    assert_equal(c.red, UInt8(0))
    assert_equal(c.green, UInt8(0))
    assert_equal(c.blue, UInt8(0))
    assert_equal(c.alpha, UInt8(255))


def test_white() raises -> None:
    var c = Color.WHITE
    assert_equal(c.red, UInt8(255))
    assert_equal(c.green, UInt8(255))
    assert_equal(c.blue, UInt8(255))
    assert_equal(c.alpha, UInt8(255))


def test_red() raises -> None:
    var c = Color.RED
    assert_equal(c.red, UInt8(255))
    assert_equal(c.green, UInt8(0))
    assert_equal(c.blue, UInt8(0))
    assert_equal(c.alpha, UInt8(255))


def test_green() raises -> None:
    var c = Color.GREEN
    assert_equal(c.red, UInt8(0))
    assert_equal(c.green, UInt8(255))
    assert_equal(c.blue, UInt8(0))
    assert_equal(c.alpha, UInt8(255))


def test_blue() raises -> None:
    var c = Color.BLUE
    assert_equal(c.red, UInt8(0))
    assert_equal(c.green, UInt8(0))
    assert_equal(c.blue, UInt8(255))
    assert_equal(c.alpha, UInt8(255))


def test_boundary_max() raises -> None:
    var c = Color(255, 255, 255, 255)
    assert_equal(c.red, UInt8(255))
    assert_equal(c.green, UInt8(255))
    assert_equal(c.blue, UInt8(255))
    assert_equal(c.alpha, UInt8(255))


def test_boundary_min() raises -> None:
    var c = Color(0, 0, 0, 0)
    assert_equal(c.red, UInt8(0))
    assert_equal(c.alpha, UInt8(0))


def test_hex_channels() raises -> None:
    var c = Color.hex("#336699")
    assert_equal(c.red, UInt8(0x33))
    assert_equal(c.green, UInt8(0x66))
    assert_equal(c.blue, UInt8(0x99))
    assert_equal(c.alpha, UInt8(255))


def test_hex_black_and_white() raises -> None:
    assert_equal(Color.hex("#000000").red, UInt8(0))
    assert_equal(Color.hex("#FFFFFF").blue, UInt8(255))


def test_hex_written_out_builds_at_compile_time() raises -> None:
    comptime color = Color.hex("#336699")
    assert_equal(color, Color(0x33, 0x66, 0x99))


def test_hex_string_six_digits() raises -> None:
    var c = Color.hex("#336699")
    assert_equal(c.red, UInt8(0x33))
    assert_equal(c.green, UInt8(0x66))
    assert_equal(c.blue, UInt8(0x99))
    assert_equal(c.alpha, UInt8(255))


def test_hex_string_hash_is_optional() raises -> None:
    assert_equal(Color.hex("336699"), Color.hex("#336699"))


def test_hex_string_is_case_insensitive() raises -> None:
    assert_equal(Color.hex("#AbCdEf"), Color.hex("#abcdef"))


def test_hex_reads_a_string_as_it_reads_one_written_out() raises -> None:
    for code in ["#369", "#3698", "336699", "#33669980", "#00FF0080"]:
        _ = Color.hex(String(code))
    assert_equal(Color.hex(String("#369")), Color.hex("#369"))
    assert_equal(Color.hex(String("#3698")), Color.hex("#3698"))
    assert_equal(Color.hex(String("00FF0080")), Color.hex("#00FF0080"))
    assert_equal(Color.hex("#00FF0080"), Color(0, 255, 0, 128))
    assert_equal(Color32.hex("#33669980"), Color32(0x33, 0x66, 0x99, 0x80))
    assert_equal(Color.hex("#ffffff"), Color.WHITE)
    assert_equal(Color.hex("#000000"), Color.BLACK)


def test_hex_string_short_form_doubles_digits() raises -> None:
    assert_equal(Color.hex("#f80"), Color.hex("#ff8800"))
    assert_equal(Color.hex("#fff"), Color.WHITE)
    assert_equal(Color.hex("#000"), Color.BLACK)


def test_hex_string_carries_alpha() raises -> None:
    var c = Color.hex("#11223344")
    assert_equal(c.red, UInt8(0x11))
    assert_equal(c.alpha, UInt8(0x44))
    assert_equal(Color.hex("#0000"), Color(0, 0, 0, 0))
    assert_equal(Color.hex("#f00f"), Color.RED)


def test_hex_string_rejects_bad_length() raises -> None:
    with assert_raises(
        contains='Color.hex: must have 3, 4, 6 or 8 hex digits, got "#12345"'
    ):
        _ = Color.hex(String("#12345"))
    with assert_raises(
        contains='Color.hex: must have 3, 4, 6 or 8 hex digits, got "#"'
    ):
        _ = Color.hex(String("#"))
    with assert_raises(
        contains='Color.hex: must have 3, 4, 6 or 8 hex digits, got ""'
    ):
        _ = Color.hex(String(""))


def test_hex_string_rejects_non_hex_digit() raises -> None:
    with assert_raises(
        contains=(
            'Color.hex: must contain only hex digits after the optional "#",'
            ' got "#gggggg"'
        )
    ):
        _ = Color.hex(String("#gggggg"))
    with assert_raises(
        contains=(
            'Color.hex: must contain only hex digits after the optional "#",'
            ' got "#12 456"'
        )
    ):
        _ = Color.hex(String("#12 456"))


def test_hsv_primaries() raises -> None:
    var r = Color.hsv(0.0, 1.0, 1.0)
    assert_equal(r.red, UInt8(255))
    assert_equal(r.green, UInt8(0))
    assert_equal(r.blue, UInt8(0))
    var g = Color.hsv(120.0, 1.0, 1.0)
    assert_equal(g.red, UInt8(0))
    assert_equal(g.green, UInt8(255))
    var b = Color.hsv(240.0, 1.0, 1.0)
    assert_equal(b.blue, UInt8(255))
    assert_equal(b.green, UInt8(0))


def test_hsv_secondaries() raises -> None:
    var y = Color.hsv(60.0, 1.0, 1.0)
    assert_equal(y.red, UInt8(255))
    assert_equal(y.green, UInt8(255))
    assert_equal(y.blue, UInt8(0))
    var c = Color.hsv(180.0, 1.0, 1.0)
    assert_equal(c.green, UInt8(255))
    assert_equal(c.blue, UInt8(255))
    var m = Color.hsv(300.0, 1.0, 1.0)
    assert_equal(m.red, UInt8(255))
    assert_equal(m.blue, UInt8(255))


def test_hsv_zero_saturation_is_gray() raises -> None:
    var c = Color.hsv(200.0, 0.0, 0.5)
    assert_equal(c.red, c.green)
    assert_equal(c.green, c.blue)
    assert_equal(c.red, UInt8(128))


def test_hsv_zero_value_is_black() raises -> None:
    var c = Color.hsv(200.0, 1.0, 0.0)
    assert_equal(c.red, UInt8(0))
    assert_equal(c.green, UInt8(0))
    assert_equal(c.blue, UInt8(0))


def test_hsv_hue_wraps() raises -> None:
    var a = Color.hsv(360.0, 1.0, 1.0)
    var b = Color.hsv(0.0, 1.0, 1.0)
    assert_equal(a.red, b.red)
    assert_equal(a.green, b.green)
    assert_equal(a.blue, b.blue)
    var neg = Color.hsv(-120.0, 1.0, 1.0)
    var pos = Color.hsv(240.0, 1.0, 1.0)
    assert_equal(neg.blue, pos.blue)
    assert_equal(neg.red, pos.red)


def test_hsv_clamps_out_of_range() raises -> None:
    var c = Color.hsv(0.0, 5.0, 5.0)
    assert_equal(c.red, UInt8(255))
    assert_equal(c.green, UInt8(0))


def test_lerp_endpoints() raises -> None:
    var a = Color.BLACK.lerp(Color.WHITE, 0.0)
    assert_equal(a.red, UInt8(0))
    var b = Color.BLACK.lerp(Color.WHITE, 1.0)
    assert_equal(b.red, UInt8(255))


def test_lerp_midpoint() raises -> None:
    var c = Color.BLACK.lerp(Color.WHITE, 0.5)
    assert_equal(c.red, UInt8(128))
    assert_equal(c.green, UInt8(128))
    assert_equal(c.blue, UInt8(128))


def test_lerp_blends_alpha() raises -> None:
    var c = Color(0, 0, 0, 0).lerp(Color(0, 0, 0, 255), 0.5)
    assert_equal(c.alpha, UInt8(128))


def test_lerp_to_transparent_keeps_the_colour() raises -> None:
    assert_equal(Color.RED.lerp(Color.TRANSPARENT, 0.5), Color(255, 0, 0, 128))
    assert_equal(Color.TRANSPARENT.lerp(Color.RED, 0.25), Color(255, 0, 0, 64))
    assert_equal(
        Color32.RED.lerp(Color32.TRANSPARENT, 0.5), Color32(255, 0, 0, 128)
    )


def test_lerp_weights_each_colour_by_its_alpha() raises -> None:
    # Halfway, red counts three times as much as blue.
    var c = Color(255, 0, 0, 240).lerp(Color(0, 0, 255, 80), 0.5)
    assert_equal(c, Color(191, 0, 64, 160))


def test_lerp_ends_are_exact_when_transparent() raises -> None:
    var clear = Color(10, 20, 30, 0)
    assert_equal(clear.lerp(Color.RED, 0), clear)
    assert_equal(clear.lerp(Color.RED, 1), Color.RED)
    assert_equal(Color.RED.lerp(clear, 0), Color.RED)
    assert_equal(Color.RED.lerp(clear, 1), clear)
    # Neither shows, so they mix evenly.
    assert_equal(clear.lerp(Color(20, 40, 60, 0), 0.5), Color(15, 30, 45, 0))


def test_lerp_carries_on_past_either_end() raises -> None:
    var a = Color(100, 100, 100)
    var b = Color(150, 50, 100)
    assert_equal(a.lerp(b, 2), Color(200, 0, 100))
    assert_equal(a.lerp(b, -1), Color(50, 150, 100))
    # As far as a channel goes.
    assert_equal(a.lerp(b, 100), Color(255, 0, 100))
    assert_equal(Color.BLACK.lerp(Color.WHITE, -2), Color.BLACK)
    assert_equal(Color.BLACK.lerp(Color.WHITE, 3), Color.WHITE)
    # Past transparent there is nothing left to see.
    assert_equal(Color.RED.lerp(Color.TRANSPARENT, 1.5).alpha, UInt8(0))
    var nan = Float64(0) / Float64(0)
    assert_equal(a.lerp(b, nan), Color.TRANSPARENT)


def test_orange() raises -> None:
    var c = Color.ORANGE
    assert_equal(c.red, UInt8(255))
    assert_equal(c.green, UInt8(128))
    assert_equal(c.blue, UInt8(0))


def test_secondary_constants() raises -> None:
    assert_equal(Color.CYAN.red, UInt8(0))
    assert_equal(Color.CYAN.green, UInt8(255))
    assert_equal(Color.MAGENTA.green, UInt8(0))
    assert_equal(Color.MAGENTA.blue, UInt8(255))
    assert_equal(Color.YELLOW.blue, UInt8(0))
    assert_equal(Color.YELLOW.red, UInt8(255))


def test_gray_constants() raises -> None:
    assert_equal(Color.DARK_GRAY.red, UInt8(0x40))
    assert_equal(Color.GRAY.green, UInt8(0x80))
    assert_equal(Color.LIGHT_GRAY.blue, UInt8(0xC0))


def test_equality() raises -> None:
    assert_equal(Color(1, 2, 3, 4), Color(1, 2, 3, 4))
    assert_true(Color.RED != Color.BLUE)
    assert_true(Color(1, 2, 3, 4) != Color(1, 2, 3, 5))


def test_equality_matches_constants() raises -> None:
    assert_equal(Color.hex("#FF0000"), Color.RED)
    assert_equal(Color.hsv(0.0, 1.0, 1.0), Color.RED)
    assert_equal(Color.hsv(180.0, 1.0, 1.0), Color.CYAN)


def test_write_to() raises -> None:
    assert_equal(String(Color(1, 2, 3, 4)), "Color(1, 2, 3, 4)")


def test_luminance_endpoints() raises -> None:
    assert_almost_equal(Color.BLACK.luminance(), 0.0)
    assert_almost_equal(Color.WHITE.luminance(), 1.0)


def test_luminance_orders_grays() raises -> None:
    assert_true(Color.DARK_GRAY.luminance() < Color.GRAY.luminance())
    assert_true(Color.GRAY.luminance() < Color.LIGHT_GRAY.luminance())


def test_luminance_weights_green_over_blue() raises -> None:
    assert_true(Color.GREEN.luminance() > Color.RED.luminance())
    assert_true(Color.RED.luminance() > Color.BLUE.luminance())


def test_to_hsv_primaries() raises -> None:
    var r = Color.RED.to_hsv()
    assert_almost_equal(r[0], 0.0)
    assert_almost_equal(r[1], 1.0)
    assert_almost_equal(r[2], 1.0)
    var g = Color.GREEN.to_hsv()
    assert_almost_equal(g[0], 120.0)
    var b = Color.BLUE.to_hsv()
    assert_almost_equal(b[0], 240.0)


def test_to_hsv_secondaries() raises -> None:
    assert_almost_equal(Color.YELLOW.to_hsv()[0], 60.0)
    assert_almost_equal(Color.CYAN.to_hsv()[0], 180.0)
    assert_almost_equal(Color.MAGENTA.to_hsv()[0], 300.0)


def test_to_hsv_gray_has_no_hue() raises -> None:
    var c = Color.GRAY.to_hsv()
    assert_almost_equal(c[0], 0.0)
    assert_almost_equal(c[1], 0.0)


def test_to_hsv_black_is_zero_value() raises -> None:
    var c = Color.BLACK.to_hsv()
    assert_almost_equal(c[1], 0.0)
    assert_almost_equal(c[2], 0.0)


def test_hsv_round_trip() raises -> None:
    var original = Color.hex("#336699")
    var h = original.to_hsv()
    assert_equal(Color.hsv(h[0], h[1], h[2]), original)


def test_over_opaque_source_replaces() raises -> None:
    assert_equal(Color.RED.over(Color.BLUE), Color.RED)


def test_over_transparent_source_keeps_destination() raises -> None:
    assert_equal(Color(255, 0, 0, 0).over(Color.BLUE), Color.BLUE)


def test_over_half_alpha_is_midpoint() raises -> None:
    var c = Color(255, 255, 255, 128).over(Color.BLACK)
    assert_equal(c.red, UInt8(128))
    assert_equal(c.green, UInt8(128))
    assert_equal(c.blue, UInt8(128))


def test_over_stays_opaque_on_opaque_destination() raises -> None:
    assert_equal(Color(0, 0, 0, 1).over(Color.WHITE).alpha, UInt8(255))
    assert_equal(Color(0, 0, 0, 128).over(Color.WHITE).alpha, UInt8(255))


def test_over_accumulates_alpha_on_translucent_destination() raises -> None:
    var c = Color(0, 0, 0, 128).over(Color(0, 0, 0, 128))
    assert_equal(c.alpha, UInt8(191))


def test_over_a_transparent_destination_keeps_the_source() raises -> None:
    var c = Color(255, 255, 255, 128).over(Color(0, 0, 0, 0))
    assert_equal(c, Color(255, 255, 255, 128))


def test_over_a_translucent_destination_weights_each_by_its_alpha() raises -> (
    None
):
    # Red covers half; blue shows through in half of what red leaves, so
    # the mix is two parts red to one part blue.
    var c = Color(255, 0, 0, 128).over(Color(0, 0, 255, 128))
    assert_equal(c, Color(170, 0, 85, 191))


def test_over_per_channel() raises -> None:
    var c = Color(255, 0, 0, 128).over(Color(0, 0, 255))
    assert_equal(c.red, UInt8(128))
    assert_equal(c.green, UInt8(0))
    assert_equal(c.blue, UInt8(127))


def test_over_repeated_converges_on_source() raises -> None:
    var c = Color.BLACK
    for _ in range(16):
        c = Color(255, 255, 255, 64).over(c)
    assert_true(c.red > UInt8(240))


def test_with_alpha_keeps_the_other_channels() raises -> None:
    var c = Color(12, 34, 56, 255).with(alpha=128)
    assert_equal(c.red, UInt8(12))
    assert_equal(c.green, UInt8(34))
    assert_equal(c.blue, UInt8(56))
    assert_equal(c.alpha, UInt8(128))


def test_with_replaces_existing_alpha() raises -> None:
    assert_equal(Color(1, 2, 3, 64).with(alpha=255), Color(1, 2, 3, 255))


def test_with_composites_like_a_spelled_out_color() raises -> None:
    var a = Color.RED.with(alpha=128).over(Color.BLUE)
    var b = Color(255, 0, 0, 128).over(Color.BLUE)
    assert_equal(a, b)


def test_with_changes_only_the_channels_named() raises -> None:
    var base = Color(10, 20, 30, 40)
    assert_equal(base.with(red=200), Color(200, 20, 30, 40))
    assert_equal(base.with(green=1, blue=2), Color(10, 1, 2, 40))
    assert_equal(base.with(), base)


def test_with_takes_another_colours_channel() raises -> None:
    var faded = Color(0, 0, 0, 90)
    assert_equal(Color.RED.with(alpha=faded.alpha), Color(255, 0, 0, 90))


def test_with_rounds_and_keeps_a_channel_from_0_to_255() raises -> None:
    assert_equal(Color.BLACK.with(red=0.5 * 255), Color(128, 0, 0))
    assert_equal(Color.BLACK.with(red=300, green=-5), Color(255, 0, 0))


def test_with_gives_a_nan_channel_0() raises -> None:
    var nan = Float64(0) / Float64(0)
    assert_equal(Color.WHITE.with(red=nan), Color(0, 255, 255))


def _close(actual: Float64, expected: Float64, within: Float64) -> Bool:
    return abs(actual - expected) <= within


def test_oklch_matches_published_values() raises -> None:
    # Reference values from Björn Ottosson's OKLab, as CSS's oklch() gives.
    var red = Color.RED.to_oklch()
    assert_true(_close(red[0], 0.62796, 0.001))
    assert_true(_close(red[1], 0.25768, 0.001))
    assert_true(_close(red[2], 29.2339, 0.1))
    var blue = Color(0, 0, 255).to_oklch()
    assert_true(_close(blue[0], 0.45201, 0.001))
    assert_true(_close(blue[1], 0.31321, 0.001))
    assert_true(_close(blue[2], 264.052, 0.1))
    var white = Color.WHITE.to_oklch()
    assert_true(_close(white[0], 1.0, 0.0001))
    assert_equal(white[1], 0.0)
    assert_equal(white[2], 0.0)  # a grey has no hue
    assert_true(_close(Color.BLACK.to_oklch()[0], 0.0, 0.0001))


def test_oklch_builds_the_published_colours() raises -> None:
    assert_equal(Color.oklch(0.62796, 0.25768, 29.2339), Color.RED)
    assert_equal(Color.oklch(0.45201, 0.31321, 264.052), Color(0, 0, 255))
    assert_equal(Color.oklch(1, 0, 0), Color.WHITE)
    assert_equal(Color.oklch(0, 0, 0), Color.BLACK)


def test_oklch_round_trips_every_tenth_colour() raises -> None:
    for r in range(0, 256, 17):
        for g in range(0, 256, 17):
            for b in range(0, 256, 17):
                var color = Color(UInt8(r), UInt8(g), UInt8(b))
                var lch = color.to_oklch()
                assert_equal(Color.oklch(lch[0], lch[1], lch[2]), color)


def test_oklch_hue_wraps() raises -> None:
    assert_equal(Color.oklch(0.7, 0.1, 30), Color.oklch(0.7, 0.1, 390))
    assert_equal(Color.oklch(0.7, 0.1, 30), Color.oklch(0.7, 0.1, -330))


def test_oklch_too_vivid_keeps_its_lightness_and_hue() raises -> None:
    # Far more chroma than any screen shows at this lightness and hue.
    var color = Color.oklch(0.7, 0.5, 145)
    var lch = color.to_oklch()
    assert_true(_close(lch[0], 0.7, 0.01))
    assert_true(_close(lch[2], 145, 2))
    assert_true(lch[1] > 0.15)  # still as colourful as fits


def test_oklch_any_chroma_too_vivid_gives_the_same_colour() raises -> None:
    for hue in range(0, 360, 30):
        var expected = Color.oklch(0.7, 0.4, hue)
        assert_true(expected.to_oklch()[1] > 0.1)
        for chroma in [0.5, 1e3, 1e7, 1e300, Float64(1) / 0]:
            assert_equal(Color.oklch(0.7, chroma, hue), expected)
        for chroma in [Float32(0.5), 1e7, 1e30, Float32(1) / 0]:
            assert_equal(
                Color32.oklch(0.7, chroma, hue), Color32.oklch(0.7, 0.4, hue)
            )


def test_equal_oklch_lightness_looks_equally_light() raises -> None:
    # The point of OKLCH: a yellow and a blue at one lightness are about as
    # light as each other, which HSV's value can't promise.
    var yellow = Color.oklch(0.7, 0.12, 100)
    var blue = Color.oklch(0.7, 0.12, 260)
    assert_true(abs(yellow.luminance() - blue.luminance()) < 0.06)


def _assert_close(a: Color, b: Color) raises:
    """Within one step in every channel, which rounding may leave."""
    assert_true(abs(Int(a.red) - Int(b.red)) <= 1)
    assert_true(abs(Int(a.green) - Int(b.green)) <= 1)
    assert_true(abs(Int(a.blue) - Int(b.blue)) <= 1)
    assert_true(abs(Int(a.alpha) - Int(b.alpha)) <= 1)


def _assert_near(
    a: Tuple[Float32, Float32, Float32], b: Tuple[Float64, Float64, Float64]
) raises:
    """Every number the same but for `Float32`'s rounding, which a hue in
    degrees shows most."""
    assert_almost_equal(Float64(a[0]), b[0], atol=1e-3)
    assert_almost_equal(Float64(a[1]), b[1], atol=1e-3)
    assert_almost_equal(Float64(a[2]), b[2], atol=1e-3)


def test_color32_makes_the_same_colours() raises -> None:
    for i in range(11):
        var x = Float64(i) / 10
        var y = Float32(x)
        _assert_close(
            Color(Color32.MAGENTA.lerp(Color32.CYAN, y)),
            Color.MAGENTA.lerp(Color.CYAN, x),
        )
        _assert_close(
            Color(Color32.hsv(y * 360, y, 1)), Color.hsv(x * 360, x, 1)
        )
        _assert_close(
            Color(Color32.oklch(y, 0.1, y * 360)),
            Color.oklch(x, 0.1, x * 360),
        )
        _assert_close(
            Color(Color32.RED.with_opacity(y)), Color.RED.with_opacity(x)
        )


def test_color32_readings_match_a_colors() raises -> None:
    for color in [
        Color.BLACK,
        Color.WHITE,
        Color.GRAY,
        Color.RED,
        Color.ORANGE,
        Color(12, 200, 90),
        Color(40, 3, 250),
    ]:
        var single = Color32(color)
        # Each only compiles if the result is a Float32.
        var luminance: Float32 = single.luminance()
        assert_almost_equal(Float64(luminance), color.luminance(), atol=1e-6)
        var hsv: Tuple[Float32, Float32, Float32] = single.to_hsv()
        _assert_near(hsv, color.to_hsv())
        var oklch: Tuple[Float32, Float32, Float32] = single.to_oklch()
        _assert_near(oklch, color.to_oklch())


def test_converting_to_color32_and_back_changes_nothing() raises -> None:
    var color = Color(12, 200, 90, 77)
    assert_equal(Color32(color), Color32(12, 200, 90, 77))
    assert_equal(Color(Color32(color)), color)


def test_color32_has_the_same_constants() raises -> None:
    assert_equal(Color32.TRANSPARENT, Color32(Color.TRANSPARENT))
    assert_equal(Color32.WHITE, Color32(Color.WHITE))
    assert_equal(Color32.ORANGE, Color32(Color.ORANGE))


def test_color32_prints_under_its_own_name() raises -> None:
    assert_equal(String(Color32.RED), "Color32(255, 0, 0, 255)")
    assert_equal(String(Color.RED), "Color(255, 0, 0, 255)")


def test_a_calculated_channel_is_rounded_and_clamped() raises -> None:
    var glow = Float32(0.5)
    assert_equal(
        Color32(glow * 255, -glow * 255, glow * 999), Color32(128, 0, 255)
    )
    assert_equal(Color32(glow * 100, 2, 3, 50), Color32(50, 2, 3, 50))
    assert_equal(Color32(glow * -9), Color32(0))
    var level = 0.5
    var count = 300
    assert_equal(Color(level * 255, count, -count, count), Color(128, 255, 0))
    assert_equal(Color(level * 100), Color(50))
    # Numbers written out too, which a `UInt8` would wrap round.
    assert_equal(Color(300, -1, 0.6), Color(255, 0, 1))
    assert_equal(Color(300), Color.WHITE)
    var channel = UInt8(9)
    assert_equal(Color(channel, 300, 0), Color(channel, UInt8(255), UInt8(0)))
    var nan = Float32(0) / Float32(0)
    assert_equal(Color32(nan, 9, 9), Color32(0, 9, 9))


def test_with_opacity_sets_the_alpha_from_a_fraction() raises -> None:
    assert_equal(Color.RED.with_opacity(0.5), Color(255, 0, 0, 128))
    assert_equal(Color.RED.with_opacity(1), Color.RED)
    # It replaces the alpha rather than scaling it, and is kept in range.
    assert_equal(Color(1, 2, 3, 40).with_opacity(0.5), Color(1, 2, 3, 128))
    assert_equal(Color(1, 2, 3, 40).with_opacity(7), Color(1, 2, 3))
    assert_equal(Color.RED.with_opacity(-7), Color(255, 0, 0, 0))
    var nan = Float64(0) / Float64(0)
    assert_equal(Color.RED.with_opacity(nan), Color(255, 0, 0, 0))
    assert_equal(
        Color32.RED.with_opacity(Float32(0.5)), Color32(255, 0, 0, 128)
    )


def test_an_alpha_is_any_whole_number() raises -> None:
    var expected = Color(255, 0, 0, 60)
    var whole = 60
    assert_equal(Color.RED.with(alpha=60), expected)
    assert_equal(Color.RED.with(alpha=whole), expected)
    assert_equal(Color.RED.with(alpha=expected.alpha), expected)
    assert_equal(Color.RED.with(alpha=UInt16(60)), expected)
    assert_equal(Color(255.0, 0, 0, whole), expected)
    assert_equal(Color32.RED.with(alpha=whole), Color32(expected))


def test_an_alpha_may_be_left_out() raises -> None:
    var none: Alpha = None
    assert_false(Bool(none))
    assert_equal(none.or_else(7), 7)
    assert_equal(Color(1, 2, 3, 4).with(alpha=none), Color(1, 2, 3, 4))
    assert_equal(String(none), "Alpha(None)")
    var half: Alpha = 128
    assert_true(Bool(half))
    assert_equal(half.or_else(7), 128)
    assert_equal(String(half), "Alpha(128)")


def test_an_alpha_is_kept_from_0_to_255() raises -> None:
    var far = 300
    assert_equal(Color.RED.with(alpha=far), Color.RED)
    assert_equal(Color.RED.with(alpha=-far), Color(255, 0, 0, 0))
    assert_equal(Color(255.0, 0, 0, far), Color.RED)
    assert_equal(Color(255.0, 0, 0, -5), Color(255, 0, 0, 0))


def test_contrast_is_the_wcag_ratio() raises -> None:
    assert_almost_equal(Color.BLACK.contrast(Color.WHITE), 21, atol=1e-9)
    assert_almost_equal(Color.WHITE.contrast(Color.BLACK), 21, atol=1e-9)
    assert_equal(Color.RED.contrast(Color.RED), 1)
    # The lightest grey that passes on white, by WCAG's own example.
    assert_almost_equal(Color(0x76).contrast(Color.WHITE), 4.54, atol=0.01)
    var single: Float32 = Color32.BLACK.contrast(Color32.WHITE)
    assert_almost_equal(Float64(single), 21, atol=1e-4)


def test_readable_on_picks_black_or_white() raises -> None:
    assert_equal(Color.readable_on(Color.YELLOW), Color.BLACK)
    assert_equal(Color.readable_on(Color.BLUE), Color.WHITE)
    assert_equal(Color32.readable_on(Color32.WHITE), Color32.BLACK)


def test_lighten_and_darken_move_only_the_lightness() raises -> None:
    var color = Color(60, 110, 160, 90)
    var at = color.to_oklch()
    for step in [0.1, -0.1]:
        var moved = color.lighten(step)
        var to = moved.to_oklch()
        assert_true(_close(to[0], at[0] + step, 0.005))
        assert_true(_close(to[1], at[1], 0.005))
        assert_true(_close(to[2], at[2], 2))
        assert_equal(moved.alpha, color.alpha)
        assert_equal(color.darken(-step), moved)
    assert_equal(color.lighten(0), color)
    assert_equal(Color.RED.lighten(1), Color.WHITE)
    assert_equal(Color.RED.darken(5), Color.BLACK)


def test_saturate_scales_how_vivid_a_colour_is() raises -> None:
    var color = Color(110, 120, 140, 90)
    var at = color.to_oklch()
    var vivid = color.saturate(1)
    assert_true(_close(vivid.to_oklch()[1], at[1] * 2, 0.005))
    assert_true(_close(vivid.to_oklch()[0], at[0], 0.005))
    assert_equal(vivid.alpha, color.alpha)
    assert_equal(color.desaturate(-1), vivid)
    for amount in [1, 3]:
        var gray = color.desaturate(amount)
        assert_equal(gray.red, gray.green)
        assert_equal(gray.green, gray.blue)
    assert_equal(Color.GRAY.saturate(9), Color.GRAY)


def test_shift_hue_turns_the_hue_and_wraps() raises -> None:
    var color = Color.oklch(0.7, 0.08, 20).with(alpha=90)
    assert_equal(color.shift_hue(0), color)
    assert_equal(color.shift_hue(360), color)
    _assert_close(
        color.shift_hue(-100), Color.oklch(0.7, 0.08, 280).with(alpha=90)
    )
    assert_equal(Color.GRAY.shift_hue(90), Color.GRAY)


def test_an_amount_that_is_not_a_number_changes_nothing() raises -> None:
    var nan = Float64(0) / Float64(0)
    var color = Color(60, 110, 160)
    assert_equal(color.lighten(nan), color)
    assert_equal(color.darken(nan), color)
    assert_equal(color.saturate(nan), color)
    assert_equal(color.desaturate(nan), color)
    assert_equal(color.shift_hue(nan), color)
    assert_equal(color.shift_hue(Float64(1) / 0), color)


def test_fractions_run_from_0_to_1() raises -> None:
    assert_equal(Color.from_fractions(1, 0.5, 0), Color(255, 128, 0))
    assert_equal(Color.from_fractions(0, 0, 1, 0.5), Color(0, 0, 255, 128))
    assert_equal(Color.from_fractions(7, -7, 0), Color.RED)
    var (red, green, blue, alpha) = Color(255, 0, 51, 102).to_fractions()
    assert_equal(red, 1)
    assert_equal(green, 0)
    assert_almost_equal(blue, 0.2, atol=1e-12)
    assert_almost_equal(alpha, 0.4, atol=1e-12)
    for i in range(256):
        var color = Color32(i, 255 - i, i, i)
        var at = color.to_fractions()
        assert_equal(Color32.from_fractions(at[0], at[1], at[2], at[3]), color)


def test_arithmetic_works_on_the_light_and_keeps_the_alpha() raises -> None:
    var color = Color(100, 200, 50, 90)
    assert_equal(color + Color(10, 100, 0), Color(110, 255, 50, 90))
    assert_equal(color - Color(10, 20, 100), Color(90, 180, 0, 90))
    assert_equal(color * Color.WHITE, color)
    assert_equal(color * Color(255, 0, 51), Color(100, 0, 10, 90))
    assert_equal(color * 0.5, Color(50, 100, 25, 90))
    assert_equal(2 * color, Color(200, 255, 100, 90))
    assert_equal(color * -1, Color(0, 0, 0, 90))
    var half = Float32(0.5)
    assert_equal(Color32.WHITE * half, Color32(128))
    assert_equal(half * Color32.WHITE, Color32(128))


def test_to_hex_is_read_back_by_hex() raises -> None:
    assert_equal(Color(0x33, 0x66, 0x99).to_hex(), "#336699")
    assert_equal(Color(0, 10, 255, 128).to_hex(), "#000aff80")
    assert_equal(Color.TRANSPARENT.to_hex(), "#00000000")
    assert_equal(Color32.RED.to_hex(), "#ff0000")
    for i in range(256):
        var color = Color(i, 255 - i, i // 2, i)
        assert_equal(Color.hex(color.to_hex()), color)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
