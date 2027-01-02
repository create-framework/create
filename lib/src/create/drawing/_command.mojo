from std.math import sqrt

from create.image.image_scaling import ImageScaling
from create.color.color import Color, _tinted
from create.drawing.gradient import Gradient
from ._image_fill import _ImageFill
from ._shader_paint import _ShaderFill, _ShaderPaint
from ._paint import Paint, TextStyle
from ._text import NO_WRAP
from .stroke_join import StrokeJoin, _MITER_LIMIT
from .pattern import Pattern
from .style import StyleFill, _ResolvedStyle
from create.geometry import Capsule, Ellipse, Polygon, Sector, Shape
from create.geometry.bezier import Bezier
from create.geometry._fillet import triangle_corner_radius
from create.geometry._rings import _Rings
from create.math.transform import Transform
from create.math.point import Point
from create.math.vector import Vector
from std.memory import ArcPointer
from std.utils import Variant

comptime _GEOM_SLOTS = 6
"""A triangle's three corners, interleaved `x1, y1, x2, y2, x3, y3`."""


@fieldwise_init
struct ClearPayload(Copyable, Movable):
    """Paint the whole framebuffer in `paint.fill_color`, or its gradient.

    A gradient spans the `w` x `h` area centred on the origin (the design
    area) that the command's transform maps to pixels; a colour clear has a
    zero area and the identity, since it covers the framebuffer, not the
    design."""

    var w: Float64
    var h: Float64


@fieldwise_init
struct FilterPayload(Copyable, Movable):
    """Shade everything drawn before it with the paint's fill shader,
    each pixel replaced by the colour the shader gives it: `canvas.filter`.

    The shader's `local` spans the `w` x `h` area centred on the origin (the
    design area) that the command's transform maps to pixels, and its source
    is the pixels drawn so far, as they were just before it."""

    var w: Float64
    var h: Float64


@fieldwise_init
struct RectPayload(Copyable, Movable):
    """A rectangle centred at `center`, `w` by `h`, its corners rounded by
    `corner_radius` (the requested radius, before the replay clamps it to
    what the shape can hold; 0 is sharp)."""

    var center: Point
    var w: Float64
    var h: Float64
    var corner_radius: Float64


@fieldwise_init
struct CirclePayload(Copyable, Movable):
    var center: Point
    var r: Float64


@fieldwise_init
struct LinePayload(Copyable, Movable):
    var start: Point
    var end: Point


@fieldwise_init
struct TrianglePayload(Copyable, Movable):
    """A triangle through `corners` (`x1, y1, x2, y2, x3, y3`), rounded by
    `corner_radius`: what the triangle can hold of the radius requested
    (`triangle_corner_radius`), plus what growing it has added. That bound is
    for the triangle as it was given, not as grown, whose rounded corners may
    reach past the middle of an edge, so nothing may clamp a grown triangle's
    radius to it again."""

    var corners: Array[Float64, _GEOM_SLOTS]
    var corner_radius: Float64


@fieldwise_init
struct ImagePayload(Copyable, Movable):
    """An image centred at `center`, rendered `w` by `h` local units.

    `image` is a backend id, interned at record time, not a pointer: the
    pixels are shared or uploaded when the image is first seen, so no borrow
    of caller-owned memory enters the buffer. `image_w` and `image_h` are the
    source's pixel dimensions, which the replay needs to resample."""

    var center: Point
    var w: Float64
    var h: Float64
    var image: Int
    var image_w: Int
    var image_h: Int
    var silhouette: Bool
    """Paint `paint.fill_color` wherever the image is opaque, scaled by its
    alpha, instead of the image. An image's shadow."""
    var tint: Color
    """The style's tint with its alpha scaled by opacity, which multiplies
    every texel. An image takes none of the style's colours, so neither can
    be resolved into one of them as for every other kind; a silhouette
    ignores it, since its colour already carries both. Set by
    `RenderCommand.__init__`."""
    var scaling: ImageScaling
    """How the image looks along an axis that enlarges it."""


