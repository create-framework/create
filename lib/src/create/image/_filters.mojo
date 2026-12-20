"""The filters `Image` makes a filtered copy with, other than `blur`, which is
in `_blur.mojo`.

Each takes the `width` x `height` RGBA pixels at `src`, row-major from the
top, and returns a new `PixelBuffer` of the same size, keeping each pixel's
alpha. A filter that goes by brightness, such as `threshold`, measures it as
`gray` does: the gray of the pixel's luminance, from 0 for black to 1 for
white.
"""

from create.color.color import _encode, _linear, _luminance
from .pixel_buffer import PixelBuffer


def _linear_table() -> List[Float64]:
    """Each byte's channel value with the sRGB curve undone, so the filters
    look a channel's linear value up rather than work it out per pixel."""
    var table = List[Float64](capacity=256)
    for v in range(256):
        table.append(_linear(UInt8(v)))
    return table^


def gray_values[
    so: Origin
](src: Pointer[UInt8, so], width: Int, height: Int) -> List[Float32]:
    """Each pixel's gray value, 0 to 1: its luminance encoded back into sRGB,
    so that a mid gray is 0.5 rather than its linear 0.21."""
    var table = _linear_table()
    var t = table.unsafe_ptr()
    var count = width * height
    var grays = List[Float32](length=count, fill=0.0)
    var g = grays.unsafe_ptr()
    for i in range(count):
        var s = i * 4
        g[unsafe_offset=i] = Float32(
            _encode(
                _luminance(
                    t[unsafe_offset=Int(src[unsafe_offset=s])],
                    t[unsafe_offset=Int(src[unsafe_offset=s + 1])],
                    t[unsafe_offset=Int(src[unsafe_offset=s + 2])],
                )
            )
        )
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
