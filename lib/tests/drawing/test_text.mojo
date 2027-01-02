# TextRenderer, driven straight onto an owned buffer.
#
# Hermetic: both faces are packaged in the library, so this asserts on real
# glyph pixels rather than mocking the rasteriser.

from std.math import nan
from std.memory import ArcPointer
from std.testing import TestSuite, assert_equal, assert_true, assert_false

from create.drawing import TextAlign
from create.color.color import Color
from create.text.font_weight import FontWeight
from create.text.font import (
    Font,
    _default_font,
    _fallback_font,
    _GlyphInfo,
)
from create.drawing.style import Style
from create.drawing._paint import TextStyle
from create.drawing._surface import MemorySurface
from create.drawing._text import (
    TextRenderer,
    draw_glyphs,
    _FONT_SLOTS,
    _GLYPH_CACHE_LIMIT,
    _GLYPH_FRAME_LIMIT,
    _MAX_BLUR,
    _MAX_SIZE,
    _MAX_WEIGHT,
    _pixel_size,
    LaidGlyph,
    PlacedOutline,
)
from create.drawing.style import _ResolvedStyle


def _ink_box(m: MemorySurface) -> Tuple[Int, Int, Int, Int]:
    """Bounding box of everything rendered — `(x0, y0, x1, y1)`, inclusive.

    The buffer starts fully transparent, so any pixel with alpha is ink.
    Returns `(-1, -1, -1, -1)` when nothing was rendered.
    """
    var x0 = m.width
    var y0 = m.height
    var x1 = -1
    var y1 = -1
    for y in range(m.height):
        for x in range(m.width):
            if m.pixel(x, y).alpha > 0:
                x0 = min(x0, x)
                y0 = min(y0, y)
                x1 = max(x1, x)
                y1 = max(y1, y)
    if x1 < 0:
        return (-1, -1, -1, -1)
    return (x0, y0, x1, y1)


def _style(align: TextAlign) -> TextStyle:
    var s = _ResolvedStyle()
    s.text_color = Color.WHITE
    s.font_size = 24
    s.text_alignment = align
    return s._text_style()


def _render(align: TextAlign, x: Float64, y: Float64) raises -> MemorySurface:
    var m = MemorySurface(200, 120)
    var t = TextRenderer()
    t.render(m.surface(), "Hi", x, y, _style(align), 1.0)
    return m^


def _render_with(
    mut t: TextRenderer, var style: TextStyle
) raises -> MemorySurface:
    """Render "Hi" through an existing renderer, so its cache carries over."""
    var m = MemorySurface(200, 120)
    t.render(m.surface(), "Hi", 40.0, 30.0, style, 1.0)
    return m^


def _same_pixels(a: MemorySurface, b: MemorySurface) -> Bool:
    if a.width != b.width or a.height != b.height:
        return False
    for y in range(a.height):
        for x in range(a.width):
            if a.pixel(x, y) != b.pixel(x, y):
                return False
    return True


def test_construction_touches_no_disk() raises -> None:
    # A program that renders no text must not pay the font load, and must not
    # fail on a missing file it never needed.
    var t = TextRenderer()
    assert_false(Bool(t._default))
    assert_equal(len(t._fallback_font), 0)
    assert_false(t._fallback_attempted)


def test_font_loads_lazily_on_first_render() raises -> None:
    var t = TextRenderer()
    t._ensure_font()
    assert_true(Bool(t._default))
    assert_true(t._fallback_attempted)


def test_fallback_is_attempted_at_most_once() raises -> None:
    # A missing fallback must not be retried on every glyph of every frame.
    var t = TextRenderer()
    t._ensure_font()
    var loaded = len(t._fallback_font)
    t._ensure_font()
    t._ensure_font()
    assert_equal(len(t._fallback_font), loaded)


def test_render_puts_ink_below_and_right_of_a_top_left_anchor() raises -> None:
    var m = _render(TextAlign.TOP_LEFT, 40.0, 30.0)
    var box = _ink_box(m)
    assert_true(box[2] >= 0, "nothing was rendered")
    assert_true(box[0] >= 40, "ink started left of the anchor")
    assert_true(box[1] >= 30, "ink started above the anchor")
    assert_true(box[2] < 200 and box[3] < 120, "ink ran off the buffer")


def test_centre_align_shifts_ink_left_of_left_align() raises -> None:
    var left = _ink_box(_render(TextAlign.TOP_LEFT, 100.0, 30.0))
    var centre = _ink_box(_render(TextAlign.TOP, 100.0, 30.0))
    var right = _ink_box(_render(TextAlign.TOP_RIGHT, 100.0, 30.0))
    assert_true(centre[0] < left[0], "CENTER did not shift left of LEFT")
    assert_true(right[0] < centre[0], "RIGHT did not shift left of CENTER")