@fieldwise_init
struct TextPayload(Copyable, Movable):
    """`text` anchored at `position`. Owned, since layout happens at replay,
    in the backend that holds the fonts."""

    var position: Point
    var text: String
    var style: ArcPointer[TextStyle]
    """Its face, size, weight, slant, alignment, and colour, the colour
    tinted by `RenderCommand.__init__`. Shared rather than inline: a
    `Font` is 80 bytes, and a `Variant` is as large as its largest arm, so
    inline it would make every command's payload text-sized. Copying a
    command shares it, so change it only through `recolor`."""
    var wrap: Float64
    """The width its lines wrap at, in local units, or `NO_WRAP`."""

    def wrap_pixels(self, pixel_scale: Float64) -> Float64:
        """`wrap` in the pixels the text is laid out in, at `pixel_scale`."""
        if self.wrap == NO_WRAP:
            return NO_WRAP
        return self.wrap * pixel_scale

    def recolor(mut self, color: Color):
        """Draw this text in `color`, without touching a command it was
        copied from."""
        var style = self.style[]
        style.text_color = color
        self.style = ArcPointer(style^)


@fieldwise_init
struct LetterboxPayload(Copyable, Movable):
    """The bars outside the *device* content rect `[x0, x1) x [y0, y1)`:
    the one payload already in pixels, because it is the frame's clip rather
    than something a program drew."""

    var x0: Float64
    var y0: Float64
    var x1: Float64
    var y1: Float64


@fieldwise_init
struct CurvesPayload(Copyable, Movable):
    """A stroke along a chain of n cubic Béziers, as 3n + 1 control
    `points`: `start, control1, control2` of each, then the last one's
    `end`; each starts where the one before it ends. Stroke only: a curve
    has no interior.

    A chain whose end meets its start is stroked as a ring, with no caps,
    unless it is `open`: a `Path`, which stays open until it is closed."""

    var points: List[Point]
    var open: Bool


@fieldwise_init
struct SectorPayload(Copyable, Movable):
    """A pie slice: its tip at `center`, radius `r`, and a signed sweep from
    `start_angle` in radians, counter-clockwise positive. `grow` offsets it
    by that many local units, outwards if positive: zero for a render call,
    a shadow's spread, or a stroke alignment otherwise."""

    var center: Point
    var r: Float64
    var start_angle: Float64
    var sweep_angle: Float64
    var grow: Float64


comptime CurvedOutline = Variant[Ellipse, Capsule, Sector, Polygon, Shape]
"""A shape recorded as the polygon through its flattened outline."""


struct PolygonPayload(Copyable, Movable):
    """A region of one or more closed loops through `vertices`, filled by
    the nonzero rule or, if `even_odd`, the even-odd one. The loops sit in
    `vertices` one after another, and `loop_ends` holds the index just past
    each one's last vertex; empty, it is one loop through them all. `grow`
    is as for a sector. `gradient_box`, when set, is the centre and
    half-extents a fill gradient spans instead of the vertices' bounds: a
    curved shape flattened to a polygon, whose chords fall short of it.
    `outline`, when set, is the curved shape `vertices` were flattened from,
    kept so that it can be flattened again for another scale: a large save,
    or a still picture in a resized window."""

    var vertices: List[Point]
    var grow: Float64
    var gradient_box: Optional[Tuple[Point, Vector]]
    var loop_ends: List[Int]
    var even_odd: Bool
    var outline: Optional[ArcPointer[CurvedOutline]]

    def __init__(
        out self,
        var vertices: List[Point],
        grow: Float64,
        gradient_box: Optional[Tuple[Point, Vector]],
        *,
        var loop_ends: List[Int] = List[Int](),
        even_odd: Bool = False,
    ):
        self.vertices = vertices^
        self.grow = grow
        self.gradient_box = gradient_box
        self.loop_ends = loop_ends^
        self.even_odd = even_odd
        self.outline = None

    def loops(self) -> List[List[Point]]:
        """Each loop's vertices, in order."""
        if len(self.loop_ends) == 0:
            return [self.vertices.copy()]
        var loops = List[List[Point]](capacity=len(self.loop_ends))
        var start = 0
        for end in self.loop_ends:
            var loop = List[Point](capacity=end - start)
            for i in range(start, end):
                loop.append(self.vertices[i])
            loops.append(loop^)
            start = end
        return loops^

    def region(self) -> _Rings:
        """The loops as a region filled by the payload's rule."""
        return _Rings(self.loops(), even_odd=self.even_odd)


