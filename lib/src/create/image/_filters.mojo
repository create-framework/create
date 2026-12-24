"""The filters `Image` makes a filtered copy with, other than `blur`, which is
in `_blur.mojo`.

Each takes the `width` x `height` RGBA pixels at `src`, row-major from the
top, and returns a new `PixelBuffer` of the same size, keeping each pixel's
alpha, except `erode` and `dilate`, which copy a neighbour's alpha with its
colour, and `mask`, which takes a second image of the same size and changes
only alpha. `blend` takes a second image of any size and blends it in. The filters that go by brightness measure it as `gray` does: the gray
of the pixel's luminance, from 0 for black to 1 for white. Those that compare
a pixel with its neighbours (`erode`, `dilate`, and `edges`) weigh that gray
by the pixel's alpha, as if over black, so a transparent pixel's colour,
which is invisible, doesn't count.
"""

from std.math import sqrt

from std.memory import unsafe_memcpy

from create.color.blend_mode import BlendMode, _blend_lanes
from create.color.color import Color, _encode, _linear, _luminance
from .pixel_buffer import PixelBuffer


def _linear_table() -> List[Float64]:
    """Each byte's channel value with the sRGB curve undone, so the filters
    look a channel's linear value up rather than work it out per pixel."""
    var table = List[Float64](capacity=256)
    for v in range(256):
        table.append(_linear(UInt8(v)))
    return table^


def gray_values[
    so: Origin, //, by_alpha: Bool = False
](src: Pointer[UInt8, so], width: Int, height: Int) -> List[Float32]:
    """Each pixel's gray value, 0 to 1: its luminance encoded back into sRGB,
    so that a mid gray is 0.5 rather than its linear 0.21. With `by_alpha`,
    each is times its pixel's alpha (0 to 1), the gray it shows over black.
    """
    var table = _linear_table()
    var t = table.unsafe_ptr()
    var count = width * height
    var grays = List[Float32](length=count, fill=0.0)
    var g = grays.unsafe_ptr()
    for i in range(count):
        var s = i * 4
        var gray = Float32(
            _encode(
                _luminance(
                    t[unsafe_offset=Int(src[unsafe_offset=s])],
                    t[unsafe_offset=Int(src[unsafe_offset=s + 1])],
                    t[unsafe_offset=Int(src[unsafe_offset=s + 2])],
                )
            )
        )
        comptime if by_alpha:
            gray *= Float32(src[unsafe_offset=s + 3]) / 255.0
        g[unsafe_offset=i] = gray
    return grays^


@always_inline
def _byte(v: Float32) -> UInt8:
    """`v`, from 0 to 1, as a byte from 0 to 255, rounded and clamped."""
    return UInt8(min(max(Int(v * 255.0 + 0.5), 0), 255))


def gray_rgba[
    so: Origin
](src: Pointer[UInt8, so], width: Int, height: Int) -> PixelBuffer:
    """Each pixel turned to the gray of the same luminance."""
    var grays = gray_values(src, width, height)
    var g = grays.unsafe_ptr()
    var out = PixelBuffer(_width=width, _height=height)
    var dst = out._data.unsafe_ptr()
    for i in range(width * height):
        var level = _byte(g[unsafe_offset=i])
        var d = i * 4
        dst[unsafe_offset=d] = level
        dst[unsafe_offset=d + 1] = level
        dst[unsafe_offset=d + 2] = level
        dst[unsafe_offset=d + 3] = src[unsafe_offset=d + 3]
    return out^


