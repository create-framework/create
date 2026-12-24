"""A shape as the command that records it, for the canvas and its clips.

`shape_command` has one overload per kind of shape: the command a render
call records for it, in `style`, mapped by `transform`. Ellipses, capsules,
`Shape`s, and rounded polygons and sectors are flattened here, as finely as
a circle of their radius is drawn at that transform and `scale`, so every
replay sees a plain polygon; `flatten_again` flattens one a still picture kept
afresh. `Canvas`'s geometry primitives record these,
and `RegionCapture` takes the one a `clip` region draws as, so a clip and a
fill of the same shape are the same command but for its style.
"""

from std.math import max
from std.memory import ArcPointer
from create.math import TAU

from create.geometry.bezier import Bezier
from ._geometry_target import _GeometryTarget
from create.geometry import (
    Capsule,
    Circle,
    Ellipse,
    FillRule,
    Line,
    Shape,
    Polygon,
    Rectangle,
    Sector,
    Triangle,
)
from create.geometry._fillet import (
    rounded_sector_vertices,
    rounded_vertices,
    sector_corner_radii,
)
from create.math.transform import Transform
from create.math.point import Point
from create.math.vector import Vector

from ._clip import clip_style
from ._command import (
    CurvedOutline,
    PolygonPayload,
    RenderCommand,
    bezier_chain_command,
    circle_command,
    framed_polygon_command,
    line_command,
    polygon_command,
    rect_command,
    rounded_sector_command,
    sector_command,
    triangle_command,
)
from .style import _ResolvedStyle
from .stroke_join import StrokeJoin
from ._curve import FLATTEN_TOLERANCE_PX, circle_segments
from ._transform import pixel_scale


def _turned_about(
    transform: Transform, center: Point, rotation: Float64
) -> Transform:
    """`transform` with a shape's own `rotation` about its `center` applied
    first. The shape keeps its place in local coordinates, which a pattern's
    tiles are counted in."""
    if rotation == 0.0:
        return transform
    return (
        transform
        @ Transform(translation=Vector(center))
        @ Transform(rotation=rotation)
        @ Transform(translation=-Vector(center))
    )


def shape_command(
    r: Rectangle, transform: Transform, style: _ResolvedStyle, scale: Float64
) -> RenderCommand:
    """A turned rectangle is the upright one turned about its centre, so its
    fill, rounding, and stroke turn with it, as under `canvas.transform`."""
    return rect_command(
        _turned_about(transform, r.position, r.rotation),
        style,
        r.position.x,
        r.position.y,
        r.width,
        r.height,
        r.corner_radius,
    )


def shape_command(
    c: Circle, transform: Transform, style: _ResolvedStyle, scale: Float64
) -> RenderCommand:
    return circle_command(
        transform, style, c.position.x, c.position.y, c.radius
    )


def shape_command(
    e: Ellipse,
    transform: Transform,
    style: _ResolvedStyle,
    scale: Float64,
    *,
    keep_outline: Bool = False,
) -> RenderCommand:
    """The polygon through the ellipse's outline, flattened as finely as a
    circle of its larger radius is drawn, in a multiple of four segments so
    its vertices span its bounds and a gradient spans them as a
    rectangle's. A flat one is the zero-size rectangle it is. A turned
    ellipse is the upright one turned about its centre, as a turned
    rectangle is, so its fill and stroke turn with it."""
    if e.rotation != 0.0:
        return shape_command(
            Ellipse(e.position, e.width, e.height),
            _turned_about(transform, e.position, e.rotation),
            style,
            scale,
            keep_outline=keep_outline,
        )
    if e._is_flat():
        return rect_command(
            transform, style, e.position.x, e.position.y, e.width, e.height, 0.0
        )
    var radius_px = max(e.width, e.height) / 2.0 * pixel_scale(transform, scale)
    var segments = (circle_segments(radius_px) + 3) // 4 * 4
    var command = polygon_command(transform, style, e._vertices(segments))
    if keep_outline:
        _keep_outline(command, CurvedOutline(e))
    return command^


