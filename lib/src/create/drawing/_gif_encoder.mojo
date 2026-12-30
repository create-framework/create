"""Encoding a GIF's frames: from RGBA pixels to the bytes `GifWriter` writes.

A GIF frame holds at most 256 colours, so each frame is quantised first:
exactly, when it has no more than 256 distinct colours (flat graphics stay
crisp), or by median cut over a 15-bit histogram otherwise, optionally with
Floyd-Steinberg dithering. The indices are then compressed with GIF's LZW.

A frame may also be transparent where its alpha is under half, through a
palette index of its own (GIF has no partial transparency), and cover only
a rectangle of the image, placed by its left and top. `encode_changes` uses
both: it holds only the rectangle that changed since the frame before, with
the pixels in it that didn't change transparent.

A recording encodes many frames a second, so `GifEncoder` keeps its tables
and buffers from one frame to the next, and its loops run over raw pointers.
A pixel is packed into a `UInt32` first, red in its lowest byte, as the
little-endian machines Create runs on load one.
"""

from std.math import sqrt
from std.memory import unsafe_memcpy

comptime TRANSPARENT = 0
"""The palette index of a transparent frame's transparent pixels."""

comptime _MAX_COLORS = 256
comptime _OPAQUE_ALPHA = 128
"""The least alpha a transparent frame draws: under it, a pixel is
transparent; at it or over it, opaque in its own colour, which the
surfaces store unpremultiplied, so an edge keeps its colour."""

comptime _RGB: UInt32 = 0xFFFFFF
"""A packed pixel's colour, without its alpha."""
comptime _HOLE: UInt32 = 0xFF000000
"""A packed pixel that is transparent. An opaque one's top byte is 0."""

comptime _LANES = 8
"""Packed pixels compared or converted at once."""
comptime _Words = SIMD[DType.uint32, _LANES]
comptime _Channels = SIMD[DType.int16, 4]
"""One pixel's red, green, and blue, and a lane nothing reads."""

comptime _BUCKETS = 1 << 15
"""Buckets in the quantiser's histogram: five bits a channel."""
comptime _HOLE_BUCKET = _BUCKETS
"""The bucket after the last, which every hole falls in."""

comptime _DITHER_ROWS = 4
"""Rows dithered at once (see `_DitherRows`): fewer leave the processor
waiting, and more gain nothing."""

comptime _MAX_CODE_BITS = 12
comptime _MAX_CODES = 1 << _MAX_CODE_BITS
comptime _HASH_BITS = 14
comptime _HASH_SIZE = 1 << _HASH_BITS
"""Slots in the LZW table's hash: four for each code it can hold."""
comptime _EMPTY: UInt32 = 0xFFFFFFFF
"""A hash slot that holds nothing. No code is stored as it: that would be
code 4095 following code 4095, which the table is cleared before."""
comptime _MIN_RUN = 4
"""The shortest known run worth looking ahead for."""


struct EncodedFrame(Movable):
    """A frame from `GifEncoder`, waiting for `GifWriter.write_frame` to put
    its delay and disposal in front of it."""

    var bytes: List[UInt8]
    """Its descriptor, its own palette, and its compressed indices."""
    var transparent: Optional[Int]
    """The palette index its transparent pixels take, if it has one."""
    var left: Int
    var top: Int
    var width: Int
    var height: Int
    """Where in the image the frame's rectangle is."""

    def __init__(
        out self,
        var bytes: List[UInt8],
        transparent: Optional[Int],
        left: Int,
        top: Int,
        width: Int,
        height: Int,
    ):
        self.bytes = bytes^
        self.transparent = transparent
        self.left = left
        self.top = top
        self.width = width
        self.height = height


@always_inline
def _any_differ(a: Pointer[UInt32, _], b: Pointer[UInt32, _], x: Int) -> Bool:
    """Whether any of the `_LANES` pixels from `x` on differ in colour."""
    var difference = a.unsafe_load[width=_LANES](offset=x) ^ b.unsafe_load[
        width=_LANES
    ](offset=x)
    return (difference & _RGB).reduce_or() != 0


@always_inline
def _differs(a: Pointer[UInt32, _], b: Pointer[UInt32, _], x: Int) -> Bool:
    """Whether pixel `x` differs in colour."""
    return (a[unsafe_offset=x] ^ b[unsafe_offset=x]) & _RGB != 0


def _first_change(
    a: Pointer[UInt32, _], b: Pointer[UInt32, _], end: Int
) -> Int:
    """The first pixel before `end` whose colour differs, or `end`."""
    var x = 0
    while x + _LANES <= end and not _any_differ(a, b, x):
        x += _LANES
    while x < end and not _differs(a, b, x):
        x += 1
    return x