def test_baseline_shifts_ink_up_the_buffer() raises -> None:
    # Glyphs rasterise upright regardless of the world y axis, so TOP must put
    # the box below the anchor and BOTTOM above it — in pixel rows, upward
    # means smaller.
    var top = _ink_box(_render(TextAlign.TOP_LEFT, 40.0, 60.0))
    var middle = _ink_box(_render(TextAlign.LEFT, 40.0, 60.0))
    var bottom = _ink_box(_render(TextAlign.BOTTOM_LEFT, 40.0, 60.0))
    assert_true(middle[1] < top[1], "MIDDLE did not sit above TOP")
    assert_true(bottom[1] < middle[1], "BOTTOM did not sit above MIDDLE")


def test_pixel_scale_grows_the_glyphs() raises -> None:
    # Font size is authored in world units, so autoscale must reach the raster.
    var m1 = MemorySurface(200, 120)
    var t1 = TextRenderer()
    t1.render(
        m1.surface(),
        "Hi",
        20.0,
        20.0,
        _style(TextAlign.TOP_LEFT),
        1.0,
    )
    var m2 = MemorySurface(200, 120)
    var t2 = TextRenderer()
    t2.render(
        m2.surface(),
        "Hi",
        20.0,
        20.0,
        _style(TextAlign.TOP_LEFT),
        2.0,
    )
    var small = _ink_box(m1)
    var big = _ink_box(m2)
    assert_true(
        (big[2] - big[0]) > (small[2] - small[0]), "2x scale was not wider"
    )


def test_style_defaults() raises -> None:
    # What every frame starts with, since style does not survive the frame
    # boundary — a wrong default here silently changes the first render call of
    # every render that doesn't set that field.
    var s = _ResolvedStyle()
    assert_equal(s.fill_color, Color.WHITE)
    assert_false(s.fill_enabled)
    assert_equal(s.stroke_color, Color.BLACK)
    assert_equal(s.stroke_thickness, 1)
    assert_true(s.stroke_enabled)
    assert_equal(s.text_color, Color.BLACK)
    assert_equal(s.font_size, 16)
    assert_equal(s.font_weight, FontWeight.REGULAR)
    assert_equal(s.text_alignment, TextAlign.CENTER)


def test_repeating_a_render_adds_no_cache_entries() raises -> None:
    # The point of the cache: a static line of text rasterises its glyphs on
    # the frame it first appears and on no frame after.
    var t = TextRenderer()
    var top_left = _style(TextAlign.TOP_LEFT)
    var first = _render_with(t, top_left)
    var after_first = len(t._glyphs)
    var second = _render_with(t, top_left)
    assert_true(after_first > 0, "nothing was cached")
    assert_equal(len(t._glyphs), after_first)
    # A cache that served a stale or wrongly-keyed mask would still render
    # something, so the pixels have to match, not just the entry count.
    assert_true(_same_pixels(first, second), "the cached render differed")


def test_size_and_weight_are_part_of_the_key() raises -> None:
    # Both change the mask, so neither may be served from the other's entry.
    var t = TextRenderer()
    var base = _style(TextAlign.TOP_LEFT)

    var regular = _render_with(t, base)
    var entries = len(t._glyphs)

    var bigger = base
    bigger.font_size = base.font_size * 2
    var big = _render_with(t, bigger^)
    assert_true(len(t._glyphs) > entries, "a new size reused the old masks")
    entries = len(t._glyphs)
    assert_false(_same_pixels(regular, big), "a larger size drew the same ink")

    var bold = base
    bold.font_weight = FontWeight.BLACK
    var heavy = _render_with(t, bold^)
    assert_true(len(t._glyphs) > entries, "a new weight reused the old masks")
    assert_false(
        _same_pixels(regular, heavy), "a heavier weight drew the same ink"
    )


def _in(font: Font) raises -> TextStyle:
    var style = _style(TextAlign.TOP_LEFT)
    style.font = font
    return style^


def _italic(var style: TextStyle) -> TextStyle:
    style.italic = True
    return style^


def test_italic_is_a_face_of_its_own() raises -> None:
    # The italic takes a slot of its own, so it neither reuses the upright
    # masks nor evicts them.
    var t = TextRenderer()
    var upright = _style(TextAlign.TOP_LEFT)
    var first = _render_with(t, upright)
    var after_upright = len(t._glyphs)
    var slanted = _render_with(t, _italic(upright))
    assert_true(len(t._glyphs) > after_upright, "italic reused upright masks")
    assert_false(_same_pixels(first, slanted), "italic drew the same ink")
    var after_italic = len(t._glyphs)
    var again = _render_with(t, upright)
    assert_equal(len(t._glyphs), after_italic, "upright rasterised again")
    assert_true(_same_pixels(first, again))


def test_the_default_italic_is_the_packaged_one() raises -> None:
    var t = TextRenderer()
    var f = t._face(_italic(_style(TextAlign.LEFT)))
    assert_true(f._draws_italic)
    assert_true(f.italic_path(), "the default face has an italic partner")
    _ = f.has_glyph(ord("a"))
    assert_false(f._faces[].face(True).sheared)


