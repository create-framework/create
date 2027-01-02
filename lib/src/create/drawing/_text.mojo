from std.collections import Dict, Optional
from std.memory import ArcPointer
from std.math import floor, max, min
from .text_align import TextAlign
from create.color.color import Color
from create.math import OptionalNumber
from create.math.point import Point
from create.text._glyph_outline import _GlyphOutline
from create.text.font import (
    Font,
    _GlyphInfo,
    _default_font,
    _fallback_font,
)
from ._blur import blur_alpha
from ._raster import blit_alpha_mapped, blit_glyph
from ._image_mapping import mask_mapping
from create.math.transform import Transform
from ._paint import TextStyle
from ._surface import Surface

comptime _MAX_SIZE = 4095
"""The largest pixel size text is rasterised at: 12 bits of the glyph key."""
comptime _MAX_LINE_HEIGHT = 1e6
"""The farthest apart lines are set, in pixels: far off any screen, and small
enough that the lines of a long text still fit in an `Int`."""
comptime _CODEPOINT_MASK = (1 << 21) - 1
"""The bits of a glyph key that hold its codepoint, the lowest."""
comptime _MAX_WEIGHT = 1023
"""The largest weight a key can hold, 10 bits; faces stop at 900 anyway."""
comptime _MAX_BLUR = 511
"""The widest shadow blur, in pixels, a glyph mask is made for: 9 bits."""
comptime _FONT_SLOTS = 128
"""Faces one renderer keys glyphs for before it starts over: 7 bits."""
comptime _SUBPIXELS = 4
"""The steps a pixel is cut into for placing text, along each axis: 2 bits
each of the glyph key.

Text is placed at the nearest quarter pixel, and a glyph is rasterised at
that offset, so text moving by less than a pixel a frame glides rather than
jumping a whole pixel at a time, and rows of text keep their spacing at a
pixel scale that makes it a fraction of a pixel."""

comptime _GLYPH_CACHE_LIMIT = 4096
"""Masks cached before the end of a frame ages the cache, dropping those that
no text has used since it was last aged (`TextRenderer.end_frame`).

Autoscale makes the pixel size a function of the window, so a window being
dragged larger mints a fresh size (and a fresh set of masks) every frame.
Unbounded, that grows without limit.
"""
comptime _GLYPH_FRAME_LIMIT = 16 * _GLYPH_CACHE_LIMIT
"""Masks cached before the cache is aged partway through a frame: far more
than a frame's text needs, so it bounds a program that measures text without
ending a frame."""


def _pixel_size(style: TextStyle, pixel_scale: Float64) -> Int:
    """The font size in pixels: world units scaled, at least one and at most
    `_MAX_SIZE`."""
    return min(max(Int(style.font_size * pixel_scale + 0.5), 1), _MAX_SIZE)


def _key_weight(style: TextStyle) -> Int:
    """The style's weight, clamped into the glyph key's 10 bits."""
    return min(max(style.font_weight.value, 0), _MAX_WEIGHT)


def _subpixel_offset(position: Float64) -> Tuple[Int, Int]:
    """`position`, in device pixels, as the whole pixel at or before its
    nearest `1 / _SUBPIXELS` of a pixel, and how many of those steps past
    that pixel it is, from 0 to `_SUBPIXELS - 1`.

    Floored rather than truncated, so a position just left of or above the
    origin steps the same way as any other.
    """
    var steps = Int(floor(position * Float64(_SUBPIXELS) + 0.5))
    var pixel = Int(floor(Float64(steps) / Float64(_SUBPIXELS)))
    return (pixel, steps - pixel * _SUBPIXELS)


struct PlacedGlyph(Copyable, Movable):
    """One glyph of a laid-out string, positioned in device pixels.

    What `layout` returns and both backends consume: the CPU replay blits the
    cached mask at `(x, y)`, the GPU one packs that same mask into its atlas and
    emits a quad there. Neither re-derives a pen position, so alignment cannot
    drift between them.

    `key` indexes `TextRenderer`'s cache rather than carrying the mask, because
    a mask is a `List[UInt8]` and copying one per character per frame is the
    cost the cache exists to avoid.
    """

    var key: Int
    """`_ensure_glyph`'s key: already cached by the time this is returned."""
    var x: Int
    """Device x of the mask's left edge."""
    var y: Int
    """Device y of the mask's top edge."""
    var width: Int
    var height: Int

    def __init__(out self, key: Int, x: Int, y: Int, width: Int, height: Int):
        self.key = key
        self.x = x
        self.y = y
        self.width = width
        self.height = height