def threshold_rgba[
    so: Origin
](
    src: Pointer[UInt8, so], width: Int, height: Int, level: Float64
) -> PixelBuffer:
    """White where a pixel's gray value is `level` or more, black below."""
    var grays = gray_values(src, width, height)
    var g = grays.unsafe_ptr()
    var cut = Float32(level)
    var out = PixelBuffer(_width=width, _height=height)
    var dst = out._data.unsafe_ptr()
    for i in range(width * height):
        var value = UInt8(255) if g[unsafe_offset=i] >= cut else UInt8(0)
        var d = i * 4
        dst[unsafe_offset=d] = value
        dst[unsafe_offset=d + 1] = value
        dst[unsafe_offset=d + 2] = value
        dst[unsafe_offset=d + 3] = src[unsafe_offset=d + 3]
    return out^


def _map_channels[
    so: Origin
](
    src: Pointer[UInt8, so], width: Int, height: Int, table: List[UInt8]
) -> PixelBuffer:
    """Each pixel's red, green, and blue looked up in `table`, 256 bytes."""
    var t = table.unsafe_ptr()
    var out = PixelBuffer(_width=width, _height=height)
    var dst = out._data.unsafe_ptr()
    for i in range(width * height):
        var d = i * 4
        dst[unsafe_offset=d] = t[unsafe_offset=Int(src[unsafe_offset=d])]
        dst[unsafe_offset=d + 1] = t[
            unsafe_offset=Int(src[unsafe_offset=d + 1])
        ]
        dst[unsafe_offset=d + 2] = t[
            unsafe_offset=Int(src[unsafe_offset=d + 2])
        ]
        dst[unsafe_offset=d + 3] = src[unsafe_offset=d + 3]
    return out^


def invert_rgba[
    so: Origin
](src: Pointer[UInt8, so], width: Int, height: Int) -> PixelBuffer:
    """Each of red, green, and blue turned to 255 minus itself."""
    var table = List[UInt8](capacity=256)
    for v in range(256):
        table.append(UInt8(255 - v))
    return _map_channels(src, width, height, table)


