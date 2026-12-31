"""Every shape kind but the analytic primitives, lowered to `Pieces`.

`shape_pieces` is the one place a line, a curve, a sector, a polygon, or a
triangle becomes what a replay draws: convex device pieces, fill and stroke,
holding only what the command's paint shows. Both replays call it on the
same command under the same matrix, so they draw the same pieces, and its
blurred shadow is the same pieces masked (`pieces_shadow_mask`).

Rectangles and circles are not lowered: each replay rasterises them from
their equations, the CPU row by row and the GPU in its own emitters, which
is where they are fast. Neither is a plain triangle's fill, one
`fill_triangle` pass, while it has no rounding and no stroke
(`is_plain_triangle`). A dashed stroke is lowered on every kind, a
rectangle's and a circle's too: its dashes are pieces (`_dash.mojo`), and
its fill the pieces the solid stroke would leave.
"""

from create.color.blend_mode import BlendMode
from create.geometry._fillet import rect_corner_radius, rounded_vertices
from create.math import TAU
from create.math.transform import Transform
from create.math.point import Point
from create.math.vector import Vector

from ._command import (
    CirclePayload,
    CurvesPayload,
    LinePayload,
    PolygonPayload,
    RectPayload,
    RenderCommand,
    SectorPayload,
    TrianglePayload,
)
from ._curve import (
    bezier_device_points,
    circle_segments,
    device_x_axis,
    stroke_pieces,
    stroke_segment,
)
from ._dash import _Corner, dashed_stroke, dashes_within, is_convex
from ._blur import PlacedMask, blur_source_box
from ._pieces import Pieces, pieces_shadow_mask
from ._pixel_box import PixelBox
from ._polygon import polygon_quads
from ._sector import sector_quads
from ._transform import pixel_scale, stroke_thickness_px
from ._triangle import triangle_pieces
from .stroke_cap import StrokeCap
from .stroke_join import StrokeJoin
from .stroke_dash import StrokeDash


def is_lowered(c: RenderCommand) -> Bool:
    """Whether `c` is drawn through `shape_pieces`: a line, a curve, a
    sector, a polygon, or a triangle, or any shape with a dashed stroke."""
    if c.paint._stroke_dashed() and c.is_shape():
        return True
    return (
        c.payload.isa[LinePayload]()
        or c.payload.isa[CurvesPayload]()
        or c.payload.isa[SectorPayload]()
        or c.payload.isa[PolygonPayload]()
        or c.payload.isa[TrianglePayload]()
    )


def strokes_over_itself(c: RenderCommand) -> Bool:
    """Whether `c`'s stroke pieces may overlap, and painting a pixel twice
    would show there, so a replay has to paint each pixel of `c` once.

    A curve's stroke overlaps itself where the curve crosses itself or
    comes closer to itself than the stroke is wide, and a dashed stroke
    where its path does; no other kind's pieces overlap. Painting twice
    shows unless the stroke is opaque and blends `NORMAL`.
    """
    if not c.paint._stroke_visible():
        return False
    if not (c.payload.isa[CurvesPayload]() or c.paint._stroke_dashed()):
        return False
    return (
        c.paint.stroke_color.alpha < 255
        or c.paint.blend_mode != BlendMode.NORMAL
    )


def is_plain_triangle(c: RenderCommand) -> Bool:
    """Whether `c` is a triangle with neither rounding nor a visible
    stroke: one convex fill, which each replay draws in a single pass
    rather than through `shape_pieces`."""
    if not c.payload.isa[TrianglePayload]():
        return False
    return (
        c.payload[TrianglePayload].corner_radius <= 0.0
        and not c.paint._stroke_visible()
    )