def test_italic_falls_back_to_an_italic() raises -> None:
    # Aries is in the symbols face only; italic text gets it slanted.
    var symbol = "\u2648"
    assert_false(_default_font().has_glyph(0x2648))
    assert_true(_fallback_font().has_glyph(0x2648))
    var t = TextRenderer()
    var upright = _style(TextAlign.TOP_LEFT)
    var a = MemorySurface(200, 120)
    t.render(a.surface(), symbol, 40.0, 30.0, upright, 1.0)
    var b = MemorySurface(200, 120)
    t.render(b.surface(), symbol, 40.0, 30.0, _italic(upright), 1.0)
    assert_true(_ink_box(a)[0] >= 0, "the symbol drew nothing")
    assert_false(_same_pixels(a, b), "the fallback symbol was not slanted")


def test_a_loaded_font_falls_back_to_noto_sans() raises -> None:
    # The fixture is cut down to a few letters. A capital omega is in Noto
    # Sans and not in the symbols face, and Aries the other way round.
    var font = Font.load("../fixtures/fonts/RobotoFlex-slnt.ttf")
    var omega = 0x03A9
    assert_false(font.has_glyph(omega))
    assert_true(_default_font().has_glyph(omega))
    var t = TextRenderer()
    var style = _style(TextAlign.TOP_LEFT)
    var loaded = _in(font)
    for symbol in ["\u03A9", "\u2648"]:
        for italic in [False, True]:
            var own = _italic(loaded) if italic else loaded
            var packaged = _italic(style) if italic else style
            var a = MemorySurface(200, 120)
            t.render(a.surface(), symbol, 40.0, 30.0, own, 1.0)
            var b = MemorySurface(200, 120)
            t.render(b.surface(), symbol, 40.0, 30.0, packaged, 1.0)
            assert_equal(
                t.width(symbol, own, 1.0), t.width(symbol, packaged, 1.0)
            )
            assert_equal(
                _ink_box(a)[2] - _ink_box(a)[0], _ink_box(b)[2] - _ink_box(b)[0]
            )
            assert_true(_ink_box(a)[0] >= 0, "the glyph drew nothing")


def test_width_follows_the_italic() raises -> None:
    var t = TextRenderer()
    var style = _italic(_style(TextAlign.LEFT))
    var right = style
    right.text_alignment = TextAlign.RIGHT
    var left_glyphs = t.layout("Hi", 40.0, 30.0, style, 1.0)
    var right_glyphs = t.layout("Hi", 40.0, 30.0, right, 1.0)
    assert_equal(
        left_glyphs[0].x - right_glyphs[0].x, t.width("Hi", style, 1.0)
    )


def test_switching_fonts_keeps_the_cache() raises -> None:
    # Each face keys its glyphs by its own slot, so going back to a face finds
    # its masks still there rather than rasterising them again.
    var t = TextRenderer()
    var a = _default_font()
    var b = _default_font()
    _ = _render_with(t, _in(a))
    var after_a = len(t._glyphs)
    assert_true(after_a > 0, "nothing was cached")
    _ = _render_with(t, _in(b))
    var after_b = len(t._glyphs)
    assert_true(after_b > after_a, "b reused a's masks")
    _ = _render_with(t, _in(a))
    assert_equal(len(t._glyphs), after_b, "going back to a rasterised again")
    assert_equal(t.atlas_generation, 0, "a switch must not reset the atlas")


def test_the_same_glyph_in_two_faces_has_two_keys() raises -> None:
    var t = TextRenderer()
    var a = t._slot(_default_font())
    var b = t._slot(_default_font())
    assert_true(a != b)
    assert_true(
        t._glyph_key(a, ord("H"), 24, 400) != t._glyph_key(b, ord("H"), 24, 400)
    )


def test_running_out_of_slots_starts_over() raises -> None:
    var t = TextRenderer()
    var f = _default_font()
    for i in range(_FONT_SLOTS):
        # Distinct identities on one open face: slots, not faces, are tested.
        var copy = f.copy()
        copy._id = -1 - i
        _ = t._slot(copy)
    t._glyphs[1] = ArcPointer(_GlyphInfo(0, 0, 0, 0, 4))
    assert_equal(t._slot(f), 0, "the first slot of a fresh start")
    assert_equal(len(t._glyphs), 0)
    assert_equal(t.atlas_generation, 1)


def test_an_oversized_font_is_clamped_not_overflowed() raises -> None:
    var big = _style(TextAlign.TOP_LEFT)
    big.font_size = 5000
    assert_equal(_pixel_size(big, 1.0), _MAX_SIZE)
    var t = TextRenderer()
    var slot = t._slot(_default_font())
    var key = t._glyph_key(slot, 0x10FFFF, _MAX_SIZE, _MAX_WEIGHT, _MAX_BLUR)
    assert_true(key > 0, "the packed key overflowed into the sign bit")


