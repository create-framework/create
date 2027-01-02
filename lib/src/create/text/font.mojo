from std.atomic import Atomic
from std.collections import Optional
from std.ffi import _DLHandle, _Global, c_long
from std.memory import ArcPointer, unsafe_memcpy
from std.math import abs
from std.os import abort
from std.sys import size_of

from create._bytes import cstr, decode_base64, le_uint, sign_extend_32
from create._library import load_library
from create._native import (
    DIFFERENT_VERSION,
    Slot,
    address,
    check,
    entry,
    layout_of,
)
from create._path import _caller_relative, _open_file
from create.math import Point
from ._glyph_outline import _GlyphOutline, _contour
from ._noto import _NOTO_SANS, _NOTO_SANS_ITALIC, _NOTO_SANS_SYMBOLS
from .font_weight import FontWeight


comptime _LoadFont = def(Int, Int, Int, Int, Int) thin abi("C") -> Bool
"""`create_font_load`: the address of the resolved path, of the resolved
italic path (an `Optional[String]`), of the `Optional[Font]` to load
into, the program's `_FONT_LAYOUT`, and the address of the error
`String`; `False`, having written the error, if a file can't be read as a
font or the layouts differ."""

comptime _HasGlyph = def(Int, Int, Int) thin abi("C") -> Int
"""`create_font_has_glyph`: the addresses of the `Font` and of the character,
and the program's `_FONT_LAYOUT`; 1 if the font has it, 0 if it doesn't, and
-1 if the layouts differ."""

comptime _FONT_LAYOUT = layout_of[Font, _FontFaces, _Face]()
"""The sizes of `Font` and of the faces it shares, as one number: the program
passes it to the library, which refuses a value laid out differently from its
own."""

# The packaged faces: Noto Sans for text, Noto Sans Italic for its italic,
# and Noto Sans Symbols for codepoints the first face has no glyph for. All
# three are under the OFL in `fonts/`.
#
# They are compiled into the library (`_noto.mojo`, generated from `fonts/` by
# `lib/scripts/embed_fonts.sh`) rather than read from disk, so text works from any
# directory and a built program needs no files beside it. Each is decoded
# once per process, on the first text render, into a global FreeType reads
# straight from: memory a face is opened on must outlive it, and a global
# outlives every face.


def _decode_noto_sans() -> List[UInt8]:
    return decode_base64(_NOTO_SANS)


def _decode_noto_sans_italic() -> List[UInt8]:
    return decode_base64(_NOTO_SANS_ITALIC)


def _decode_noto_sans_symbols() -> List[UInt8]:
    return decode_base64(_NOTO_SANS_SYMBOLS)


comptime _NOTO_SANS_BYTES = _Global["create_noto_sans", _decode_noto_sans]
comptime _NOTO_SANS_ITALIC_BYTES = _Global[
    "create_noto_sans_italic", _decode_noto_sans_italic
]
comptime _NOTO_SANS_SYMBOLS_BYTES = _Global[
    "create_noto_sans_symbols", _decode_noto_sans_symbols
]


@fieldwise_init
struct _FontSource(ImplicitlyCopyable, Movable):
    """Where a face is read from: the file at `name`, or, with an `address`,
    the `length` bytes there, a packaged face that `name` only labels."""

    var name: String
    var address: Int
    var length: Int

    @staticmethod
    def file(path: String) -> _FontSource:
        return _FontSource(path, 0, 0)

    @staticmethod
    def packaged(name: String, ref bytes: List[UInt8]) -> _FontSource:
        return _FontSource(name, Int(bytes.unsafe_ptr()), len(bytes))


def _noto_sans() raises -> _FontSource:
    """Noto Sans, the face every text render uses unless `canvas.font` swaps
    it."""
    return _FontSource.packaged(
        "NotoSans.ttf", _NOTO_SANS_BYTES.get_or_create_ptr()[]
    )


def _noto_sans_italic() raises -> _FontSource:
    """Noto Sans Italic, the default face's italic: variable on the same
    axes, so `font_weight` reaches it too."""
    return _FontSource.packaged(
        "NotoSans-Italic.ttf", _NOTO_SANS_ITALIC_BYTES.get_or_create_ptr()[]
    )


def _noto_sans_symbols() raises -> _FontSource:
    """Noto Sans Symbols, consulted for codepoints the default face lacks."""
    return _FontSource.packaged(
        "NotoSansSymbols.ttf", _NOTO_SANS_SYMBOLS_BYTES.get_or_create_ptr()[]
    )


def _default_font() raises -> Font:
    """Noto Sans with its italic: what text is drawn in without a font."""
    return Font._open(_noto_sans(), _noto_sans_italic())


def _fallback_font() raises -> Font:
    """Noto Sans Symbols: where a glyph the drawing face lacks comes from."""
    return Font._open(_noto_sans_symbols())


def _open_default_font() -> Optional[Font]:
    try:
        return _default_font()
    except:
        return None


comptime _DEFAULT_FONT = _Global["create_default_font", _open_default_font]
"""The open face `Font.DEFAULT` answers `has_glyph` from, or none where the
font engine can't start. Each text renderer draws with one of its own."""


def _is_variation_selector(codepoint: Int) -> Bool:
    """Whether `codepoint` only picks how the character before it looks,
    such as U+FE0F, which asks for an emoji's coloured form, and so draws
    nothing itself."""
    return 0xFE00 <= codepoint <= 0xFE0F or 0xE0100 <= codepoint <= 0xE01EF