def posterize_rgba[
    so: Origin
](src: Pointer[UInt8, so], width: Int, height: Int, levels: Int) -> PixelBuffer:
    """Each of red, green, and blue rounded to the nearest of `levels` evenly
    spaced values from 0 to 255; `levels` is 2 or more."""
    var steps = levels - 1
    var table = List[UInt8](capacity=256)
    for v in range(256):
        var step = (v * steps * 2 + 255) // 510  # v * steps / 255, rounded
        table.append(UInt8((step * 255 * 2 + steps) // (steps * 2)))
    return _map_channels(src, width, height, table)


@always_inline
def _pick[
    lightest: Bool
](grays: Pointer[Float32, _], best: Int, candidate: Int) -> Int:
    """`candidate` if its gray is lighter (`lightest`) or darker than
    `best`'s, otherwise `best`, so a tie keeps `best`."""
    var gray = grays[unsafe_offset=candidate]
    var best_gray = grays[unsafe_offset=best]
    comptime if lightest:
        return candidate if gray > best_gray else best
    else:
        return candidate if gray < best_gray else best


def _pick_rgba[
    so: Origin, //, lightest: Bool
](src: Pointer[UInt8, so], width: Int, height: Int) -> PixelBuffer:
    """Each pixel replaced, whole, alpha included, by the lightest (`dilate`)
    or darkest (`erode`) of itself and its four neighbours, by gray value
    weighed by alpha; a neighbour past the edge is the edge pixel itself. A
    tie keeps the pixel."""
    var grays = gray_values[by_alpha=True](src, width, height)
    var g = grays.unsafe_ptr()
    var out = PixelBuffer(_width=width, _height=height)
    var dst = out._data.unsafe_ptr()
    for y in range(height):
        var up = max(y - 1, 0) * width
        var row = y * width
        var down = min(y + 1, height - 1) * width
        for x in range(width):
            var left = max(x - 1, 0)
            var right = min(x + 1, width - 1)
            var best = row + x
            best = _pick[lightest](g, best, row + left)
            best = _pick[lightest](g, best, row + right)
            best = _pick[lightest](g, best, up + x)
            best = _pick[lightest](g, best, down + x)
            var s = best * 4
            var d = (row + x) * 4
            dst[unsafe_offset=d] = src[unsafe_offset=s]
            dst[unsafe_offset=d + 1] = src[unsafe_offset=s + 1]
            dst[unsafe_offset=d + 2] = src[unsafe_offset=s + 2]
            dst[unsafe_offset=d + 3] = src[unsafe_offset=s + 3]
    return out^


def erode_rgba[
    so: Origin
](src: Pointer[UInt8, so], width: Int, height: Int) -> PixelBuffer:
    """Each pixel replaced by the darkest of itself and its neighbours."""
    return _pick_rgba[lightest=False](src, width, height)


def dilate_rgba[
    so: Origin
](src: Pointer[UInt8, so], width: Int, height: Int) -> PixelBuffer:
    """Each pixel replaced by the lightest of itself and its neighbours."""
    return _pick_rgba[lightest=True](src, width, height)


@always_inline
def _sobel(
    v: Pointer[Float32, _],
    up: Int,
    row: Int,
    down: Int,
    left: Int,
    x: Int,
    right: Int,
) -> Float32:
    """The size of the Sobel gradient of the plane `v` at (`x`, `row`), from
    0 where nothing changes to 1 at a step from 0 to 1, or sharper. `up`,
    `row`, and `down` are the rows' offsets, and `left` and `right` the
    neighbouring columns."""
    var across = (
        v[unsafe_offset=up + right]
        + 2.0 * v[unsafe_offset=row + right]
        + v[unsafe_offset=down + right]
        - v[unsafe_offset=up + left]
        - 2.0 * v[unsafe_offset=row + left]
        - v[unsafe_offset=down + left]
    )
    var downwards = (
        v[unsafe_offset=down + left]
        + 2.0 * v[unsafe_offset=down + x]
        + v[unsafe_offset=down + right]
        - v[unsafe_offset=up + left]
        - 2.0 * v[unsafe_offset=up + x]
        - v[unsafe_offset=up + right]
    )
    # A step from 0 to 1 gives 4: the kernel's weights on one side, 1 + 2 + 1.
    return sqrt(across * across + downwards * downwards) / 4.0


def edges_rgba[
    so: Origin
](src: Pointer[UInt8, so], width: Int, height: Int) -> PixelBuffer:
    """The Sobel gradient of the gray values weighed by alpha, or of alpha
    itself where that is larger, as a gray: 1 (white) at a step from black
    to white, or from clear to opaque, or sharper, and 0 (black) where
    nothing changes. A neighbour past the edge is the edge pixel itself, so
    the image's own border is not an edge."""
    var grays = gray_values[by_alpha=True](src, width, height)
    var g = grays.unsafe_ptr()
    var alphas = List[Float32](length=width * height, fill=0.0)
    var a = alphas.unsafe_ptr()
    for i in range(width * height):
        a[unsafe_offset=i] = Float32(src[unsafe_offset=i * 4 + 3]) / 255.0
    var out = PixelBuffer(_width=width, _height=height)
    var dst = out._data.unsafe_ptr()
    for y in range(height):
        var up = max(y - 1, 0) * width
        var row = y * width
        var down = min(y + 1, height - 1) * width
        for x in range(width):
            var left = max(x - 1, 0)
            var right = min(x + 1, width - 1)
            var level = _byte(
                max(
                    _sobel(g, up, row, down, left, x, right),
                    _sobel(a, up, row, down, left, x, right),
                )
            )
            var d = (row + x) * 4
            dst[unsafe_offset=d] = level
            dst[unsafe_offset=d + 1] = level
            dst[unsafe_offset=d + 2] = level
            dst[unsafe_offset=d + 3] = src[unsafe_offset=d + 3]
    return out^


def mask_rgba[
    so: Origin, mo: Origin
](
    src: Pointer[UInt8, so],
    mask: Pointer[UInt8, mo],
    width: Int,
    height: Int,
) -> PixelBuffer:
    """Each pixel of `src` with its alpha times the gray of the pixel of
    `mask` at the same place, itself times that pixel's alpha. Both are
    `width` x `height`; red, green, and blue are kept."""
    var grays = gray_values[by_alpha=True](mask, width, height)
    var g = grays.unsafe_ptr()
    var out = PixelBuffer(_width=width, _height=height)
    var dst = out._data.unsafe_ptr()
    for i in range(width * height):
        var d = i * 4
        dst[unsafe_offset=d] = src[unsafe_offset=d]
        dst[unsafe_offset=d + 1] = src[unsafe_offset=d + 1]
        dst[unsafe_offset=d + 2] = src[unsafe_offset=d + 2]
        var alpha = Float32(src[unsafe_offset=d + 3]) / 255.0
        dst[unsafe_offset=d + 3] = _byte(alpha * g[unsafe_offset=i])
    return out^


def blend_rgba[
    so: Origin, oo: Origin
](
    src: Pointer[UInt8, so],
    width: Int,
    height: Int,
    other: Pointer[UInt8, oo],
    other_width: Int,
    other_height: Int,
    mode: BlendMode,
    opacity: UInt8,
) -> PixelBuffer:
    """`src` with `other` blended into it by `mode`, as the canvas's image
    blit blends a texel: its alpha times `opacity` as the canvas fades it,
    then `Color.over` under `NORMAL` and `_blend_lanes` under any other
    mode. `other` is placed so that the two images' centre pixels, column
    `width // 2` and `other_width // 2` and likewise for rows, coincide, as
    `canvas.image` centres it; what of it falls outside `src` is cut off."""
    var out = PixelBuffer(_width=width, _height=height)
    var dst = out._data.unsafe_ptr()
    if width == 0 or height == 0:
        return out^
    unsafe_memcpy(dest=dst, src=src, count=width * height * 4)
    # Where `other`'s top-left pixel lands, and the rows and columns of
    # `src` it covers.
    var left = width // 2 - other_width // 2
    var top = height // 2 - other_height // 2
    var x_lo = max(left, 0)
    var x_hi = min(left + other_width, width)
    var y_lo = max(top, 0)
    var y_hi = min(top + other_height, height)
    for y in range(y_lo, y_hi):
        for x in range(x_lo, x_hi):
            var o = ((y - top) * other_width + (x - left)) * 4
            var alpha = other[unsafe_offset=o + 3]
            if opacity != 255:
                alpha = UInt8(Int(alpha) * Int(opacity) // 255)
            if alpha == 0:
                continue
            var d = (y * width + x) * 4
            if mode != BlendMode.NORMAL:
                var lanes = SIMD[DType.uint8, 4](
                    other[unsafe_offset=o],
                    other[unsafe_offset=o + 1],
                    other[unsafe_offset=o + 2],
                    255,
                ).cast[DType.uint32]()
                var under = dst.unsafe_load[width=4](offset=d).cast[
                    DType.uint32
                ]()
                var blended = _blend_lanes[4](
                    lanes, under, SIMD[DType.uint32, 4](UInt32(alpha)), mode
                )
                dst.unsafe_store[width=4](
                    offset=d, val=blended.cast[DType.uint8]()
                )
                continue
            var color = Color(
                other[unsafe_offset=o],
                other[unsafe_offset=o + 1],
                other[unsafe_offset=o + 2],
                alpha,
            )
            if alpha != 255:
                color = color.over(
                    Color(
                        dst[unsafe_offset=d],
                        dst[unsafe_offset=d + 1],
                        dst[unsafe_offset=d + 2],
                        dst[unsafe_offset=d + 3],
                    )
                )
            dst[unsafe_offset=d] = color.red
            dst[unsafe_offset=d + 1] = color.green
            dst[unsafe_offset=d + 2] = color.blue
            dst[unsafe_offset=d + 3] = color.alpha
    return out^