comptime RenderPayload = Variant[
    ClearPayload,
    RectPayload,
    CirclePayload,
    LinePayload,
    TrianglePayload,
    ImagePayload,
    TextPayload,
    LetterboxPayload,
    CurvesPayload,
    SectorPayload,
    PolygonPayload,
    FilterPayload,
]
"""What a command draws. Check the kind with `.isa[T]()` and read or change
its fields through `[T]`, for example `c.payload[RectPayload].w`."""


struct RenderCommand(Copyable, Movable):
    """One recorded render, everything a backend needs to replay it.

    `Canvas` appends one of these per render call instead of rasterising, and a
    backend consumes the whole buffer at the end of the frame. That seam is
    what lets a GPU backend exist at all: a `Surface` is a pixel pointer, which
    a GPU does not have, whereas this is just data.

    **Geometry is local, never device.** `payload` is the shape as the
    program asked for it, paired with the `transform` that maps it: *not* a
    pre-mapped device rect. A rotated rectangle is not an axis-aligned device
    rectangle, so pre-mapping would be lossy; the CPU replay needs the matrix
    anyway to inverse-map per pixel, and the GPU backend wants exactly this
    shape because the transform becomes a vertex-shader uniform. The one
    exception is `LetterboxPayload`.

    Everything else the replay needs is derivable from `transform`: whether it
    is an axis-aligned uniform scale, the world-units-per-pixel factor, and the
    device scan bounds of a local box.

    Build one with the free functions below rather than by hand.
    """

    var payload: RenderPayload
    var transform: Transform
    var paint: Paint
    """The style's fill, stroke, shadow, and blend mode, resolved at record
    time with its tint and opacity folded in. A later `canvas.fill(...)` cannot
    reach back and change what an already-recorded command paints."""
    var clip: Int
    """The id of the innermost `canvas.clip` this was rendered under (an
    index into `CommandBuffer.clips`, one past), or 0 for none. Stamped by
    `CommandBuffer.record`, so no builder below has to know about clips."""
    var stroke_grow: Float64
    """How far `aligned_stroke` grew the shape to move its stroke out, in
    local units; 0 for a command as recorded. `_fill_box` takes it back off
    a rectangle and a circle, so a fill gradient stays where the shape is."""

    def __init__(
        out self,
        var payload: RenderPayload,
        transform: Transform,
        style: _ResolvedStyle,
    ):
        self.payload = payload^
        self.transform = transform
        self.paint = style._paint()
        if style.tint != Color.WHITE or style.opacity != 1.0:
            var tint = style.tint
            var opacity = style.opacity
            self.paint.fill_color = _tinted(
                self.paint.fill_color, tint, opacity
            )
            if self.paint.fill_source:
                ref source = self.paint.fill_source.value()
                if source.isa[Gradient]():
                    source = source[Gradient]._tinted(tint, opacity)
                elif source.isa[_ImageFill]():
                    ref image = source[_ImageFill]
                    image.tint = _tinted(image.tint, tint, opacity)
                else:
                    ref shader = source[_ShaderFill]
                    shader.tint = _tinted(shader.tint, tint, opacity)
            self.paint.stroke_color = _tinted(
                self.paint.stroke_color, tint, opacity
            )
            self.paint.shadow_color = _tinted(
                self.paint.shadow_color, tint, opacity
            )
            if self.payload.isa[TextPayload]():
                ref text = self.payload[TextPayload]
                text.recolor(_tinted(text.style[].text_color, tint, opacity))
            elif self.payload.isa[ImagePayload]():
                self.payload[ImagePayload].tint = _tinted(
                    Color.WHITE, tint, opacity
                )
        self.clip = 0
        self.stroke_grow = 0.0

    def is_region(self) -> Bool:
        """Whether this draws a shape with an inside: a rectangle, circle,
        triangle, sector, or polygon."""
        return (
            self.payload.isa[RectPayload]()
            or self.payload.isa[CirclePayload]()
            or self.payload.isa[TrianglePayload]()
            or self.payload.isa[SectorPayload]()
            or self.payload.isa[PolygonPayload]()
        )

    def is_shape(self) -> Bool:
        """Whether this draws a shape or a curve: a region, a line, or a
        chain of Béziers, what the antialiased shape replay takes."""
        return (
            self.is_region()
            or self.payload.isa[LinePayload]()
            or self.payload.isa[CurvesPayload]()
        )


