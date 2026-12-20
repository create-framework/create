"""Gaussian blur passes, shared by `Image.blur` and the shadows' masks.

Three box blurs in a row approximate a Gaussian closely, and each costs the
same per pixel whatever its width, through a running sum. The box widths come
from W. Kovesi, "Fast Almost-Gaussian Filtering" (2010): the two odd widths
bracketing the ideal one, mixed so the three passes' variances sum to
`sigma` squared.

The passes work on one plane of `Float32` values, and read past the plane's
edge as the edge's own value. The image's blur therefore needs no padding,
so its memory and time follow the image's size whatever the blur's width.
`drawing`'s shadow masks pad theirs with zeros as far as the blur reaches,
so their edge, and so what the passes read past it, stays zero.
"""

from std.math import floor, sqrt

from .pixel_buffer import PixelBuffer


comptime PASSES = 3
"""How many box blurs make up one Gaussian blur."""


def box_widths(sigma: Float64) -> Array[Int, 3]:
    """The three odd box widths whose variances sum closest to `sigma`^2.

    Each is at least 1 (the identity), so a tiny `sigma` degrades to no blur
    rather than to nonsense.
    """
    var n = Float64(PASSES)
    var ideal = sqrt(12.0 * sigma * sigma / n + 1.0)
    var lower = Int(floor(ideal))
    if lower % 2 == 0:
        lower -= 1
    lower = max(lower, 1)
    var upper = lower + 2
    var wl = Float64(lower)
    var m = Int(
        (12.0 * sigma * sigma - n * wl * wl - 4.0 * n * wl - 3.0 * n)
        / (-4.0 * wl - 4.0)
        + 0.5
    )
    var widths = Array[Int, 3](fill=upper)
    for i in range(PASSES):
        if i < m:
            widths[i] = lower
    return widths^


def blur_reach(sigma: Float64) -> Int:
    """How far a blur of `sigma` pixels spreads past its source: the sum of
    the three boxes' radii, and so `BlurredMask.pad`."""
    if sigma <= 0.0:
        return 0
    var widths = box_widths(sigma)
    var reach = 0
    for i in range(PASSES):
        reach += (widths[i] - 1) // 2
    return reach


comptime Floats = Pointer[Float32, MutUntrackedOrigin]
"""A pass's buffer, reached through a pointer: indexing a `List` checked
each access, which measured as most of a blur's cost."""


def box_rows(src: Floats, dst: Floats, width: Int, height: Int, r: Int):
    """Each row of `src` averaged over a `2r + 1` window, reading the row's
    edge value past its ends."""
    var inv = Float32(1.0) / Float32(2 * r + 1)
    var last = width - 1
    var inside = min(r, last)
    for y in range(height):
        var s = src.unsafe_offset(y * width)
        var d = dst.unsafe_offset(y * width)
        # The window at x = 0: the first value r + 1 times, the next ones,
        # and the last value for whatever of the window lies past it.
        var sum = Float32(r + 1) * s[unsafe_offset=0]
        for x in range(1, inside + 1):
            sum += s[unsafe_offset=x]
        sum += Float32(r - inside) * s[unsafe_offset=last]
        for x in range(width):
            d[unsafe_offset=x] = sum * inv
            sum += s[unsafe_offset=min(x + r + 1, last)]
            sum -= s[unsafe_offset=max(x - r, 0)]


def box_columns(
    src: Floats,
    dst: Floats,
    sums: Floats,
    width: Int,
    height: Int,
    r: Int,
):
    """Each column of `src` averaged over a `2r + 1` window, reading the
    column's edge value past its ends.

    Walks the rows in order, keeping every column's running sum in `sums`
    (`width` of them), so it reads memory in order rather than down a column
    at a time. Each column's sum takes the same steps in the same order as
    a walk down that column would, so the result is the same, bit for bit.
    """
    var inv = Float32(1.0) / Float32(2 * r + 1)
    var last = height - 1
    var inside = min(r, last)
    # The window at y = 0, as `box_rows` builds it.
    _scale_row(sums, src, Float32(r + 1), width)
    for y in range(1, inside + 1):
        _add_row(sums, src.unsafe_offset(y * width), width)
    _add_scaled_row(
        sums, src.unsafe_offset(last * width), Float32(r - inside), width
    )
    for y in range(height):
        _scale_row(dst.unsafe_offset(y * width), sums, inv, width)
        _add_row(sums, src.unsafe_offset(min(y + r + 1, last) * width), width)
        _subtract_row(sums, src.unsafe_offset(max(y - r, 0) * width), width)


comptime _LANES = 8
"""Columns a row step works on at once."""


def _scale_row(dst: Floats, src: Floats, k: Float32, width: Int):
    """Each of `src`'s `width` values times `k`, into `dst`."""
    var x = 0
    while x + _LANES <= width:
        dst.unsafe_offset(x).unsafe_store(
            src.unsafe_offset(x).unsafe_load[width=_LANES]() * k
        )
        x += _LANES
    while x < width:
        dst[unsafe_offset=x] = src[unsafe_offset=x] * k
        x += 1