# FT_FaceRec offsets
comptime _FACE_STYLE_FLAGS = 24  # FT_Long
comptime _FACE_NUM_FIXED_SIZES = 56  # FT_Int
comptime _FACE_AVAILABLE_SIZES = 64  # FT_Bitmap_Size* array
comptime _FACE_UNITS_PER_EM = 136  # FT_UShort
comptime _FACE_GLYPH = 152
comptime _FACE_SIZE = 160  # FT_Size* pointer

# FT_SizeRec: face(8) + generic(16) = metrics at offset 24
# FT_Size_Metrics: x_ppem(2)+y_ppem(2)+pad(4)+x_scale(8)+y_scale(8) = ascender at +24, descender at +32, height at +40
comptime _SIZE_METRICS = 24
comptime _METRICS_ASC = 24
comptime _METRICS_DESC = 32
comptime _METRICS_HEIGHT = 40

# FT_Bitmap_Size: height(2)+width(2)+pad(4)+size(8)+x_ppem(8)+y_ppem(8)
comptime _FIXED_SIZE_Y_PPEM = 24  # 26.6 fixed point
comptime _FIXED_SIZE_SIZE = 32  # sizeof(FT_Bitmap_Size)

# FT_MM_Var offsets (64-bit layout: 3×UInt(4)+pad(4)+pointer(8))
comptime _MM_NUM_AXIS = 0
comptime _MM_AXIS = 16

# FT_Var_Axis offsets (64-bit layout: ptr(8)+3×Fixed(8)+ULong(8)+UInt(4)+pad(4) = 48 bytes)
comptime _AXIS_MIN = 8  # FT_Fixed minimum design value (16.16)
comptime _AXIS_DEF = 16  # FT_Fixed default design value (16.16)
comptime _AXIS_MAX = 24  # FT_Fixed maximum design value (16.16)
comptime _AXIS_TAG = 32  # FT_ULong 4-char tag
comptime _AXIS_SIZE = 48  # sizeof(FT_Var_Axis)

comptime _TAG_WGHT = 0x77676874  # 'wght'
comptime _TAG_ITAL = 0x6974616C  # 'ital'
comptime _TAG_SLNT = 0x736C6E74  # 'slnt'

comptime _SHEAR = 13933
"""tan(12°) in 16.16 fixed point: the lean of an italic synthesised by
shearing a face that has none of its own."""

comptime _FT_STYLE_FLAG_BOLD = 2
comptime _FT_SFNT_OS2 = 2
comptime _OS2_WEIGHT_CLASS = 4  # TT_OS2's usWeightClass, FT_UShort

comptime _BOLD_FROM = 600
"""The weight from which a font with no weight axis is thickened, and below
which a font's own weight leaves it to be: CSS's rule for a synthesised bold,
so a medium weight leaves a pixel font crisp."""
comptime _BOLD_STRENGTH = 0x0AAA
"""How much thicker 300 more of weight, regular to bold, makes a stem, as a
16.16 fraction of an em: 1/24, as FreeType's own synthesised bold."""

# FT_GlyphSlotRec offsets
comptime _GLYPH_ADVANCE = 128  # FT_Vector: x = first FT_Pos (8 bytes)
comptime _GLYPH_BITMAP = 152  # FT_Bitmap struct
comptime _GLYPH_BMP_LEFT = 192  # FT_Int (signed, 4 bytes)
comptime _GLYPH_BMP_TOP = 196  # FT_Int (signed, 4 bytes)

comptime _GLYPH_FORMAT = 144  # FT_Glyph_Format, a 4-char tag
comptime _GLYPH_OUTLINE = 200  # FT_Outline struct

# FT_Outline field offsets (relative to outline start)
comptime _OUTLINE_N_CONTOURS = 0  # 16-bit count
comptime _OUTLINE_POINTS = 8  # FT_Vector*: two FT_Pos (8 bytes each)
comptime _OUTLINE_TAGS = 16  # 1 byte for each point
comptime _OUTLINE_CONTOURS = 24  # 16-bit index of each contour's last point

# FT_Bitmap field offsets (relative to bitmap start)
comptime _BMP_ROWS = 0
comptime _BMP_WIDTH = 4
comptime _BMP_PITCH = 8
comptime _BMP_BUFFER = 16
comptime _BMP_NUM_GRAYS = 24  # FT_UShort
comptime _BMP_PIXEL_MODE = 26  # 1 byte
comptime _BMP_WORDS = 5  # sizeof(FT_Bitmap), in 8-byte words

comptime _FT_LOAD_DEFAULT = 0
comptime _FT_LOAD_NO_SCALE = 1  # font units, unhinted
comptime _FT_LOAD_IGNORE_TRANSFORM = 1 << 11
comptime _FT_GLYPH_FORMAT_OUTLINE = 0x6F75746C  # 'outl'
comptime _FT_RENDER_MODE_NORMAL = 0
comptime _FT_PIXEL_MODE_GRAY = 2  # a byte for each pixel, 0 to 255


def _layout_matches(face: Int) raises -> Bool:
    """Whether FreeType's structures are laid out as the offsets above say.

    The offsets are for a 64-bit `long`, as on Linux and macOS, which the
    compiler checks. A newly opened face already has a glyph slot and a size,
    and each points back at the face (`FT_GlyphSlotRec.face`, 8 bytes in,
    and `FT_SizeRec.face`, at the start), so reading those back checks the
    face's offsets against the library actually loaded.

    A word read at a wrong offset is read through only if it could be a
    pointer (`_could_be_pointer`), so a count or a flag there fails the
    check rather than crashing it. Where another pointer sits there, it is
    read through, which fails the check unless what it points at is too
    small to read, and then crashes.
    """
    comptime assert (
        size_of[c_long]() == 8
    ), "FreeType's offsets in font.mojo are for a 64-bit long"
    var glyph = _read_ptr(face + _FACE_GLYPH)
    var size = _read_ptr(face + _FACE_SIZE)
    return (
        _could_be_pointer(glyph)
        and _could_be_pointer(size)
        and _read_ptr(glyph + 8) == face
        and _read_ptr(size) == face
    )