def _fill_the_cache(mut t: TextRenderer, count: Int, size: Int = 16) raises:
    """Put blank masks `size` pixels large in `t`'s cache until it holds
    `count`. Directly rather than through `_ensure_glyph`: rasterising
    thousands of real glyphs would cost the suite a minute and prove nothing
    extra."""
    var slot = t._slot(t._face(_style(TextAlign.TOP_LEFT)))
    while len(t._glyphs) < count:
        var key = t._glyph_key(
            slot, 0xE000 + len(t._glyphs), size, FontWeight.REGULAR.value
        )
        t._glyphs[key] = ArcPointer(_GlyphInfo(0, 0, 0, 0, 4))


def test_the_cache_is_bounded() raises -> None:
    # Autoscale mints a fresh pixel size per window size, so the key space is
    # unbounded in a way a long-running program really reaches.
    var t = TextRenderer()
    _fill_the_cache(t, _GLYPH_CACHE_LIMIT)
    t.end_frame()
    assert_equal(len(t._glyphs), 0)
    assert_equal(len(t._aged_glyphs), _GLYPH_CACHE_LIMIT, "set aside")
    # Unused by the time the cache fills again, with masks of another size,
    # they are dropped.
    _fill_the_cache(t, _GLYPH_CACHE_LIMIT + 1, size=17)
    t.end_frame()
    assert_equal(len(t._aged_glyphs), _GLYPH_CACHE_LIMIT + 1)


def test_the_cache_keeps_what_every_frame_draws() raises -> None:
    # A frame of more masks than the limit must not rasterise them again in
    # the next frame. A mask made afresh would be another allocation.
    var t = TextRenderer()
    var style = _style(TextAlign.TOP_LEFT)
    var key = t.layout("H", 0.0, 0.0, style, 1.0)[0].key
    var mask = Int(t.glyph_mask(key).unsafe_ptr())
    # Held, so that no new mask could be given the same address.
    var held = t._glyphs[key]
    for _ in range(4):
        _fill_the_cache(t, _GLYPH_CACHE_LIMIT + 10)
        t.end_frame()
        assert_true(key not in t._glyphs, "the full cache wasn't aged")
        _ = t.layout("H", 0.0, 0.0, style, 1.0)
        assert_equal(Int(t.glyph_mask(key).unsafe_ptr()), mask)
    _ = held^


def test_a_cache_no_frame_ends_is_bounded() raises -> None:
    var t = TextRenderer()
    _fill_the_cache(t, _GLYPH_FRAME_LIMIT)
    _ = t.width("Q", _style(TextAlign.TOP_LEFT), 1.0)
    assert_equal(len(t._glyphs), 1)


def _alpha_column_peak(m: MemorySurface, y: Int) -> Int:
    """The column where row `y` is most opaque."""
    var best = 0
    for x in range(m.width):
        if m.pixel(x, y).alpha > m.pixel(best, y).alpha:
            best = x
    return best


def test_a_blurred_glyph_peaks_under_its_stem() raises -> None:
    # "l" is one vertical stem: blurred, it spreads sideways but stays
    # centred where the plain glyph's ink is.
    var style = _style(TextAlign.CENTER)
    style.font_size = 40
    var plain = MemorySurface(120, 120)
    var blurred = MemorySurface(120, 120)
    var t = TextRenderer()
    t.render(plain.surface(), "l", 60.0, 60.0, style, 1.0)
    t.render(blurred.surface(), "l", 60.0, 60.0, style, 1.0, 6)
    var box = _ink_box(plain)
    var wide = _ink_box(blurred)
    var mid = (box[1] + box[3]) // 2
    var stem = (box[0] + box[2]) // 2
    assert_true(abs(_alpha_column_peak(blurred, mid) - stem) <= 1)
    assert_true(wide[0] < box[0] and wide[2] > box[2], "the blur didn't spread")
    assert_true(blurred.pixel(stem, mid).alpha < 255, "the stem stayed hard")


def test_a_repeated_blurred_render_hits_the_cache() raises -> None:
    var t = TextRenderer()
    var m = MemorySurface(200, 120)
    t.render(m.surface(), "Hi", 40.0, 30.0, _style(TextAlign.CENTER), 1.0, 4)
    var entries = len(t._glyphs)
    t.render(m.surface(), "Hi", 40.0, 30.0, _style(TextAlign.CENTER), 1.0, 4)
    assert_equal(len(t._glyphs), entries)
    # A different blur is a different mask.
    t.render(m.surface(), "Hi", 40.0, 30.0, _style(TextAlign.CENTER), 1.0, 5)
    assert_true(len(t._glyphs) > entries)


def test_text_align_writes_its_constant_name() raises -> None:
    assert_equal(String(TextAlign.TOP), "TextAlign.TOP")
    assert_equal(String(TextAlign.BOTTOM_RIGHT), "TextAlign.BOTTOM_RIGHT")
    assert_equal(String(TextAlign(99)), "TextAlign(99)")