def _add_row(sums: Floats, row: Floats, width: Int):
    """Add each of `row`'s `width` values to its column's sum."""
    var x = 0
    while x + _LANES <= width:
        var at = sums.unsafe_offset(x)
        at.unsafe_store(
            at.unsafe_load[width=_LANES]()
            + row.unsafe_offset(x).unsafe_load[width=_LANES]()
        )
        x += _LANES
    while x < width:
        sums[unsafe_offset=x] = sums[unsafe_offset=x] + row[unsafe_offset=x]
        x += 1


def _add_scaled_row(sums: Floats, row: Floats, k: Float32, width: Int):
    """Add each of `row`'s `width` values, times `k`, to its column's sum."""
    var x = 0
    while x + _LANES <= width:
        var at = sums.unsafe_offset(x)
        at.unsafe_store(
            at.unsafe_load[width=_LANES]()
            + row.unsafe_offset(x).unsafe_load[width=_LANES]() * k
        )
        x += _LANES
    while x < width:
        sums[unsafe_offset=x] = sums[unsafe_offset=x] + row[unsafe_offset=x] * k
        x += 1


def _subtract_row(sums: Floats, row: Floats, width: Int):
    """Take each of `row`'s `width` values from its column's sum."""
    var x = 0
    while x + _LANES <= width:
        var at = sums.unsafe_offset(x)
        at.unsafe_store(
            at.unsafe_load[width=_LANES]()
            - row.unsafe_offset(x).unsafe_load[width=_LANES]()
        )
        x += _LANES
    while x < width:
        sums[unsafe_offset=x] = sums[unsafe_offset=x] - row[unsafe_offset=x]
        x += 1


comptime _WIDEST = 512.0
"""The widest blur, as a `sigma` per pixel of the image's longer side.

A box wider than the image averages mostly copies of the edge, so past this
each pass leaves every row and column within half a level of what any wider
blur would, and a wider `sigma` changes nothing visible. Capping it keeps the
box widths, and their sums, finite for any `sigma`, infinity included."""


def blur_rgba[
    so: Origin
](
    src: Pointer[UInt8, so], width: Int, height: Int, sigma: Float64
) -> PixelBuffer:
    """The `width` x `height` RGBA image at `src` blurred by a Gaussian of
    standard deviation `sigma` pixels, at the same size.

    Blurs premultiplied colour, so a transparent pixel's colour, which is
    invisible, doesn't tint its neighbours, and divides the alpha back out
    at the end. Past the edge, each pass reads the edge's own values, so the
    edges don't fade towards transparent black. A `sigma` of 0 or less, or
    NaN, copies the image, and one past `_WIDEST` blurs as `_WIDEST` does.
    """
    var out = PixelBuffer(_width=width, _height=height)
    var dst = out._data.unsafe_ptr()
    if width == 0 or height == 0:
        return out^
    if not sigma > 0.0:
        for i in range(width * height * 4):
            dst[unsafe_offset=i] = src[unsafe_offset=i]
        return out^
    var widths = box_widths(min(sigma, _WIDEST * Float64(max(width, height))))
    # Red, green, and blue premultiplied, then alpha, a plane each.
    var plane = width * height
    var planes = List[Float32](length=4 * plane, fill=0.0)
    var spare = List[Float32](length=plane, fill=0.0)
    var sums = List[Float32](length=width, fill=0.0)
    var pp = planes.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin]()
    var pt = spare.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin]()
    var ps = sums.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin]()
    for i in range(plane):
        var s = i * 4
        var alpha = Float32(src[unsafe_offset=s + 3])
        var k = alpha / 255.0
        pp[unsafe_offset=i] = Float32(src[unsafe_offset=s]) * k
        pp[unsafe_offset=plane + i] = Float32(src[unsafe_offset=s + 1]) * k
        pp[unsafe_offset=2 * plane + i] = Float32(src[unsafe_offset=s + 2]) * k
        pp[unsafe_offset=3 * plane + i] = alpha
    for c in range(4):
        var p = pp.unsafe_offset(c * plane)
        for i in range(PASSES):
            var r = (widths[i] - 1) // 2
            if r == 0:
                continue
            box_rows(p, pt, width, height, r)
            box_columns(pt, p, ps, width, height, r)
    for i in range(plane):
        var d = i * 4
        var alpha = pp[unsafe_offset=3 * plane + i]
        var a = _byte(alpha)
        dst[unsafe_offset=d + 3] = a
        if a == 0:
            continue
        var k = Float32(255.0) / alpha
        dst[unsafe_offset=d] = _byte(pp[unsafe_offset=i] * k)
        dst[unsafe_offset=d + 1] = _byte(pp[unsafe_offset=plane + i] * k)
        dst[unsafe_offset=d + 2] = _byte(pp[unsafe_offset=2 * plane + i] * k)
    # Reached only through the pointers above, so kept alive past them.
    _ = planes^
    _ = spare^
    _ = sums^
    return out^


@always_inline
def _byte(v: Float32) -> UInt8:
    """`v` rounded to the nearest byte, clamped to 0..255."""
    return UInt8(min(max(Int(v + 0.5), 0), 255))