def _could_be_pointer(word: Int) -> Bool:
    """Whether `word` could be the address of a structure FreeType
    allocated: past the first 64 KiB, which no process maps, and aligned to
    8 bytes, as every allocation is. A count, a flag, or a small offset is
    neither."""
    return word >= 0x10000 and word % 8 == 0


# These wrap `le_uint` rather than being replaced by it: reading a C struct
# field means copying it out of foreign memory first. The copy is what differs
# from the image decoders; the assembly is not, so only that is shared.


def _foreign(addr: Int) -> Pointer[UInt8, MutUntrackedOrigin]:
    """The bytes FreeType owns at `addr`."""
    return Pointer[UInt8, MutUntrackedOrigin](unsafe_from_address=addr)


def _read_u16(addr: Int) raises -> Int:
    var buf = Array[UInt8, 2](fill=0)
    unsafe_memcpy(dest=buf.unsafe_ptr(), src=_foreign(addr), count=2)
    return le_uint(buf.unsafe_ptr(), 0, 2)


def _read_u32(addr: Int) raises -> Int:
    var buf = Array[UInt8, 4](fill=0)
    unsafe_memcpy(dest=buf.unsafe_ptr(), src=_foreign(addr), count=4)
    return le_uint(buf.unsafe_ptr(), 0, 4)


def _read_i32(addr: Int) raises -> Int:
    return sign_extend_32(_read_u32(addr))


def _read_ptr(addr: Int) raises -> Int:
    var buf = Array[UInt8, 8](fill=0)
    unsafe_memcpy(dest=buf.unsafe_ptr(), src=_foreign(addr), count=8)
    return le_uint(buf.unsafe_ptr(), 0, 8)


struct _GlyphInfo(Movable):
    """One rendered glyph: its coverage mask and where to put it.

    The mask is alpha only: the colour comes from the style at blit time, so
    one cached glyph serves every colour it is ever rendered in. `TextRenderer`
    keeps them, keyed by codepoint, pixel size, and weight; a `Font` renders
    one and forgets it.
    """

    var pixels: List[UInt8]  # 8-bit greyscale alpha, row-major
    var width: Int
    var height: Int
    var bearing_x: Int  # horizontal offset from pen to glyph left edge
    var bearing_y: Int  # vertical offset from baseline to glyph top
    var advance_x: Int  # horizontal pen advance in pixels

    def __init__(
        out self,
        width: Int,
        height: Int,
        bearing_x: Int,
        bearing_y: Int,
        advance_x: Int,
    ):
        self.pixels = List[UInt8](length=width * height, fill=0)
        self.width = width
        self.height = height
        self.bearing_x = bearing_x
        self.bearing_y = bearing_y
        self.advance_x = advance_x