def _grow_triangle(mut g: Array[Float64, _GEOM_SLOTS], d: Float64):
    """Move each vertex out along its corner's bisector so every edge lands
    `d` further out. Shrinks for a negative `d`; a degenerate triangle is left
    alone."""
    var xs = Array[Float64, 3](fill=0.0)
    var ys = Array[Float64, 3](fill=0.0)
    var out = Array[Float64, 6](fill=0.0)
    for i in range(3):
        xs[i] = g[2 * i]
        ys[i] = g[2 * i + 1]
    for i in range(3):
        var px = xs[(i + 2) % 3]
        var py = ys[(i + 2) % 3]
        var nx = xs[(i + 1) % 3]
        var ny = ys[(i + 1) % 3]
        var l1 = sqrt((px - xs[i]) ** 2 + (py - ys[i]) ** 2)
        var l2 = sqrt((nx - xs[i]) ** 2 + (ny - ys[i]) ** 2)
        if l1 <= 0.0 or l2 <= 0.0:
            return
        var ux = (px - xs[i]) / l1
        var uy = (py - ys[i]) / l1
        var wx = (nx - xs[i]) / l2
        var wy = (ny - ys[i]) / l2
        # `u + w` points inward along the bisector; its length is
        # `2 cos(theta/2)` and the vertex has to move `d / sin(theta/2)`.
        var bx = ux + wx
        var by = uy + wy
        var bl = sqrt(bx * bx + by * by)
        var cross = ux * wy - uy * wx
        var sin_half = sqrt(max(0.0, (1.0 - (ux * wx + uy * wy)) / 2.0))
        if bl <= 1e-12 or sin_half <= 1e-6 or abs(cross) <= 1e-12:
            return
        var k = d / sin_half
        out[2 * i] = xs[i] - bx / bl * k
        out[2 * i + 1] = ys[i] - by / bl * k
    for i in range(6):
        g[i] = out[i]


def covers_pixels(c: RenderCommand) -> Bool:
    """Whether `c` can cover any pixels. A transform that can't be undone,
    such as `canvas.scale(0)`, squashes everything onto a line or a point,
    so a region, text, or an image under it covers nothing, and has no
    inverse to sample through: the replays skip it. An image with no pixels
    of its own covers nothing either. A line's or a curve's stroke is still
    as thick in device pixels as `stroke_thickness_px` makes it, and is
    lowered in device space, so it is drawn."""
    if c.payload.isa[ImagePayload]():
        ref image = c.payload[ImagePayload]
        if image.image_w == 0 or image.image_h == 0:
            return False
    return (
        c.payload.isa[LinePayload]()
        or c.payload.isa[CurvesPayload]()
        or c.transform._invertible()
    )