def shape_command(
    c: Capsule,
    transform: Transform,
    style: _ResolvedStyle,
    scale: Float64,
    *,
    keep_outline: Bool = False,
) -> RenderCommand:
    """The polygon through the capsule's outline, each half circle in half
    the chords a circle of its radius is drawn with, its gradient spanning
    its bounds. With no radius it is the flat polygon through its spine's
    ends, or a circle with no radius where they meet: nothing inside, but
    a stroke on or outside its edge runs along the spine. Its ends stay
    round whatever the join, as they are at any radius."""
    if c.radius <= 0.0:
        if c.start == c.end:
            return circle_command(transform, style, c.start.x, c.start.y, 0.0)
        var round = style
        round.stroke_join = StrokeJoin.ROUND
        return polygon_command(transform, round, [c.start, c.end])
    var steps = max(
        (circle_segments(c.radius * pixel_scale(transform, scale)) + 1) // 2, 2
    )
    var b = c.bounds()
    var command = framed_polygon_command(
        transform,
        style,
        c._vertices(steps),
        b.position.x,
        b.position.y,
        b.width / 2.0,
        b.height / 2.0,
    )
    if keep_outline:
        _keep_outline(command, CurvedOutline(c))
    return command^


def shape_command(
    t: Triangle, transform: Transform, style: _ResolvedStyle, scale: Float64
) -> RenderCommand:
    return triangle_command(
        transform,
        style,
        t.a.x,
        t.a.y,
        t.b.x,
        t.b.y,
        t.c.x,
        t.c.y,
        t.corner_radius,
    )


def shape_command(
    s: Sector,
    transform: Transform,
    style: _ResolvedStyle,
    scale: Float64,
    *,
    keep_outline: Bool = False,
) -> RenderCommand:
    """Rounded, the polygon through the sector's outline, its curves
    flattened as finely as circles of their radii are drawn; sharp, a
    sector's own."""
    var radii = sector_corner_radii(s.radius, s.sweep_angle, s.corner_radius)
    if radii[0] <= 0.0 and radii[1] <= 0.0:
        return sector_command(
            transform,
            style,
            s.position.x,
            s.position.y,
            s.radius,
            s.start_angle,
            s.sweep_angle,
        )
    var sf = pixel_scale(transform, scale)
    var fillet = max(radii[0], radii[1])
    var command = rounded_sector_command(
        transform,
        style,
        rounded_sector_vertices(
            s.position,
            s.radius,
            s.start_angle,
            s.sweep_angle,
            s.corner_radius,
            TAU / Float64(circle_segments(fillet * sf)),
            TAU / Float64(circle_segments(s.radius * sf)),
        ),
        s.position.x,
        s.position.y,
        s.radius,
    )
    if keep_outline:
        _keep_outline(command, CurvedOutline(s))
    return command^


def shape_command(
    p: Polygon,
    transform: Transform,
    style: _ResolvedStyle,
    scale: Float64,
    *,
    keep_outline: Bool = False,
) -> RenderCommand:
    """The polygon through `p.vertices`, every corner rounded by
    `p.corner_radius` with its fillets flattened now, in local space."""
    if p.corner_radius <= 0.0:
        return polygon_command(transform, style, p.vertices.copy())
    var radius_px = p.corner_radius * pixel_scale(transform, scale)
    var step = TAU / Float64(circle_segments(radius_px))
    var command = polygon_command(
        transform, style, rounded_vertices(p.vertices, p.corner_radius, step)
    )
    if keep_outline:
        _keep_outline(command, CurvedOutline(p.copy()))
    return command^


def shape_command(
    p: Shape,
    transform: Transform,
    style: _ResolvedStyle,
    scale: Float64,
    *,
    keep_outline: Bool = False,
) -> RenderCommand:
    """The polygon through each of the shape's outlines, one loop apiece,
    every curve flattened now, in local space, as finely as a curve is
    drawn at that transform and `scale`; filled by the shape's rule, its
    gradient spanning its exact bounds."""
    var tolerance = FLATTEN_TOLERANCE_PX / pixel_scale(transform, scale)
    var vertices = List[Point]()
    var loop_ends = List[Int](capacity=len(p._outlines))
    for outline in p._outlines:
        vertices.append(outline.start)
        for segment in outline.segments:
            if segment.straight:
                vertices.append(segment.curve.end)
                continue
            var points = segment.curve.flatten(tolerance)
            for i in range(1, len(points)):
                vertices.append(points[i])
        loop_ends.append(len(vertices))
    var b = p.bounds()
    var c = framed_polygon_command(
        transform,
        style,
        vertices^,
        b.position.x,
        b.position.y,
        b.width / 2.0,
        b.height / 2.0,
    )
    c.payload[PolygonPayload].loop_ends = loop_ends^
    c.payload[PolygonPayload].even_odd = p.fill_rule() == FillRule.EVEN_ODD
    if keep_outline:
        _keep_outline(c, CurvedOutline(p.copy()))
    return c^