def _last_change(
    a: Pointer[UInt32, _], b: Pointer[UInt32, _], after: Int, width: Int
) -> Int:
    """The last pixel of `width` past `after` whose colour differs, or
    `after`."""
    var x = width - 1
    while x - _LANES >= after and not _any_differ(a, b, x - _LANES + 1):
        x -= _LANES
    while x > after and not _differs(a, b, x):
        x -= 1
    return x


def changed_rect(
    previous: List[UInt8], current: List[UInt8], width: Int, height: Int
) -> Optional[Tuple[Int, Int, Int, Int]]:
    """The smallest rectangle, as left, top, width, and height, holding
    every pixel whose colour differs between the two `width` x `height`
    RGBA frames, or `None` if none does. Alpha is not compared: an opaque
    GIF shows none."""
    var a = previous.unsafe_ptr().unsafe_bitcast[UInt32]()
    var b = current.unsafe_ptr().unsafe_bitcast[UInt32]()
    var left = width
    var right = -1
    var top = height
    var bottom = -1
    for y in range(height):
        var row_a = a.unsafe_offset(y * width)
        var row_b = b.unsafe_offset(y * width)
        # Until a row differs the whole of each is looked at, and after it
        # only what lies outside the columns found so far, or between them
        # when neither side widens.
        var first = _first_change(row_a, row_b, left)
        var last = _last_change(row_a, row_b, right, width)
        if first < left or last > right:
            left = min(left, first)
            right = max(right, last)
        elif right < 0 or (
            _first_change(
                row_a.unsafe_offset(left),
                row_b.unsafe_offset(left),
                right - left + 1,
            )
            > right - left
        ):
            continue
        top = min(top, y)
        bottom = y
    if right < 0:
        return None
    return (left, top, right - left + 1, bottom - top + 1)


@always_inline
def _bucket(word: UInt32) -> Int:
    """The histogram bucket of an opaque packed pixel: the top five bits of
    each channel, red's highest."""
    return Int(
        ((word & 0xF8) << 7) | ((word >> 6) & 0x3E0) | ((word >> 19) & 31)
    )


@always_inline
def _buckets(words: _Words) -> _Words:
    """The bucket of each packed pixel, `_HOLE_BUCKET` for a hole."""
    var buckets = (
        ((words & 0xF8) << 7) | ((words >> 6) & 0x3E0) | ((words >> 19) & 31)
    )
    return words.eq(_Words(_HOLE)).select(_Words(_HOLE_BUCKET), buckets)


@fieldwise_init
struct _Box(ImplicitlyCopyable, Movable):
    """A median-cut box: some of the histogram's populated buckets, a range
    of `GifEncoder._cut`."""

    var start: Int
    var end: Int
    var count: Int
    """Pixels in the box, the weight it is split and averaged by."""
    var channel: Int
    """The channel it spans furthest: 0 red, 1 green, 2 blue."""
    var score: Int
    """How much it is worth splitting: 0 when it can't be."""


@no_inline
def _nearest(
    palette: Pointer[Int16, ImmUntrackedOrigin],
    first: Int,
    colors: Int,
    bucket: Int,
) -> Int16:
    """The palette's colour nearest the middle of `bucket`, from index
    `first` on. The lowest index wins a tie."""
    var r = Int32((bucket >> 10) * 8 + 4)
    var g = Int32(((bucket >> 5) & 31) * 8 + 4)
    var b = Int32((bucket & 31) * 8 + 4)
    # The index is in the lowest byte, under the distance, so the least of
    # these is the nearest colour, and the first of several as near.
    var best = UInt32.max
    for i in range(first, colors):
        var dr = r - Int32(palette[unsafe_offset=i * 4])
        var dg = g - Int32(palette[unsafe_offset=i * 4 + 1])
        var db = b - Int32(palette[unsafe_offset=i * 4 + 2])
        var distance = UInt32(dr * dr + dg * dg + db * db)
        best = min(best, (distance << 8) | UInt32(i))
    return Int16(best & 255)