def grow_region(mut c: RenderCommand, d: Float64, grow_triangle: Bool = True):
    """Grow the region `c` by `d` local units all round (shrink it for a
    negative `d`), never below nothing, its corners turned by its stroke
    join as a stroke's edge is: what a stroke alignment and a shadow's
    spread both do. With `grow_triangle` false a triangle is left as it is.

    Moving out, a sharp corner stays sharp under `MITER`, and is rounded by
    `d` under `ROUND`; a rounded corner's radius grows by `d` whatever the
    join, since it has no sharp turn. A bevelled corner, or a triangle's
    mitre past the limit, is no shape a rectangle or triangle can hold, so
    those become the polygon through their corners, grown when tiled. A
    sector and a polygon are grown when tiled, through their `grow`.
    Moving in, a convex corner stays sharp and a rounded one shrinks.
    """
    var join = c.paint.stroke_join
    if c.payload.isa[RectPayload]():
        ref rect = c.payload[RectPayload]
        if rect.corner_radius <= 0.0 and d > 0.0:
            if join == StrokeJoin.BEVEL:
                var hw = rect.w / 2.0
                var hh = rect.h / 2.0
                var x = rect.center.x
                var y = rect.center.y
                var corners: List[Point] = [
                    Point(x - hw, y - hh),
                    Point(x + hw, y - hh),
                    Point(x + hw, y + hh),
                    Point(x - hw, y + hh),
                ]
                c.payload = PolygonPayload(corners^, d, None)
                return
            if join == StrokeJoin.ROUND:
                rect.corner_radius = d
        elif rect.corner_radius > 0.0:
            rect.corner_radius = max(rect.corner_radius + d, 0.0)
        rect.w = max(rect.w + 2.0 * d, 0.0)
        rect.h = max(rect.h + 2.0 * d, 0.0)
    elif c.payload.isa[CirclePayload]():
        ref circle = c.payload[CirclePayload]
        circle.r = max(circle.r + d, 0.0)
    elif c.payload.isa[TrianglePayload]() and grow_triangle:
        ref triangle = c.payload[TrianglePayload]
        if triangle.corner_radius <= 0.0 and d > 0.0:
            if join == StrokeJoin.BEVEL or (
                join == StrokeJoin.MITER and _past_miter_limit(triangle.corners)
            ):
                ref g = triangle.corners
                var corners: List[Point] = [
                    Point(g[0], g[1]),
                    Point(g[2], g[3]),
                    Point(g[4], g[5]),
                ]
                c.payload = PolygonPayload(corners^, d, None)
                return
            if join == StrokeJoin.ROUND:
                triangle.corner_radius = d
        elif triangle.corner_radius > 0.0:
            triangle.corner_radius = max(triangle.corner_radius + d, 0.0)
        _grow_triangle(triangle.corners, d)
    elif c.payload.isa[SectorPayload]():
        c.payload[SectorPayload].grow += d
    elif c.payload.isa[PolygonPayload]():
        c.payload[PolygonPayload].grow += d


def _past_miter_limit(g: Array[Float64, _GEOM_SLOTS]) -> Bool:
    """Whether any corner of the triangle `g` is so sharp that its mitre
    would reach past `_MITER_LIMIT`, so a mitred stroke bevels it."""
    for i in range(3):
        var p = Point(g[2 * i], g[2 * i + 1])
        var a = Point(g[(2 * i + 2) % 6], g[(2 * i + 3) % 6]) - p
        var b = Point(g[(2 * i + 4) % 6], g[(2 * i + 5) % 6]) - p
        var la = a.magnitude()
        var lb = b.magnitude()
        if la <= 0.0 or lb <= 0.0:
            return False
        # The sine of half the corner's angle, which the mitre divides by.
        var sin_half = sqrt(max(0.0, (1.0 - a.dot(b) / (la * lb)) / 2.0))
        if sin_half * _MITER_LIMIT < 1.0:
            return True
    return False


