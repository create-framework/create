from create.color.color import Color32
from create.math.functions import floor
from create.math.point import Point, Point32
from create.math.transform import Transform


@fieldwise_init
struct _Source(Copyable, ImplicitlyCopyable, Movable):
    """The pixels a `Pixel` samples: an RGBA buffer, row-major from the top,
    and where `position`s land in it. Borrowed: whoever builds one keeps
    the pixels alive while a shader reads them."""

    var pixels: Optional[Pointer[UInt8, MutUntrackedOrigin]]
    """The first byte of the buffer, or none when there is nothing to
    sample, as for a shape's fill."""
    var width: Int
    var height: Int
    var to_texel: Transform
    """From a `position` to the buffer's own coordinates: x across and y
    down, in pixels, from the top-left corner, so pixel `(i, j)` covers
    `[i, i + 1) × [j, j + 1)` and its centre is at `(i + 0.5, j + 0.5)`."""

    @staticmethod
    def none() -> _Source:
        """Nothing to sample: every read is `Color32.TRANSPARENT`."""
        return _Source(None, 0, 0, Transform())

    def texel(self, column: Int, row: Int) -> Color32:
        """The pixel in `column` of `row`, clamped to the buffer's edge, or
        `Color32.TRANSPARENT` when there is nothing to sample."""
        if not self.pixels or self.width <= 0 or self.height <= 0:
            return Color32.TRANSPARENT
        var x = min(max(column, 0), self.width - 1)
        var y = min(max(row, 0), self.height - 1)
        var p = self.pixels.value()
        var off = (y * self.width + x) * 4
        return Color32(
            p[unsafe_offset=off],
            p[unsafe_offset=off + 1],
            p[unsafe_offset=off + 2],
            p[unsafe_offset=off + 3],
        )

    def nearest(self, point: Point) -> Color32:
        """The pixel under `point`, clamped to the buffer's edge."""
        var t = self.to_texel.apply(point)
        # Written so that NaN reads the first pixel rather than an
        # out-of-range one: `Int` of NaN is undefined.
        var tx = t.x if t.x == t.x else 0.0
        var ty = t.y if t.y == t.y else 0.0
        return self.texel(Int(floor(tx)), Int(floor(ty)))

    def sample(self, point: Point32) -> Color32:
        """The colour at `point`, read bilinearly between the four pixels
        around it, the edge's colour past the edge. Mixed with the colours
        weighted by their alpha, so a transparent pixel's colour doesn't
        tint its neighbours."""
        if not self.pixels or self.width <= 0 or self.height <= 0:
            return Color32.TRANSPARENT
        var t = Point32(self.to_texel.apply(Point(point)))
        var tx = t.x - 0.5 if t.x == t.x else Float32(0)
        var ty = t.y - 0.5 if t.y == t.y else Float32(0)
        # Clamped before `floor`, so a point far outside can't overflow `Int`.
        tx = min(max(tx, -1.0), Float32(self.width))
        ty = min(max(ty, -1.0), Float32(self.height))
        var x0 = Int(floor(tx))
        var y0 = Int(floor(ty))
        var fx = tx - Float32(x0)
        var fy = ty - Float32(y0)
        var c00 = self.texel(x0, y0)
        var c10 = self.texel(x0 + 1, y0)
        var c01 = self.texel(x0, y0 + 1)
        var c11 = self.texel(x0 + 1, y0 + 1)
        var w00 = (1.0 - fx) * (1.0 - fy)
        var w10 = fx * (1.0 - fy)
        var w01 = (1.0 - fx) * fy
        var w11 = fx * fy
        var a00 = w00 * Float32(c00.alpha)
        var a10 = w10 * Float32(c10.alpha)
        var a01 = w01 * Float32(c01.alpha)
        var a11 = w11 * Float32(c11.alpha)
        var alpha = a00 + a10 + a01 + a11
        if alpha <= 0.0:
            return Color32.TRANSPARENT
        var red = (
            a00 * Float32(c00.red)
            + a10 * Float32(c10.red)
            + a01 * Float32(c01.red)
            + a11 * Float32(c11.red)
        ) / alpha
        var green = (
            a00 * Float32(c00.green)
            + a10 * Float32(c10.green)
            + a01 * Float32(c01.green)
            + a11 * Float32(c11.green)
        ) / alpha
        var blue = (
            a00 * Float32(c00.blue)
            + a10 * Float32(c10.blue)
            + a01 * Float32(c01.blue)
            + a11 * Float32(c11.blue)
        ) / alpha
        return Color32(
            _byte(red),
            _byte(green),
            _byte(blue),
            _byte(alpha),
        )


@always_inline
def _byte(value: Float32) -> UInt8:
    """`value` rounded to the nearest byte, clamped to 0–255."""
    return UInt8(min(max(value + 0.5, 0.0), 255.0))