struct _DitherRows[rows: Int]:
    """Floyd-Steinberg dithering of `rows` rows at once.

    A pixel's rounding error is spread over the pixels right of and below
    it, so each pixel of a row waits for the one before it. A processor can
    do several such rows side by side, though: each row here runs two pixels
    behind the one above, by when that one has finished with every pixel this
    one reads. The indices are those of one row at a time.

    Errors are whole sixteenths of a level. They are held as such, so the
    sums are exact.
    """

    var source: Pointer[UInt32, ImmUntrackedOrigin]
    """The rows' packed pixels."""
    var indices: Pointer[UInt8, MutUntrackedOrigin]
    var below: Pointer[Int16, MutUntrackedOrigin]
    """The error passed down to each column, four numbers a pixel, one
    column to the left: a row reads what the row above left, then writes its
    own for the row below."""
    var lookup: Pointer[Int16, MutUntrackedOrigin]
    var palette: Pointer[Int16, ImmUntrackedOrigin]
    var first: Int
    """The first palette index a drawn pixel may take."""
    var colors: Int
    var width: Int
    var last: Array[_Channels, Self.rows]
    """Each row's error at the pixel before."""
    var before_last: Array[_Channels, Self.rows]
    """Each row's error at the pixel before that."""

    def __init__(out self, encoder: GifEncoder, y: Int, width: Int, first: Int):
        """The `width`-pixel rows from `y` on of what `encoder` holds, which
        has to outlive this."""
        self.source = {
            unsafe_from_address = Int(
                encoder._packed.unsafe_ptr().unsafe_offset(y * width)
            )
        }
        self.indices = {
            unsafe_from_address = Int(
                encoder.indices.unsafe_ptr().unsafe_offset(y * width)
            )
        }
        self.below = {unsafe_from_address = Int(encoder._below.unsafe_ptr())}
        self.lookup = {unsafe_from_address = Int(encoder._lookup.unsafe_ptr())}
        self.palette = {
            unsafe_from_address = Int(encoder._palette_lanes.unsafe_ptr())
        }
        self.first = first
        self.colors = len(encoder.palette) // 3
        self.width = width
        self.last = Array[_Channels, Self.rows](fill=_Channels(0))
        self.before_last = Array[_Channels, Self.rows](fill=_Channels(0))

    @always_inline
    def _pass_down[row: Int](mut self, x: Int, error: _Channels):
        """Write what column `x - 1` of the row below gets, now that the
        last of the three pixels above it, `x`, has its `error`."""
        self.below.unsafe_store[width=4](
            offset=x * 4,
            val=error * 3 + self.last[row] * 5 + self.before_last[row],
        )

    @always_inline
    def _pixel[row: Int](mut self, x: Int):
        """Dither pixel `x` of row `row`. A hole takes no error and passes
        none on."""
        var at = row * self.width + x
        var word = self.source[unsafe_offset=at]
        var error = _Channels(0)
        if word == _HOLE:
            self.indices[unsafe_offset=at] = TRANSPARENT
        else:
            var channels = _Channels(
                Int16(word & 255),
                Int16((word >> 8) & 255),
                Int16((word >> 16) & 255),
                0,
            )
            var sixteenths = (
                (channels << 4)
                + self.last[row] * 7
                + self.below.unsafe_load[width=4](offset=(x + 1) * 4)
            )
            var wanted = (sixteenths.clamp(0, 255 * 16) + 8) >> 4
            var bucket = Int(
                ((wanted >> 3) * _Channels(1024, 32, 1, 0)).reduce_add()
            )
            # A dithered colour can land in a bucket no pixel had, so a
            # bucket's nearest colour is found when first needed.
            var chosen = self.lookup[unsafe_offset=bucket]
            if chosen < 0:
                chosen = _nearest(self.palette, self.first, self.colors, bucket)
                self.lookup[unsafe_offset=bucket] = chosen
            self.indices[unsafe_offset=at] = UInt8(chosen)
            error = wanted - self.palette.unsafe_load[width=4](
                offset=Int(chosen) * 4
            )
        self._pass_down[row](x, error)
        self.before_last[row] = self.last[row]
        self.last[row] = error

    @always_inline
    def _step(mut self, step: Int):
        """The pixel each row is at on `step`, where it is inside the row or
        just past its end, which passes down the last column's error."""
        comptime for row in range(Self.rows):
            var x = step - 2 * row
            if x >= 0 and x < self.width:
                self._pixel[row](x)
            elif x == self.width:
                self._pass_down[row](x, _Channels(0))

    def run(mut self):
        """Dither the rows."""
        comptime lag = 2 * (Self.rows - 1)
        var step = 0
        while step < lag:
            self._step(step)
            step += 1
        # Every row is inside the frame from here to the first one's end.
        while step < self.width:
            comptime for row in range(Self.rows):
                self._pixel[row](step - 2 * row)
            step += 1
        while step <= self.width + lag:
            self._step(step)
            step += 1


