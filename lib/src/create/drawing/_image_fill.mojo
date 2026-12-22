"""An image as a fill: what a command carries for a `Pattern`, and how both
replays sample it.

**Where the image lies.** A tiled fill repeats a tile `width` by `height`
local units. Its corners fall on the multiples of the tile's size, counted
from the shape's local origin, not from its bounding box, so two shapes drawn
in the same coordinates line up, and a shape drawn under a transform carries
its tiles with it. The image is upright: its top row is towards +y, with a
tile's top-left corner at the origin. A covering fill lays one image over the
shape's bounding box (`_fill_box`), scaled to cover it with its aspect ratio
kept, centred, and cropped where it overhangs.

**How it is sampled.** Bilinearly between the four texel centres nearest a
pixel's centre, mixed premultiplied, so a transparent texel adds no dark
fringe. A tiled fill wraps across the image's edges, a covering one clamps to
them. The colour is then multiplied by `tint`. There are no mipmaps, so an
image drawn much smaller than its size shimmers. `_ImageFill._sample` is the
reference; the GL fragment shader's `image_fill` does the same sums.

**Texel coordinates** run in pixels, columns from the image's left edge and
rows from its top edge, so texel `(i, j)`'s centre is at `(i + 0.5, j + 0.5)`.
They are affine in device pixels, which is what lets the GPU carry them per
vertex.
"""

from std.math import floor, max, min

from create.color.color import Color, _tinted
from create.image.image import Image
from create.math.point import Point
from create.math.transform import Transform
from create.math.vector import Vector


comptime _DEGENERATE = 1e-9
"""Below this, a box has no extent to cover, and a covering fill paints the
image's centre texel everywhere."""


@fieldwise_init
struct _TexelMapping(Copyable, ImplicitlyCopyable, Movable):
    """Texel coordinates as a function of device pixel position.

    `u` (the column) and `v` (the row) are affine in the device coordinates,
    each as `(per x, per y, at the origin, unused)`, like a gradient's
    `_DeviceMapping`.
    """

    var u: SIMD[DType.float64, 4]
    var v: SIMD[DType.float64, 4]

    def at(self, x: Float64, y: Float64) -> Tuple[Float64, Float64]:
        """The texel coordinates at device position `(x, y)`."""
        return (
            self.u[0] * x + self.u[1] * y + self.u[2],
            self.v[0] * x + self.v[1] * y + self.v[2],
        )


@fieldwise_init
struct _ImageFill(Copyable, ImplicitlyCopyable, Movable):
    """A `Pattern` as a command paints it: the image, where it lies, and the
    style's tint.

    Copying one is cheap: the image's pixels are shared.
    """

    var image: Image
    var id: Int
    """The image's backend id, which the GL backend keys its texture by.
    Interned when the command is recorded (`Canvas._record`), 0 before."""
    var width: Float64
    """A tile's width in local units; unused while `cover` is set."""
    var height: Float64
    """A tile's height in local units; unused while `cover` is set."""
    var cover: Bool
    """Lay one image over the shape's bounding box instead of tiling."""
    var tint: Color
    """The style's tint, its alpha scaled by opacity, which multiplies every
    sample. White until the command folds the style's in."""

    def _visible(self) -> Bool:
        """Whether it paints anything at all: the tint isn't transparent."""
        return self.tint.alpha > 0

    def _local_mapping(
        self, center: Point, half: Vector
    ) -> Tuple[SIMD[DType.float64, 4], SIMD[DType.float64, 4]]:
        """Texel coordinates as affine functions of the local position, each
        as `(per x, per y, constant, unused)`, for a shape whose bounding box
        is centred on `center` with half-extents `half`."""
        var iw = Float64(self.image.width())
        var ih = Float64(self.image.height())
        if not self.cover:
            return (
                SIMD[DType.float64, 4](iw / self.width, 0.0, 0.0, 0.0),
                SIMD[DType.float64, 4](0.0, -ih / self.height, 0.0, 0.0),
            )
        # Local units per texel: enough for the image to reach both of the
        # box's edges, so it overhangs along one axis.
        var size = max(2.0 * half.x / iw, 2.0 * half.y / ih)
        if size < _DEGENERATE:
            return (
                SIMD[DType.float64, 4](0.0, 0.0, iw / 2.0, 0.0),
                SIMD[DType.float64, 4](0.0, 0.0, ih / 2.0, 0.0),
            )
        return (
            SIMD[DType.float64, 4](
                1.0 / size, 0.0, iw / 2.0 - center.x / size, 0.0
            ),
            SIMD[DType.float64, 4](
                0.0, -1.0 / size, ih / 2.0 + center.y / size, 0.0
            ),
        )

    def _texel_at(
        self, local: Point, center: Point, half: Vector
    ) -> Tuple[Float64, Float64]:
        """The texel coordinates at `local`, for a box centred on `center`
        with half-extents `half`, all in the shape's own coordinates."""
        var rows = self._local_mapping(center, half)
        var u = rows[0]
        var v = rows[1]
        return (
            u[0] * local.x + u[1] * local.y + u[2],
            v[0] * local.x + v[1] * local.y + v[2],
        )

    def _device_mapping(
        self, inverse: Transform, center: Point, half: Vector
    ) -> _TexelMapping:
        """`_texel_at` in device pixels, for a box centred on `center` with
        half-extents `half`, and `inverse` mapping device pixels back into
        the shape's own coordinates."""
        var rows = self._local_mapping(center, half)
        var u = rows[0]
        var v = rows[1]
        # The local position is affine in the device one, row by row of
        # `inverse`: x along (m00, m01, m02), y along (m10, m11, m12).
        var lx = SIMD[DType.float64, 4](
            inverse._xx, inverse._xy, inverse._x0, 0.0
        )
        var ly = SIMD[DType.float64, 4](
            inverse._yx, inverse._yy, inverse._y0, 0.0
        )
        var du = lx * u[0] + ly * u[1]
        var dv = lx * v[0] + ly * v[1]
        du[2] += u[2]
        dv[2] += v[2]
        return _TexelMapping(du, dv)

    def _sample(self, u: Float64, v: Float64) -> Color:
        """The colour at texel coordinates `(u, v)`: bilinear between the four
        nearest texel centres, premultiplied, wrapped or clamped at the
        image's edges, then tinted. `_raster._shade_image` gives a run of
        pixels the same colours through the same `_bilinear`."""
        var p = _bilinear(
            self.image._pixels[].unsafe_ptr(),
            self.image.width(),
            self.image.height(),
            self.cover,
            u,
            v,
        )
        return _tinted(_straight(p), self.tint)


