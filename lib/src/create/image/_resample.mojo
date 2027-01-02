"""Where an image lands and how it is sampled at another size, shared by
`Image.resize` and `Image.blend`, by everything that draws an image
(`drawing/_raster.mojo`, `drawing/_image_fill.mojo`, and
`drawing/_image_mapping.mojo`), and by everything that reads a canvas's pixels
at another scale (`_seed` in `drawing/_backend.mojo`), so each holds the pixels
that drawing gives.

Along an axis made smaller, each new pixel averages the old ones it covers, so
detail finer than a pixel blends rather than being skipped. Along one made
larger, `ImageScaling` decides: under `SMOOTH` a new pixel mixes the two old
ones whose centres are either side of its own (`_bilinear`), and under `SHARP`
it takes the one its centre lands on.
"""

from std.math import ceil, floor, max, min

from create.color._lanes import ALPHA_LANES, _alpha_of, _spread
from .image_scaling import ImageScaling

from .pixel_buffer import PixelBuffer


comptime _EDGE_NUDGE = 1e-6
"""Added to an image's edge before it is rounded, in pixels. The edge two
tiles share is worked out from each one's own centre and size, so the two
sums may differ by a rounding error: without the nudge, an edge halfway
between two pixels could round down for one tile and up for the other."""


def _image_edge(position: Float64) -> Int:
    """The whole pixel nearest to an image's edge at `position`."""
    return Int(floor(position + 0.5 + _EDGE_NUDGE))


def _averaged[
    so: Origin
](
    src: Pointer[UInt8, so],
    sw: Int,
    x_lo: Int,
    x_hi: Int,
    y_lo: Int,
    y_hi: Int,
) -> SIMD[DType.uint8, 4]:
    """The average of the texels in columns `x_lo..<x_hi` and rows
    `y_lo..<y_hi` of the `sw`-wide RGBA buffer at `src`, as RGBA bytes:
    what a device pixel covering them all shows. Each texel's colour counts
    by its alpha, so a transparent texel's colour, often black, never
    darkens an opaque neighbour; the alpha is the plain average.

    Each product is at most 65,025, and the rounding term `_averaged_in`
    adds before dividing at most 127.5 a texel, so up to 32,960 texels
    sum in `Int32` lanes, which convert to `Float64` in one instruction; a
    larger footprint sums in `UInt64` instead."""
    if (x_hi - x_lo) * (y_hi - y_lo) <= 32960:
        return _averaged_in[DType.int32](src, sw, x_lo, x_hi, y_lo, y_hi)
    return _averaged_in[DType.uint64](src, sw, x_lo, x_hi, y_lo, y_hi)


