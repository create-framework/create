"""Where an image command lands on the device, for both backends.

An image under a transform that keeps it upright (no rotation, shear, or
mirroring, the plain mapping and any scale of it) is an axis-aligned device
rect, blitted directly (`blit_image`). Any other transform turns the rect into
a parallelogram, which the CPU replay fills pixel by pixel through the inverse
mapping (`blit_image_mapped`) and the GPU backend draws as one quad through its
four mapped corners. Both decisions are made here, so the two backends agree
on which path an image takes and where it lands.
"""

from std.math import ceil, floor, max, min

from create.math.transform import Transform
from create.math.point import Point


def upright(m: Transform) -> Bool:
    """True when `m` maps an image onto an upright, unmirrored device rect:
    an axis-aligned scale (y flipped, as device rows run down) plus a
    translation. The scale may differ between the axes."""
    return m._xy == 0.0 and m._yx == 0.0 and m._xx > 0.0 and m._yy < 0.0


@fieldwise_init
struct UprightRect(Copyable, ImplicitlyCopyable, Movable):
    """An upright image's device rect, in whole pixels."""

    var x: Int
    var y: Int
    var width: Int
    var height: Int


comptime _EDGE_NUDGE = 1e-6
"""Added to an image's edge before it is rounded, in pixels. The edge two
tiles share is worked out from each one's own centre and size, so the two
sums may differ by a rounding error: without the nudge, an edge halfway
between two pixels could round down for one tile and up for the other."""


def _edge(position: Float64) -> Int:
    """The whole pixel nearest to an image's edge at `position`."""
    return Int(floor(position + 0.5 + _EDGE_NUDGE))


def upright_rect(
    m: Transform, cx: Float64, cy: Float64, w: Float64, h: Float64
) -> UprightRect:
    """The device rect of the image centred at `(cx, cy)`, `w` by `h` local
    units, under an `upright` `m`: at least a pixel each way.

    Each edge is rounded to a pixel on its own, rather than the centre and
    the size, so images laid edge to edge share the pixel their edges round
    to, with no gap or overlap between them. An image whose size isn't a
    whole number of pixels may then be a pixel wider in one place than in
    another."""
    var p = m._apply_xy(cx, cy)
    var half_w = w * m._xx / 2.0
    var half_h = h * -m._yy / 2.0
    var x0 = _edge(p[0] - half_w)
    var y0 = _edge(p[1] - half_h)
    return UprightRect(
        x0,
        y0,
        max(_edge(p[0] + half_w) - x0, 1),
        max(_edge(p[1] + half_h) - y0, 1),
    )


def image_corners(
    m: Transform, cx: Float64, cy: Float64, w: Float64, h: Float64
) -> List[Point]:
    """The device corners of the image centred at `(cx, cy)`, `w` by `h`
    local units: top-left, top-right, bottom-right, bottom-left of the image
    as it is stored, so row 0 is the edge at local `cy + h / 2`."""
    var x0 = cx - w / 2.0
    var x1 = cx + w / 2.0
    var top = cy + h / 2.0
    var bottom = cy - h / 2.0
    var out = List[Point](capacity=4)
    for corner in [(x0, top), (x1, top), (x1, bottom), (x0, bottom)]:
        var p = m._apply_xy(corner[0], corner[1])
        out.append(Point(p[0], p[1]))
    return out^


@fieldwise_init
struct ImageMapping(Copyable, ImplicitlyCopyable, Movable):
    """An image placed by any transform: the device pixels it may cover and
    the texel each one samples.

    The texel coordinate of the pixel centre `(px, py)` is
    `(u + u_dx * px + u_dy * py, v + v_dx * px + v_dy * py)`, in source
    pixels; the pixel takes a texel only when that lies inside the image.
    """

    var x0: Int
    """Device bounds, half-open: columns `[x0, x1)`, rows `[y0, y1)`."""
    var y0: Int
    var x1: Int
    var y1: Int
    var u: Float64
    var u_dx: Float64
    var u_dy: Float64
    var v: Float64
    var v_dx: Float64
    var v_dy: Float64

    @staticmethod
    def empty() -> Self:
        """A mapping that covers no pixels."""
        return Self(0, 0, 0, 0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)

    def translated(self, dx: Int, dy: Int) -> Self:
        """The same mapping onto a device moved by `(dx, dy)` pixels."""
        var fx = Float64(dx)
        var fy = Float64(dy)
        return Self(
            self.x0 + dx,
            self.y0 + dy,
            self.x1 + dx,
            self.y1 + dy,
            self.u - self.u_dx * fx - self.u_dy * fy,
            self.u_dx,
            self.u_dy,
            self.v - self.v_dx * fx - self.v_dy * fy,
            self.v_dx,
            self.v_dy,
        )


def image_mapping(
    m: Transform,
    cx: Float64,
    cy: Float64,
    w: Float64,
    h: Float64,
    source_width: Int,
    source_height: Int,
) -> ImageMapping:
    """The `source_width` x `source_height` image centred at `(cx, cy)`,
    `w` by `h` local units, mapped onto the device by `m`. A zero extent or
    a singular `m` covers nothing."""
    if w <= 0.0 or h <= 0.0 or not m.is_invertible():
        return ImageMapping.empty()
    var corners = image_corners(m, cx, cy, w, h)
    var lo = corners[0]
    var hi = corners[0]
    for p in corners:
        lo = Point(min(lo.x, p.x), min(lo.y, p.y))
        hi = Point(max(hi.x, p.x), max(hi.y, p.y))
    # Device to local, then local to texels: `u` runs right from the left
    # edge, `v` down from the top one.
    var i = m.inverse()
    var su = Float64(source_width) / w
    var sv = Float64(source_height) / h
    return ImageMapping(
        Int(floor(lo.x)),
        Int(floor(lo.y)),
        Int(ceil(hi.x)),
        Int(ceil(hi.y)),
        (i._x0 - cx + w / 2.0) * su,
        i._xx * su,
        i._xy * su,
        (cy + h / 2.0 - i._y0) * sv,
        -i._yx * sv,
        -i._yy * sv,
    )


def mask_mapping(
    a: Transform, x: Int, y: Int, width: Int, height: Int
) -> ImageMapping:
    """A `width` x `height` mask placed at `(x, y)` in a space that `a` maps
    onto the device, texel `(tx, ty)` covering `[x + tx, x + tx + 1)` by
    `[y + ty, y + ty + 1)` there, as a laid-out glyph is. The bounds reach a
    pixel past the mapped corners, for a bilinear sample's spill. A singular
    `a` covers nothing."""
    if not a.is_invertible():
        return ImageMapping.empty()
    var x0 = Float64(x)
    var y0 = Float64(y)
    var x1 = Float64(x + width)
    var y1 = Float64(y + height)
    var p = a._apply_xy(x0, y0)
    var lo = Point(p[0], p[1])
    var hi = lo
    for corner in [(x1, y0), (x1, y1), (x0, y1)]:
        var q = a._apply_xy(corner[0], corner[1])
        lo = Point(min(lo.x, q[0]), min(lo.y, q[1]))
        hi = Point(max(hi.x, q[0]), max(hi.y, q[1]))
    var i = a.inverse()
    return ImageMapping(
        Int(floor(lo.x)) - 1,
        Int(floor(lo.y)) - 1,
        Int(ceil(hi.x)) + 1,
        Int(ceil(hi.y)) + 1,
        i._x0 - x0,
        i._xx,
        i._xy,
        i._y0 - y0,
        i._yx,
        i._yy,
    )
