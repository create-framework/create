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
them. Under `ImageScaling.SHARP`, an axis that enlarges the image reads the
texel under the pixel's centre instead: the coordinate is moved to that texel's
centre (`_snapped`), where the mix is that texel alone. The colour is then multiplied by `tint`. Four pixels are sampled at
once (`_ImageFill._lanes`), and one pixel is lane 0 of four. There are no mipmaps, so an
image drawn much smaller than its size shimmers. `_ImageFill._sample` is the
reference; the GPU fragment shader's `image_fill` does the same sums.

**Texel coordinates** run in pixels, columns from the image's left edge and
rows from its top edge, so texel `(i, j)`'s centre is at `(i + 0.5, j + 0.5)`.
They are affine in device pixels, which is what lets the GPU carry them per
vertex.
"""

from std.math import max

from create.color.color import Color
from create.image._resample import _bilinear, _snapped
from create.image.image import Image
from create.image.image_scaling import ImageScaling
from create.math.point import Point
from create.math.transform import Transform
from create.math.vector import Vector
from create.color._lanes import _pixel
from ._image_mapping import _enlarges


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
    var scaling: ImageScaling
    """How the image looks along an axis that enlarges it."""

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

    def _snaps(self, mapping: _TexelMapping) -> Tuple[Bool, Bool]:
        """Whether, placed by `mapping`, the fill reads whole texels across
        and down: sharp, along an axis that enlarges the image."""
        if self.scaling != ImageScaling.SHARP:
            return (False, False)
        return (
            _enlarges(mapping.u[0], mapping.u[1]),
            _enlarges(mapping.v[0], mapping.v[1]),
        )

    def _sample(
        self,
        u: Float64,
        v: Float64,
        snaps: Tuple[Bool, Bool] = (False, False),
    ) -> Color:
        """The colour at texel coordinates `(u, v)`: lane 0 of `_lanes`, so
        one pixel gets the same colour as `_raster._shade_span` gives it
        among four. `snaps` is `_snaps`'s."""
        return _pixel(
            self._lanes(
                SIMD[DType.float64, 4](u), SIMD[DType.float64, 4](v), snaps
            ),
            0,
        )

    @always_inline
    def _lanes(
        self,
        u: SIMD[DType.float64, 4],
        v: SIMD[DType.float64, 4],
        snaps: Tuple[Bool, Bool],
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
            _snapped(u) if snaps[0] else u,
            _snapped(v) if snaps[1] else v,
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