def _scaled_glyph(g: _GlyphInfo, to: Int, of: Int) -> _GlyphInfo:
    """`g`, a glyph of size `of`, drawn at size `to` with its advance as it
    is. Each pixel is the average of what it covers of `g`, so a smaller glyph
    is smooth and one a whole number of times larger keeps its hard edges.

    Lengths are counted in units that make a pixel of `g` `to` long and a
    pixel of the result `of` long, which keeps every edge a whole number.
    """
    var left = g.bearing_x * to
    var top = -g.bearing_y * to  # y down from the baseline
    var x0 = left // of
    var y0 = top // of
    var x1 = -(-(left + g.width * to) // of)
    var y1 = -(-(top + g.height * to) // of)
    var out = _GlyphInfo(x1 - x0, y1 - y0, x0, -y0, g.advance_x)
    var area = of * of
    for y in range(out.height):
        var y_start = (y0 + y) * of - top
        var y_end = y_start + of
        var rows = range(max(y_start // to, 0), min(-(-y_end // to), g.height))
        for x in range(out.width):
            var x_start = (x0 + x) * of - left
            var x_end = x_start + of
            var total = 0
            for row in rows:
                var across = 0
                for column in range(
                    max(x_start // to, 0), min(-(-x_end // to), g.width)
                ):
                    var covered = min(x_end, (column + 1) * to) - max(
                        x_start, column * to
                    )
                    across += covered * Int(g.pixels[row * g.width + column])
                total += across * (
                    min(y_end, (row + 1) * to) - max(y_start, row * to)
                )
            out.pixels[y * out.width + x] = UInt8((total + area // 2) // area)
    return out^


def _new_font_ids() -> Atomic[Int64]:
    return Atomic[Int64](0)


comptime _FONT_IDS = _Global["create_font_ids", _new_font_ids]
"""Process-wide counter behind `Font._id`, global for the same reason as
`Image`'s: uniqueness between fonts, whichever renderer draws them."""


def _next_font_id() raises -> Int:
    """The next never-yet-used font identity, from 1."""
    return Int(_FONT_IDS.get_or_create_ptr()[].fetch_add(1)) + 1


struct _Face(Movable):
    """One open FreeType face and the library instance it was opened with,
    closed when dropped. Shared by every copy of the `Font` that opened it.

    Size and weight are sticky state on the face rather than arguments to
    `render`, which is why both setters return early when nothing changed:
    re-scaling a face or re-solving its variation axes per glyph would be paid
    on every character of every string.

    Opened `slanted`, a face draws its file's italic: the `ital` axis at 1 or
    the `slnt` axis at its forward end where the file has one, otherwise its
    upright glyphs sheared. Fixed for the face's life, since an italic is a
    different face as far as any glyph cache is concerned.

    A weight is the `wght` axis where the file has one. Otherwise a bold one
    thickens the glyphs of a font that isn't bold already.
    """

    var _ft: _DLHandle  # FreeType, kept so no call has to find it again
    var _lib: Int  # FT_Library opaque pointer
    var _face: Int  # FT_Face opaque pointer
    var _size: Int  # last set pixel height
    var _strike: Int  # size of the bitmaps scaled to `_size` (26.6), else 0
    var _weight: Int  # last set design-space weight (100–900)
    var _boldness: Int  # stem thickening (16.16 of an em) for it, else 0
    var _italic_tag: Int  # 'ital' or 'slnt' when slanted by an axis, else 0
    var _italic_coord: Int  # that axis's design value (16.16)
    var sheared: Bool  # slanted by a transform, the file having no italic
    var ascender: Int  # pixels above baseline (positive)
    var descender: Int  # pixels below baseline (negative)
    var line_height: Int  # pixels from one baseline to the next

    def __init__(
        out self,
        source: _FontSource,
        size: Int,
        weight: Int,
        slanted: Bool = False,
    ) raises:
        var ft: _DLHandle
        try:
            ft = load_library("libfreetype", 6)
        except:
            raise Error(
                "cannot start the font engine (FreeType unavailable): ",
                source.name,
            )
        self._ft = ft

        var lib_buf = Array[UInt8, 8](fill=0)
        if ft.call["FT_Init_FreeType", Int32](lib_buf.unsafe_ptr()) != 0:
            raise Error("cannot start the font engine: ", source.name)
        self._lib = _read_ptr(Int(lib_buf.unsafe_ptr()))

        var face_buf = Array[UInt8, 8](fill=0)
        var error: Int32
        if source.address:
            error = ft.call["FT_New_Memory_Face", Int32](
                self._lib,
                source.address,
                source.length,
                Int(0),
                face_buf.unsafe_ptr(),
            )
        else:
            # FreeType doesn't say why it can't open a file, so a missing one
            # raises here, as every loader's does.
            with _open_file(source.name, "r"):
                pass
            var cpath = cstr(source.name)
            error = ft.call["FT_New_Face", Int32](
                self._lib, cpath.unsafe_ptr(), Int(0), face_buf.unsafe_ptr()
            )
            # FFI rule 1: the path buffer must outlive the call that read it.
            _ = cpath^
        if error != 0:
            _ = ft.call["FT_Done_FreeType", Int32](self._lib)
            raise Error("cannot read the file as a font: ", source.name)
        var face = _read_ptr(Int(face_buf.unsafe_ptr()))
        if not _layout_matches(face):
            _ = ft.call["FT_Done_Face", Int32](face)
            _ = ft.call["FT_Done_FreeType", Int32](self._lib)
            raise Error(
                (
                    "cannot use the font engine (FreeType's structures are not"
                    " laid out as Create reads them): "
                ),
                source.name,
            )
        self._face = face
        self._size = 0
        self._strike = 0
        self._weight = 0
        self._boldness = 0
        self._italic_tag = 0
        self._italic_coord = 0
        self.sheared = False
        self.ascender = 0
        self.descender = 0
        self.line_height = 0
        if slanted:
            self._slant()
        self._set_size(size)
        self._set_weight(weight)

    def __deinit__(deinit self):
        """Close the face, then the library it belongs to. Nothing can be
        done about a failure this late, so none is raised. It uses the
        FreeType the face was opened with, so a program that drops a face
        doesn't compile `load_library`'s search."""
        _ = self._ft.call["FT_Done_Face", Int32](self._face)
        _ = self._ft.call["FT_Done_FreeType", Int32](self._lib)

    def _set_size(mut self, size: Int) raises:
        """Scale the face to `size` pixels, or, for a face that holds only
        bitmaps and has none of that size, pick the nearest size it has, which
        its metrics here and its glyphs in `render` are scaled from."""
        if size == self._size:
            return
        self._strike = 0
        if (
            self._ft.call["FT_Set_Pixel_Sizes", Int32](
                self._face, UInt32(0), UInt32(size)
            )
            != 0
        ):
            self._select_nearest_size(size)
        self._size = size
        var size_ptr = _read_ptr(self._face + _FACE_SIZE)
        var m = size_ptr + _SIZE_METRICS
        var ascender = _read_ptr(m + _METRICS_ASC)
        var descender = _read_ptr(m + _METRICS_DESC)
        var line_height = _read_ptr(m + _METRICS_HEIGHT)
        if self._strike == 0:
            self.ascender = ascender >> 6
            self.descender = descender >> 6
            self.line_height = line_height >> 6
            return
        # Rounded as FreeType rounds an outline font's: the ascent and descent
        # outwards, so they hold the glyphs, and the line height to nearest.
        self.ascender = -(-ascender * size // self._strike)
        self.descender = descender * size // self._strike
        self.line_height = self._scaled(line_height)

    def _scaled(self, length: Int) -> Int:
        """A length in the selected bitmaps, in 26.6 fixed point, as whole
        pixels at the face's size."""
        return (length * self._size + self._strike // 2) // self._strike

    def _select_nearest_size(mut self, size: Int) raises:
        """Select the fixed size nearest to `size` pixels, the first of two
        as near, and keep it in `_strike`. A face with no fixed sizes is left
        as it was."""
        var sizes = _read_ptr(self._face + _FACE_AVAILABLE_SIZES)
        var nearest = -1
        var nearest_ppem = 0
        var nearest_distance = Int.max
        for i in range(_read_i32(self._face + _FACE_NUM_FIXED_SIZES)):
            var ppem = _read_ptr(
                sizes + i * _FIXED_SIZE_SIZE + _FIXED_SIZE_Y_PPEM
            )
            var distance = abs(ppem - (size << 6))
            if ppem > 0 and distance < nearest_distance:
                nearest = i
                nearest_ppem = ppem
                nearest_distance = distance
        if (
            nearest >= 0
            and self._ft.call["FT_Select_Size", Int32](
                self._face, Int32(nearest)
            )
            == 0
        ):
            self._strike = nearest_ppem

    def _slant(mut self) raises:
        """Find this file's italic axis, or shear the face if it has none.

        `ital` is a switch, so its maximum is the italic; `slnt` is an angle
        counter-clockwise, so its minimum leans furthest forward. The axis
        takes effect in `_set_weight`, which sets every coordinate at once.
        """
        var ft = self._ft
        var master_buf = Array[UInt8, 8](fill=0)
        if (
            ft.call["FT_Get_MM_Var", Int32](self._face, master_buf.unsafe_ptr())
            == 0
        ):
            var master = _read_ptr(Int(master_buf.unsafe_ptr()))
            var num_axis = _read_u32(master + _MM_NUM_AXIS)
            var axis_ptr = _read_ptr(master + _MM_AXIS)
            for i in range(num_axis):
                var a = axis_ptr + i * _AXIS_SIZE
                var tag = _read_ptr(a + _AXIS_TAG)
                if tag == _TAG_ITAL:
                    self._italic_tag = tag
                    self._italic_coord = Int(Int64(_read_ptr(a + _AXIS_MAX)))
                    break
                if tag == _TAG_SLNT:
                    self._italic_tag = tag
                    self._italic_coord = Int(Int64(_read_ptr(a + _AXIS_MIN)))
            _ = ft.call["FT_Done_MM_Var", Int32](self._lib, master)
        if self._italic_tag != 0:
            return
        # FT_Matrix {xx, xy, yx, yy}, FT_Fixed each: x' = x + tan(12°)·y.
        var matrix = Array[Int64, 4](fill=0)
        matrix[0] = 1 << 16
        matrix[1] = _SHEAR
        matrix[3] = 1 << 16
        ft.call["FT_Set_Transform", NoneType](
            self._face, matrix.unsafe_ptr(), Int(0)
        )
        self.sheared = True

    def _set_weight(mut self, weight: Int) raises:
        """Draw at `weight`: along the weight axis, or, without one, by
        thickening the glyphs (see `_BOLD_FROM`)."""
        if weight == self._weight:
            return
        self._weight = weight
        self._boldness = 0
        if self._set_axes(weight) or weight < _BOLD_FROM:
            return
        var own = self._own_weight()
        if own < _BOLD_FROM:
            self._boldness = _BOLD_STRENGTH * (weight - own) // 300

    def _own_weight(self) raises -> Int:
        """The weight the file says it was drawn at, from 1 to 1000."""
        var os2 = self._ft.call["FT_Get_Sfnt_Table", Int](
            self._face, Int32(_FT_SFNT_OS2)
        )
        if os2 != 0:
            var weight = _read_u16(os2 + _OS2_WEIGHT_CLASS)
            if 1 <= weight <= 1000:
                return weight
        var flags = _read_ptr(self._face + _FACE_STYLE_FLAGS)
        if flags & _FT_STYLE_FLAG_BOLD:
            return FontWeight.BOLD.value
        return FontWeight.REGULAR.value

    def _set_axes(mut self, weight: Int) raises -> Bool:
        """Set every axis of a variable font: its weight to `weight`, its
        italic as the face was opened, and the rest to their defaults.
        Whether it has a weight axis."""
        var ft = self._ft
        var master_buf = Array[UInt8, 8](fill=0)
        if (
            ft.call["FT_Get_MM_Var", Int32](self._face, master_buf.unsafe_ptr())
            != 0
        ):
            return False
        var master = _read_ptr(Int(master_buf.unsafe_ptr()))
        var num_axis = _read_u32(master + _MM_NUM_AXIS)
        var axis_ptr = _read_ptr(master + _MM_AXIS)

        var has_weight = False
        # Build coord array: num_axis FT_Fixed values (8 bytes each, little-endian)
        var coords = List[UInt8](length=num_axis * 8, fill=0)
        for i in range(num_axis):
            var a = axis_ptr + i * _AXIS_SIZE
            var tag = _read_ptr(a + _AXIS_TAG)
            var val = _read_ptr(a + _AXIS_DEF)
            if tag == _TAG_WGHT:
                val = weight << 16
                has_weight = True
            elif tag == self._italic_tag:
                val = self._italic_coord
            var v = val
            for b in range(8):
                coords[i * 8 + b] = UInt8(v & 0xFF)
                v >>= 8

        _ = ft.call["FT_Set_Var_Design_Coordinates", Int32](
            self._face, UInt32(num_axis), coords.unsafe_ptr()
        )
        _ = ft.call["FT_Done_MM_Var", Int32](self._lib, master)
        return has_weight

    def _thicken(self, glyph: Int) raises -> Int:
        """Thicken the glyph loaded in the slot at `glyph` by `_boldness`, and
        return how much further it advances, in 26.6 fixed point.

        An outline grows right and up from where it was. A bitmap smears to
        the right by whole pixels, at least one, and not upwards, which would
        close up the letters of a small pixel font.
        """
        if self._boldness == 0:
            return 0
        var size = self._strike if self._strike != 0 else self._size << 6
        var strength = (size * self._boldness + (1 << 15)) >> 16
        if _read_u32(glyph + _GLYPH_FORMAT) == _FT_GLYPH_FORMAT_OUTLINE:
            _ = self._ft.call["FT_Outline_EmboldenXY", Int32](
                glyph + _GLYPH_OUTLINE, strength, strength
            )
        else:
            strength = max((strength + 32) >> 6, 1) << 6
            _ = self._ft.call["FT_GlyphSlot_Own_Bitmap", Int32](glyph)
            _ = self._ft.call["FT_Bitmap_Embolden", Int32](
                self._lib, glyph + _GLYPH_BITMAP, strength, Int(0)
            )
        # A mark that sits on the letter before it still doesn't advance.
        return strength if _read_ptr(glyph + _GLYPH_ADVANCE) != 0 else 0

    def has_glyph(self, codepoint: Int) raises -> Bool:
        """Whether this face can render this codepoint: how `TextRenderer`
        decides to fall back to the symbols face."""
        var ft = self._ft
        return (
            ft.call["FT_Get_Char_Index", UInt32](self._face, Int(codepoint))
            != 0
        )

    def render(
        mut self, codepoint: Int, size: Int, dx: Int = 0, dy: Int = 0
    ) raises -> _GlyphInfo:
        """Rasterise one glyph at `size` pixels, its outline moved by `dx`
        and `dy` 64ths of a pixel, y up, before it is rasterised. The move
        shows in the bearings and the mask, not in the advance.

        A codepoint this face cannot load or render yields an empty glyph that
        still advances the pen, so a missing character leaves a gap rather than
        collapsing the line or raising mid-string.
        """
        var ft = self._ft
        self._set_size(size)

        # The transform applies when the glyph loads, so it is set for this
        # load alone and put back at once: the shear, or nothing.
        var moved = dx != 0 or dy != 0
        var matrix = Array[Int64, 4](fill=0)
        matrix[0] = 1 << 16
        matrix[1] = _SHEAR
        matrix[3] = 1 << 16
        var matrix_address = Int(matrix.unsafe_ptr()) if self.sheared else 0
        if moved:
            var delta = Array[Int64, 2](fill=0)
            delta[0] = Int64(dx)
            delta[1] = Int64(dy)
            ft.call["FT_Set_Transform", NoneType](
                self._face, matrix_address, Int(delta.unsafe_ptr())
            )
            _ = delta^
        var loaded = ft.call["FT_Load_Char", Int32](
            self._face, codepoint, Int32(_FT_LOAD_DEFAULT)
        )
        if moved:
            ft.call["FT_Set_Transform", NoneType](
                self._face, matrix_address, Int(0)
            )
        _ = matrix^
        if loaded != 0:
            return _GlyphInfo(0, 0, 0, 0, size)

        var glyph = _read_ptr(self._face + _FACE_GLYPH)
        var thicker = self._thicken(glyph)
        if (
            ft.call["FT_Render_Glyph", Int32](
                glyph,
                Int32(_FT_RENDER_MODE_NORMAL),
            )
            != 0
        ):
            return _GlyphInfo(0, 0, 0, 0, size)

        var bmp = glyph + _GLYPH_BITMAP
        var rows = _read_u32(bmp + _BMP_ROWS)
        var width = _read_u32(bmp + _BMP_WIDTH)
        var pitch = _read_i32(bmp + _BMP_PITCH)
        var buf_ptr = _read_ptr(bmp + _BMP_BUFFER)
        var bmp_left = _read_i32(glyph + _GLYPH_BMP_LEFT)
        var bmp_top = _read_i32(glyph + _GLYPH_BMP_TOP)
        # 26.6 fixed point: whole pixels, but for what a bold adds.
        var advance = _read_ptr(glyph + _GLYPH_ADVANCE) + thicker
        var advance_x = (
            advance + 32
        ) >> 6 if self._strike == 0 else self._scaled(advance)

        var g = _GlyphInfo(width, rows, bmp_left, bmp_top, advance_x)
        if buf_ptr == 0 or width == 0 or rows == 0:
            return g^

        # FreeType hands over a glyph the font holds as a bitmap as it is
        # stored, which may pack several pixels into a byte.
        var converted = Array[Int64, _BMP_WORDS](fill=0)
        var converted_address = Int(converted.unsafe_ptr())
        var is_packed = (
            Int(_foreign(bmp + _BMP_PIXEL_MODE)[]) != _FT_PIXEL_MODE_GRAY
        )
        if is_packed:
            if (
                ft.call["FT_Bitmap_Convert", Int32](
                    self._lib, bmp, converted_address, Int32(1)
                )
                != 0
            ):
                return _GlyphInfo(0, 0, 0, 0, advance_x)
            pitch = _read_i32(converted_address + _BMP_PITCH)
            buf_ptr = _read_ptr(converted_address + _BMP_BUFFER)

        var stride = abs(pitch)
        for row in range(rows):
            unsafe_memcpy(
                dest=g.pixels.unsafe_ptr().unsafe_offset(row * width),
                src=_foreign(buf_ptr + row * stride),
                count=width,
            )
        if is_packed:
            # A converted pixel counts from 0 to one less than the levels.
            var levels = _read_u16(converted_address + _BMP_NUM_GRAYS)
            var scale = UInt8(255 // (levels - 1))
            for i in range(len(g.pixels)):
                g.pixels[i] *= scale
            _ = ft.call["FT_Bitmap_Done", Int32](self._lib, converted_address)
        # Passed by address only, so kept alive past the calls by hand.
        _ = converted^
        if self._strike != 0:
            return _scaled_glyph(g, size << 6, self._strike)
        return g^

    def outline(mut self, codepoint: Int) raises -> _GlyphOutline:
        """One glyph's curves, at the face's weight and slant, in ems.

        The glyph loads in the font's own units, so nothing is hinted or
        rounded, and neither the face's size nor its transform takes part:
        the shear of a face without an italic is applied here. A codepoint
        this face can't load yields no contours and advances by an em, as
        `render` does.
        """
        var missing = _GlyphOutline(advance=1.0)
        var units = Float64(_read_u16(self._face + _FACE_UNITS_PER_EM))
        if (
            units == 0.0
            or self._ft.call["FT_Load_Char", Int32](
                self._face,
                codepoint,
                Int32(_FT_LOAD_NO_SCALE | _FT_LOAD_IGNORE_TRANSFORM),
            )
            != 0
        ):
            return missing^
        var glyph = _read_ptr(self._face + _FACE_GLYPH)
        if _read_u32(glyph + _GLYPH_FORMAT) != _FT_GLYPH_FORMAT_OUTLINE:
            return missing^

        var outline = glyph + _GLYPH_OUTLINE
        var advance = Float64(_read_ptr(glyph + _GLYPH_ADVANCE))
        if self._boldness != 0:
            var strength = Int(units) * self._boldness >> 16
            _ = self._ft.call["FT_Outline_EmboldenXY", Int32](
                outline, strength, strength
            )
            if advance != 0.0:
                advance += Float64(strength)
        var out = _GlyphOutline(advance=advance / units)
        var shear = Float64(_SHEAR) / 65536.0 if self.sheared else 0.0
        var positions = _read_ptr(outline + _OUTLINE_POINTS)
        var point_tags = _read_ptr(outline + _OUTLINE_TAGS)
        var ends = _read_ptr(outline + _OUTLINE_CONTOURS)
        var next = 0
        for i in range(_read_u16(outline + _OUTLINE_N_CONTOURS)):
            var points = List[Point]()
            var tags = List[UInt8]()
            var end = _read_u16(ends + 2 * i) + 1
            for j in range(next, end):
                var x = Float64(_read_ptr(positions + 16 * j)) / units
                var y = Float64(_read_ptr(positions + 16 * j + 8)) / units
                points.append(Point(x + shear * y, y))
                tags.append(_foreign(point_tags + j)[])
            next = end
            if len(points) > 0:
                out.contours.append(_contour(points, tags))
        return out^


struct _FontFaces(Movable):
    """What every copy of one `Font` shares: its upright face, its italic once
    something has asked for it, and the identity each is cached by."""

    var upright: _Face
    var italic: Optional[_Face]
    """The partner file's face, opened with the font; otherwise the upright
    file opened slanted, on first use."""
    var upright_id: Int
    var italic_id: Int
    var source: _FontSource
    """Where the upright was read from, read again slanted for an italic."""

    def __init__(
        out self, source: _FontSource, italic_source: Optional[_FontSource]
    ) raises:
        self.upright = _Face(source, 16, FontWeight.REGULAR.value)
        self.italic = None
        if italic_source:
            self.italic = _Face(
                italic_source.value(), 16, FontWeight.REGULAR.value
            )
        self.upright_id = _next_font_id()
        self.italic_id = _next_font_id()
        self.source = source

    def face(
        mut self, italic: Bool
    ) raises -> ref[self.upright, self.italic.value()] _Face:
        """The face to draw upright or italic text in, opening the italic
        first if it has not been yet."""
        if not italic:
            return self.upright
        if not self.italic:
            self.italic = _Face(
                self.source, 16, FontWeight.REGULAR.value, slanted=True
            )
        return self.italic.value()


struct Font(Copyable, ImplicitlyCopyable, Movable, Writable):
    """A typeface loaded from a file: an asset, like an `Image`.

    `Font.load(path)` opens it once; copies share the open face, so a font
    is cheap to keep in a field, a `Style`, or several of each. The face is
    closed when the last copy goes. Size and weight are not part of a font:
    they come from the style each time text is drawn.

    Its italic is the `italic_path` file where one was given, otherwise the
    font's own italic axis, otherwise its upright glyphs sheared.

    Its weights are its weight axis where it is a variable font. A font with
    one weight draws that one, and is thickened from `FontWeight.SEMI_BOLD`
    up unless it is bold already.
    """

    comptime DEFAULT = Font(
        _faces=None,
        _draws_italic=False,
        _id=0,
        _path="NotoSans.ttf",
        _italic_path=String("NotoSans-Italic.ttf"),
    )
    """The packaged Noto Sans, which text is drawn in until a font is set:
    `canvas.font(Font.DEFAULT)` goes back to it."""

    var _faces: Optional[ArcPointer[_FontFaces]]
    """The open faces, or none for `DEFAULT`, a constant, which has none of
    its own: what draws or asks opens the packaged font in its place."""
    var _draws_italic: Bool
    """Whether this copy draws the italic face: what `_italic()` returns, so
    a renderer can treat the italic as a font of its own."""
    var _id: Int
    """The identity of the face this copy draws, unique for the life of the
    process and shared by its copies: what a renderer keys its cached glyphs
    by. The upright and the italic each have their own."""
    var _path: String
    var _italic_path: Optional[String]

    @staticmethod
    @always_inline
    def load(path: String, italic_path: Optional[String] = None) raises -> Font:
        """Open the face at `path`, and the italic at `italic_path` if given.
        Raises with the failing file's absolute path if either is missing or
        cannot be read as a font.

        A relative path is resolved against the directory of the calling
        source file, not the working directory, as `Image.load`'s is.
        """
        # The paths are resolved here, where the program's line is known;
        # the library reads the files and opens the faces, which a program
        # would otherwise compile.
        var resolved = _caller_relative(path)
        var italic_resolved: Optional[String] = None
        if italic_path:
            italic_resolved = _caller_relative(italic_path.value())
        var font = Slot(Optional[Font]())
        var error = Slot(String())
        try:
            var ok = entry[_LoadFont, "create_font_load"]()(
                address(resolved),
                address(italic_resolved),
                font.address(),
                _FONT_LAYOUT,
                error.address(),
            )
            # Passed by address only, so kept alive past the call by hand.
            _ = resolved^
            _ = italic_resolved^
            check(ok, error^)
        except e:
            raise Error("Font.load: ", e)
        var loaded = font^.take()
        return loaded.take()

    @staticmethod
    def _load(path: String, italic_path: Optional[String]) raises -> Font:
        """`load`, from paths already resolved: the library's half."""
        var italic_source: Optional[_FontSource] = None
        if italic_path:
            italic_source = _FontSource.file(italic_path.value())
        return Font._open(_FontSource.file(path), italic_source)

    @staticmethod
    def _open(
        source: _FontSource, italic_source: Optional[_FontSource] = None
    ) raises -> Font:
        """Open the face at `source`, and the italic at `italic_source` if
        given: `load`, from a file or a packaged face. A packaged face's path
        is its file's name."""
        var faces = ArcPointer(_FontFaces(source, italic_source))
        var id = faces[].upright_id
        var italic_path: Optional[String] = None
        if italic_source:
            italic_path = italic_source.value().name
        return Font(
            _faces=faces^,
            _draws_italic=False,
            _id=id,
            _path=source.name,
            _italic_path=italic_path^,
        )

    def __init__(
        out self,
        *,
        var _faces: Optional[ArcPointer[_FontFaces]],
        _draws_italic: Bool,
        _id: Int,
        var _path: String,
        var _italic_path: Optional[String],
    ):
        self._faces = _faces^
        self._draws_italic = _draws_italic
        self._id = _id
        self._path = _path^
        self._italic_path = _italic_path^

    def path(self) -> String:
        """The file it was loaded from. `DEFAULT`, which comes with Create,
        gives only its file's name."""
        return self._path

    def italic_path(self) -> Optional[String]:
        """The file its italic was loaded from, if it was given one."""
        return self._italic_path

    def write_to[W: Writer](self, mut writer: W):
        if self._is_default():
            writer.write("Font.DEFAULT")
            return
        writer.write('Font.load("', self._path, '"')
        if self._italic_path:
            writer.write(', italic_path="', self._italic_path.value(), '"')
        writer.write(")")

    def _italic(self) -> Font:
        """This font drawing its italic face, under the italic's identity."""
        return Font(
            _faces=self._faces,
            _draws_italic=True,
            _id=self._faces.value()[].italic_id,
            _path=self._path,
            _italic_path=self._italic_path,
        )

    def _is_default(self) -> Bool:
        """Whether this is `DEFAULT`, with no open faces of its own."""
        return not self._faces

    def has_glyph(self, character: String) -> Bool:
        """Whether the font itself can draw `character`, such as `"é"`. In a
        longer string, whether it can draw every character.

        `canvas.text` draws a character the font lacks from Noto Sans
        Symbols, or as the font's own mark for a missing one.
        """
        # The library looks, so a program compiles none of FreeType's calls.
        # This can't raise, so a library that can't ends the program.
        var found: Int
        try:
            found = entry[_HasGlyph, "create_font_has_glyph"]()(
                address(self), address(character), _FONT_LAYOUT
            )
        except e:
            abort(String(e))
        if found < 0:
            abort(DIFFERENT_VERSION)
        return found == 1

    def _has_glyph_here(self, character: String) -> Bool:
        """`has_glyph`, in the library. A font engine that can't start draws
        nothing, so the packaged font then has no glyph."""
        try:
            var font = self
            if self._is_default():
                ref default = _DEFAULT_FONT.get_or_create_ptr()[]
                if not default:
                    return False
                font = default.value()
            for codepoint in character.codepoints():
                var c = Int(codepoint)
                if not _is_variation_selector(c) and not font._has_glyph(c):
                    return False
            return True
        except:
            return False

    def _has_glyph(self, codepoint: Int) raises -> Bool:
        """Whether the face this copy draws can render `codepoint`."""
        return (
            self._faces.value()[].face(self._draws_italic).has_glyph(codepoint)
        )

    def _set_weight(mut self, weight: Int) raises:
        self._faces.value()[].face(self._draws_italic)._set_weight(weight)

    def _vertical_metrics(mut self, size: Int) raises -> Tuple[Int, Int, Int]:
        """Pixels above and below the baseline at `size`, the second
        negative, and from one line's baseline to the next. Scales the face
        to `size` first, free when it already is."""
        ref face = self._faces.value()[].face(self._draws_italic)
        face._set_size(size)
        return (face.ascender, face.descender, face.line_height)

    def _render(
        mut self, codepoint: Int, size: Int, dx: Int = 0, dy: Int = 0
    ) raises -> _GlyphInfo:
        """Rasterise one glyph at `size` pixels, moved by `dx` and `dy`
        64ths of a pixel, y up; see `_Face.render`."""
        return (
            self._faces.value()[]
            .face(self._draws_italic)
            .render(codepoint, size, dx, dy)
        )

    def _outline(mut self, codepoint: Int) raises -> _GlyphOutline:
        """One glyph's curves, in ems; see `_Face.outline`."""
        return self._faces.value()[].face(self._draws_italic).outline(codepoint)
