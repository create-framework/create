"""Where an image lands and how it is sampled at another size, shared by
`Image.resize` and `Image.blend` and by `canvas.image` (`drawing/_raster.mojo`
and `drawing/_image_mapping.mojo`), so each holds the pixels that drawing
gives.

Along an axis made smaller, each new pixel averages the old ones it covers, so
detail finer than a pixel blends rather than being skipped. Otherwise each new
pixel takes one old one, nearest-neighbour, so an enlarged image keeps its
sharp squares.
"""

from std.math import floor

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
    larger, it shows the one texel its left edge lands on, as the
    nearest-neighbour walk does."""
    var spans = List[Int](capacity=device * 2)
    for i in range(device):
        if source > device:
            # ceil((2 * i * source - device) / (2 * device)), the first
            # texel whose centre, `t + 0.5`, is at or past the footprint's
            # start; the next pixel's first is this one's end.
            spans.append(-((device - 2 * i * source) // (2 * device)))
            spans.append(-((device - 2 * (i + 1) * source) // (2 * device)))
        else:
            var t = i * source // device
            spans.append(t)
            spans.append(t + 1)
    return spans^


def resample_rgba[
    so: Origin
](
    src: Pointer[UInt8, so],
    source_width: Int,
    source_height: Int,
    width: Int,
    height: Int,
) -> PixelBuffer:
    """The `source_width` x `source_height` RGBA pixels at `src`, resampled to
    `width` x `height`. Transparent when either has no pixels."""
    var out = PixelBuffer(_width=width, _height=height)
    if width == 0 or height == 0 or source_width == 0 or source_height == 0:
        return out^
    var dst = out._data.unsafe_ptr()
    var columns = _footprints(source_width, width)
    var rows = _footprints(source_height, height)
    for row in range(height):
        var y_lo = rows[row * 2]
        var y_hi = rows[row * 2 + 1]
        for column in range(width):
            var x_lo = columns[column * 2]
            var x_hi = columns[column * 2 + 1]
            var pixel: SIMD[DType.uint8, 4]
            if x_hi - x_lo == 1 and y_hi - y_lo == 1:
                # Copied whole: the average of one transparent pixel would
                # lose the colour it holds.
                pixel = src.unsafe_load[width=4](
                    offset=(y_lo * source_width + x_lo) * 4
                )
            else:
                pixel = _averaged(src, source_width, x_lo, x_hi, y_lo, y_hi)
            dst.unsafe_store[width=4](
                offset=(row * width + column) * 4, val=pixel
            )
    return out^
