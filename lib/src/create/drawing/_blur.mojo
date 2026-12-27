"""Gaussian blur of an alpha mask, for the shadows no formula describes.

A shape's blurred shadow is evaluated analytically (`_shadow.mojo`); a glyph's
or an image's silhouette is an arbitrary mask, so it is blurred as pixels
instead: once, and cached by whoever owns the mask. The blur passes
themselves are `image`'s (`create.image._blur`), shared with `Image.blur`.
"""

from create.image._blur import (
    PASSES,
    blur_reach,
    box_columns,
    box_rows,
    box_widths,
)


comptime SHADOW_MASK_LIMIT = 256
"""Blurred image masks a cache keeps before it is dropped whole: the same
policy, for the same reason, as `_text._GLYPH_CACHE_LIMIT`. Both backends'
caches (CPU masks, GPU textures) use it."""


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
    for i in range(PASSES):
        var r = (widths[i] - 1) // 2
        if r == 0:
            continue
        box_rows(pa, pb, w, h, r)
        box_columns(pb, pa, ps, w, h, r)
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