def _fill_box(c: RenderCommand) -> Tuple[Point, Vector]:
    """The local box a fill gradient spans: its centre and half-extents.

    The shape's own bounds, before the transform, so the gradient moves and
    turns with it. A sector spans its whole circle, like a circle, so a
    slice shows the part of the circle's gradient it covers; a triangle and
    a polygon span their vertices' bounds. Both replays read this, so they
    agree on where a gradient lies. A stroke moved out by `aligned_stroke`
    leaves it where it was.
    """
    if c.payload.isa[RectPayload]():
        ref rect = c.payload[RectPayload]
        return (
            rect.center,
            Vector(rect.w / 2.0 - c.stroke_grow, rect.h / 2.0 - c.stroke_grow),
        )
    if c.payload.isa[ClearPayload]():
        ref clear = c.payload[ClearPayload]
        return (Point(0.0, 0.0), Vector(clear.w / 2.0, clear.h / 2.0))
    if c.payload.isa[FilterPayload]():
        ref filter = c.payload[FilterPayload]
        return (Point(0.0, 0.0), Vector(filter.w / 2.0, filter.h / 2.0))
    if c.payload.isa[CirclePayload]():
        ref circle = c.payload[CirclePayload]
        var r = circle.r - c.stroke_grow
        return (circle.center, Vector(r, r))
    if c.payload.isa[SectorPayload]():
        ref sector = c.payload[SectorPayload]
        return (sector.center, Vector(sector.r, sector.r))
    var lo_x = Float64.max
    var lo_y = Float64.max
    var hi_x = -Float64.max
    var hi_y = -Float64.max
    if c.payload.isa[TrianglePayload]():
        var g = c.payload[TrianglePayload].corners.copy()
        if c.stroke_grow != 0.0:
            _grow_triangle(g, -c.stroke_grow)
        for i in range(3):
            lo_x = min(lo_x, g[2 * i])
            hi_x = max(hi_x, g[2 * i])
            lo_y = min(lo_y, g[2 * i + 1])
            hi_y = max(hi_y, g[2 * i + 1])
    elif c.payload.isa[PolygonPayload]():
        ref polygon = c.payload[PolygonPayload]
        if polygon.gradient_box:
            return polygon.gradient_box.value()
        for p in polygon.vertices:
            lo_x = min(lo_x, p.x)
            hi_x = max(hi_x, p.x)
            lo_y = min(lo_y, p.y)
            hi_y = max(hi_y, p.y)
    if lo_x > hi_x:
        return (Point(0.0, 0.0), Vector(0.0, 0.0))
    return (
        Point((lo_x + hi_x) / 2.0, (lo_y + hi_y) / 2.0),
        Vector((hi_x - lo_x) / 2.0, (hi_y - lo_y) / 2.0),
    )


def clear_command(color: Color) -> RenderCommand:
    """Paint the whole framebuffer. Carries no transform: it covers the
    framebuffer, not the design area, so no mapping applies."""
    var s = _ResolvedStyle()
    s.fill_color = color
    s.fill_enabled = True
    return RenderCommand(ClearPayload(0.0, 0.0), Transform(), s)


def clear_command(
    gradient: Gradient, screen: Transform, w: Float64, h: Float64
) -> RenderCommand:
    """Paint the whole framebuffer with `gradient`, spread over the `w` x `h`
    screen-space area centred on the origin (the design area), which
    `screen` maps to pixels. Beyond that area, as in the letterbox, its end
    colours carry on. The geometry is the rectangle's, which is the box
    `_fill_box` reads."""
    var s = _ResolvedStyle()
    s.set_fill_source(StyleFill(gradient))
    return RenderCommand(ClearPayload(w, h), screen, s)


def clear_command(
    pattern: Pattern, screen: Transform, w: Float64, h: Float64
) -> RenderCommand:
    """Paint the whole framebuffer with `pattern`, its tiles starting at the
    centre of the `w` x `h` design area, or its image covering that area,
    as `clear_command(gradient, ...)` spreads a gradient over it. The image
    is interned when the canvas records it."""
    var s = _ResolvedStyle()
    s.set_fill_source(StyleFill(pattern))
    return RenderCommand(ClearPayload(w, h), screen, s)