@always_inline
def _index(i: Int, size: Int, cover: Bool) -> Int:
    """Texel index `i` along an axis of `size` texels: clamped to the edge
    for a covering fill, wrapped round for a tiled one."""
    if cover:
        return min(max(i, 0), size - 1)
    var r = i % size
    return r + size if r < 0 else r


@always_inline
def _bilinear[
    o: Origin
](
    px: Pointer[UInt8, o],
    width: Int,
    height: Int,
    cover: Bool,
    u: Float64,
    v: Float64,
) -> SIMD[DType.float64, 4]:
    """The premultiplied colour at texel coordinates `(u, v)` of the `width`
    x `height` RGBA pixels at `px`, each channel from 0 to 255: the four
    nearest texel centres mixed by distance, their indices clamped or
    wrapped by `_index`."""
    var x = u - 0.5
    var y = v - 0.5
    var fx = floor(x)
    var fy = floor(y)
    var tx = x - fx
    var ty = y - fy
    var x0: Int
    var x1: Int
    var y0: Int
    var y1: Int
    if cover:
        x0 = _index(Int(fx), width, True)
        x1 = _index(Int(fx) + 1, width, True)
        y0 = _index(Int(fy), height, True)
        y1 = _index(Int(fy) + 1, height, True)
    else:
        # Wrapped in floating point rather than by `%`, an integer
        # division, which cost most of a pixel's time; clamped in case
        # rounding lands the result one past the end.
        var w = Float64(width)
        var h = Float64(height)
        x0 = _index(Int(fx - w * floor(fx / w)), width, True)
        y0 = _index(Int(fy - h * floor(fy / h)), height, True)
        x1 = x0 + 1 if x0 + 1 < width else 0
        y1 = y0 + 1 if y0 + 1 < height else 0
    var top = _premultiplied(px, (y0 * width + x0) * 4) * (1.0 - tx) + (
        _premultiplied(px, (y0 * width + x1) * 4) * tx
    )
    var bottom = _premultiplied(px, (y1 * width + x0) * 4) * (1.0 - tx) + (
        _premultiplied(px, (y1 * width + x1) * 4) * tx
    )
    return top * (1.0 - ty) + bottom * ty


@always_inline
def _premultiplied[
    o: Origin
](px: Pointer[UInt8, o], at: Int) -> SIMD[DType.float64, 4]:
    """The texel at byte `at` of the RGBA pixels at `px`, premultiplied, each
    channel from 0 to 255."""
    var c = px.unsafe_load[width=4](offset=at).cast[DType.float64]()
    var a = c[3]
    var p = c * (a / 255.0)
    p[3] = a
    return p


@always_inline
def _straight(p: SIMD[DType.float64, 4]) -> Color:
    """Undo `_premultiplied`, rounding to bytes."""
    var a = p[3]
    if a <= 0.0:
        return Color.TRANSPARENT
    var c = p * (255.0 / a)
    c[3] = a
    var b = (min(max(c, 0.0), 255.0) + 0.5).cast[DType.uint8]()
    return Color(b[0], b[1], b[2], b[3])