struct PlacedOutline(Copyable, Movable):
    """One glyph of a string laid out as curves, in local units, y up."""

    var outline: _GlyphOutline
    """In ems: the style's font size is what one of them measures."""
    var position: Point
    """Where the glyph's pen is, on its line's baseline."""

    def __init__(out self, var outline: _GlyphOutline, position: Point):
        self.outline = outline^
        self.position = position


comptime _TAB = 9
comptime _NEWLINE = 10
comptime _CARRIAGE_RETURN = 13
comptime _SPACE = 32
comptime _TAB_SPACES = 4
"""How many spaces a tab is laid out as."""


def _is_variation_selector(codepoint: Int) -> Bool:
    """Whether `codepoint` only picks how the character before it looks,
    such as U+FE0F, which asks for an emoji's coloured form, and so draws
    nothing itself."""
    return 0xFE00 <= codepoint <= 0xFE0F or 0xE0100 <= codepoint <= 0xE01EF


comptime NO_WRAP = -1.0
"""The wrap width of text that breaks only at its newlines."""
comptime _WRAP_TOLERANCE = 0.01
"""How far past the wrap width a line may reach, in pixels. A width measured
in pixels is divided by the pixel scale to give a program its own units, and
multiplied by it again to wrap at, which may leave it a rounding error short:
without the tolerance, text wrapped at its own measured width could break."""


@fieldwise_init
struct _Line(ImplicitlyCopyable, Movable):
    """One line of a `_Run`: its glyphs `[start, end)` and their width in
    pixels."""

    var start: Int
    var end: Int
    var width: Int


struct _Run(Movable):
    """A string measured for layout: each glyph's cache key and pen position,
    and the lines they break into. Line breaks take no glyph."""

    var keys: List[Int]
    var pens: List[Int]
    """The pen's x before each glyph, from the run's start, and one more
    after the last: glyphs sit advance to advance with no kerning, so the
    glyphs `[a, b)` are `pens[b] - pens[a]` wide."""
    var spaces: List[Bool]
    """Whether each glyph is a space, where a wrapped line may break."""
    var lines: List[_Line]

    def __init__(out self):
        self.keys = List[Int]()
        self.pens = [0]
        self.spaces = List[Bool]()
        self.lines = List[_Line]()

    def append(mut self, key: Int, advance: Int, space: Bool):
        self.keys.append(key)
        self.pens.append(self.pens[len(self.pens) - 1] + advance)
        self.spaces.append(space)

    def width(self, start: Int, end: Int) -> Int:
        """How wide the glyphs `[start, end)` are, in pixels."""
        return self.pens[end] - self.pens[start]

    def end_line(mut self, start: Int, end: Int):
        self.lines.append(_Line(start, end, self.width(start, end)))


def wrap_width(width: OptionalNumber) -> Float64:
    """The width to wrap at for a `width` keyword: `NO_WRAP` when none was
    given, and 0 for one below it."""
    return max(width.value(), 0.0) if width else NO_WRAP


def _shift(align: TextAlign) -> Float64:
    """How much of a line's width lies left of the anchor: none, half, or
    all of it."""
    var anchor = align._anchor()
    if anchor._right():
        return 1.0
    return 0.0 if anchor._left() else 0.5


def _first_baseline(
    metrics: Tuple[Int, Int, Int], lines: Int, align: TextAlign
) -> Int:
    """How far below the anchor the first of `lines` baselines lies, in
    pixels, for a face with these vertical `metrics`: `align` anchors the box
    from the first line's ascent to the last line's descent, or the first
    baseline itself."""
    if align._is_baseline():
        return 0
    var (ascent, descent, line_height) = metrics
    var block = (lines - 1) * line_height
    var anchor = align._anchor()
    if anchor._top():
        return ascent
    if anchor._bottom():
        return descent - block
    return (ascent + descent - block) // 2


