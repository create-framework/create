"""Writing animated GIFs, frame by frame: what `canvas.start_recording` saves.

A GIF frame holds at most 256 colours, so each frame is quantised first:
exactly, when it has no more than 256 distinct colours (flat graphics stay
crisp), or by median cut over a 15-bit histogram otherwise, optionally with
Floyd-Steinberg dithering. The indices are then compressed with GIF's LZW,
and the frame is written with its own palette and display time.

A frame may also be transparent where its alpha is under half, through a
palette index of its own (GIF has no partial transparency), and cover only
a rectangle of the image, placed by its left and top. Its disposal says
what the next frame is drawn over: this one left in place
(`DISPOSE_KEEP`), so a frame need hold only what changed, or this one's
rectangle cleared to transparent (`DISPOSE_BACKGROUND`), so a transparent
frame doesn't show the one before through its holes.

The file is streamed: `GifWriter` writes the header when opened, each frame
as it is added, and the trailer at `finish`, so a long recording holds one
frame in memory, not all of them. It streams to a `.partial` file of its own
beside the target and renames it into place at `finish`, so the target is
only ever a whole GIF, even when two recordings write to it at once, an older
file there survives a `cancel`, and a crash leaves a `.partial` behind rather
than a broken GIF under the real name.
"""

from std.math import clamp, sqrt
from std.os import remove

from create._path import (
    _move_partial,
    _partial_file,
    _PartialFile,
    _remove_if_there,
)

comptime _HISTOGRAM = 1 << 15
"""Buckets in the quantiser's histogram: five bits a channel."""
comptime _MAX_COLORS = 256
comptime _MAX_CODE_BITS = 12
comptime _TRANSPARENT = 0
"""The palette index of a transparent frame's transparent pixels."""
comptime _OPAQUE_ALPHA = 128
"""The least alpha a transparent frame draws: under it, a pixel is
transparent; at it or over it, opaque in its own colour, which the
surfaces store unpremultiplied, so an edge keeps its colour."""

comptime DISPOSE_KEEP = 1
"""Leave the frame in place: the next one is drawn over it."""
comptime DISPOSE_BACKGROUND = 2
"""Clear the frame's rectangle to transparent before the next one."""