def shape_pieces(
    c: RenderCommand,
    m: Transform,
    scale: Float64,
    *,
    within: Optional[PixelBox] = None,
) -> Pieces:
    """`c` (`is_lowered`) mapped by the device matrix `m` and cut into
    convex pieces, keeping only the parts its paint shows. `scale` is the
    fallback pixel scale for a transform that flattens.

    With `within`, the dashes that can't reach a pixel of it are left out:
    a long path, or a large shape, can have thousands. Every other piece is
    kept, wherever it lies."""
    if c.paint._stroke_dashed():
        return _dashed_pieces(c, m, scale, within)
    var out: Pieces
    if c.payload.isa[LinePayload]():
        out = _line_pieces(c, m, scale)
    elif c.payload.isa[CurvesPayload]():
        out = Pieces()
        if c.paint._stroke_visible():
            out.add_stroke(
                stroke_pieces(
                    bezier_device_points(c, m),
                    Float64(stroke_thickness_px(c.paint, m, scale)),
                    c.paint.stroke_cap,
                    c.paint.stroke_join,
                    device_x_axis(m),
                    open=c.payload[CurvesPayload].open,
                )
            )
    elif c.payload.isa[SectorPayload]():
        out = sector_quads(c, m, scale)
    elif c.payload.isa[PolygonPayload]():
        out = polygon_quads(c, m, scale)
    elif c.payload.isa[TrianglePayload]():
        out = triangle_pieces(c, m, scale)
    else:
        out = Pieces()
    if not c.paint._fill_visible():
        out.clear_fill()
    if not c.paint._stroke_visible():
        out.clear_stroke()
    return out^


def _dashed_pieces(
    c: RenderCommand, m: Transform, scale: Float64, within: Optional[PixelBox]
) -> Pieces:
    """`c`'s pieces with its stroke dashed: the fill the solid stroke would
    leave, and the dashes along that stroke's middle that can reach
    `within`."""
    var out = Pieces()
    var tangled = False
    var parted = List[_Corner]()
    var dashes = dashed_stroke(c, m, scale, tangled, parted, within=within)
    if c.payload.isa[LinePayload]() or c.payload.isa[CurvesPayload]():
        out.add_stroke(dashes)
        return out^
    # A region's dashes are cut to the band its solid stroke covers, so
    # none leaves it where the shape is thinner than the stroke.
    if c.payload.isa[RectPayload]() or c.payload.isa[CirclePayload]():
        if c.paint._fill_visible():
            var fill = _eroded_outline(c, m, scale)
            if len(fill) > 0:
                out.fill_polygons.append(fill^)
        # Thicker than the stroke, the shape keeps its dashes in the band
        # on their own; thinner, the band is the whole convex shape.
        var outline = _thin_outline(c, m, scale)
        if len(outline) > 0:
            out.add_stroke(dashes_within(dashes, outline))
        else:
            out.add_stroke(dashes)
        return out^
    var solid = c.copy()
    solid.paint.stroke_dash = StrokeDash.SOLID
    var band = shape_pieces(solid, m, scale)
    dashes = dashes_within(
        dashes,
        band.stroke_quads,
        band.stroke_polygons,
        notched=tangled and not _is_convex_region(c),
        parted=parted,
    )
    band.clear_stroke()
    band.add_stroke(dashes)
    return band^


def _is_convex_region(c: RenderCommand) -> Bool:
    """Whether the triangle, sector, or polygon `c` is one convex loop,
    whose band has no notch for a dash to cross even where its middle line
    folds."""
    if c.payload.isa[TrianglePayload]():
        return True
    if c.payload.isa[SectorPayload]():
        return abs(c.payload[SectorPayload].sweep_angle) <= TAU / 2.0
    if c.payload.isa[PolygonPayload]():
        ref polygon = c.payload[PolygonPayload]
        return len(polygon.loop_ends) <= 1 and is_convex(polygon.vertices)
    return False


def _thin_outline(
    c: RenderCommand, m: Transform, scale: Float64
) -> List[Point]:
    """The rectangle or circle `c`'s outline mapped by `m`, flattened as
    finely as each replay draws it, if its stroke is thicker than the
    shape leaves room for, so it covers it whole; else empty."""
    var sf = pixel_scale(m, scale)
    var t = Float64(stroke_thickness_px(c.paint, m, scale)) / sf
    var local: List[Point]
    if c.payload.isa[RectPayload]():
        ref rect = c.payload[RectPayload]
        if 2.0 * t <= min(rect.w, rect.h):
            return List[Point]()
        var r = rect_corner_radius(rect.corner_radius, rect.w, rect.h)
        var hw = rect.w / 2.0
        var hh = rect.h / 2.0
        var x = rect.center.x
        var y = rect.center.y
        var corners: List[Point] = [
            Point(x - hw, y + hh),
            Point(x - hw, y - hh),
            Point(x + hw, y - hh),
            Point(x + hw, y + hh),
        ]
        local = rounded_vertices(
            corners, r, TAU / Float64(circle_segments(r * sf))
        )
    else:
        ref circle = c.payload[CirclePayload]
        if t <= circle.r:
            return List[Point]()
        var n = circle_segments(circle.r * sf)
        local = List[Point](capacity=n)
        for i in range(n):
            local.append(
                circle.center
                + Vector.from_angle(TAU * Float64(i) / Float64(n)) * circle.r
            )
    var out = List[Point](capacity=len(local))
    for p in local:
        var q = m._apply_xy(p.x, p.y)
        out.append(Point(q[0], q[1]))
    return out^


