"""The device pixels a command can write, for skipping what no one would see:
a command off the surface or outside its clip, and, on the CPU, one that a
tile of rows doesn't reach.

A command's box is worked out from its geometry's local box, mapped onto the
device and widened by a margin, before the command is cut into anything. The
box is conservative: it holds every pixel either replay paints for the
command, and may hold more, which costs drawing something unseen, never a
missing pixel.
"""

from std.math import ceil, max, min

from create.image._blur import blur_reach
from create.math.point import Point
from create.math.transform import Transform

from ._clip import _Clip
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
    covers_pixels,
)
from ._pixel_box import PixelBox
from ._shadow import (
    BlurredSilhouette,
    blurs_analytically,
    local_stroke_thickness,
)
from ._transform import stroke_thickness_px
from .stroke_join import _MITER_LIMIT

comptime BOX_MARGIN = 2
"""Pixels added on every side of a command's mapped box: the one an
antialiased edge or a bilinear sample spills into, and the rounding of the
box's ends to whole pixels."""

comptime _FARTHEST = 1e15
"""Where a box's ends are held, in device pixels: far past any surface, and
near enough that an `Int` holds them with room to grow the box."""


def _held(end: Float64) -> Int:
    return Int(min(max(end, -_FARTHEST), _FARTHEST))


def _pixels(
    x0: Float64, y0: Float64, x1: Float64, y1: Float64
) -> Optional[PixelBox]:
    """The whole pixels from `(x0, y0)` to `(x1, y1)`, widened by
    `BOX_MARGIN`; `None` when an end is NaN, which bounds nothing."""
    if not (x0 <= x1 and y0 <= y1):
        return None
    return PixelBox(
        _held(x0) - 1 - BOX_MARGIN,
        _held(y0) - 1 - BOX_MARGIN,
        _held(x1) + 1 + BOX_MARGIN,
        _held(y1) + 1 + BOX_MARGIN,
    )


def _mapped_box(
    m: Transform, lx0: Float64, ly0: Float64, lx1: Float64, ly1: Float64
) -> Optional[PixelBox]:
    """The device pixels of the local box `[lx0, lx1] x [ly0, ly1]` mapped by
    `m`: from its four corners, which a rotation makes the extremes."""
    var p0 = m._apply_xy(lx0, ly0)
    var p1 = m._apply_xy(lx1, ly0)
    var p2 = m._apply_xy(lx1, ly1)
    var p3 = m._apply_xy(lx0, ly1)
    return _pixels(
        min(min(p0[0], p1[0]), min(p2[0], p3[0])),
        min(min(p0[1], p1[1]), min(p2[1], p3[1])),
        max(max(p0[0], p1[0]), max(p2[0], p3[0])),
        max(max(p0[1], p1[1]), max(p2[1], p3[1])),
    )


def _points_box(
    m: Transform, points: List[Point], grow: Float64
) -> Optional[PixelBox]:
    """The box round `points`, grown by `grow` local units, mapped by `m`."""
    var x0 = points[0].x
    var x1 = x0
    var y0 = points[0].y
    var y1 = y0
    for ref p in points:
        x0 = min(x0, p.x)
        x1 = max(x1, p.x)
        y0 = min(y0, p.y)
        y1 = max(y1, p.y)
    return _mapped_box(m, x0 - grow, y0 - grow, x1 + grow, y1 + grow)


def _stroke_box(
    m: Transform, points: List[Point], reach: Float64
) -> Optional[PixelBox]:
    """The box round `points` mapped by `m`, grown by `reach` device pixels:
    a stroke keeps its thickness in pixels, even under a transform that
    squashes its path flat."""
    var first = m._apply_xy(points[0].x, points[0].y)
    var x0 = first[0]
    var x1 = x0
    var y0 = first[1]
    var y1 = y0
    for ref p in points:
        var q = m._apply_xy(p.x, p.y)
        x0 = min(x0, q[0])
        x1 = max(x1, q[0])
        y0 = min(y0, q[1])
        y1 = max(y1, q[1])
    return _pixels(x0 - reach, y0 - reach, x1 + reach, y1 + reach)


def _stroke_reach(c: RenderCommand, m: Transform, scale: Float64) -> Float64:
    """How far from its middle `c`'s stroke can paint, in device pixels: a
    mitred corner reaches farthest, `_MITER_LIMIT` half widths."""
    return Float64(stroke_thickness_px(c.paint, m, scale)) / 2.0 * _MITER_LIMIT


def _past_outline(
    box: Optional[PixelBox], c: RenderCommand, m: Transform, scale: Float64
) -> Optional[PixelBox]:
    """`box`, the rectangle or circle `c`'s outline, grown to hold its dashes
    if its stroke is dashed. They are stroked along a middle inside the
    outline and cut to it only where the stroke is too thick for the shape
    (`_lower.mojo`), so a square cap, or a dash under an uneven scale, can
    reach past it."""
    if not box or not c.paint._stroke_dashed():
        return box
    var reach = Int(ceil(min(_stroke_reach(c, m, scale), _FARTHEST)))
    return box.value().grown(reach, reach)


