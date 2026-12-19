"""Gaussian blur of an alpha mask, for the shadows no formula describes.

A shape's blurred shadow is evaluated analytically (`_shadow.mojo`); a glyph's
or an image's silhouette is an arbitrary mask, so it is blurred as pixels
instead: once, and cached by whoever owns the mask.

Three box blurs in a row approximate a Gaussian closely, and each costs the
same per pixel whatever its width, through a running sum. The box widths come
from W. Kovesi, "Fast Almost-Gaussian Filtering" (2010): the two odd widths
bracketing the ideal one, mixed so the three passes' variances sum to
`sigma` squared.
"""

from std.math import floor, sqrt


comptime _PASSES = 3


comptime SHADOW_MASK_LIMIT = 256
"""Blurred image masks a cache keeps before it is dropped whole: the same
policy, for the same reason, as `_text._GLYPH_CACHE_LIMIT`. Both backends'
caches (CPU masks, GL textures) use it."""


def shadow_mask_key(image: Int, width: Int, height: Int, blur: Int) -> Int:
    """Pack what a blurred image mask depends on into one key: 24 bits of
    image id, 15 each of device width and height, and 10 of blur."""
    return (
        image
        | (min(width, 0x7FFF) << 24)
        | (min(height, 0x7FFF) << 39)
        | (min(blur, 0x3FF) << 54)
    )


struct BlurredMask(Movable):
    """An alpha mask blurred, grown by `pad` pixels on every side.

    The blur reaches exactly `pad` pixels past the source (a box kernel has
    compact support), so nothing is cut off and nothing wasted.
    """

    var pixels: List[UInt8]
    """8-bit alpha, row-major, `width` x `height`."""
    var width: Int
    var height: Int
    var pad: Int
    """How far the mask grew on each side; the source's `(0, 0)` sits at
    `(pad, pad)`."""

    def __init__(
        out self, var pixels: List[UInt8], width: Int, height: Int, pad: Int
    ):
        self.pixels = pixels^
        self.width = width
        self.height = height
        self.pad = pad


struct PlacedMask(Movable):
    """A mask and where its top-left pixel lands on the device."""

    var mask: BlurredMask
    var x: Int
    var y: Int

    def __init__(out self, var mask: BlurredMask, x: Int, y: Int):
        self.mask = mask^
        self.x = x
        self.y = y

    @staticmethod
    def empty() -> PlacedMask:
        """A mask of no pixels, which covers nothing."""
        return PlacedMask(BlurredMask(List[UInt8](), 0, 0, 0), 0, 0)

    def blurred(self, blur: Int) -> PlacedMask:
        """This mask blurred by `blur` device pixels, placed so the source
        stays where it was; a copy of it for a `blur` of 0, and an empty
        mask stays empty."""
        if self.mask.width == 0 or self.mask.height == 0:
            return PlacedMask.empty()
        var mask = blur_alpha(
            self.mask.pixels,
            self.mask.width,
            self.mask.height,
            Float64(blur) / 2.0,
        )
        var pad = mask.pad
        return PlacedMask(mask^, self.x - pad, self.y - pad)


def box_widths(sigma: Float64) -> Array[Int, 3]:
    """The three odd box widths whose variances sum closest to `sigma`^2.

    Each is at least 1 (the identity), so a tiny `sigma` degrades to no blur
    rather than to nonsense.
    """
    var n = Float64(_PASSES)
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
    for i in range(_PASSES):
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
    for i in range(_PASSES):
        reach += (widths[i] - 1) // 2
    return reach


comptime _Floats = Pointer[Float32, MutUntrackedOrigin]
"""A pass's buffer, reached through a pointer: indexing a `List` checked
each access, which measured as most of a blur's cost."""


def _box_rows(src: _Floats, dst: _Floats, width: Int, height: Int, r: Int):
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


def _box_columns(
    src: _Floats,
    dst: _Floats,
    sums: _Floats,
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


def _scale_row(dst: _Floats, src: _Floats, k: Float32, width: Int):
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


def _add_row(sums: _Floats, row: _Floats, width: Int):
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


def _subtract_row(sums: _Floats, row: _Floats, width: Int):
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


def blur_alpha(
    alpha: List[UInt8], width: Int, height: Int, sigma: Float64
) -> BlurredMask:
    """`alpha` (`width` x `height`, one byte per pixel) blurred by a Gaussian
    of standard deviation `sigma` pixels, padded to hold all of it.

    Accumulates in `Float32` and rounds once at the end, so the three passes
    don't each lose half a level to rounding: the mask's total mass comes back
    to within rounding of what went in.
    """
    if sigma <= 0.0:
        return BlurredMask(alpha.copy(), width, height, 0)
    var widths = box_widths(sigma)
    var pad = blur_reach(sigma)
    var w = width + 2 * pad
    var h = height + 2 * pad
    var a = List[Float32](length=w * h, fill=0.0)
    var b = List[Float32](length=w * h, fill=0.0)
    var sums = List[Float32](length=w, fill=0.0)
    var pa = a.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin]()
    var pb = b.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin]()
    var ps = sums.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin]()
    var src = alpha.unsafe_ptr()
    for y in range(height):
        var row = pa.unsafe_offset((y + pad) * w + pad)
        var from_row = src.unsafe_offset(y * width)
        for x in range(width):
            row[unsafe_offset=x] = Float32(from_row[unsafe_offset=x])
    for i in range(_PASSES):
        var r = (widths[i] - 1) // 2
        if r == 0:
            continue
        _box_rows(pa, pb, w, h, r)
        _box_columns(pb, pa, ps, w, h, r)
    var out = List[UInt8](length=w * h, fill=0)
    var po = out.unsafe_ptr()
    for i in range(w * h):
        po[unsafe_offset=i] = UInt8(
            min(max(Int(pa[unsafe_offset=i] + 0.5), 0), 255)
        )
    # Reached only through the pointers above, so kept alive past them.
    _ = a^
    _ = b^
    _ = sums^
    return BlurredMask(out^, w, h, pad)


def blur_image_alpha[
    so: Origin
](
    src: Pointer[UInt8, so],
    src_width: Int,
    src_height: Int,
    width: Int,
    height: Int,
    sigma: Float64,
) -> BlurredMask:
    """The alpha of the `src_width` x `src_height` RGBA image at `src`,
    resampled to `width` x `height` and blurred by `sigma` pixels.

    Resampled first, nearest-neighbour, as `blit_image` maps an image drawn
    at its size or larger, so the blur is in device pixels: blurring a small image before
    scaling it up would magnify its blur into blocks.
    """
    var alpha = List[UInt8](length=width * height, fill=0)
    for row in range(height):
        var src_row = (row * src_height // height) * src_width
        for col in range(width):
            var src_col = col * src_width // width
            alpha[row * width + col] = src[
                unsafe_offset=(src_row + src_col) * 4 + 3
            ]
    return blur_alpha(alpha, width, height, sigma)