struct _BitWriter:
    """Codes packed least significant bit first, as GIF packs them, into
    memory with room for all of them, rounded up to four bytes."""

    var _out: Pointer[UInt8, MutUntrackedOrigin]
    var _written: Int
    var _bits: UInt64
    var _filled: Int

    def __init__(out self, out_: Pointer[UInt8, _]):
        self._out = {unsafe_from_address = Int(out_)}
        self._written = 0
        self._bits = 0
        self._filled = 0

    @always_inline
    def write(mut self, code: Int, width: Int):
        self._bits |= UInt64(code) << UInt64(self._filled)
        self._filled += width
        if self._filled >= 32:
            self._out.unsafe_offset(self._written).unsafe_bitcast[
                UInt32
            ]()[] = UInt32(self._bits & 0xFFFFFFFF)
            self._written += 4
            self._bits >>= 32
            self._filled -= 32

    def finish(mut self) -> Int:
        """Write what is left, the last byte padded with zero bits, and
        return how many bytes there are."""
        while self._filled > 0:
            self._out[unsafe_offset=self._written] = UInt8(self._bits & 255)
            self._written += 1
            self._bits >>= 8
            self._filled -= 8
        return self._written


struct _CodeTable(Movable):
    """The codes GIF's LZW has given to the phrases seen so far.

    A phrase is an earlier phrase's code and one more symbol, found through
    an open-addressed hash. A slot packs the phrase's 20 bits above its
    code's 12.

    Runs of one symbol are kept a second way. Flat colour and unchanged
    pixels are long runs, and looking up the known code for a run's length
    is far quicker than walking to it a symbol at a time.
    """

    var _slots: List[UInt32]
    var _run_codes: List[UInt16]
    """For each symbol, the code of its run of each length, from 1."""
    var _run_lengths: List[Int32]
    """The longest run of each symbol that has a code. Every shorter one has
    one too, since a run's code follows from the one before it."""

    comptime _RUN_ROOM = _MAX_CODES + 1

    def __init__(out self):
        self._slots = List[UInt32](length=_HASH_SIZE, fill=_EMPTY)
        self._run_codes = List[UInt16](length=256 * Self._RUN_ROOM, fill=0)
        self._run_lengths = List[Int32](length=256, fill=1)
        for symbol in range(256):
            self._run_codes[symbol * Self._RUN_ROOM + 1] = UInt16(symbol)

    def clear(mut self):
        """Forget every phrase but the single symbols."""
        Span(self._slots).fill(_EMPTY)
        Span(self._run_lengths).fill(1)

    @always_inline
    def slot(self, prefix: Int, symbol: Int) -> Int:
        """The slot holding the phrase `prefix` then `symbol`, or the empty
        one it belongs in."""
        var slots = self._slots.unsafe_ptr()
        var phrase = UInt32((prefix << 8) | symbol)
        var at = Int((phrase * 0x9E3779B1) >> (32 - _HASH_BITS))
        while (
            slots[unsafe_offset=at] != _EMPTY
            and slots[unsafe_offset=at] >> _MAX_CODE_BITS != phrase
        ):
            at = (at + 1) & (_HASH_SIZE - 1)
        return at

    @always_inline
    def code(self, slot: Int) -> Optional[Int]:
        """The code in `slot`, if it holds one."""
        var held = self._slots.unsafe_ptr()[unsafe_offset=slot]
        if held == _EMPTY:
            return None
        return Int(held & (_MAX_CODES - 1))

    @always_inline
    def add(mut self, slot: Int, prefix: Int, symbol: Int, code: Int):
        """Give the phrase `slot` was found for `code`."""
        self._slots.unsafe_ptr()[unsafe_offset=slot] = (
            UInt32((prefix << 8) | symbol) << _MAX_CODE_BITS
        ) | UInt32(code)
        var runs = self._run_codes.unsafe_ptr().unsafe_offset(
            symbol * Self._RUN_ROOM
        )
        var longest = Int(self._run_lengths.unsafe_ptr()[unsafe_offset=symbol])
        if Int(runs[unsafe_offset=longest]) == prefix:
            runs[unsafe_offset=longest + 1] = UInt16(code)
            self._run_lengths.unsafe_ptr()[unsafe_offset=symbol] = Int32(
                longest + 1
            )

    @always_inline
    def run(self, symbols: Pointer[UInt8, _], count: Int) -> Tuple[Int, Int]:
        """The code of the longest known run that opens the `count` symbols
        at `symbols`, and its length, at least 1."""
        var symbol = symbols[]
        var most = min(
            Int(self._run_lengths.unsafe_ptr()[unsafe_offset=Int(symbol)]),
            count,
        )
        if most < _MIN_RUN:
            return (Int(symbol), 1)
        comptime lanes = 32
        var length = 1
        while (
            length + lanes <= most
            and (
                symbols.unsafe_load[width=lanes](offset=length)
                ^ SIMD[DType.uint8, lanes](symbol)
            ).reduce_or()
            == 0
        ):
            length += lanes
        while length < most and symbols[unsafe_offset=length] == symbol:
            length += 1
        return (
            Int(
                self._run_codes.unsafe_ptr()[
                    unsafe_offset=Int(symbol) * Self._RUN_ROOM + length
                ]
            ),
            length,
        )