def test_width_is_the_distance_alignment_moves_text_by() raises -> None:
    var t = TextRenderer()
    var left = t.layout("Hi", 40.0, 30.0, _style(TextAlign.LEFT), 1.0)
    var right = t.layout("Hi", 40.0, 30.0, _style(TextAlign.RIGHT), 1.0)
    assert_equal(
        left[0].x - right[0].x, t.width("Hi", _style(TextAlign.LEFT), 1.0)
    )


def test_width_of_a_string_is_the_sum_of_its_parts() raises -> None:
    var t = TextRenderer()
    var style = _style(TextAlign.LEFT)
    var whole = t.width("Hé!", style, 1.0)
    assert_true(whole > 0)
    assert_equal(
        whole,
        t.width("H", style, 1.0)
        + t.width("é", style, 1.0)
        + t.width("!", style, 1.0),
    )
    assert_equal(t.width("", style, 1.0), 0)


def _line_height() raises -> Int:
    """The packaged face's baseline-to-baseline distance at `_style`'s size."""
    var font = _default_font()
    return font._vertical_metrics(24)[2]


def test_a_newline_starts_a_line_below() raises -> None:
    var t = TextRenderer()
    var placed = t.layout("H\nH", 40.0, 30.0, _style(TextAlign.TOP_LEFT), 1.0)
    assert_equal(len(placed), 2)
    assert_equal(placed[1].x, placed[0].x)
    assert_true(_line_height() > 0)
    assert_equal(placed[1].y - placed[0].y, _line_height())


def test_a_carriage_return_takes_no_glyph() raises -> None:
    var t = TextRenderer()
    var style = _style(TextAlign.TOP_LEFT)
    var windows = t.layout("H\r\nH", 40.0, 30.0, style, 1.0)
    var unix = t.layout("H\nH", 40.0, 30.0, style, 1.0)
    assert_equal(len(windows), len(unix))
    for i in range(len(unix)):
        assert_equal(windows[i].x, unix[i].x)
        assert_equal(windows[i].y, unix[i].y)


def test_each_line_is_aligned_on_its_own() raises -> None:
    var t = TextRenderer()
    var style = _style(TextAlign.RIGHT)
    var placed = t.layout("Hi\nH", 40.0, 30.0, style, 1.0)
    # The second line's "H" ends where the first line's "i" does.
    assert_equal(placed[2].x - placed[0].x, t.width("i", style, 1.0))