def _line_metrics(
    mut face: Font, style: TextStyle, size: Int
) raises -> Tuple[Int, Int, Int]:
    """`face._vertical_metrics(size)` with the line height multiplied by the
    style's `line_spacing`, which is 0 when below it or not a number."""
    var (ascent, descent, line_height) = face._vertical_metrics(size)
    var spacing = style.line_spacing if style.line_spacing > 0.0 else 0.0
    var apart = min(Float64(line_height) * spacing, _MAX_LINE_HEIGHT)
    return (ascent, descent, Int(apart + 0.5))


struct TextRenderer(Movable):
    """Font ownership and glyph layout, kept out of the rendering surface.

    Holds the loaded faces, so it is the other half of what has to survive a
    frame: reloading a font every frame would be absurd. Lays a string out in
    pixel space and hands each glyph's coverage mask to the rasteriser.
    """

    var _default: Optional[Font]
    """Noto Sans, loaded on first use."""
    var _fallback_font: List[Font]
    var _fallback_attempted: Bool
    var _fonts: Dict[Int, Font]
    """The faces glyphs have been cached for, by slot: the number a glyph
    key carries to say which face drew it. Held so a slot keeps naming its
    face for as long as its keys are cached."""
    var _font_slots: Dict[Int, Int]
    """`Font._id` to its slot."""
    var _glyphs: Dict[Int, ArcPointer[_GlyphInfo]]
    """The masks by key, each shared, so a layout taken through `laid`
    keeps its glyphs when they leave the cache: as it is aged (`_age`), or
    when the slots run out."""
    var _aged_glyphs: Dict[Int, ArcPointer[_GlyphInfo]]
    """The masks that were in `_glyphs` when the cache was last aged, and
    haven't been used since: using one moves it back."""
    var atlas_generation: Int
    """Bumped whenever a glyph key starts meaning a different bitmap: only
    when the slots run out and are handed out afresh. A backend that caches
    glyphs of its own (the GPU atlas does) watches this and drops them.
    Switching fonts does not bump it: each face has keys of its own."""

    def __init__(out self):
        self._default = None
        self._fallback_font = List[Font]()
        self._fallback_attempted = False
        self._fonts = Dict[Int, Font]()
        self._font_slots = Dict[Int, Int]()
        self._glyphs = Dict[Int, ArcPointer[_GlyphInfo]]()
        self._aged_glyphs = Dict[Int, ArcPointer[_GlyphInfo]]()
        self.atlas_generation = 0

    def end_frame(mut self):
        """Age the cache if it is full. Once a frame rather than as soon as
        it fills, so every mask the frame drew is still there for the next:
        text that needs more than `_GLYPH_CACHE_LIMIT` masks a frame takes
        the cache past the limit, rather than being rasterised afresh each
        frame."""
        if len(self._glyphs) >= _GLYPH_CACHE_LIMIT:
            self._age()

    def _age(mut self):
        """Drop the masks not used since the cache was last aged, and set the
        rest aside until they are used again."""
        self._aged_glyphs = self._glyphs^
        self._glyphs = Dict[Int, ArcPointer[_GlyphInfo]]()

    def _ensure_font(mut self) raises:
        """Lazily load the packaged default/fallback fonts on first use.

        Construction opens nothing: a program that renders no text pays no
        freetype or decoding cost. The fallback load is attempted at most
        once; a fallback that fails to open just means no fallback glyphs,
        not a render failure.
        """
        if not self._default:
            self._default = _default_font()
        if not self._fallback_attempted:
            self._fallback_attempted = True
            try:
                self._fallback_font.append(_fallback_font())
            except:
                pass

    def _face(mut self, style: TextStyle) raises -> Font:
        """The face `style` draws text in: its own, or the packaged
        default, and its italic if the style asks for one. The italic has an
        identity of its own, so it takes a slot of its own."""
        self._ensure_font()
        var f = (
            style.font.value().copy() if style.font else self._default.value()
        )
        if style.italic:
            return f._italic()
        return f^

    def _slot(mut self, f: Font) -> Int:
        """The slot `f`'s glyphs are keyed by, assigned on first sight.

        Slots are 10 bits of the key. A renderer that has seen that many
        faces starts over: every cached glyph goes, and `atlas_generation`
        tells the GPU atlas its keys now mean something else.
        """
        if f._id in self._font_slots:
            try:
                return self._font_slots[f._id]
            except:
                pass  # unreachable: just checked
        if len(self._fonts) >= _FONT_SLOTS:
            self._fonts.clear()
            self._font_slots.clear()
            self._glyphs.clear()
            self._aged_glyphs.clear()
            self.atlas_generation += 1
        var slot = len(self._fonts)
        self._fonts[slot] = f.copy()
        self._font_slots[f._id] = slot
        return slot

    def _glyph_key(
        self,
        slot: Int,
        codepoint: Int,
        size: Int,
        weight: Int,
        blur: Int = 0,
        offset: Int = 0,
    ) -> Int:
        """Pack what a mask depends on into one key: 21 bits of codepoint,
        12 of size, 10 of weight, 9 of blur, 7 of font slot, and 4 of
        subpixel offset (see `_subpixel_offset`). Size, weight, and blur are
        clamped into theirs where they enter (`_MAX_SIZE`, `_MAX_WEIGHT`,
        `_MAX_BLUR`)."""
        return (
            codepoint
            | (size << 21)
            | (weight << 33)
            | (blur << 43)
            | (slot << 52)
            | (offset << 59)
        )

    def _ensure_glyph(
        mut self,
        slot: Int,
        codepoint: Int,
        size: Int,
        weight: Int,
        blur: Int = 0,
        offset: Int = 0,
    ) raises -> Int:
        """Cache the mask for `(codepoint, size, weight, blur)` in the face
        in `slot`, moved right and down by the fraction of a pixel `offset`
        packs (see `_subpixel_offset`), and return its key.

        A `blur` above 0 is a shadow's: the plain mask blurred with sigma
        `blur / 2` pixels, grown by the blur's reach and moved back by it, so
        it lays out exactly where the plain glyph does. `blur` is a whole
        number of pixels so that a zooming camera, which changes it
        continuously, mints a new mask only once per pixel.

        Every FreeType call in the text path is behind this miss: rasterising a
        glyph costs an `FT_Load_Char` and an `FT_Render_Glyph` over the C ABI,
        and choosing the face costs an `FT_Get_Char_Index` on top. Laying a
        string out reads each glyph twice (once to measure, once to render), so
        uncached, a static line of text paid all three per character per frame.

        The mask is alpha only and the pen advance is a number, so nothing here
        depends on the fill, the alignment, or the position beyond its
        fraction of a pixel; only these inputs change what is stored.
        """
        var key = self._glyph_key(slot, codepoint, size, weight, blur, offset)
        if key in self._glyphs:
            return key
        if key in self._aged_glyphs:
            self._glyphs[key] = self._aged_glyphs.pop(key)
            return key
        if blur > 0:
            var plain = self._ensure_glyph(
                slot, codepoint, size, weight, 0, offset
            )
            ref g = self._glyphs[plain][]
            var mask = blur_alpha(
                g.pixels, g.width, g.height, Float64(blur) / 2.0
            )
            var blurred = _GlyphInfo(
                mask.width,
                mask.height,
                g.bearing_x - mask.pad,
                g.bearing_y + mask.pad,
                g.advance_x,
            )
            blurred.pixels = mask.pixels.copy()
            self._glyphs[key] = ArcPointer(blurred^)
            return key
        # FreeType's offsets are in 64ths of a pixel, with y up.
        comptime step = 64 // _SUBPIXELS
        var dx = (offset % _SUBPIXELS) * step
        var dy = -(offset // _SUBPIXELS) * step
        # The key names the primary face's slot, so a glyph from the fallback
        # never shares an entry with one of the fallback's own.
        var face = self._glyph_face(slot, codepoint, weight)
        self._glyphs[key] = ArcPointer(face._render(codepoint, size, dx, dy))
        return key

    def _glyph_face(
        self, slot: Int, codepoint: Int, weight: Int
    ) raises -> Font:
        """The face `codepoint` is drawn in for text in the face in `slot`,
        set to `weight`: that one, or, where it has no such glyph, the
        packaged Noto Sans, or else the symbols face. Italic text falls back
        to a face's italic."""
        # A copy shares the face, so its weight is the shared face's.
        var face = self._fonts[slot].copy()
        if not face.has_glyph(codepoint):
            var italic = face._draws_italic
            if self._default and self._default.value().has_glyph(codepoint):
                face = self._default.value().copy()
            elif len(self._fallback_font) > 0:
                face = self._fallback_font[0].copy()
            else:
                italic = False  # the face itself, which draws the gap
            if italic:
                face = face._italic()
        face._set_weight(weight)
        return face^

    def glyph_mask(
        self, key: Int
    ) raises -> ref[self._glyphs[0][].pixels] List[UInt8]:
        """A cached glyph's coverage mask, row-major, 8-bit, by reference."""
        return self._glyphs[key][].pixels

    def _measure(
        mut self,
        slot: Int,
        s: String,
        size: Int,
        weight: Int,
        blur: Int,
        wrap: Float64 = NO_WRAP,
        offset: Int = 0,
    ) raises -> _Run:
        """Cache every glyph of `s`, at the subpixel `offset`, and break it
        into lines: at each newline, and, unless `wrap` is `NO_WRAP`,
        wherever a line would grow wider than `wrap` pixels. An offset moves
        no glyph's advance, so it changes no line.

        A carriage return is dropped, so a Windows line ending breaks once,
        and so is a variation selector. A tab is `_TAB_SPACES` spaces. A
        wrapped line breaks before the last run of spaces that fits, and the
        spaces are dropped, so no line starts or ends with them; a word wider
        than `wrap` alone breaks between its glyphs. Every line keeps at
        least one glyph, so a `wrap` of 0 puts one on each. Spaces may
        overhang `wrap`, as they do in CSS, since nothing is drawn of them.
        """
        # The cache is aged here, before the string's first glyph, and
        # never partway through it: the caller reads every key of the run
        # back from the cache, so each must still be there. One string may
        # take the cache past its limit by its own length.
        if len(self._glyphs) >= _GLYPH_FRAME_LIMIT:
            self._age()
        var run = _Run()
        # The current line's first glyph.
        var start = 0
        # The current line's last run of spaces after a word, where it would
        # break: the run's first space.
        var gap = -1
        for cp in s.codepoints():
            var c = Int(cp)
            if c == _NEWLINE:
                run.end_line(start, len(run.keys))
                start = len(run.keys)
                gap = -1
                continue
            if c == _CARRIAGE_RETURN or _is_variation_selector(c):
                continue
            var repeats = 1
            if c == _TAB:
                c = _SPACE
                repeats = _TAB_SPACES
            var key = self._ensure_glyph(slot, c, size, weight, blur, offset)
            var advance = self._glyphs[key][].advance_x
            var i = len(run.keys)
            var space = c == _SPACE
            while (
                wrap >= 0.0
                and not space
                and i > start
                and Float64(run.width(start, i) + advance)
                > wrap + _WRAP_TOLERANCE
            ):
                if gap > start:
                    run.end_line(start, gap)
                    start = gap
                    while start < i and run.spaces[start]:
                        start += 1
                    gap = -1
                else:
                    run.end_line(start, i)
                    start = i
            if space and i > start and not run.spaces[i - 1]:
                gap = i
            for _ in range(repeats):
                run.append(key, advance, space)
        run.end_line(start, len(run.keys))
        return run^

    def width(
        mut self,
        s: String,
        style: TextStyle,
        pixel_scale: Float64,
        wrap: Float64 = NO_WRAP,
    ) raises -> Int:
        """How wide `layout` makes `s`, in pixels, without placing it: its
        widest line."""
        var size = _pixel_size(style, pixel_scale)
        var slot = self._slot(self._face(style))
        var run = self._measure(slot, s, size, _key_weight(style), 0, wrap)
        var widest = 0
        for ref line in run.lines:
            widest = max(widest, line.width)
        return widest

    def height(
        mut self,
        s: String,
        style: TextStyle,
        pixel_scale: Float64,
        wrap: Float64 = NO_WRAP,
    ) raises -> Int:
        """How tall `layout` makes `s`, in pixels: the top of its first line
        to the bottom of its last, the box `TextAlign` anchors."""
        var size = _pixel_size(style, pixel_scale)
        var face = self._face(style)
        var slot = self._slot(face)
        var run = self._measure(slot, s, size, _key_weight(style), 0, wrap)
        var metrics = _line_metrics(face, style, size)
        return metrics[0] - metrics[1] + (len(run.lines) - 1) * metrics[2]

    def metrics(
        mut self, style: TextStyle, pixel_scale: Float64
    ) raises -> Tuple[Int, Int, Int]:
        """How far the face `style` draws in reaches above its baseline and
        below it, the second negative, and how far apart `layout` sets its
        baselines, in pixels."""
        var face = self._face(style)
        return _line_metrics(face, style, _pixel_size(style, pixel_scale))

    def layout(
        mut self,
        s: String,
        tx: Float64,
        ty: Float64,
        style: TextStyle,
        pixel_scale: Float64,
        blur: Int = 0,
        wrap: Float64 = NO_WRAP,
    ) raises -> List[PlacedGlyph]:
        """Place `s` around the already-mapped anchor `(tx, ty)`, as masks
        blurred by `blur` pixels (see `_ensure_glyph`), broken into lines at
        its newlines and wrapped at `wrap` pixels (see `_measure`).

        The anchor is placed at the nearest `1 / _SUBPIXELS` of a pixel, and
        every glyph is rasterised at that fraction (see `_subpixel_offset`),
        so text drawn at any position lands within an eighth of a pixel of it.

        Glyphs lay out upright in pixel space, y down, so `TextAlign.TOP`/`BOTTOM`
        mean the top and bottom of the text box: the first line's ascent to
        the last line's descent, lines a face's line height apart, times the
        style's `line_spacing`. `TextAlign.BASELINE` means the first line's
        baseline. Each line is aligned horizontally on its own. Under an upright transform the
        caller maps the anchor and the layout is final; under any other it
        lays out around the origin and maps each glyph's rect through
        `glyph_transform`, so the box turns with the text.

        Every glyph is in the cache when this returns, so a caller can read
        each one's mask by key without another FreeType call.
        """
        var size = _pixel_size(style, pixel_scale)
        var face = self._face(style)
        var slot = self._slot(face)
        var weight = _key_weight(style)
        var blur_px = min(max(blur, 0), _MAX_BLUR)

        var x = _subpixel_offset(tx)
        var y = _subpixel_offset(ty)
        var offset = x[1] + y[1] * _SUBPIXELS

        # Two passes: measure every line for alignment, then place.
        var run = self._measure(slot, s, size, weight, blur_px, wrap, offset)

        var metrics = _line_metrics(face, style, size)
        var align = style.text_alignment
        var baseline_y = y[0] + _first_baseline(metrics, len(run.lines), align)

        var placed = List[PlacedGlyph]()
        for ref line in run.lines:
            var cx = x[0] - Int(Float64(line.width) * _shift(align))
            for i in range(line.start, line.end):
                # Bound by reference: the mask stays in the cache rather than
                # being copied out of it once per character.
                var key = run.keys[i]
                ref g = self._glyphs[key][]
                if g.width > 0 and g.height > 0:
                    var x = cx + run.width(line.start, i)
                    placed.append(
                        PlacedGlyph(
                            key,
                            x + g.bearing_x,
                            baseline_y - g.bearing_y,
                            g.width,
                            g.height,
                        )
                    )
            baseline_y += metrics[2]
        return placed^

    def has_outlines(
        mut self, s: String, style: TextStyle, pixel_scale: Float64
    ) raises -> Bool:
        """Whether `layout_outlines` can place every glyph of `s` that
        `layout` draws: false where a font holds one only as a bitmap."""
        var size = _pixel_size(style, pixel_scale)
        var slot = self._slot(self._face(style))
        var weight = _key_weight(style)
        var run = self._measure(slot, s, size, weight, 0)
        for key in run.keys:
            ref mask = self._glyphs[key][]
            if mask.width == 0 or mask.height == 0:
                continue
            var codepoint = key & _CODEPOINT_MASK
            var drawn_in = self._glyph_face(slot, codepoint, weight)
            if len(drawn_in._outline(codepoint).contours) == 0:
                return False
        return True

    def layout_outlines(
        mut self,
        s: String,
        style: TextStyle,
        pixel_scale: Float64,
        wrap: Float64 = NO_WRAP,
    ) raises -> List[PlacedOutline]:
        """Place `s` around the origin as curves, in local units, y up: what
        `layout` places as masks at `pixel_scale` pixels to the unit, wrapped
        at `wrap` pixels.

        The lines are the ones `layout` breaks, and sit where it puts them. A
        glyph follows the one before it by its own advance, which a mask's
        rounds to a whole pixel, so letters are spaced evenly at any size, and
        a line may be a little narrower or wider than its masks. A glyph that
        draws nothing is left out.
        """
        var size = _pixel_size(style, pixel_scale)
        var face = self._face(style)
        var slot = self._slot(face)
        var weight = _key_weight(style)
        var run = self._measure(slot, s, size, weight, 0, wrap)

        var metrics = _line_metrics(face, style, size)
        var align = style.text_alignment
        var baseline = _first_baseline(metrics, len(run.lines), align)

        var placed = List[PlacedOutline]()
        for ref line in run.lines:
            var first = len(placed)
            var pen = 0.0
            for i in range(line.start, line.end):
                var codepoint = run.keys[i] & _CODEPOINT_MASK
                var drawn_in = self._glyph_face(slot, codepoint, weight)
                var outline = drawn_in._outline(codepoint)
                var advance = outline.advance * style.font_size
                if len(outline.contours) > 0:
                    placed.append(
                        PlacedOutline(
                            outline^,
                            Point(pen, -Float64(baseline) / pixel_scale),
                        )
                    )
                pen += advance
            for i in range(first, len(placed)):
                placed[i].position.x -= pen * _shift(align)
            baseline += metrics[2]
        return placed^

    def laid(self, placed: List[PlacedGlyph]) raises -> List[LaidGlyph]:
        """`placed` with a share of each glyph's mask, so it can be drawn
        after the cache has been emptied, and without touching the cache:
        by another thread too."""
        var out = List[LaidGlyph](capacity=len(placed))
        for ref p in placed:
            out.append(LaidGlyph(self._glyphs[p.key], p.x, p.y))
        return out^

    def render[
        o: Origin[mut=True]
    ](
        mut self,
        surf: Surface[o],
        s: String,
        tx: Float64,
        ty: Float64,
        style: TextStyle,
        pixel_scale: Float64,
        blur: Int = 0,
        wrap: Float64 = NO_WRAP,
    ) raises:
        """Lay `s` out and draw it upright, in one call."""
        var placed = self.layout(s, tx, ty, style, pixel_scale, blur, wrap)
        draw_glyphs(surf, self.laid(placed), style.text_color)


struct LaidGlyph(Copyable, Movable):
    """A glyph of a laid-out string with a share of its mask: what drawing
    text reads, rather than the glyph cache."""

    var glyph: ArcPointer[_GlyphInfo]
    var x: Int
    """Device x of the mask's left edge, as in `PlacedGlyph`."""
    var y: Int
    """Device y of the mask's top edge."""

    def __init__(out self, glyph: ArcPointer[_GlyphInfo], x: Int, y: Int):
        self.glyph = glyph
        self.x = x
        self.y = y


def draw_glyphs[
    o: Origin[mut=True]
](surf: Surface[o], glyphs: List[LaidGlyph], color: Color):
    """Blit text laid out upright in device pixels, in `color`."""
    for ref g in glyphs:
        blit_glyph(surf, g.glyph[], g.x, g.y, color)


def draw_glyphs_mapped[
    o: Origin[mut=True]
](surf: Surface[o], glyphs: List[LaidGlyph], mapped: Transform, color: Color):
    """Blit text laid out upright around the origin, every glyph mapped onto
    the device by `mapped` (`glyph_transform`): text turned, sheared, or
    mirrored with its transform."""
    for ref g in glyphs:
        ref mask = g.glyph[]
        blit_alpha_mapped(
            surf,
            mask.pixels.unsafe_ptr(),
            mask.width,
            mask.height,
            mask_mapping(mapped, g.x, g.y, mask.width, mask.height),
            color,
        )