def _key15(r: Int, g: Int, b: Int) -> Int:
    """The histogram bucket of a colour: the top five bits of each channel."""
    return ((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3)


struct _Box(Copyable, Movable):
    """A median-cut box: some of the histogram's populated buckets."""

    var keys: List[Int]
    var count: Int
    """Pixels in the box, the weight it is split and averaged by."""

    def __init__(out self, var keys: List[Int], counts: List[Int]):
        self.count = 0
        for key in keys:
            self.count += counts[key]
        self.keys = keys^


def _channel(key: Int, channel: Int) -> Int:
    """Channel `channel` (0 red, 1 green, 2 blue) of a bucket, 0 to 31."""
    return (key >> (10 - 5 * channel)) & 31


def _widest(box: _Box) -> Tuple[Int, Int]:
    """The channel `box` spans furthest, and that span."""
    var best_channel = 0
    var best_span = -1
    for channel in range(3):
        var low = 31
        var high = 0
        for key in box.keys:
            var value = _channel(key, channel)
            low = min(low, value)
            high = max(high, value)
        if high - low > best_span:
            best_span = high - low
            best_channel = channel
    return (best_channel, best_span)


def _median_cut(counts: List[Int], most: Int) -> List[_Box]:
    """Up to `most` boxes covering every populated bucket, each split from
    the one spanning furthest at the median of its pixels."""
    var populated = List[Int]()
    for key in range(_HISTOGRAM):
        if counts[key] > 0:
            populated.append(key)
    var boxes = List[_Box]()
    boxes.append(_Box(populated^, counts))
    while len(boxes) < most:
        var pick = -1
        var pick_score = 0
        var pick_channel = 0
        for i in range(len(boxes)):
            if len(boxes[i].keys) < 2:
                continue
            var widest = _widest(boxes[i])
            # Wide and well-used boxes first: a big span over few pixels
            # matters less than a moderate one over many.
            var score = widest[1] * Int(sqrt(Float64(boxes[i].count)) + 1.0)
            if widest[1] > 0 and score > pick_score:
                pick = i
                pick_score = score
                pick_channel = widest[0]
        if pick < 0:
            break
        var box = boxes.pop(pick)
        var by_value = List[List[Int]](length=32, fill=List[Int]())
        for key in box.keys:
            by_value[_channel(key, pick_channel)].append(key)
        var low = List[Int]()
        var high = List[Int]()
        var seen = 0
        for value in range(32):
            for key in by_value[value]:
                # Below the median, or the first bucket at all, goes low; so
                # neither half is ever empty.
                if seen * 2 < box.count or len(low) == 0:
                    low.append(key)
                    seen += counts[key]
                else:
                    high.append(key)
        if len(high) == 0:
            high.append(low.pop())
        boxes.append(_Box(low^, counts))
        boxes.append(_Box(high^, counts))
    return boxes^


struct _Quantised(Movable):
    var palette: List[UInt8]
    """Red, green, and blue a colour, padded to a power of two colours."""
    var indices: List[UInt8]
    var bits: Int
    """log2 of the palette's length in colours, at least 1."""
    var transparent: Optional[Int]
    """The transparent pixels' index, in a frame that has one."""

    def __init__(
        out self,
        var palette: List[UInt8],
        var indices: List[UInt8],
        transparent: Optional[Int],
    ):
        self.transparent = transparent
        var colors = len(palette) // 3
        self.bits = 1
        while (1 << self.bits) < colors:
            self.bits += 1
        while len(palette) < (1 << self.bits) * 3:
            palette.append(0)
        self.palette = palette^
        self.indices = indices^


def _opaque(pixels: List[UInt8], i: Int, transparent: Bool) -> Bool:
    """Whether pixel `i` is drawn: always, unless the frame is transparent
    and its alpha is under `_OPAQUE_ALPHA`."""
    return not transparent or Int(pixels[i * 4 + 3]) >= _OPAQUE_ALPHA


def _exact(
    pixels: List[UInt8], count: Int, transparent: Bool
) raises -> Optional[_Quantised]:
    """The frame's own colours as its palette, if it has no more than 256,
    or 255 beside the transparent index."""
    var index = Dict[Int, Int]()
    var palette = List[UInt8]()
    var first = 0
    if transparent:
        palette = [0, 0, 0]
        first = 1
    var indices = List[UInt8](length=count, fill=0)
    for i in range(count):
        if not _opaque(pixels, i, transparent):
            continue  # already _TRANSPARENT
        var o = i * 4
        var rgb = (
            (Int(pixels[o]) << 16)
            | (Int(pixels[o + 1]) << 8)
            | Int(pixels[o + 2])
        )
        var found = index.get(rgb)
        if found:
            indices[i] = UInt8(found.value())
            continue
        if first + len(index) == _MAX_COLORS:
            return None
        index[rgb] = first + len(index)
        indices[i] = UInt8(first + len(index) - 1)
        palette.append(pixels[o])
        palette.append(pixels[o + 1])
        palette.append(pixels[o + 2])
    return _Quantised(
        palette^, indices^, Optional(_TRANSPARENT) if transparent else None
    )


def _nearest(palette: List[UInt8], first: Int, r: Int, g: Int, b: Int) -> Int:
    """The palette's colour nearest `r`, `g`, `b`, from index `first` on."""
    var best = first
    var best_distance = Int.max
    for i in range(first, len(palette) // 3):
        var dr = r - Int(palette[i * 3])
        var dg = g - Int(palette[i * 3 + 1])
        var db = b - Int(palette[i * 3 + 2])
        var distance = dr * dr + dg * dg + db * db
        if distance < best_distance:
            best_distance = distance
            best = i
    return best


def quantise(
    pixels: List[UInt8],
    width: Int,
    height: Int,
    dither: Bool,
    transparent: Bool = False,
) raises -> _Quantised:
    """Reduce `width` x `height` RGBA pixels to a palette of at most 256
    colours and an index a pixel. Alpha is ignored unless `transparent`,
    where a pixel under `_OPAQUE_ALPHA` takes the transparent index,
    `_TRANSPARENT`, which is kept out of every other pixel's choice."""
    var count = width * height
    var exact = _exact(pixels, count, transparent)
    if exact:
        return exact.take()

    var first = 1 if transparent else 0
    var counts = List[Int](length=_HISTOGRAM, fill=0)
    var sums = List[Int](length=_HISTOGRAM * 3, fill=0)
    for i in range(count):
        if not _opaque(pixels, i, transparent):
            continue
        var o = i * 4
        var key = _key15(Int(pixels[o]), Int(pixels[o + 1]), Int(pixels[o + 2]))
        counts[key] += 1
        sums[key * 3] += Int(pixels[o])
        sums[key * 3 + 1] += Int(pixels[o + 1])
        sums[key * 3 + 2] += Int(pixels[o + 2])

    # Each box's colour is the mean of the pixels in it, and every bucket
    # maps to its own box's colour.
    var boxes = _median_cut(counts, _MAX_COLORS - first)
    var palette = List[UInt8](length=first * 3, fill=0)
    var lookup = List[Int](length=_HISTOGRAM, fill=-1)
    for b in range(len(boxes)):
        var r = 0
        var g = 0
        var bl = 0
        for key in boxes[b].keys:
            r += sums[key * 3]
            g += sums[key * 3 + 1]
            bl += sums[key * 3 + 2]
            lookup[key] = first + b
        var n = max(boxes[b].count, 1)
        palette.append(UInt8((r + n // 2) // n))
        palette.append(UInt8((g + n // 2) // n))
        palette.append(UInt8((bl + n // 2) // n))

    var transparent_index = Optional(_TRANSPARENT) if transparent else None
    var indices = List[UInt8](length=count, fill=0)
    if not dither:
        for i in range(count):
            if not _opaque(pixels, i, transparent):
                continue  # already _TRANSPARENT
            var o = i * 4
            indices[i] = UInt8(
                lookup[
                    _key15(
                        Int(pixels[o]), Int(pixels[o + 1]), Int(pixels[o + 2])
                    )
                ]
            )
        return _Quantised(palette^, indices^, transparent_index)

    # Floyd-Steinberg: each pixel's rounding error is spread over the pixels
    # right of and below it, so a smooth ramp becomes a fine mix of palette
    # colours rather than bands. A dithered colour can land in a bucket no
    # pixel had, so a bucket's nearest colour is found when first needed.
    # A transparent pixel takes no error and passes none on.
    var error = List[Float64](length=(width + 2) * 2 * 3, fill=0.0)
    for y in range(height):
        var row = (y % 2) * (width + 2) * 3
        var next = ((y + 1) % 2) * (width + 2) * 3
        for x in range(width + 2):
            for c in range(3):
                error[next + x * 3 + c] = 0.0
        for x in range(width):
            if not _opaque(pixels, y * width + x, transparent):
                continue
            var o = (y * width + x) * 4
            var wanted = List[Int](length=3, fill=0)
            for c in range(3):
                var value = (
                    Float64(pixels[o + c]) + error[row + (x + 1) * 3 + c]
                )
                wanted[c] = Int(clamp(value, 0.0, 255.0) + 0.5)
            var key = _key15(wanted[0], wanted[1], wanted[2])
            if lookup[key] < 0:
                lookup[key] = _nearest(
                    palette,
                    first,
                    (key >> 10) * 8 + 4,
                    ((key >> 5) & 31) * 8 + 4,
                    (key & 31) * 8 + 4,
                )
            var chosen = lookup[key]
            indices[y * width + x] = UInt8(chosen)
            for c in range(3):
                var off = Float64(wanted[c] - Int(palette[chosen * 3 + c]))
                error[row + (x + 2) * 3 + c] += off * 7.0 / 16.0
                error[next + x * 3 + c] += off * 3.0 / 16.0
                error[next + (x + 1) * 3 + c] += off * 5.0 / 16.0
                error[next + (x + 2) * 3 + c] += off * 1.0 / 16.0
    return _Quantised(palette^, indices^, transparent_index)


struct _BitWriter(Movable):
    """Codes packed least significant bit first, as GIF packs them."""

    var bytes: List[UInt8]
    var _accumulator: Int
    var _filled: Int

    def __init__(out self):
        self.bytes = List[UInt8]()
        self._accumulator = 0
        self._filled = 0

    def write(mut self, code: Int, width: Int):
        self._accumulator |= code << self._filled
        self._filled += width
        while self._filled >= 8:
            self.bytes.append(UInt8(self._accumulator & 0xFF))
            self._accumulator >>= 8
            self._filled -= 8

    def finish(deinit self) -> List[UInt8]:
        """The bytes, the last one padded with zero bits."""
        var bytes = self.bytes^
        if self._filled > 0:
            bytes.append(UInt8(self._accumulator & 0xFF))
        return bytes^


def lzw_encode(indices: List[UInt8], min_code_size: Int) raises -> List[UInt8]:
    """`indices` compressed with GIF's LZW, as the code stream's bytes.

    Code widths grow as the classic encoders grow them: a code is written at
    the current width, and the width steps up once the next code to be
    assigned no longer fits it. A full table of 4096 codes is cleared.
    """
    var clear = 1 << min_code_size
    var end = clear + 1
    var out = _BitWriter()
    var width = min_code_size + 1
    var next = end + 1
    var table = Dict[Int, Int]()
    out.write(clear, width)
    if len(indices) == 0:
        out.write(end, width)
        return out^.finish()
    var prefix = Int(indices[0])
    for i in range(1, len(indices)):
        var symbol = Int(indices[i])
        var key = (prefix << 8) | symbol
        var found = table.get(key)
        if found:
            prefix = found.value()
            continue
        out.write(prefix, width)
        if next > (1 << width) - 1 and width < _MAX_CODE_BITS:
            width += 1
        if next < (1 << _MAX_CODE_BITS):
            table[key] = next
            next += 1
        else:
            out.write(clear, width)
            table = Dict[Int, Int]()
            next = end + 1
            width = min_code_size + 1
        prefix = symbol
    out.write(prefix, width)
    if next > (1 << width) - 1 and width < _MAX_CODE_BITS:
        width += 1
    out.write(end, width)
    return out^.finish()


def _u16(mut bytes: List[UInt8], value: Int):
    bytes.append(UInt8(value & 0xFF))
    bytes.append(UInt8((value >> 8) & 0xFF))


struct EncodedFrame(Movable):
    """A frame from `encode_frame`, waiting for `GifWriter.write_frame` to
    put its delay and disposal in front of it."""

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


def encode_frame(
    pixels: List[UInt8],
    width: Int,
    height: Int,
    dither: Bool,
    transparent: Bool = False,
    left: Int = 0,
    top: Int = 0,
) raises -> EncodedFrame:
    """A GIF frame of `width` x `height` RGBA pixels, at `left`, `top` in
    the image, quantised by `quantise`: with `transparent`, the pixels under
    half alpha are left out."""
    var q = quantise(pixels, width, height, dither, transparent)
    var bytes = List[UInt8]()
    bytes.append(0x2C)  # image descriptor
    _u16(bytes, left)
    _u16(bytes, top)
    _u16(bytes, width)
    _u16(bytes, height)
    bytes.append(UInt8(0x80 | (q.bits - 1)))  # a local colour table
    bytes += q.palette.copy()
    var min_code_size = max(2, q.bits)
    bytes.append(UInt8(min_code_size))
    var data = lzw_encode(q.indices, min_code_size)
    var at = 0
    while at < len(data):
        var size = min(255, len(data) - at)
        bytes.append(UInt8(size))
        for i in range(size):
            bytes.append(data[at + i])
        at += size
    bytes.append(0)  # the data's terminator
    return EncodedFrame(bytes^, q.transparent, left, top, width, height)


comptime _MAX_DELAY = 65535
"""The longest a GIF frame can be shown, in hundredths of a second: 16 bits,
about 11 minutes."""


struct GifWriter(Movable):
    """An animated GIF being written, looping forever when played."""

    var _file: Optional[FileHandle]
    """Open until `finish`, `discard`, or `cancel` closes it. Writing a frame
    or finishing needs it open; `discard` and `cancel` don't."""
    var path: String
    """Where the GIF ends up; it is written to `partial` until `finish`."""
    var partial: _PartialFile
    """The temporary file, which no other recording shares."""
    var width: Int
    var height: Int
    var frames: Int
    """Frames written so far, one written again for its delay counted once."""

    def __init__(out self, path: String, width: Int, height: Int) raises:
        if width <= 0 or height <= 0:
            raise Error(
                "Canvas.start_recording: cannot record a GIF with no area: "
                + path
            )
        if width > 65535 or height > 65535:
            raise Error(
                "Canvas.start_recording: a GIF is at most 65535 pixels a side: "
                + path
            )
        try:
            self.partial = _partial_file(path)
        except e:
            raise Error("Canvas.start_recording: ", e)
        try:
            self._file = open(self.partial.path, "w")
        except:
            _remove_if_there(self.partial.path)
            raise Error(
                "Canvas.start_recording: cannot open the GIF for writing: ",
                path,
            )
        self.path = path
        self.width = width
        self.height = height
        self.frames = 0
        var header = List[UInt8]()
        for c in "GIF89a".as_bytes():
            header.append(c)
        _u16(header, width)
        _u16(header, height)
        header.append(0)  # no global colour table: each frame has its own
        header.append(0)  # background colour
        header.append(0)  # pixel aspect ratio
        # The NETSCAPE2.0 extension: loop forever.
        header.append(0x21)
        header.append(0xFF)
        header.append(11)
        for c in "NETSCAPE2.0".as_bytes():
            header.append(c)
        header.append(3)
        header.append(1)
        _u16(header, 0)
        header.append(0)
        self._write(header)

    def _write(mut self, bytes: List[UInt8]) raises:
        try:
            self._file.value().write_all(Span(bytes))
        except:
            raise Error(
                "Canvas.start_recording: cannot write the GIF: ", self.path
            )

    def write_frame(
        mut self, frame: EncodedFrame, delay: Int, dispose: Int = DISPOSE_KEEP
    ) raises:
        """Write a frame from `encode_frame`, shown for `delay` hundredths of
        a second, then disposed of as `dispose` says (`DISPOSE_KEEP` or
        `DISPOSE_BACKGROUND`).

        A GIF frame's delay is at most `_MAX_DELAY`, so a frame shown for
        longer is written again for the rest of it: drawn over itself, or
        once more after it is cleared, it looks the same."""
        if (
            frame.left < 0
            or frame.top < 0
            or frame.left + frame.width > self.width
            or frame.top + frame.height > self.height
        ):
            raise Error(
                "Canvas.start_recording: a GIF frame must lie inside the"
                " image: "
                + self.path
            )
        var left = max(delay, 0)
        while True:
            var shown = min(left, _MAX_DELAY)
            self._write_control(frame, shown, dispose)
            self._write(frame.bytes)
            left -= shown
            if left == 0:
                break
        self.frames += 1

    def _write_control(
        mut self, frame: EncodedFrame, delay: Int, dispose: Int
    ) raises:
        """Write the graphic control extension that goes before `frame`."""
        var control = List[UInt8]()
        control.append(0x21)  # graphic control extension
        control.append(0xF9)
        control.append(4)
        var flags = dispose << 2
        if frame.transparent:
            flags |= 1
        control.append(UInt8(flags))
        _u16(control, delay)
        control.append(
            UInt8(frame.transparent.value()) if frame.transparent else 0
        )
        control.append(0)
        self._write(control)

    def finish(mut self) raises:
        """Write the trailer, close the file, and move it to `path`, replacing
        any file there."""
        var trailer: List[UInt8] = [0x3B]
        self._write(trailer)
        try:
            self._file.take().close()
        except:
            raise Error(
                "Canvas.start_recording: cannot finish writing the GIF: ",
                self.path,
            )
        try:
            _move_partial(self.partial)
        except e:
            raise Error(
                (
                    "Canvas.start_recording: cannot move the finished recording"
                    " into place ("
                ),
                e,
                "): ",
                self.path,
            )

    def discard(mut self):
        """Close and delete the file after a failure to write it, leaving
        `path` as it was. Never raises: the file may already be closed, or
        gone with its folder, and the failure that led here is the one to
        report."""
        if self._file:
            try:
                self._file.take().close()
            except:
                pass
        _remove_if_there(self.partial.path)

    def cancel(mut self) raises:
        """Close and delete the file, leaving `path` as it was. The file may
        already be closed, by a `finish` that failed."""
        try:
            if self._file:
                self._file.take().close()
            remove(self.partial.path)
        except:
            raise Error(
                "Canvas.cancel_recording: cannot discard the unfinished GIF: ",
                self.path,
            )