def test_alignment_anchors_the_whole_block() raises -> None:
    var t = TextRenderer()
    var one = t.layout("H", 40.0, 30.0, _style(TextAlign.CENTER), 1.0)
    var two = t.layout("H\nH", 40.0, 30.0, _style(TextAlign.CENTER), 1.0)
    # Centred, two lines rise half a line from one.
    var font = _default_font()
    var m = font._vertical_metrics(24)
    var half_up = (m[0] + m[1]) // 2 - (m[0] + m[1] - m[2]) // 2
    assert_true(abs(half_up - m[2] // 2) <= 1)
    assert_equal(one[0].y - two[0].y, half_up)
    var bottom = t.layout("H\nH", 40.0, 30.0, _style(TextAlign.BOTTOM), 1.0)
    var last = t.layout("H", 40.0, 30.0, _style(TextAlign.BOTTOM), 1.0)
    assert_equal(bottom[1].y, last[0].y)


def test_a_baseline_anchors_the_first_line() raises -> None:
    var t = TextRenderer()
    var small = _style(TextAlign.BASELINE_LEFT)
    var large = _style(TextAlign.BASELINE_LEFT)
    large.font_size = 48
    # An "H" stands on the baseline, whatever its size, the line count, or
    # the letters beside it.
    for style in [small, large]:
        for text in ["H", "H\nH", "Hg"]:
            var h = t.layout(text, 40.0, 60.0, style, 1.0)[0].copy()
            assert_equal(h.y + h.height, 60)
    var left = t.layout("H", 40.0, 60.0, small, 1.0)[0].x
    var middle = t.layout("H", 40.0, 60.0, _style(TextAlign.BASELINE), 1.0)[0].x
    var right = t.layout("H", 40.0, 60.0, _style(TextAlign.BASELINE_RIGHT), 1.0)
    var width = t.width("H", small, 1.0)
    assert_equal(left - middle, Int(width / 2))
    assert_equal(left - right[0].x, width)


def test_line_spacing_multiplies_the_line_height() raises -> None:
    var t = TextRenderer()
    var style = _style(TextAlign.TOP_LEFT)
    var one = t.height("H", style, 1.0)
    for pair in [
        (2.0, 2 * _line_height()),
        (0.0, 0),
        (-1.0, 0),
        (nan[DType.float64](), 0),
    ]:
        style.line_spacing = pair[0]
        var placed = t.layout("H\nH", 40.0, 30.0, style, 1.0)
        assert_equal(placed[1].y - placed[0].y, pair[1])
        assert_equal(t.height("H", style, 1.0), one)
        assert_equal(t.height("H\nH", style, 1.0), one + pair[1])
        assert_equal(t.metrics(style, 1.0)[2], pair[1])


def test_width_is_the_widest_line() raises -> None:
    var t = TextRenderer()
    var style = _style(TextAlign.LEFT)
    assert_equal(t.width("H\nHi\nH", style, 1.0), t.width("Hi", style, 1.0))


def test_height_grows_by_a_line_per_break() raises -> None:
    var t = TextRenderer()
    var style = _style(TextAlign.LEFT)
    var one = t.height("Hi", style, 1.0)
    assert_true(one > 0)
    assert_equal(t.height("", style, 1.0), one)
    assert_equal(t.height("Hi\n", style, 1.0), one + _line_height())
    assert_equal(t.height("a\nb\nc", style, 1.0), one + 2 * _line_height())


def _same_layout(
    mut t: TextRenderer, wrapped: String, wrap: Int, broken: String
) raises -> Bool:
    """Whether `wrapped`, wrapped at `wrap` pixels, places its glyphs where
    `broken` places them, its line breaks written in."""
    var style = _style(TextAlign.TOP_LEFT)
    var a = t.layout(wrapped, 40.0, 30.0, style, 1.0, wrap=Float64(wrap))
    var b = t.layout(broken, 40.0, 30.0, style, 1.0)
    if len(a) != len(b):
        return False
    for i in range(len(a)):
        if a[i].key != b[i].key or a[i].x != b[i].x or a[i].y != b[i].y:
            return False
    return True


def test_wrapping_breaks_at_the_last_space_that_fits() raises -> None:
    var t = TextRenderer()
    var style = _style(TextAlign.LEFT)
    var whole = t.width("Hi there you", style, 1.0)
    assert_true(_same_layout(t, "Hi there you", whole, "Hi there you"))
    assert_true(_same_layout(t, "Hi there you", whole - 1, "Hi there\nyou"))
    # The widest word.
    var word = t.width("there", style, 1.0)
    assert_true(_same_layout(t, "Hi there you", word, "Hi\nthere\nyou"))


def test_wrapping_drops_the_spaces_it_breaks_at() raises -> None:
    var t = TextRenderer()
    var wrap = t.width("there", _style(TextAlign.LEFT), 1.0)
    assert_true(_same_layout(t, "Hi   there", wrap, "Hi\nthere"))


def test_a_word_wider_than_the_wrap_breaks_between_glyphs() raises -> None:
    var t = TextRenderer()
    var wrap = t.width("Hel", _style(TextAlign.LEFT), 1.0)
    assert_true(_same_layout(t, "Hello", wrap, "Hel\nlo"))
    assert_true(_same_layout(t, "Hi", 0, "H\ni"))


def test_wrapping_keeps_the_newlines() raises -> None:
    var t = TextRenderer()
    var word = t.width("there", _style(TextAlign.LEFT), 1.0)
    assert_true(_same_layout(t, "Hi\nthere you", word, "Hi\nthere\nyou"))
    var wrap = t.width("Hi there", _style(TextAlign.LEFT), 1.0)
    assert_true(_same_layout(t, "Hi there you\nHi", wrap, "Hi there\nyou\nHi"))


def test_wrapped_measures_follow_the_lines() raises -> None:
    var t = TextRenderer()
    var style = _style(TextAlign.LEFT)
    var wrap = Float64(t.width("Hi there", style, 1.0))
    assert_equal(
        t.width("Hi there you", style, 1.0, wrap),
        t.width("Hi there", style, 1.0),
    )
    assert_equal(
        t.height("Hi there you", style, 1.0, wrap),
        t.height("Hi\nyou", style, 1.0),
    )


def _ink_centroid(m: MemorySurface) -> Tuple[Float64, Float64]:
    """The alpha-weighted centre of everything rendered, `(x, y)`."""
    var total = 0.0
    var sx = 0.0
    var sy = 0.0
    for y in range(m.height):
        for x in range(m.width):
            var a = Float64(m.pixel(x, y).alpha)
            total += a
            sx += a * Float64(x)
            sy += a * Float64(y)
    return (sx / total, sy / total)


def test_text_moves_by_quarter_pixels() raises -> None:
    # Text placed a quarter pixel further along is drawn a quarter pixel
    # further along, not snapped to the same whole pixel.
    var previous = _ink_centroid(_render(TextAlign.LEFT, 40.0, 30.0))
    for i in range(1, 5):
        var step = Float64(i) * 0.25
        var now = _ink_centroid(
            _render(TextAlign.LEFT, 40.0 + step, 30.0 + step)
        )
        assert_true(now[0] - previous[0] > 0.15, "x did not move")
        assert_true(now[1] - previous[1] > 0.15, "y did not move")
        assert_true(now[0] - previous[0] < 0.35, "x moved too far")
        assert_true(now[1] - previous[1] < 0.35, "y moved too far")
        previous = now


def test_a_whole_pixel_move_redraws_the_same_glyphs() raises -> None:
    # A whole pixel apart, the fraction is the same, so the same masks land
    # one pixel over.
    var t = TextRenderer()
    var a = t.layout("Hi", 40.25, 30.5, _style(TextAlign.LEFT), 1.0)
    var b = t.layout("Hi", 41.25, 31.5, _style(TextAlign.LEFT), 1.0)
    for i in range(len(a)):
        assert_equal(a[i].key, b[i].key)
        assert_equal(b[i].x - a[i].x, 1)
        assert_equal(b[i].y - a[i].y, 1)


def test_text_left_of_the_origin_rounds_alike() raises -> None:
    # Floored, not truncated: -0.75 is a quarter pixel past -1, as 0.25 is a
    # quarter past 0.
    var t = TextRenderer()
    var a = t.layout("Hi", 0.25, 0.25, _style(TextAlign.LEFT), 1.0)
    var b = t.layout("Hi", -0.75, -0.75, _style(TextAlign.LEFT), 1.0)
    for i in range(len(a)):
        assert_equal(a[i].key, b[i].key)
        assert_equal(a[i].x - b[i].x, 1)
        assert_equal(a[i].y - b[i].y, 1)


def _laid_hi(mut t: TextRenderer) raises -> List[LaidGlyph]:
    return t.laid(t.layout("Hi", 40.0, 30.0, _style(TextAlign.TOP_LEFT), 1.0))


def _drawn(glyphs: List[LaidGlyph]) -> MemorySurface:
    var m = MemorySurface(200, 120)
    draw_glyphs(m.surface(), glyphs, Color.WHITE)
    return m^


def test_laid_glyphs_draw_after_the_cache_is_emptied() raises -> None:
    var t = TextRenderer()
    var glyphs = _laid_hi(t)
    var before = _drawn(glyphs)
    assert_true(_ink_box(before)[2] >= 0, "nothing was drawn")
    t._glyphs.clear()
    assert_true(_same_pixels(_drawn(glyphs), before))


def test_laid_glyphs_draw_after_the_cache_drops_them() raises -> None:
    var t = TextRenderer()
    var glyphs = _laid_hi(t)
    var before = _drawn(glyphs)
    for _ in range(2):
        _fill_the_cache(t, _GLYPH_CACHE_LIMIT)
        t.end_frame()
    assert_equal(len(t._glyphs), 0)
    assert_true(_same_pixels(_drawn(glyphs), before))


def test_the_cache_fills_partway_through_a_string() raises -> None:
    # One short of the limit, a string of new glyphs takes the cache past it.
    # Aging it at the first of them would lose the keys measured before,
    # and the layout would fail to read them back.
    var t = TextRenderer()
    _fill_the_cache(t, _GLYPH_FRAME_LIMIT - 1)
    var placed = t.layout("Hello", 40.0, 30.0, _style(TextAlign.TOP_LEFT), 1.0)
    assert_equal(len(placed), 5)
    for ref g in placed:
        _ = t.glyph_mask(g.key)
    # The next string starts by aging it.
    _ = t.layout("Q", 0.0, 0.0, _style(TextAlign.TOP_LEFT), 1.0)
    assert_equal(len(t._glyphs), 1)


def test_laid_glyphs_draw_after_the_slots_run_out() raises -> None:
    var t = TextRenderer()
    var glyphs = _laid_hi(t)
    var before = _drawn(glyphs)
    var f = _default_font()
    for i in range(_FONT_SLOTS):
        var copy = f.copy()
        copy._id = -1 - i
        _ = t._slot(copy)
    assert_equal(len(t._glyphs), 0, "the slots ran out and started over")
    assert_true(_same_pixels(_drawn(glyphs), before))


comptime _PARAGRAPH = (
    "The quick brown fox jumps over the lazy dog, and then it does the same"
    " again for anyone who missed it.\nThe end."
)


def _outline_box(
    placed: List[PlacedOutline], font_size: Float64
) -> Tuple[Float64, Float64, Float64, Float64]:
    """The box round every glyph's points on the curve, y down as in pixels:
    `(x0, y0, x1, y1)`."""
    var x0 = Float64.max
    var y0 = Float64.max
    var x1 = -Float64.max
    var y1 = -Float64.max
    for ref glyph in placed:
        for contour in glyph.outline.contours:
            for segment in contour.segments:
                var x = glyph.position.x + segment.end.x * font_size
                var y = -(glyph.position.y + segment.end.y * font_size)
                x0 = min(x0, x)
                y0 = min(y0, y)
                x1 = max(x1, x)
                y1 = max(y1, y)
    return (x0, y0, x1, y1)


def _baselines(placed: List[PlacedOutline]) -> List[Tuple[Float64, Int]]:
    """Each baseline, from the top, and how many glyphs draw on it."""
    var lines = List[Tuple[Float64, Int]]()
    for ref glyph in placed:
        if len(lines) == 0 or lines[len(lines) - 1][0] != glyph.position.y:
            lines.append((glyph.position.y, 0))
        lines[len(lines) - 1][1] += 1
    return lines^


def test_outlines_break_into_the_frames_own_lines() raises -> None:
    # Every size here gives the masks other rounded advances, so lines broken
    # by the outlines' own widths would differ at some of them.
    var t = TextRenderer()
    for size in [11, 16, 24, 37]:
        var style = _style(TextAlign.TOP_LEFT)
        style.font_size = Float64(size)
        var wrap = Float64(size) * 12.0
        var face = t._face(style)
        var slot = t._slot(face)
        var run = t._measure(slot, _PARAGRAPH, size, 400, 0, wrap)
        var lines = _baselines(t.layout_outlines(_PARAGRAPH, style, 1.0, wrap))
        assert_true(len(run.lines) > 4)
        assert_equal(len(lines), len(run.lines))
        var spacing = lines[0][0] - lines[1][0]
        assert_equal(spacing, Float64(face._vertical_metrics(size)[2]))
        for i in range(len(lines)):
            var drawn = 0
            for j in range(run.lines[i].start, run.lines[i].end):
                if not run.spaces[j]:
                    drawn += 1
            assert_equal(lines[i][1], drawn, String("line ", i, " at ", size))


def test_outlines_lie_where_the_masks_do() raises -> None:
    # One short line, so its unrounded advances can't add up to much.
    var t = TextRenderer()
    for align in [
        TextAlign.TOP_LEFT,
        TextAlign.TOP,
        TextAlign.TOP_RIGHT,
        TextAlign.LEFT,
        TextAlign.CENTER,
        TextAlign.RIGHT,
        TextAlign.BOTTOM_LEFT,
        TextAlign.BOTTOM,
        TextAlign.BOTTOM_RIGHT,
    ]:
        var style = _style(align)
        style.font_size = 40.0
        var m = MemorySurface(200, 200)
        t.render(m.surface(), "Hi\nEl", 100.0, 100.0, style, 1.0)
        var ink = _ink_box(m)
        var box = _outline_box(t.layout_outlines("Hi\nEl", style, 1.0), 40.0)
        var name = String(align)
        assert_true(abs(box[0] + 100.0 - Float64(ink[0])) <= 1.5, name)
        assert_true(abs(box[1] + 100.0 - Float64(ink[1])) <= 1.5, name)
        assert_true(abs(box[2] + 99.0 - Float64(ink[2])) <= 1.5, name)
        assert_true(abs(box[3] + 99.0 - Float64(ink[3])) <= 1.5, name)


def test_outlines_are_in_local_units_at_any_scale() raises -> None:
    var t = TextRenderer()
    var style = _style(TextAlign.LEFT)
    var one = _outline_box(t.layout_outlines("Hi", style, 1.0), 24.0)
    var three = _outline_box(t.layout_outlines("Hi", style, 3.0), 24.0)
    assert_equal(three[0], one[0])
    assert_equal(three[2], one[2])
    assert_true(abs(three[1] - one[1]) <= 1.0)


def test_an_outline_comes_from_the_fallback_too() raises -> None:
    var t = TextRenderer()
    var style = _style(TextAlign.LEFT)
    var placed = t.layout_outlines("\u2648", style, 1.0)
    assert_equal(len(placed), 1)
    var fallback = _fallback_font()
    var expected = fallback._outline(0x2648)
    assert_equal(placed[0].outline.advance, expected.advance)
    assert_equal(len(placed[0].outline.contours), len(expected.contours))


def test_a_tab_is_laid_out_as_four_spaces() raises -> None:
    var t = TextRenderer()
    var style = _style(TextAlign.TOP_LEFT)
    for wrap in [-1.0, 20.0]:
        var tab = t.layout("H\tH", 40.0, 30.0, style, 1.0, wrap=wrap)
        var spaces = t.layout("H    H", 40.0, 30.0, style, 1.0, wrap=wrap)
        assert_equal(len(tab), 2)
        assert_equal(len(spaces), 2)
        for i in range(2):
            assert_equal(tab[i].x, spaces[i].x)
            assert_equal(tab[i].y, spaces[i].y)
    assert_equal(len(t.layout_outlines("H\tH", style, 1.0)), 2)


def test_a_variation_selector_draws_nothing() raises -> None:
    var t = TextRenderer()
    var style = _style(TextAlign.TOP_LEFT)
    var plain = t.width("☀H", style, 1.0)
    for selector in [0xFE0E, 0xFE0F, 0xE0100]:
        var text = String(
            "☀", Codepoint(unsafe_unchecked_codepoint=UInt32(selector)), "H"
        )
        assert_equal(t.width(text, style, 1.0), plain)
        assert_equal(len(t.layout(text, 40.0, 30.0, style, 1.0)), 2)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