def clear_command(
    shader: _ShaderPaint, screen: Transform, w: Float64, h: Float64
) -> RenderCommand:
    """Paint the whole framebuffer with `shader`, its `local` spanning the
    `w` x `h` screen-space area centred on the origin (the design area) and
    its `position` in screen space, which `screen` maps to pixels."""
    var s = _ResolvedStyle()
    s.set_fill_source(StyleFill(shader))
    return RenderCommand(ClearPayload(w, h), screen, s)


def filter_command(
    shader: _ShaderPaint, screen: Transform, w: Float64, h: Float64
) -> RenderCommand:
    """Shade everything drawn so far with `shader`, its `local` spanning the
    `w` x `h` screen-space area centred on the origin (the design area) and
    its `position` in screen space, which `screen` maps to pixels."""
    var s = _ResolvedStyle()
    s.set_fill_source(StyleFill(shader))
    return RenderCommand(FilterPayload(w, h), screen, s)


def _fill_is_opaque(c: RenderCommand) -> Bool:
    """Whether `c`'s fill hides everything under it."""
    if c.paint.fill_source:
        ref source = c.paint.fill_source.value()
        # Whether an image is opaque throughout would cost a scan of its
        # pixels on every record, and a shader's colours are known only when
        # it shades, so either always blends.
        return source.isa[Gradient]() and source[Gradient]._opaque()
    return c.paint.fill_color.alpha == 255


def rect_command(
    transform: Transform,
    style: _ResolvedStyle,
    x: Float64,
    y: Float64,
    w: Float64,
    h: Float64,
    corner_radius: Float64 = 0.0,
) -> RenderCommand:
    """A rectangle centred at `(x, y)`, `w` by `h`, in local units, its
    corners rounded by `corner_radius`."""
    return RenderCommand(
        RectPayload(
            Point(x, y), max(w, 0.0), max(h, 0.0), max(corner_radius, 0.0)
        ),
        transform,
        style,
    )


def circle_command(
    transform: Transform,
    style: _ResolvedStyle,
    cx: Float64,
    cy: Float64,
    r: Float64,
) -> RenderCommand:
    return RenderCommand(
        CirclePayload(Point(cx, cy), max(r, 0.0)), transform, style
    )


def sector_command(
    transform: Transform,
    style: _ResolvedStyle,
    cx: Float64,
    cy: Float64,
    r: Float64,
    start: Float64,
    sweep: Float64,
) -> RenderCommand:
    return RenderCommand(
        SectorPayload(Point(cx, cy), max(r, 0.0), start, sweep, 0.0),
        transform,
        style,
    )


def line_command(
    transform: Transform,
    style: _ResolvedStyle,
    x0: Float64,
    y0: Float64,
    x1: Float64,
    y1: Float64,
) -> RenderCommand:
    return RenderCommand(
        LinePayload(Point(x0, y0), Point(x1, y1)), transform, style
    )


def triangle_command(
    transform: Transform,
    style: _ResolvedStyle,
    x1: Float64,
    y1: Float64,
    x2: Float64,
    y2: Float64,
    x3: Float64,
    y3: Float64,
    corner_radius: Float64 = 0.0,
) -> RenderCommand:
    var corners = Array[Float64, _GEOM_SLOTS](fill=0.0)
    corners[0] = x1
    corners[1] = y1
    corners[2] = x2
    corners[3] = y2
    corners[4] = x3
    corners[5] = y3
    var radius = triangle_corner_radius(corner_radius, x1, y1, x2, y2, x3, y3)
    return RenderCommand(TrianglePayload(corners^, radius), transform, style)


def bezier_command(
    transform: Transform, style: _ResolvedStyle, curve: Bezier
) -> RenderCommand:
    return bezier_chain_command(
        transform,
        style,
        [curve.start, curve.control1, curve.control2, curve.end],
    )


