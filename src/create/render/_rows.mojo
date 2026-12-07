"""The device rows a shape or an image can write, for binning a CPU frame's
commands by the windows of rows they reach.

A command's rows are worked out from its geometry's local box, mapped onto
the device and widened by a margin. The box is conservative: it holds every
pixel the rasterisers paint for the command, and may hold more, which costs
a window a command it then draws nothing of, never a missing pixel.
"""

from std.math import max, min

from create.math.point import Point
from create.math.transform import Transform

from ._command import (
    CirclePayload,
    CurvesPayload,
    ImagePayload,
    LinePayload,
    PolygonPayload,
    RectPayload,
    RenderCommand,
    SectorPayload,
    TrianglePayload,
)
from ._transform import stroke_thickness_px
from .stroke_join import _MITER_LIMIT

comptime ROW_MARGIN = 2
"""Rows added either side of a command's mapped box: the pixel an
antialiased edge or a bilinear sample spills into, and the rounding of
the box's ends to whole rows."""


def _box_rows(
    m: Transform, lx0: Float64, ly0: Float64, lx1: Float64, ly1: Float64
) -> Tuple[Int, Int]:
    """The device rows, half-open and widened by `ROW_MARGIN`, of the local
    box `[lx0, lx1] x [ly0, ly1]` mapped by `m`: from its four corners, which
    a rotation makes the extremes."""
    var y0 = m._apply_xy(lx0, ly0)[1]
    var y1 = m._apply_xy(lx1, ly0)[1]
    var y2 = m._apply_xy(lx1, ly1)[1]
    var y3 = m._apply_xy(lx0, ly1)[1]
    var lo = min(min(y0, y1), min(y2, y3))
    var hi = max(max(y0, y1), max(y2, y3))
    return (Int(lo) - 1 - ROW_MARGIN, Int(hi) + 1 + ROW_MARGIN)


def _points_rows(
    m: Transform, points: List[Point], grow: Float64
) -> Tuple[Int, Int]:
    """The rows of the box round `points`, grown by `grow` local units."""
    var x0 = points[0].x
    var x1 = x0
    var y0 = points[0].y
    var y1 = y0
    for ref p in points:
        x0 = min(x0, p.x)
        x1 = max(x1, p.x)
        y0 = min(y0, p.y)
        y1 = max(y1, p.y)
    return _box_rows(m, x0 - grow, y0 - grow, x1 + grow, y1 + grow)


def _stroke_rows(
    m: Transform, points: List[Point], reach: Float64
) -> Tuple[Int, Int]:
    """The rows of `points` mapped by `m`, grown by `reach` device pixels:
    a stroke keeps its thickness in pixels, even under a transform that
    squashes its path flat."""
    var lo = m._apply_xy(points[0].x, points[0].y)[1]
    var hi = lo
    for ref p in points:
        var y = m._apply_xy(p.x, p.y)[1]
        lo = min(lo, y)
        hi = max(hi, y)
    return (
        Int(lo - reach) - 1 - ROW_MARGIN,
        Int(hi + reach) + 1 + ROW_MARGIN,
    )


def shape_rows(
    c: RenderCommand, m: Transform, scale: Float64
) -> Optional[Tuple[Int, Int]]:
    """The device rows `c`, a shape or an image under the device mapping
    `m`, can write, half-open and not cut to the surface; `None` for a kind
    this doesn't bound, which may write any row.

    `c` is the command as it is drawn, its stroke already aligned
    (`aligned_stroke`), so a region's stroke is an inset ring inside its
    geometry. A sector or a polygon is grown when it is tiled, by its
    `grow` turned by the stroke join, which reaches at most `_MITER_LIMIT`
    times as far at a corner. A line's or a curve's stroke is centred on it:
    its caps reach half the thickness past the ends, a little further across
    a square cap's corner, and a curve's mitred joins `_MITER_LIMIT` half
    widths."""
    if c.payload.isa[RectPayload]():
        ref rect = c.payload[RectPayload]
        var hw = rect.w / 2.0
        var hh = rect.h / 2.0
        return _box_rows(
            m,
            rect.center.x - hw,
            rect.center.y - hh,
            rect.center.x + hw,
            rect.center.y + hh,
        )
    if c.payload.isa[CirclePayload]():
        ref circle = c.payload[CirclePayload]
        return _box_rows(
            m,
            circle.center.x - circle.r,
            circle.center.y - circle.r,
            circle.center.x + circle.r,
            circle.center.y + circle.r,
        )
    if c.payload.isa[TrianglePayload]():
        ref k = c.payload[TrianglePayload].corners
        var points: List[Point] = [
            Point(k[0], k[1]),
            Point(k[2], k[3]),
            Point(k[4], k[5]),
        ]
        return _points_rows(m, points, 0.0)
    if c.payload.isa[SectorPayload]():
        ref sector = c.payload[SectorPayload]
        var r = sector.r + max(sector.grow, 0.0) * _MITER_LIMIT
        return _box_rows(
            m,
            sector.center.x - r,
            sector.center.y - r,
            sector.center.x + r,
            sector.center.y + r,
        )
    if c.payload.isa[PolygonPayload]():
        ref polygon = c.payload[PolygonPayload]
        if len(polygon.vertices) == 0:
            return (0, 0)
        return _points_rows(
            m, polygon.vertices, max(polygon.grow, 0.0) * _MITER_LIMIT
        )
    if c.payload.isa[LinePayload]() or c.payload.isa[CurvesPayload]():
        var reach = (
            Float64(stroke_thickness_px(c.paint, m, scale)) / 2.0 * _MITER_LIMIT
        )
        if c.payload.isa[LinePayload]():
            ref line = c.payload[LinePayload]
            var points: List[Point] = [line.start, line.end]
            return _stroke_rows(m, points, reach)
        ref points = c.payload[CurvesPayload].points
        if len(points) == 0:
            return (0, 0)
        # A Bézier lies inside its control points' hull.
        return _stroke_rows(m, points, reach)
    if c.payload.isa[ImagePayload]():
        ref image = c.payload[ImagePayload]
        var hw = image.w / 2.0
        var hh = image.h / 2.0
        return _box_rows(
            m,
            image.center.x - hw,
            image.center.y - hh,
            image.center.x + hw,
            image.center.y + hh,
        )
    return None
