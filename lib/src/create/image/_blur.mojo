"""Gaussian blur passes, shared by `Image.blur` and the shadows' masks.

Three box blurs in a row approximate a Gaussian closely, and each costs the
same per pixel whatever its width, through a running sum. The box widths come
from W. Kovesi, "Fast Almost-Gaussian Filtering" (2010): the two odd widths
bracketing the ideal one, mixed so the three passes' variances sum to
`sigma` squared.

The passes work on one plane of `Float32` values. The image's blur pads its
planes with its edge pixels and `drawing`'s shadow masks pad theirs with
zeros, so each pass treats what lies outside its plane as zero.
"""

from std.math import floor, sqrt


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
    """Each row of `src` averaged over a `2r + 1` window, zero outside."""
    var inv = Float32(1.0) / Float32(2 * r + 1)
    for y in range(height):
        var s = src.unsafe_offset(y * width)
        var d = dst.unsafe_offset(y * width)
        var sum = Float32(0.0)
        for x in range(min(r, width - 1) + 1):
            sum += s[unsafe_offset=x]
        for x in range(width):
            d[unsafe_offset=x] = sum * inv
            if x + r + 1 < width:
                sum += s[unsafe_offset=x + r + 1]
            if x - r >= 0:
                sum -= s[unsafe_offset=x - r]


def box_columns(
    src: Floats,
    dst: Floats,
    sums: Floats,
    width: Int,
    height: Int,
    r: Int,
):
    """Each column of `src` averaged over a `2r + 1` window, zero outside.

    Walks the rows in order, keeping every column's running sum in `sums`
    (`width` of them), so it reads memory in order rather than down a column
    at a time. Each column's sum takes the same steps in the same order as
    a walk down that column would, so the result is the same, bit for bit.
    """
    var inv = Float32(1.0) / Float32(2 * r + 1)
    for x in range(width):
        sums[unsafe_offset=x] = 0.0
    for y in range(min(r, height - 1) + 1):
        _add_row(sums, src.unsafe_offset(y * width), width)
    for y in range(height):
        _scale_row(dst.unsafe_offset(y * width), sums, inv, width)
        if y + r + 1 < height:
            _add_row(sums, src.unsafe_offset((y + r + 1) * width), width)
        if y - r >= 0:
            _subtract_row(sums, src.unsafe_offset((y - r) * width), width)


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