def _eroded_outline(
    c: RenderCommand, m: Transform, scale: Float64
) -> List[Point]:
    """The rectangle or circle `c` eroded by its stroke, mapped by `m`: the
    convex fill inside the stroke's inner edge, where each replay's own
    rasteriser stops the fill. Empty when the stroke leaves none."""
    var sf = pixel_scale(m, scale)
    var t = Float64(stroke_thickness_px(c.paint, m, scale)) / sf
    var local: List[Point]
    if c.payload.isa[RectPayload]():
        ref rect = c.payload[RectPayload]
        var hw = rect.w / 2.0 - t
        var hh = rect.h / 2.0 - t
        if hw <= 0.0 or hh <= 0.0:
            return List[Point]()
        var r = max(
            rect_corner_radius(rect.corner_radius, rect.w, rect.h) - t, 0.0
        )
        var x = rect.center.x
        var y = rect.center.y
        var corners: List[Point] = [
            Point(x - hw, y + hh),
            Point(x - hw, y - hh),
            Point(x + hw, y - hh),
            Point(x + hw, y + hh),
        ]
        local = rounded_vertices(
            corners, r, TAU / Float64(circle_segments(r * sf))
        )
    else:
        ref circle = c.payload[CirclePayload]
        var r = circle.r - t
        if r <= 0.0:
            return List[Point]()
        var n = circle_segments(r * sf)
        local = List[Point](capacity=n)
        for i in range(n):
            local.append(
                circle.center
                + Vector.from_angle(TAU * Float64(i) / Float64(n)) * r
            )
    var out = List[Point](capacity=len(local))
    for p in local:
        var q = m._apply_xy(p.x, p.y)
        out.append(Point(q[0], q[1]))
    return out^


def _line_pieces(c: RenderCommand, m: Transform, scale: Float64) -> Pieces:
    """A line's stroke: `stroke_segment`'s one quad, or `stroke_pieces`
    for a round cap or a line of no length. A line has no interior."""
    var out = Pieces()
    if not c.paint._stroke_visible():
        return out^
    ref line = c.payload[LinePayload]
    var p0 = m._apply_xy(line.start.x, line.start.y)
    var p1 = m._apply_xy(line.end.x, line.end.y)
    var a = Point(p0[0], p0[1])
    var b = Point(p1[0], p1[1])
    var width = Float64(stroke_thickness_px(c.paint, m, scale))
    var cap = c.paint.stroke_cap
    if cap == StrokeCap.ROUND or a == b:
        out.add_stroke(
            stroke_pieces(
                [a, b], width, cap, StrokeJoin.MITER, device_x_axis(m)
            )
        )
        return out^
    var quad = stroke_segment(a, b, width, cap)
    if quad:
        ref q = quad.value()
        for i in range(4):
            out.stroke_quads.append(q[i])
    return out^


def shape_shadow_mask(
    c: RenderCommand,
    m: Transform,
    scale: Float64,
    blur: Int,
    surface: PixelBox,
) -> PlacedMask:
    """The shadow command `c` (`is_lowered`, one colour) mapped by `m`,
    lowered, rasterised into an alpha mask and blurred by `blur` device
    pixels: only what it paints, so a stroke-only ring leaves its middle,
    and only what can reach `surface`."""
    var within = blur_source_box(surface, blur)
    return pieces_shadow_mask(
        shape_pieces(c, m, scale, within=within), blur, surface
    )