struct GifEncoder(Movable):
    """Encodes one GIF's frames, one after another, reusing its memory."""

    var palette: List[UInt8]
    """The last frame's palette: red, green, and blue a colour."""
    var indices: List[UInt8]
    """The last frame's palette index for each pixel."""
    var _packed: List[UInt32]
    """The frame's pixels, packed, its transparent ones as `_HOLE`."""
    var _histogram: List[UInt32]
    """Four numbers a bucket: its pixels, and the sums of the three bits of
    their red, green, and blue that the bucket's number leaves out."""
    var _cut: List[Int16]
    """The populated buckets, each median-cut box's together."""
    var _sorted: List[Int16]
    """Where a box is sorted before it is split."""
    var _lookup: List[Int16]
    """Each bucket's palette index, or -1 until dithering asks for it."""
    var _palette_lanes: List[Int16]
    """The palette as `_Channels`, for dithering."""
    var _below: List[Int16]
    """See `_DitherRows.below`."""
    var _codes: _CodeTable
    var _compressed: List[UInt8]

    def __init__(out self):
        self.palette = List[UInt8]()
        self.indices = List[UInt8]()
        self._packed = List[UInt32]()
        self._histogram = List[UInt32](length=_BUCKETS * 4, fill=0)
        self._cut = List[Int16](length=_BUCKETS, fill=0)
        self._sorted = List[Int16](length=_BUCKETS, fill=0)
        self._lookup = List[Int16](length=_BUCKETS + 1, fill=0)
        self._palette_lanes = List[Int16](length=_MAX_COLORS * 4, fill=0)
        self._below = List[Int16]()
        self._codes = _CodeTable()
        self._compressed = List[UInt8]()

    def encode(
        mut self,
        pixels: List[UInt8],
        width: Int,
        height: Int,
        *,
        dither: Bool,
        transparent: Bool = False,
        left: Int = 0,
        top: Int = 0,
    ) -> EncodedFrame:
        """A GIF frame of `width` x `height` RGBA pixels, at `left`, `top` in
        the image. Alpha is ignored unless `transparent`, where the pixels
        under `_OPAQUE_ALPHA` are left out."""
        self._pack(pixels, width * height, transparent)
        self._quantise(width, height, dither, transparent)
        return self._frame(left, top, width, height, transparent)

    def encode_changes(
        mut self,
        previous: List[UInt8],
        current: List[UInt8],
        width: Int,
        height: Int,
        *,
        dither: Bool,
    ) -> Optional[EncodedFrame]:
        """The frame to draw over `previous`, an image of `width` x `height`
        RGBA pixels, so that it becomes `current`: the rectangle that
        changed, with the pixels in it that didn't transparent. `None` when
        nothing changed."""
        guard case .some(rect) = changed_rect(
            previous, current, width, height
        ) else:
            return None
        var holes = self._pack_changes(previous, current, width, rect)
        self._quantise(rect[2], rect[3], dither, holes)
        return self._frame(rect[0], rect[1], rect[2], rect[3], holes)

    def _pack(mut self, pixels: List[UInt8], count: Int, transparent: Bool):
        """Pack `count` pixels, as holes where they are `transparent`."""
        self._packed.resize(unsafe_uninit_length=count)
        var source = pixels.unsafe_ptr().unsafe_bitcast[UInt32]()
        var packed = self._packed.unsafe_ptr()
        # Alpha is the top byte, so a pixel under the least alpha drawn is
        # under this.
        var least = UInt32(_OPAQUE_ALPHA) << 24 if transparent else UInt32(0)
        var i = 0
        while i + _LANES <= count:
            var words = source.unsafe_load[width=_LANES](offset=i)
            packed.unsafe_store[width=_LANES](
                offset=i,
                val=words.lt(_Words(least)).select(_Words(_HOLE), words & _RGB),
            )
            i += _LANES
        while i < count:
            var word = source[unsafe_offset=i]
            packed[unsafe_offset=i] = _HOLE if word < least else word & _RGB
            i += 1

    def _pack_changes(
        mut self,
        previous: List[UInt8],
        current: List[UInt8],
        width: Int,
        rect: Tuple[Int, Int, Int, Int],
    ) -> Bool:
        """Pack `rect` of `current`, an image `width` pixels wide, as holes
        where its colour is `previous`'s, and return whether there are any."""
        var w = rect[2]
        self._packed.resize(unsafe_uninit_length=w * rect[3])
        var seen = _Words(0)
        for y in range(rect[3]):
            var at = (rect[1] + y) * width + rect[0]
            var before = (
                previous.unsafe_ptr().unsafe_bitcast[UInt32]().unsafe_offset(at)
            )
            var now = (
                current.unsafe_ptr().unsafe_bitcast[UInt32]().unsafe_offset(at)
            )
            var packed = self._packed.unsafe_ptr().unsafe_offset(y * w)
            var x = 0
            while x + _LANES <= w:
                var words = now.unsafe_load[width=_LANES](offset=x) & _RGB
                var kept = (
                    before.unsafe_load[width=_LANES](offset=x) & _RGB
                ).eq(words)
                words = kept.select(_Words(_HOLE), words)
                seen |= words
                packed.unsafe_store[width=_LANES](offset=x, val=words)
                x += _LANES
            while x < w:
                var word = _HOLE
                if _differs(before, now, x):
                    word = now[unsafe_offset=x] & _RGB
                seen |= word
                packed[unsafe_offset=x] = word
                x += 1
        return seen.reduce_or() & _HOLE != 0

    def _quantise(
        mut self, width: Int, height: Int, dither: Bool, transparent: Bool
    ):
        """Reduce the packed pixels to `palette`, of at most 256 colours, and
        `indices`. `transparent` keeps an index for the holes,
        `TRANSPARENT`, which no other pixel takes."""
        self.indices.resize(unsafe_uninit_length=len(self._packed))
        if self._quantise_exactly(transparent):
            return
        var first = 1 if transparent else 0
        self._count()
        self._median_cut(first)
        if dither:
            self._dither(width, height, first)
        else:
            self._look_up()

    def _quantise_exactly(mut self, transparent: Bool) -> Bool:
        """Use the frame's own colours as its palette, if it has no more than
        256, or 255 beside the transparent index. Return whether it has."""
        comptime size = 1024
        var slots = Array[UInt32, size](fill=_HOLE)
        var slot_index = Array[UInt8, size](fill=0)
        self.palette.clear()
        if transparent:
            self.palette = [0, 0, 0]
        var used = len(self.palette) // 3
        var source = self._packed.unsafe_ptr()
        var indices = self.indices.unsafe_ptr()
        # Neighbours are often the same colour, which needs no second look.
        var last = _HOLE
        var last_index: UInt8 = TRANSPARENT
        for i in range(len(self._packed)):
            var word = source[unsafe_offset=i]
            if word != last:
                last = word
                last_index = TRANSPARENT
                if word != _HOLE:
                    var at = Int((word * 0x9E3779B1) >> 22)
                    while slots[at] != word and slots[at] != _HOLE:
                        at = (at + 1) & (size - 1)
                    if slots[at] == _HOLE:
                        if used == _MAX_COLORS:
                            return False
                        slots[at] = word
                        slot_index[at] = UInt8(used)
                        used += 1
                        self.palette.append(UInt8(word & 255))
                        self.palette.append(UInt8((word >> 8) & 255))
                        self.palette.append(UInt8((word >> 16) & 255))
                    last_index = slot_index[at]
            indices[unsafe_offset=i] = last_index
        return True

    def _count(mut self):
        """Fill the histogram from the packed pixels.

        A sum stays under 2^32 for up to 600 million pixels in one bucket,
        more than a surface of 2 GB holds."""
        Span(self._histogram).fill(0)
        var count = len(self._packed)
        var source = self._packed.unsafe_ptr()
        var histogram = self._histogram.unsafe_ptr()
        var i = 0
        while i < count:
            var word = source[unsafe_offset=i]
            var start = i
            i += 1
            while i < count and source[unsafe_offset=i] == word:
                i += 1
            if word == _HOLE:
                continue
            var bucket = histogram.unsafe_offset(_bucket(word) * 4)
            var pixel = SIMD[DType.uint32, 4](
                1, word & 7, (word >> 8) & 7, (word >> 16) & 7
            )
            bucket.unsafe_store(
                bucket.unsafe_load[width=4]() + pixel * UInt32(i - start)
            )

    def _box(self, start: Int, end: Int) -> _Box:
        """The box of the buckets from `start` to `end` of `_cut`."""
        var cut = self._cut.unsafe_ptr()
        var histogram = self._histogram.unsafe_ptr()
        var count = 0
        var low = _Channels(31)
        var high = _Channels(0)
        for i in range(start, end):
            var bucket = cut[unsafe_offset=i]
            var channels = _Channels(
                bucket >> 10, (bucket >> 5) & 31, bucket & 31, 0
            )
            low = min(low, channels)
            high = max(high, channels)
            count += Int(histogram[unsafe_offset=Int(bucket) * 4])
        var channel = 0
        for c in range(1, 3):
            if high[c] - low[c] > high[channel] - low[channel]:
                channel = c
        # Wide and well-used boxes first: a big span over few pixels matters
        # less than a moderate one over many.
        var span = max(Int(high[channel] - low[channel]), 0)
        var score = span * Int(sqrt(Float64(count)) + 1.0)
        return _Box(start, end, count, channel, score)

    def _split(mut self, box: _Box) -> Int:
        """Sort `box`'s buckets by its widest channel, and return where to
        cut them: at the median of its pixels, with a bucket on each side."""
        var cut = self._cut.unsafe_ptr()
        var sorted_ = self._sorted.unsafe_ptr()
        var histogram = self._histogram.unsafe_ptr()
        var shift = Int16(10 - 5 * box.channel)
        # A counting sort: how many buckets have each value, then where the
        # first of each goes.
        var places = Array[Int, 33](fill=0)
        for i in range(box.start, box.end):
            places[Int((cut[unsafe_offset=i] >> shift) & 31) + 1] += 1
        for value in range(32):
            places[value + 1] += places[value]
        for i in range(box.start, box.end):
            var bucket = cut[unsafe_offset=i]
            var value = Int((bucket >> shift) & 31)
            sorted_[unsafe_offset=places[value]] = bucket
            places[value] += 1
        unsafe_memcpy(
            dest=cut.unsafe_offset(box.start),
            src=sorted_,
            count=box.end - box.start,
        )
        var middle = box.start
        var seen = 0
        while middle < box.end - 1 and (
            middle == box.start or seen * 2 < box.count
        ):
            seen += Int(
                histogram[unsafe_offset=Int(cut[unsafe_offset=middle]) * 4]
            )
            middle += 1
        return middle

    def _median_cut(mut self, first: Int):
        """Fill `palette` from the histogram, and `_lookup` with each
        populated bucket's index in it, from `first` on: up to 256 boxes, each
        split from the one most worth it, and each the mean colour of the
        pixels in it."""
        var populated = 0
        for bucket in range(_BUCKETS):
            self._cut[populated] = Int16(bucket)
            if self._histogram[bucket * 4] > 0:
                populated += 1
        var boxes = List[_Box](capacity=_MAX_COLORS)
        boxes.append(self._box(0, populated))
        while len(boxes) < _MAX_COLORS - first:
            var pick = 0
            for i in range(1, len(boxes)):
                if boxes[i].score > boxes[pick].score:
                    pick = i
            if boxes[pick].score == 0:
                break
            var box = boxes.pop(pick)
            var middle = self._split(box)
            boxes.append(self._box(box.start, middle))
            boxes.append(self._box(middle, box.end))

        Span(self._lookup).fill(-1)
        self._lookup[_HOLE_BUCKET] = TRANSPARENT
        self.palette.clear()
        self.palette.resize(first * 3, 0)
        var histogram = self._histogram.unsafe_ptr()
        for b in range(len(boxes)):
            ref box = boxes[b]
            var sum = SIMD[DType.uint64, 4](0)
            for i in range(box.start, box.end):
                var bucket = Int(self._cut[i])
                var held = (
                    histogram.unsafe_offset(bucket * 4)
                    .unsafe_load[width=4]()
                    .cast[DType.uint64]()
                )
                var high_bits = SIMD[DType.uint64, 4](
                    0,
                    UInt64((bucket >> 10) << 3),
                    UInt64(((bucket >> 5) & 31) << 3),
                    UInt64((bucket & 31) << 3),
                )
                sum += held + high_bits * held[0]
                self._lookup[bucket] = Int16(first + b)
            var count = UInt64(max(box.count, 1))
            for c in range(1, 4):
                self.palette.append(UInt8((sum[c] + count // 2) // count))

    def _look_up(mut self):
        """Give each pixel its bucket's index."""
        var count = len(self._packed)
        var source = self._packed.unsafe_ptr()
        var indices = self.indices.unsafe_ptr()
        var lookup = self._lookup.unsafe_ptr()
        var i = 0
        while i + _LANES <= count:
            var buckets = _buckets(source.unsafe_load[width=_LANES](offset=i))
            comptime for k in range(_LANES):
                indices[unsafe_offset=i + k] = UInt8(
                    lookup[unsafe_offset=Int(buckets[k])]
                )
            i += _LANES
        while i < count:
            var word = source[unsafe_offset=i]
            var bucket = _HOLE_BUCKET if word == _HOLE else _bucket(word)
            indices[unsafe_offset=i] = UInt8(lookup[unsafe_offset=bucket])
            i += 1

    def _dither(mut self, width: Int, height: Int, first: Int):
        """Give each pixel an index by Floyd-Steinberg dithering, so a smooth
        ramp becomes a fine mix of palette colours rather than bands."""
        for i in range(len(self.palette) // 3):
            for c in range(3):
                self._palette_lanes[i * 4 + c] = Int16(self.palette[i * 3 + c])
        self._below.clear()
        self._below.resize((width + 2) * 4, 0)
        var y = 0
        while y + _DITHER_ROWS <= height:
            var rows = _DitherRows[_DITHER_ROWS](self, y, width, first)
            rows.run()
            y += _DITHER_ROWS
        while y < height:
            var row = _DitherRows[1](self, y, width, first)
            row.run()
            y += 1

    def _compress(mut self, min_code_size: Int) -> Int:
        """Compress `indices` with GIF's LZW into `_compressed`, and return
        how many bytes its code stream takes.

        Code widths grow as the classic encoders grow them: a code is written
        at the current width, and the width steps up once the next code to be
        assigned no longer fits it. A full table of 4096 codes is cleared.
        """
        var count = len(self.indices)
        # At most a 12-bit code for each pixel and for each clear, of which
        # there is one in every 3838 codes.
        self._compressed.resize(
            unsafe_uninit_length=count * 3 // 2 + count // 1024 + 64
        )
        var out_ = _BitWriter(self._compressed.unsafe_ptr())
        var symbols = self.indices.unsafe_ptr()
        var clear = 1 << min_code_size
        var end = clear + 1
        var width = min_code_size + 1
        var next = end + 1
        self._codes.clear()
        out_.write(clear, width)
        if count > 0:
            var prefix = Int(symbols[])
            var i = 1
            while i < count:
                var symbol = Int(symbols[unsafe_offset=i])
                var slot = self._codes.slot(prefix, symbol)
                if case .some(code) = self._codes.code(slot):
                    prefix = code
                    i += 1
                    continue
                out_.write(prefix, width)
                if next > (1 << width) - 1 and width < _MAX_CODE_BITS:
                    width += 1
                if next < _MAX_CODES:
                    self._codes.add(slot, prefix, symbol, next)
                    next += 1
                else:
                    out_.write(clear, width)
                    self._codes.clear()
                    next = end + 1
                    width = min_code_size + 1
                var run = self._codes.run(symbols.unsafe_offset(i), count - i)
                prefix = run[0]
                i += run[1]
            out_.write(prefix, width)
            if next > (1 << width) - 1 and width < _MAX_CODE_BITS:
                width += 1
        out_.write(end, width)
        return out_.finish()

    def _frame(
        mut self,
        left: Int,
        top: Int,
        width: Int,
        height: Int,
        transparent: Bool,
    ) -> EncodedFrame:
        """The quantised pixels as a frame: a descriptor, the palette, padded
        to a power of two colours, and the compressed indices in blocks of up
        to 255 bytes."""
        var bits = 1
        while (1 << bits) * 3 < len(self.palette):
            bits += 1
        self.palette.resize((1 << bits) * 3, 0)
        var min_code_size = max(2, bits)
        var size = self._compress(min_code_size)
        var bytes = List[UInt8](
            capacity=12 + len(self.palette) + size + size // 255 + 1
        )
        bytes.append(0x2C)  # image descriptor
        for value in [left, top, width, height]:
            bytes.append(UInt8(value & 0xFF))
            bytes.append(UInt8((value >> 8) & 0xFF))
        bytes.append(UInt8(0x80 | (bits - 1)))  # a local colour table
        bytes.extend(Span(self.palette))
        bytes.append(UInt8(min_code_size))
        for start in range(0, size, 255):
            var block = Span(self._compressed)[start : min(start + 255, size)]
            bytes.append(UInt8(len(block)))
            bytes.extend(block)
        bytes.append(0)  # the data's terminator
        return EncodedFrame(
            bytes^,
            Optional(TRANSPARENT) if transparent else None,
            left,
            top,
            width,
            height,
        )