def shape_command(
    l: Line, transform: Transform, style: _ResolvedStyle, scale: Float64
) -> RenderCommand:
    return line_command(
        transform, style, l.start.x, l.start.y, l.end.x, l.end.y
    )


def _keep_outline(mut c: RenderCommand, var outline: CurvedOutline):
    """Keep in `c`, a polygon, the shape it was flattened from."""
    c.payload[PolygonPayload].outline = ArcPointer(outline^)


def flatten_again(mut c: RenderCommand, scale: Float64):
    """Flatten the outline `c` keeps, if it keeps one, as finely as its
    transform and `scale` now ask for. Its paint stays as it was recorded."""
    if not c.payload.isa[PolygonPayload]():
        return
    if not c.payload[PolygonPayload].outline:
        return
    var kept = c.payload[PolygonPayload].outline.value()
    ref outline = kept[]
    var style = clip_style()  # only the geometry is taken from the command
    var flat: RenderCommand
    if outline.isa[Ellipse]():
        flat = shape_command(outline[Ellipse], c.transform, style, scale)
    elif outline.isa[Capsule]():
        flat = shape_command(outline[Capsule], c.transform, style, scale)
    elif outline.isa[Sector]():
        flat = shape_command(outline[Sector], c.transform, style, scale)
    elif outline.isa[Polygon]():
        flat = shape_command(outline[Polygon], c.transform, style, scale)
    else:
        flat = shape_command(outline[Shape], c.transform, style, scale)
    c.payload = flat.payload.copy()


def curves_command(
    curves: List[Bezier],
    transform: Transform,
    style: _ResolvedStyle,
    *,
    open: Bool,
) -> RenderCommand:
    """`curves`, each starting where the last ends, as one stroke, `open` as
    `CurvesPayload` says. At least one curve."""
    var points = List[Point](capacity=3 * len(curves) + 1)
    points.append(curves[0].start)
    for c in curves:
        points.append(c.control1)
        points.append(c.control2)
        points.append(c.end)
    return bezier_chain_command(transform, style, points^, open=open)


struct RegionCapture(_GeometryTarget):
    """A geometry target that keeps the command a region draws as, in
    `clip_style()`, instead of recording it: how `canvas.clip` turns any
    `Region` into its clip's command. A shape draws as exactly one command;
    a curve never reaches it, since a curve is not a `Region`."""

    var transform: Transform
    var scale: Float64
    var keep_outline: Bool
    var command: Optional[RenderCommand]

    def __init__(
        out self, transform: Transform, scale: Float64, keep_outline: Bool
    ):
        self.transform = transform
        self.scale = scale
        self.keep_outline = keep_outline
        self.command = None

    def _rectangle(mut self, r: Rectangle):
        self.command = shape_command(
            r, self.transform, clip_style(), self.scale
        )

    def _circle(mut self, c: Circle):
        self.command = shape_command(
            c, self.transform, clip_style(), self.scale
        )

    def _ellipse(mut self, e: Ellipse):
        self.command = shape_command(
            e,
            self.transform,
            clip_style(),
            self.scale,
            keep_outline=self.keep_outline,
        )

    def _capsule(mut self, c: Capsule):
        self.command = shape_command(
            c,
            self.transform,
            clip_style(),
            self.scale,
            keep_outline=self.keep_outline,
        )

    def _triangle(mut self, t: Triangle):
        self.command = shape_command(
            t, self.transform, clip_style(), self.scale
        )

    def _sector(mut self, s: Sector):
        self.command = shape_command(
            s,
            self.transform,
            clip_style(),
            self.scale,
            keep_outline=self.keep_outline,
        )

    def _polygon(mut self, p: Polygon):
        self.command = shape_command(
            p,
            self.transform,
            clip_style(),
            self.scale,
            keep_outline=self.keep_outline,
        )

    def _shape(mut self, p: Shape):
        self.command = shape_command(
            p,
            self.transform,
            clip_style(),
            self.scale,
            keep_outline=self.keep_outline,
        )

    def _line(mut self, l: Line):
        pass

    def _curves(mut self, curves: List[Bezier], *, open: Bool):
        pass