def bezier_chain_command(
    transform: Transform,
    style: _ResolvedStyle,
    var points: List[Point],
    *,
    open: Bool = False,
) -> RenderCommand:
    """A stroke along the joined Béziers whose control points are `points`,
    laid out as `RenderCommand.points` describes: 3n + 1 of them. `open`
    keeps its caps even where its end meets its start (`CurvesPayload`)."""
    return RenderCommand(CurvesPayload(points^, open), transform, style)


def polygon_command(
    transform: Transform, style: _ResolvedStyle, var vertices: List[Point]
) -> RenderCommand:
    """A polygon through `vertices`, in order, closed back to the first."""
    return RenderCommand(PolygonPayload(vertices^, 0.0, None), transform, style)


def rounded_sector_command(
    transform: Transform,
    style: _ResolvedStyle,
    var vertices: List[Point],
    cx: Float64,
    cy: Float64,
    r: Float64,
) -> RenderCommand:
    """A rounded sector, recorded as the polygon through its flattened
    outline `vertices`, its gradient still spanning its whole circle (at
    `(cx, cy)`, radius `r`) as a sector's does."""
    return framed_polygon_command(transform, style, vertices^, cx, cy, r, r)


def framed_polygon_command(
    transform: Transform,
    style: _ResolvedStyle,
    var vertices: List[Point],
    cx: Float64,
    cy: Float64,
    half_w: Float64,
    half_h: Float64,
) -> RenderCommand:
    """The polygon through a curved shape's flattened outline `vertices`,
    its gradient spanning the box at `(cx, cy)` with these half-extents
    rather than the vertices' bounds, which the chords fall short of."""
    var c = polygon_command(transform, style, vertices^)
    c.payload[PolygonPayload].gradient_box = (
        Point(cx, cy),
        Vector(half_w, half_h),
    )
    return c^


def image_command(
    transform: Transform,
    style: _ResolvedStyle,
    cx: Float64,
    cy: Float64,
    w: Float64,
    h: Float64,
    image: Int,
    image_w: Int,
    image_h: Int,
    scaling: Optional[ImageScaling] = None,
) -> RenderCommand:
    """An image centred at `(cx, cy)`, rendered `w` by `h` local units.

    `image` is a backend id, not a pointer: see the field docstring. `image_w`
    and `image_h` are the source pixel dimensions, which the replay needs to
    resample and the record site already knows. `scaling` takes the place of
    the style's `image_scaling`.
    """
    return RenderCommand(
        ImagePayload(
            Point(cx, cy),
            w,
            h,
            image,
            image_w,
            image_h,
            silhouette=False,
            tint=Color.WHITE,
            scaling=scaling.or_else(style.image_scaling),
        ),
        transform,
        style,
    )


def text_command(
    transform: Transform,
    style: _ResolvedStyle,
    x: Float64,
    y: Float64,
    var s: String,
    wrap: Float64 = NO_WRAP,
) -> RenderCommand:
    """Text anchored at `(x, y)` in local units, its lines wrapped at `wrap`
    local units.

    Deferred whole: the alignment, advances, line breaks, and baseline all come
    out of `style` and the backend's font at replay time, so nothing about the
    layout is decided here.
    """
    return RenderCommand(
        TextPayload(Point(x, y), s^, ArcPointer(style._text_style()), wrap),
        transform,
        style,
    )


def letterbox_command(
    color: Color, cx0: Float64, cy0: Float64, cx1: Float64, cy1: Float64
) -> RenderCommand:
    """The bars outside the device content rect `[cx0, cx1) x [cy0, cy1)`.

    Recorded last, so it doubles as the clip for anything a program drew past
    the edges of the design area.
    """
    var s = _ResolvedStyle()
    s.fill_color = color
    s.fill_enabled = True
    return RenderCommand(LetterboxPayload(cx0, cy0, cx1, cy1), Transform(), s)