def shape_box(
    c: RenderCommand, m: Transform, scale: Float64
) -> Optional[PixelBox]:
    """The device pixels `c`, a shape or an image under the device mapping
    `m`, can write, not cut to the surface; `None` for a kind this doesn't
    bound, which may write any pixel.

    `c` is the command as it is drawn, its stroke already aligned
    (`aligned_stroke`), so a region's stroke is an inset ring inside its
    geometry, though a dashed one can reach past a rectangle or a circle
    (`_past_outline`). A sector or a polygon is grown when it is tiled, by its
    `grow` turned by the stroke join, which reaches at most `_MITER_LIMIT`
    times as far at a corner. A line's or a curve's stroke is centred on it:
    its caps reach half the thickness past the ends, a little further across
    a square cap's corner, and a curve's mitred joins `_MITER_LIMIT` half
    widths."""
    if c.payload.isa[RectPayload]():
        ref rect = c.payload[RectPayload]
        var hw = rect.w / 2.0
        var hh = rect.h / 2.0
        var outline = _mapped_box(
            m,
            rect.center.x - hw,
            rect.center.y - hh,
            rect.center.x + hw,
            rect.center.y + hh,
        )
        return _past_outline(outline, c, m, scale)
    if c.payload.isa[CirclePayload]():
        ref circle = c.payload[CirclePayload]
        var outline = _mapped_box(
            m,
            circle.center.x - circle.r,
            circle.center.y - circle.r,
            circle.center.x + circle.r,
            circle.center.y + circle.r,
        )
        return _past_outline(outline, c, m, scale)
    if c.payload.isa[TrianglePayload]():
        ref k = c.payload[TrianglePayload].corners
        var points: List[Point] = [
            Point(k[0], k[1]),
            Point(k[2], k[3]),
            Point(k[4], k[5]),
        ]
        return _points_box(m, points, 0.0)
    if c.payload.isa[SectorPayload]():
        ref sector = c.payload[SectorPayload]
        var r = sector.r + max(sector.grow, 0.0) * _MITER_LIMIT
        return _mapped_box(
            m,
            sector.center.x - r,
            sector.center.y - r,
            sector.center.x + r,
            sector.center.y + r,
        )
    if c.payload.isa[PolygonPayload]():
        ref polygon = c.payload[PolygonPayload]
        if len(polygon.vertices) == 0:
            return PixelBox(0, 0, 0, 0)
        return _points_box(
            m, polygon.vertices, max(polygon.grow, 0.0) * _MITER_LIMIT
        )
    if c.payload.isa[LinePayload]() or c.payload.isa[CurvesPayload]():
        var reach = _stroke_reach(c, m, scale)
        if c.payload.isa[LinePayload]():
            ref line = c.payload[LinePayload]
            var points: List[Point] = [line.start, line.end]
            return _stroke_box(m, points, reach)
        ref points = c.payload[CurvesPayload].points
        if len(points) == 0:
            return PixelBox(0, 0, 0, 0)
        # A Bézier lies inside its control points' hull.
        return _stroke_box(m, points, reach)
    if c.payload.isa[ImagePayload]():
        ref image = c.payload[ImagePayload]
        var hw = image.w / 2.0
        var hh = image.h / 2.0
        return _mapped_box(
            m,
            image.center.x - hw,
            image.center.y - hh,
            image.center.x + hw,
            image.center.y + hh,
        )
    return None


def shadow_box(
    sh: RenderCommand, m: Transform, scale: Float64, blur: Int
) -> Optional[PixelBox]:
    """The device pixels the outer shadow `sh` (`shadow_command`) can write
    under the device mapping `m`, blurred by `blur` device pixels; `None` for
    text's, which only laying it out bounds."""
    if blur > 0 and blurs_analytically(sh):
        # Blurred in its own units, so under an uneven scale it reaches
        # farther along one axis than the other.
        var shape = BlurredSilhouette(sh, local_stroke_thickness(sh, m, scale))
        var reach = shape.reach()
        return _mapped_box(
            m,
            shape.x0 - reach,
            shape.y0 - reach,
            shape.x1 + reach,
            shape.y1 + reach,
        )
    var box = shape_box(sh, m, scale)
    if not box:
        return None
    var reach = blur_reach(Float64(blur) / 2.0)
    return box.value().grown(reach, reach)


def meets(box: Optional[PixelBox], visible: PixelBox) -> Bool:
    """Whether a command that writes only the pixels of `box` can write any of
    `visible`; one with no box may write any pixel."""
    if visible.is_empty():
        return False
    return not box or not box.value().clipped(visible).is_empty()


def clip_boxes(
    clips: List[_Clip], pre: Transform, scale: Float64, surface: PixelBox
) -> List[PixelBox]:
    """For each `canvas.clip` level of a frame, in id order, a box round the
    pixels of `surface` it keeps. Each region is mapped by its transform and
    then `pre`. An inverted level keeps what lies around its region, so its
    box is its parent's."""
    var boxes = List[PixelBox](capacity=len(clips))
    for ref clip in clips:
        var box = surface if clip.parent == 0 else boxes[clip.parent - 1]
        if not clip.invert:
            if not covers_pixels(clip.region):
                box = PixelBox(0, 0, 0, 0)
            else:
                var region = shape_box(
                    clip.region, pre @ clip.region.transform, scale
                )
                if region:
                    box = box.clipped(region.value())
        boxes.append(box)
    return boxes^