@always_inline
def _averaged_in[
    dtype: DType, so: Origin
](
    src: Pointer[UInt8, so],
    sw: Int,
    x_lo: Int,
    x_hi: Int,
    y_lo: Int,
    y_hi: Int,
) -> SIMD[DType.uint8, 4]:
    """`_averaged`, summing in `dtype` lanes, wide enough for the
    footprint.

    A texel's three products and its alpha add up in one vector, four
    texels of a row at a time, their products in 16 bits. The four
    divisions round to nearest as one `Float64` division, which is exact
    here: a quotient is at most 255, and one that isn't whole is at least
    `1 / a` short of the next whole number, far more than a `Float64`'s
    rounding step at 255."""
    var alpha_lane = SIMD[DType.bool, 16](fill=False)
    comptime for k in range(3, 16, 4):
        alpha_lane[k] = True
    var keep_alpha = SIMD[dtype, 4](0, 0, 0, 1)
    var sums = SIMD[dtype, 4](0)
    for y in range(y_lo, y_hi):
        var off = (y * sw + x_lo) * 4
        var x = x_lo
        var fours = SIMD[dtype, 16](0)
        while x + 4 <= x_hi:
            var bytes = src.unsafe_load[width=16](offset=off)
            # r, g, and b times the alpha, and the alpha times one.
            var alphas = bytes.shuffle[
                3, 3, 3, 3, 7, 7, 7, 7, 11, 11, 11, 11, 15, 15, 15, 15
            ]().cast[DType.uint16]()
            var weights = alpha_lane.select(SIMD[DType.uint16, 16](1), alphas)
            fours += (bytes.cast[DType.uint16]() * weights).cast[dtype]()
            off += 16
            x += 4
        sums += (
            fours.slice[4, offset=0]()
            + fours.slice[4, offset=4]()
            + fours.slice[4, offset=8]()
            + fours.slice[4, offset=12]()
        )
        while x < x_hi:
            var texel = src.unsafe_load[width=4](offset=off).cast[dtype]()
            sums += texel * keep_alpha.eq(1).select(
                keep_alpha, SIMD[dtype, 4](texel[3])
            )
            off += 4
            x += 1
    var a = sums[3]
    if a == 0:
        return SIMD[DType.uint8, 4](0)
    var n = Scalar[dtype]((x_hi - x_lo) * (y_hi - y_lo))
    var half = SIMD[dtype, 4](a // 2, a // 2, a // 2, n // 2)
    var by = SIMD[dtype, 4](a, a, a, n)
    var quotient = floor(
        (sums + half).cast[DType.float64]() / by.cast[DType.float64]()
    )
    return quotient.cast[DType.int32]().cast[DType.uint8]()


def _footprints(source: Int, device: Int) -> List[Int]:
    """For each of `device` pixels along one axis of an image `source`
    texels long, the texels it shows, as `lo, hi` pairs (`hi` exclusive).

    Drawn smaller than its size, a pixel covers the texels whose centres
    fall inside its footprint, `[i, i + 1) * source / device`: at least one,
    since the footprint is a texel or more long. Drawn at its size or
    larger, it shows the one texel its centre lands on (`_texel_under`)."""
    var spans = List[Int](capacity=device * 2)
    for i in range(device):
        if source > device:
            # ceil((2 * i * source - device) / (2 * device)), the first
            # texel whose centre, `t + 0.5`, is at or past the footprint's
            # start; the next pixel's first is this one's end.
            spans.append(-((device - 2 * i * source) // (2 * device)))
            spans.append(-((device - 2 * (i + 1) * source) // (2 * device)))
        else:
            var t = _texel_under(i, source, device)
            spans.append(t)
            spans.append(t + 1)
    return spans^


@always_inline
def _texel_under(i: Int, source: Int, device: Int) -> Int:
    """The texel the centre of pixel `i` lands on, of `source` texels spread
    over `device` pixels: the later one where it lands between two."""
    return (2 * i + 1) * source // (2 * device)


@always_inline
def _texel_centers(
    first: Int, source: Int, device: Int
) -> SIMD[DType.float64, 4]:
    """Where the centres of pixels `first` to `first + 3` land along
    `source` texels spread over `device` pixels, in texels."""
    var centers = SIMD[DType.float64, 4](0.5, 1.5, 2.5, 3.5) + Float64(first)
    return centers * Float64(source) / Float64(device)


@always_inline
def _snapped(at: SIMD[DType.float64, 4]) -> SIMD[DType.float64, 4]:
    """The centres of the texels at `at`, where `_bilinear` reads each
    alone. Nudged as an edge is, so pixels that all land between two texels
    take the same one of them."""
    return floor(at + _EDGE_NUDGE) + 0.5


@fieldwise_init
struct _Span(Copyable, ImplicitlyCopyable, Movable):
    """What a pixel shows along one axis of an image: the average of the
    texels `lo` to `hi` exclusive, with `share` of texel `next` mixed in."""

    var lo: Int
    var hi: Int
    var next: Int
    var share: Float32

    @staticmethod
    def between(at: Float64, size: Int) -> Self:
        """The two texels either side of `at`, along `size` texels, each
        counting by how near its centre is: `_bilinear`'s mix along one
        axis."""
        var x = min(max(at - 0.5, 0.0), Float64(size - 1))
        var lo = Int(floor(x))
        return Self(lo, lo + 1, min(lo + 1, size - 1), Float32(x - Float64(lo)))


def _placed_spans(
    device: Int,
    start: Float64,
    step: Float64,
    size: Int,
    first: Int,
    last: Int,
    scaling: ImageScaling,
) -> List[_Span]:
    """What each of `device` pixels shows along one axis of an image `size`
    texels long, where pixel `i` covers the `step` texels from
    `start + i * step`: `_spans` for pixels placed anywhere, so a read can take
    a part of a canvas.

    Only the texels `first` to `last` exclusive are shown: a pixel over the
    others takes the nearest of these. A pixel whose centre is off the image
    shows nothing, an empty span."""
    var out = List[_Span](capacity=device)
    # The step comes from two mappings composed, so it is off by a rounding
    # error where the pixels are the same size.
    var smaller = step > 1.0 + 1e-9
    var larger = step < 1.0 - 1e-9
    for i in range(device):
        var center = start + (Float64(i) + 0.5) * step
        if center < 0.0 or center >= Float64(size):
            out.append(_Span(0, 0, 0, 0.0))
            continue
        if larger and scaling != ImageScaling.SHARP:
            var span = _Span.between(center - Float64(first), last - first)
            span.lo += first
            span.hi += first
            span.next += first
            out.append(span)
            continue
        var lo = Int(floor(center + _EDGE_NUDGE))
        var hi = lo + 1
        if smaller:
            # The texels whose centres are inside the pixel.
            lo = Int(ceil(center - step / 2.0 - 0.5 - _EDGE_NUDGE))
            hi = Int(ceil(center + step / 2.0 - 0.5 - _EDGE_NUDGE))
        lo = min(max(lo, first), last - 1)
        out.append(_Span(lo, min(max(hi, lo + 1), last), 0, 0.0))
    return out^


def _spans(source: Int, device: Int, scaling: ImageScaling) -> List[_Span]:
    """What each of `device` pixels shows along one axis of an image
    `source` texels long, drawn by `scaling`."""
    var out = List[_Span](capacity=device)
    if device > source and scaling != ImageScaling.SHARP:
        for i in range(device):
            out.append(
                _Span.between(_texel_centers(i, source, device)[0], source)
            )
        return out^
    var footprints = _footprints(source, device)
    for i in range(device):
        out.append(_Span(footprints[i * 2], footprints[i * 2 + 1], 0, 0.0))
    return out^


def _sampled[
    so: Origin
](src: Pointer[UInt8, so], sw: Int, column: _Span, row: _Span) -> SIMD[
    DType.uint8, 4
]:
    """What a pixel shows of the `sw`-wide RGBA buffer at `src`, `column`
    across and `row` down, mixed premultiplied as `_bilinear` mixes."""
    var shown = _averaged(src, sw, column.lo, column.hi, row.lo, row.hi)
    if column.share > 0.0:
        var beside = _averaged(
            src, sw, column.next, column.next + 1, row.lo, row.hi
        )
        shown = _mixed(shown, beside, column.share)
    if row.share > 0.0:
        var below = _averaged(
            src, sw, column.lo, column.hi, row.next, row.next + 1
        )
        if column.share > 0.0:
            var corner = _averaged(
                src, sw, column.next, column.next + 1, row.next, row.next + 1
            )
            below = _mixed(below, corner, column.share)
        shown = _mixed(shown, below, row.share)
    return shown


@always_inline
def _mixed(
    a: SIMD[DType.uint8, 4], b: SIMD[DType.uint8, 4], share: Float32
) -> SIMD[DType.uint8, 4]:
    """`a` with `share` of `b` mixed in, each colour counting by its
    alpha."""
    var wa = Float32(a[3]) * (1.0 - share)
    var wb = Float32(b[3]) * share
    var alpha = wa + wb
    if alpha <= 0.0:
        return SIMD[DType.uint8, 4](0)
    var color = (
        a.cast[DType.float32]() * wa + b.cast[DType.float32]() * wb
    ) / alpha
    color[3] = alpha
    return (min(color, SIMD[DType.float32, 4](255.0)) + 0.5).cast[DType.uint8]()


@always_inline
def _axis(
    f: SIMD[DType.float64, 4], size: Int, clamped: Bool
) -> Tuple[SIMD[DType.int64, 4], SIMD[DType.int64, 4]]:
    """The indices of the texels either side of four coordinates, `f` their
    floors, along an axis of `size` texels: clamped to the edge if
    `clamped`, as for an image drawn once, and wrapped round if not, as for
    tiles."""
    var zero = SIMD[DType.int64, 4](0)
    var last = SIMD[DType.int64, 4](size - 1)
    var n = Float64(size)
    if clamped:
        # Clamped before the cast, so a coordinate far off the image can't
        # overflow it.
        var lo = min(max(f, -1.0), n).cast[DType.int64]()
        return (min(max(lo, zero), last), min(max(lo + 1, zero), last))
    # Wrapped in floating point rather than by `%`, an integer division,
    # and clamped in case rounding lands the result one past the end.
    var lo = min(max((f - n * floor(f / n)).cast[DType.int64](), zero), last)
    var hi = lo + 1
    return (lo, hi.eq(SIMD[DType.int64, 4](size)).select(zero, hi))


@always_inline
def _texels[
    o: Origin
](px: Pointer[UInt8, o], at: SIMD[DType.int64, 4]) -> SIMD[DType.float32, 16]:
    """The four texels at byte offsets `at` of the RGBA pixels at `px`,
    premultiplied, each channel from 0 to 255."""
    var bytes = (
        px.unsafe_load[width=4](offset=Int(at[0]))
        .join(px.unsafe_load[width=4](offset=Int(at[1])))
        .join(
            px.unsafe_load[width=4](offset=Int(at[2])).join(
                px.unsafe_load[width=4](offset=Int(at[3]))
            )
        )
    )
    var c = bytes.cast[DType.float32]()
    return ALPHA_LANES.select(c, c * (_alpha_of(c) * (1.0 / 255.0)))


@always_inline
def _bilinear[
    o: Origin
](
    px: Pointer[UInt8, o],
    width: Int,
    height: Int,
    clamped: Bool,
    u: SIMD[DType.float64, 4],
    v: SIMD[DType.float64, 4],
) -> SIMD[DType.uint16, 16]:
    """Four pixels' colours at texel coordinates `(u[k], v[k])` of the
    `width` x `height` RGBA pixels at `px`, as straight-alpha bytes in
    lanes: the four texel centres nearest each mixed by distance,
    premultiplied, their indices clamped or wrapped by `_axis`.

    The coordinates are `Float64`, since they grow with the distance from
    the shape's origin; the mix is `Float32`, which holds a byte's 256
    levels with room to spare, and fits twice the lanes in a register."""
    var x = u - 0.5
    var y = v - 0.5
    var fx = floor(x)
    var fy = floor(y)
    var tx = _spread((x - fx).cast[DType.float32]())
    var ty = _spread((y - fy).cast[DType.float32]())
    var cols = _axis(fx, width, clamped)
    var rows = _axis(fy, height, clamped)
    var w = SIMD[DType.int64, 4](width)
    var top_row = rows[0] * w
    var bottom_row = rows[1] * w
    var p00 = _texels(px, (top_row + cols[0]) * 4)
    var p01 = _texels(px, (top_row + cols[1]) * 4)
    var p10 = _texels(px, (bottom_row + cols[0]) * 4)
    var p11 = _texels(px, (bottom_row + cols[1]) * 4)
    var top = p00 + (p01 - p00) * tx
    var bottom = p10 + (p11 - p10) * tx
    var p = top + (bottom - top) * ty
    # Back to straight alpha, rounded to bytes; a pixel with no alpha left
    # is transparent black.
    var a = _alpha_of(p)
    var straight = ALPHA_LANES.select(
        p, p * (255.0 / max(a, SIMD[DType.float32, 16](1e-6)))
    )
    var bytes = (
        min(max(straight, SIMD[DType.float32, 16](0.0)), 255.0) + 0.5
    ).cast[DType.uint16]()
    return a.gt(0.0).select(bytes, SIMD[DType.uint16, 16](0))


def resample_rgba[
    so: Origin
](
    src: Pointer[UInt8, so],
    source_width: Int,
    source_height: Int,
    width: Int,
    height: Int,
    scaling: ImageScaling,
) -> PixelBuffer:
    """The `source_width` x `source_height` RGBA pixels at `src`, resampled to
    `width` x `height` by `scaling`. Transparent when either has no pixels."""
    var out = PixelBuffer(_width=width, _height=height)
    if width == 0 or height == 0 or source_width == 0 or source_height == 0:
        return out^
    var dst = out._data.unsafe_ptr()
    var same = width == source_width and height == source_height
    if (
        scaling != ImageScaling.SHARP
        and not same
        and width >= source_width
        and height >= source_height
    ):
        for row in range(height):
            var v = SIMD[DType.float64, 4](
                _texel_centers(row, source_height, height)[0]
            )
            for column in range(0, width, 4):
                var pixels = _bilinear(
                    src,
                    source_width,
                    source_height,
                    True,
                    _texel_centers(column, source_width, width),
                    v,
                ).cast[DType.uint8]()
                var off = (row * width + column) * 4
                if column + 4 <= width:
                    dst.unsafe_store[width=16](offset=off, val=pixels)
                else:
                    for k in range((width - column) * 4):
                        dst[unsafe_offset=off + k] = pixels[k]
        return out^
    _sample_spans(
        src,
        source_width,
        _spans(source_width, width, scaling),
        _spans(source_height, height, scaling),
        dst,
    )
    return out^


def _sample_spans[
    so: Origin, do: Origin[mut=True]
](
    src: Pointer[UInt8, so],
    source_width: Int,
    columns: List[_Span],
    rows: List[_Span],
    dst: Pointer[UInt8, do],
):
    """Write what each pixel shows of the `source_width`-wide RGBA buffer at
    `src` to `dst`, `columns` across and `rows` down. A pixel whose span is
    empty is left as it was."""
    var width = len(columns)
    for row in range(len(rows)):
        ref down = rows[row]
        if down.hi == down.lo:
            continue
        for column in range(width):
            ref across = columns[column]
            if across.hi == across.lo:
                continue
            var pixel: SIMD[DType.uint8, 4]
            if (
                across.hi - across.lo == 1
                and down.hi - down.lo == 1
                and across.share == 0.0
                and down.share == 0.0
            ):
                # Copied whole: the average of one transparent pixel would
                # lose the colour it holds.
                pixel = src.unsafe_load[width=4](
                    offset=(down.lo * source_width + across.lo) * 4
                )
            else:
                pixel = _sampled(src, source_width, across, down)
            dst.unsafe_store[width=4](
                offset=(row * width + column) * 4, val=pixel
            )
