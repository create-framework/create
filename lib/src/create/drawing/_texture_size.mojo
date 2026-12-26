"""Fitting pixels into the largest texture a graphics card takes.

A card refuses a texture wider or taller than its `GL_MAX_TEXTURE_SIZE`, often
16384 texels, where an `Image` may be any size. Pixels over the limit are
averaged down to it before they are uploaded. Texture coordinates run from 0 to
1 across a texture whatever its size, so what draws it needn't know, except an
image fill, which counts in texels: `_tessellate._shade_fill` scales those by
`texture_size` too.
"""


def texture_size(size: Int, limit: Int) -> Int:
    """The texels a side of `size` pixels takes in a texture whose sides may
    have at most `limit`."""
    return min(size, limit)


def shrunk[
    o: Origin
](
    pixels: Pointer[UInt8, o],
    width: Int,
    height: Int,
    channels: Int,
    to_width: Int,
    to_height: Int,
) -> List[UInt8]:
    """The `width` x `height` pixels at `pixels` as `to_width` x `to_height`,
    neither side larger than it was: each new pixel is the average of the
    ones it stands for. `channels` is 4 for RGBA, averaged premultiplied so
    a transparent pixel's colour doesn't bleed in, or 1 for a mask."""
    var out = List[UInt8](capacity=to_width * to_height * channels)
    for row in range(to_height):
        var y0 = row * height // to_height
        var y1 = (row + 1) * height // to_height
        for column in range(to_width):
            var x0 = column * width // to_width
            var x1 = (column + 1) * width // to_width
            var count = (x1 - x0) * (y1 - y0)
            if channels == 1:
                var sum = 0
                for y in range(y0, y1):
                    for x in range(x0, x1):
                        sum += Int(pixels[unsafe_offset=y * width + x])
                out.append(UInt8((sum + count // 2) // count))
                continue
            var red = 0
            var green = 0
            var blue = 0
            var alpha = 0
            for y in range(y0, y1):
                for x in range(x0, x1):
                    var at = (y * width + x) * 4
                    var a = Int(pixels[unsafe_offset=at + 3])
                    red += Int(pixels[unsafe_offset=at]) * a
                    green += Int(pixels[unsafe_offset=at + 1]) * a
                    blue += Int(pixels[unsafe_offset=at + 2]) * a
                    alpha += a
            # A block with no alpha has no colour either.
            var whole = max(alpha, 1)
            out.append(UInt8((red + whole // 2) // whole))
            out.append(UInt8((green + whole // 2) // whole))
            out.append(UInt8((blue + whole // 2) // whole))
            out.append(UInt8((alpha + count // 2) // count))
    return out^
