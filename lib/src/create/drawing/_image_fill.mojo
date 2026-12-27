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
them. The colour is then multiplied by `tint`. Four pixels are sampled at
once (`_ImageFill._lanes`), and one pixel is lane 0 of four. There are no mipmaps, so an
image drawn much smaller than its size shimmers. `_ImageFill._sample` is the
reference; the GPU fragment shader's `image_fill` does the same sums.

**Texel coordinates** run in pixels, columns from the image's left edge and
rows from its top edge, so texel `(i, j)`'s centre is at `(i + 0.5, j + 0.5)`.
They are affine in device pixels, which is what lets the GPU carry them per
vertex.
"""

from std.math import floor, max, min

from create.color.color import Color
from create.image.image import Image
from create.math.point import Point
from create.math.transform import Transform
from create.math.vector import Vector
from ._lanes import ALPHA_LANES, _alpha_of, _pixel, _spread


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
    """The image's backend id, which the GPU backend keys its texture by.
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
        """Whether it paints anything at all: the tint isn't transparent, and the
        image has pixels to sample. A covering image may have none."""
        return (
            self.tint.alpha > 0
            and self.image.width() > 0
            and self.image.height() > 0
        )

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
        """The colour at texel coordinates `(u, v)`: lane 0 of `_lanes`, so
        one pixel gets the same colour as `_raster._shade_span` gives it
        among four."""
        return _pixel(
            self._lanes(SIMD[DType.float64, 4](u), SIMD[DType.float64, 4](v)),
            0,
        )

    @always_inline
    def _lanes(
        self, u: SIMD[DType.float64, 4], v: SIMD[DType.float64, 4]
    ) -> SIMD[DType.uint16, 16]:
        """Four pixels' colours, at texel coordinates `(u[k], v[k])`, as
        straight-alpha bytes in lanes (`_lanes.mojo`): bilinear between the
        four nearest texel centres, premultiplied, wrapped or clamped at
        the image's edges, then multiplied by the tint, each channel
        rounded as `_multiplied` rounds it."""
        return _image_lanes(
            self.image._pixels[].unsafe_ptr(),
            self.image.width(),
            self.image.height(),
            self.cover,
            self.tint,
            u,
            v,
        )


@always_inline
def _image_lanes[
    o: Origin
](
    px: Pointer[UInt8, o],
    width: Int,
    height: Int,
    cover: Bool,
    tint: Color,
    u: SIMD[DType.float64, 4],
    v: SIMD[DType.float64, 4],
) -> SIMD[DType.uint16, 16]:
    """`_ImageFill._lanes` for the `width` x `height` RGBA pixels at `px`,
    which `_raster._shade_span` reads once for a run."""
    var bytes = _bilinear(px, width, height, cover, u, v)
    if tint == Color.WHITE:
        return bytes
    var t = SIMD[DType.uint8, 4](tint.red, tint.green, tint.blue, tint.alpha)
    var tints = t.join(t).join(t.join(t)).cast[DType.uint32]()
    return ((bytes.cast[DType.uint32]() * tints + 127) // 255).cast[
        DType.uint16
    ]()


@always_inline
def _axis(
    f: SIMD[DType.float64, 4], size: Int, cover: Bool
) -> Tuple[SIMD[DType.int64, 4], SIMD[DType.int64, 4]]:
    """The indices of the texels either side of four coordinates, `f` their
    floors, along an axis of `size` texels: clamped to the edge for a
    covering fill, wrapped round for a tiled one."""
    var zero = SIMD[DType.int64, 4](0)
    var last = SIMD[DType.int64, 4](size - 1)
    var n = Float64(size)
    if cover:
        # Clamped before the cast, so a coordinate far off the image can't
        # overflow it.
        var lo = min(max(f, -1.0), n).cast[DType.int64]()
        return (min(max(lo, zero), last), min(max(lo + 1, zero), last))
    # Wrapped in floating point rather than by `%`, an integer division,
    # and clamped in case rounding lands the result one past the end.
    var lo = min(max((f - n * floor(f / n)).cast[DType.int64](), zero), last)
    var hi = lo + 1
    return (lo, hi.eq(SIMD[DType.int64, 4](size)).select(zero, hi))


@always_inline
def _texels[
    o: Origin
](px: Pointer[UInt8, o], at: SIMD[DType.int64, 4]) -> SIMD[DType.float32, 16]:
    """The four texels at byte offsets `at` of the RGBA pixels at `px`,
    premultiplied, each channel from 0 to 255."""
    var bytes = (
        px.unsafe_load[width=4](offset=Int(at[0]))
        .join(px.unsafe_load[width=4](offset=Int(at[1])))
        .join(
            px.unsafe_load[width=4](offset=Int(at[2])).join(
                px.unsafe_load[width=4](offset=Int(at[3]))
            )
        )
    )
    var c = bytes.cast[DType.float32]()
    return ALPHA_LANES.select(c, c * (_alpha_of(c) * (1.0 / 255.0)))


@always_inline
def _bilinear[
    o: Origin
](
    px: Pointer[UInt8, o],
    width: Int,
    height: Int,
    cover: Bool,
    u: SIMD[DType.float64, 4],
    v: SIMD[DType.float64, 4],
) -> SIMD[DType.uint16, 16]:
    """Four pixels' colours at texel coordinates `(u[k], v[k])` of the
    `width` x `height` RGBA pixels at `px`, as straight-alpha bytes in
    lanes: the four texel centres nearest each mixed by distance,
    premultiplied, their indices clamped or wrapped by `_axis`.

    The coordinates are `Float64`, since they grow with the distance from
    the shape's origin; the mix is `Float32`, which holds a byte's 256
    levels with room to spare, and fits twice the lanes in a register."""
    var x = u - 0.5
    var y = v - 0.5
    var fx = floor(x)
    var fy = floor(y)
    var tx = _spread((x - fx).cast[DType.float32]())
    var ty = _spread((y - fy).cast[DType.float32]())
    var cols = _axis(fx, width, cover)
    var rows = _axis(fy, height, cover)
    var w = SIMD[DType.int64, 4](width)
    var top_row = rows[0] * w
    var bottom_row = rows[1] * w
    var p00 = _texels(px, (top_row + cols[0]) * 4)
    var p01 = _texels(px, (top_row + cols[1]) * 4)
    var p10 = _texels(px, (bottom_row + cols[0]) * 4)
    var p11 = _texels(px, (bottom_row + cols[1]) * 4)
    var top = p00 + (p01 - p00) * tx
    var bottom = p10 + (p11 - p10) * tx
    var p = top + (bottom - top) * ty
    # Back to straight alpha, rounded to bytes; a pixel with no alpha left
    # is transparent black.
    var a = _alpha_of(p)
    var straight = ALPHA_LANES.select(
        p, p * (255.0 / max(a, SIMD[DType.float32, 16](1e-6)))
    )
    var bytes = (
        min(max(straight, SIMD[DType.float32, 16](0.0)), 255.0) + 0.5
    ).cast[DType.uint16]()
    return a.gt(0.0).select(bytes, SIMD[DType.uint16, 16](0))
