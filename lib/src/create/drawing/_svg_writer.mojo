"""A frame's recorded commands as an SVG document: what `canvas.save_svg`
writes.

`frame_svg` turns each `RenderCommand` into the element that draws the same,
from the command's exact geometry rather than from the pieces a replay cuts it
into, so a curve stays a curve at any size. A gradient is written in the units
of the shape it fills, and each level of `canvas.clip` as a group clipped to its
region. Text is written as its letters' outlines, so the file needs no font, and
an image as its own pixels, embedded once however often it is drawn. Coordinates are design units, with
the origin at the top left of the saved region and y down, as an SVG's are.

**What SVG can't draw is embedded as an image**, so nothing a frame shows is
left out of its file:

- A command that needs only itself (`_draws_as_vectors` is false) is replayed
  on the CPU onto transparent pixels, `_EMBEDDED_PIXEL_SCALE` to the unit, and
  placed where it falls in the order. Commands in a row share one image.
- A command that reads what is under it (`_reads_below`), such as
  `canvas.filter`, flattens everything up to and including itself into one
  image. Elements start again after it.

**A shadow is a group under what casts it**: its silhouette, opaque, blurred and
faded as one, so that where its fill and stroke overlap shows once.

**Strokes.** Create draws a region's stroke as a ring inside its edge, with the
shape grown first to move the ring out. SVG strokes both sides of a path. So a
rectangle or a circle is written with its size changed by half the thickness,
and any other shape with a stroke twice as thick, clipped to its inside or
masked to its outside. In Create a fill ends where the stroke begins, but in
SVG the stroke covers it: that shows only under a translucent stroke or between
dashes, and there the fill is cut back too. A stroke is at least a unit thick,
since a frame at the design size draws none thinner than a pixel.
"""

from std.math import abs, ceil, floor, isnan, max, min, sqrt
from std.memory import ArcPointer

from create._bytes import encode_base64
from create.color.blend_mode import BlendMode
from create.color.color import Color, _multiplied
from create.data import XML
from create.geometry import (
    Arc,
    Capsule,
    Circle,
    Ellipse,
    Polygon,
    Rectangle,
    Sector,
    Shape,
    Triangle,
)
from create.geometry._fillet import rect_corner_radius
from create.geometry._outline import _line, _Outline, _Segment
from create.geometry._rings import _pieces
from create.geometry.bezier import Bezier
from create.image._png import encode_png
from create.math import TAU, Point, Transform, Vector

from ._backend import Backend, _seed
from ._clip import _Clip
from ._command import (
    CirclePayload,
    ClearPayload,
    CurvesPayload,
    FilterPayload,
    ImagePayload,
    LetterboxPayload,
    LinePayload,
    PolygonPayload,
    RectPayload,
    RenderCommand,
    SectorPayload,
    TextPayload,
    TrianglePayload,
    _fill_box,
    _fill_is_opaque,
    covers_pixels,
)
from ._dash import _fitted, _uncut
from ._image_fill import _ImageFill
from ._shadow import (
    blurs_analytically,
    casts_inset_shadow,
    casts_outer_shadow,
    shadow_transform,
)
from ._resources import Resources
from ._stroke import aligned_stroke
from ._surface import MemorySurface, _force_opaque
from ._text import PlacedOutline, TextRenderer
from ._transform import pixel_scale, text_pixel_scale, uniform
from .gradient import _DEGENERATE, _LINEAR, Gradient
from .stroke_align import StrokeAlign
from .stroke_cap import StrokeCap
from .stroke_dash import StrokeDash
from .stroke_join import StrokeJoin, _MITER_LIMIT

comptime _EMBEDDED_PIXEL_SCALE = 2.0
"""The pixels to a unit of what is embedded as an image: enough to look sharp
on a dense screen without a large file."""

comptime _DECIMALS = 3
"""The decimals a coordinate is written with, in design units: a thousandth of
a pixel at the design size, and the same text on every machine."""

comptime _FIT_SLACK = 0.001
"""How far short of a straight path's end a fitted pattern stops, so that
rounding can't push its last dash past the end, where it wouldn't be drawn."""

comptime _CURVED_FIT_SLACK = 0.1
"""The same for a path with curves, whose length a program that draws the file
finds from straight pieces, a little shorter than the curve."""


comptime _BLEND_STEPS = 8
"""The straight steps a blend between two stops of different colours and
alphas is written in."""


def frame_svg(
    mut backend: Backend, region: Rectangle, transparent: Bool
) raises -> XML:
    """The frame recorded so far, inside `region` (screen space, upright), as
    an SVG document of the region's size. `transparent` leaves out its clears,
    and the last frame's pixels, which a frame drawn with the autoclear off
    otherwise starts from."""
    var writer = _SvgWriter(region, transparent)
    writer.write(backend)
    return writer.root


# Numbers and attributes


def _number(value: Float64, decimals: Int = _DECIMALS) -> String:
    """`value` rounded to `decimals` places, without trailing zeros."""
    var unit = 1
    for _ in range(decimals):
        unit *= 10
    # Past this a whole number no longer fits an `Int`; nothing drawn is so
    # far away that the difference shows.
    var scaled = min(abs(value) * Float64(unit) + 0.5, 1e18)
    var digits = Int(scaled)
    var text = String(digits // unit)
    var fraction = digits % unit
    if fraction != 0:
        var places = String(fraction)
        while fraction % 10 == 0:
            fraction //= 10
        var written = String(fraction)
        text += "."
        text += "0" * (decimals - places.byte_length())
        text += written
    if value < 0.0 and digits != 0:
        return "-" + text
    return text^


def _is_finite(values: List[Float64]) -> Bool:
    for value in values:
        if not (abs(value) <= Float64.MAX_FINITE):
            return False
    return True


def _hex(color: Color) -> String:
    """`color` as `#rrggbb`, without its alpha."""
    var digits = "0123456789abcdef"
    var text = String("#")
    for channel in [color.red, color.green, color.blue]:
        text += digits[byte=Int(channel) >> 4]
        text += digits[byte=Int(channel) & 15]
    return text^


def _set_color(element: XML, attribute: String, color: Color):
    """Paint `element`'s `attribute`, its `fill` or `stroke`, in `color`."""
    element.set(attribute, _hex(color))
    if color.alpha < 255:
        element.set(
            attribute + "-opacity", _number(Float64(Int(color.alpha)) / 255.0)
        )


def _add_style(element: XML, style: String) raises:
    """Add the CSS declaration `style` to `element`'s own."""
    if element.has_attribute("style"):
        element.set("style", String(element.string("style"), ";", style))
    else:
        element.set("style", style)


def _set_matrix(element: XML, attribute: String, m: Transform):
    """Write `m` as `matrix(…)`. The turn and scale have more decimals than a
    coordinate, since every coordinate is multiplied by them."""
    element.set(
        attribute,
        String(
            "matrix(",
            _number(m._xx, 8),
            " ",
            _number(m._yx, 8),
            " ",
            _number(m._xy, 8),
            " ",
            _number(m._yy, 8),
            " ",
            _number(m._x0),
            " ",
            _number(m._y0),
            ")",
        ),
    )


def _add_stop(gradient: XML, position: Float64, color: Color, alpha: UInt8):
    var stop = gradient.append("stop")
    stop.set("offset", _number(position, 5))
    stop.set("stop-color", _hex(color))
    if alpha < 255:
        stop.set("stop-opacity", _number(Float64(Int(alpha)) / 255.0))


def _add_stops(element: XML, gradient: Gradient):
    """Give `element` `gradient`'s stops. SVG blends a colour and its alpha
    apart, where Create blends them together, so stops go in between where
    that shows."""
    ref stops = gradient._stops[]
    for i in range(len(stops)):
        var (position, color) = stops[i]
        if i > 0:
            var (last_position, last) = stops[i - 1]
            if (
                last.alpha != color.alpha
                and _hex(last) != _hex(color)
                and position > last_position
            ):
                if last.alpha == 0:
                    # A fade in or out keeps the other stop's colour.
                    _add_stop(element, last_position, color, 0)
                elif color.alpha == 0:
                    _add_stop(element, position, last, 0)
                else:
                    for k in range(1, _BLEND_STEPS):
                        var at = last_position + (
                            position - last_position
                        ) * Float64(k) / Float64(_BLEND_STEPS)
                        var between = gradient._at(at)
                        _add_stop(element, at, between, between.alpha)
        _add_stop(element, position, color, color.alpha)


# Where geometry lands


def _even_scale(m: Transform) -> Optional[Float64]:
    """How much `m` enlarges, if it does so evenly in every direction,
    whatever it turns or mirrors; none if it stretches or shears."""
    var across = Vector(m._xx, m._yx)
    var up = Vector(m._xy, m._yy)
    var a = across.magnitude()
    var b = up.magnitude()
    var most = 1e-9 * max(a, b)
    if abs(a - b) > most or abs(across.dot(up)) > most * max(a, b):
        return None
    return a


struct _Placing(ImplicitlyCopyable, Movable):
    """How a command's local geometry is written: its points mapped by
    `points`, its lengths multiplied by `unit`, and its elements given
    `matrix`, if there is one, as their transform."""

    var points: Transform
    var matrix: Optional[Transform]
    var unit: Float64
    var decimals: Int
    """The decimals of a coordinate: more for local units that `matrix`
    enlarges."""

    def __init__(out self, m: Transform):
        """For a region mapped to the document by `m`: written where it lands
        when `m` only moves, scales, and flips it, and otherwise in local
        units under a matrix, which stretches its stroke with it, as Create
        does."""
        self.points = m
        self.matrix = None
        self.unit = 1.0
        self.decimals = _DECIMALS
        if uniform(m):
            self.unit = abs(m._xx)
            return
        self.points = Transform()
        self.matrix = m
        var scale = max(
            max(abs(m._xx), abs(m._xy)), max(abs(m._yx), abs(m._yy))
        )
        while scale > 1.0 and self.decimals < 9:
            scale /= 10.0
            self.decimals += 1

    @staticmethod
    def on_the_document(m: Transform) -> Self:
        """For what Create strokes in device space, equally thick whichever
        way it runs: a line, a curve, or a dash. As in a frame, a length is
        scaled by `m` only where `m` doesn't turn or stretch it."""
        var placing = Self(Transform())
        placing.points = m
        placing.unit = pixel_scale(m, 1.0)
        return placing

    def number(self, value: Float64) -> String:
        return _number(value, self.decimals)

    def length(self, value: Float64) -> String:
        """A local length as it is written."""
        return self.number(value * self.unit)

    def place(self, element: XML):
        """Give `element` the matrix, if there is one."""
        if self.matrix:
            _set_matrix(element, "transform", self.matrix.value())


# A command's exact outline


def _region_outlines(c: RenderCommand) -> List[_Outline]:
    """The region `c`'s outlines in local units, its curves as they are, each
    starting where Create starts its dashes and running the same way."""
    var box = _Box.of(c)
    if box:
        return box.value().outlines()
    if c.payload.isa[TrianglePayload]():
        ref triangle = c.payload[TrianglePayload]
        ref g = triangle.corners
        return Shape(
            Triangle(
                Point(g[0], g[1]),
                Point(g[2], g[3]),
                Point(g[4], g[5]),
                corner_radius=triangle.corner_radius,
            )
        )._outlines.copy()
    if c.payload.isa[SectorPayload]():
        ref sector = c.payload[SectorPayload]
        var sweep = max(min(sector.sweep_angle, TAU), -TAU)
        if abs(sweep) == TAU:
            # A whole disc has no tip.
            return Shape(
                Arc(sector.center, sector.r, sector.start_angle, sweep)
            )._outlines.copy()
        return Shape(
            Sector(sector.center, sector.r, sector.start_angle, sweep)
        )._outlines.copy()
    ref polygon = c.payload[PolygonPayload]
    if not polygon.outline:
        var outlines = List[_Outline]()
        for loop in polygon.loops():
            if len(loop) == 0:
                continue
            var outline = _Outline(loop[0])
            for i in range(1, len(loop)):
                outline.segments.append(_line(loop[i - 1], loop[i]))
            outlines.append(outline^)
        return outlines^
    ref kept = polygon.outline.value()[]
    if kept.isa[Ellipse]():
        return Shape(kept[Ellipse])._outlines.copy()
    if kept.isa[Capsule]():
        # Create starts one at the end of its first side.
        var outlines = Shape(kept[Capsule])._outlines.copy()
        ref outline = outlines[0]
        var side = outline.segments.pop(0)
        outline.start = side.curve.end
        outline.segments.append(side)
        return outlines^
    if kept.isa[Sector]():
        return Shape(kept[Sector])._outlines.copy()
    if kept.isa[Polygon]():
        return Shape(kept[Polygon])._outlines.copy()
    return kept[Shape]._outlines.copy()


def _is_even_odd(c: RenderCommand) -> Bool:
    return (
        c.payload.isa[PolygonPayload]() and c.payload[PolygonPayload].even_odd
    )


def _path_data(
    outlines: List[_Outline], placing: _Placing, *, closed: Bool
) -> String:
    """`outlines` as the `d` of a path."""
    var d = String()
    for ref outline in outlines:
        var mapped = outline.mapped(placing.points)
        if d.byte_length() > 0:
            d += " "
        d += "M"
        _add_point(d, mapped.start, placing.decimals)
        var count = len(mapped.segments)
        for i in range(count):
            ref segment = mapped.segments[i]
            if segment.straight:
                # Closing the outline draws its last straight edge.
                if closed and i == count - 1 and _ends_at_start(mapped):
                    break
                d += " L"
            else:
                d += " C"
                _add_point(d, segment.curve.control1, placing.decimals)
                d += " "
                _add_point(d, segment.curve.control2, placing.decimals)
                d += " "
            _add_point(d, segment.curve.end, placing.decimals)
        if closed:
            d += " Z"
    return d^


def _ends_at_start(outline: _Outline) -> Bool:
    """Whether `outline` comes back to its start, but for a rounding
    error."""
    return outline.end().distance(outline.start) < 1e-9 * (
        1.0 + abs(outline.start.x) + abs(outline.start.y)
    )


def _add_point(mut d: String, p: Point, decimals: Int):
    d += _number(p.x, decimals)
    d += " "
    d += _number(p.y, decimals)


struct _Box(ImplicitlyCopyable, Movable):
    """A rectangle or a circle: the shapes whose stroke is a ring of the same
    kind, so moving it is a change of size."""

    var center: Point
    var width: Float64
    var height: Float64
    var corner_radius: Float64
    """Already clamped to what the rectangle can hold."""
    var circle: Bool

    @staticmethod
    def of(c: RenderCommand) -> Optional[Self]:
        """`c`'s box, if it draws a rectangle or a circle."""
        if c.payload.isa[RectPayload]():
            ref rect = c.payload[RectPayload]
            return Self(
                rect.center,
                rect.w,
                rect.h,
                rect_corner_radius(rect.corner_radius, rect.w, rect.h),
                circle=False,
            )
        if c.payload.isa[CirclePayload]():
            ref circle = c.payload[CirclePayload]
            return Self(
                circle.center,
                2.0 * circle.r,
                2.0 * circle.r,
                circle.r,
                circle=True,
            )
        return None

    def __init__(
        out self,
        center: Point,
        width: Float64,
        height: Float64,
        corner_radius: Float64,
        *,
        circle: Bool,
    ):
        self.center = center
        self.width = width
        self.height = height
        self.corner_radius = corner_radius
        self.circle = circle

    def shrunk(self, d: Float64) -> Self:
        """It with every edge `d` further in, a sharp corner still sharp."""
        return Self(
            self.center,
            max(self.width - 2.0 * d, 0.0),
            max(self.height - 2.0 * d, 0.0),
            max(self.corner_radius - d, 0.0),
            circle=self.circle,
        )

    def is_empty(self) -> Bool:
        return self.width <= 0.0 or self.height <= 0.0

    def outlines(self) -> List[_Outline]:
        """Its outline, starting where Create starts its dashes: a
        rectangle's top left, a circle's right, both counter-clockwise."""
        if self.circle:
            return Shape(Circle(self.center, self.width / 2.0))._outlines.copy()
        var right = Vector(self.width / 2.0, 0.0)
        var up = Vector(0.0, self.height / 2.0)
        var corners: List[Point] = [
            self.center - right + up,
            self.center - right - up,
            self.center + right - up,
            self.center + right + up,
        ]
        return Shape(
            Polygon(corners^, corner_radius=self.corner_radius)
        )._outlines.copy()


struct _BoxStroke(ImplicitlyCopyable, Movable):
    """The parts of a rectangle or a circle stroked with one of its own
    kind."""

    var outer: _Box
    """The stroke's outer edge."""
    var middle: _Box
    """What SVG strokes, half its thickness either side."""
    var inner: _Box
    """What the fill covers. Empty where the stroke covers the middle too."""
    var join: StrokeJoin
    """How the middle's corners turn to give the outer edge its own."""

    @staticmethod
    def of(c: RenderCommand) -> Optional[Self]:
        """`c`'s, if it is a rectangle or a circle, and its stroke's middle is
        one too. A bevelled corner, or one rounded by less than half the
        thickness, isn't the corner of any rectangle's stroke."""
        var t = c.paint.stroke_thickness
        var fraction = c.paint.stroke_alignment._offset_fraction()
        var outer = _Box.of(aligned_stroke(c, fraction * t))
        if not outer or not _Box.of(c):
            return None
        var box = outer.value()
        var sharp = box.corner_radius == 0.0
        if not sharp and box.corner_radius < t / 2.0 - 1e-9:
            return None
        var stroke = Self(box, box.shrunk(t / 2.0), box.shrunk(t))
        if not sharp and stroke.middle.corner_radius < 1e-9:
            stroke.join = StrokeJoin.ROUND
        return stroke

    def __init__(out self, outer: _Box, middle: _Box, inner: _Box):
        self.outer = outer
        self.middle = middle
        self.inner = inner
        self.join = StrokeJoin.MITER


def _text_outlines(
    glyphs: List[PlacedOutline], font_size: Float64, anchor: Point
) -> List[_Outline]:
    """The contours of `glyphs`, laid out round `anchor`, in local units."""
    var outlines = List[_Outline]()
    for ref glyph in glyphs:
        var place = Transform(
            translation=Vector(anchor) + Vector(glyph.position)
        ) @ Transform(scale=font_size)
        for ref contour in glyph.outline.contours:
            var outline = _Outline(contour.start)
            for piece in contour.segments:
                outline.segments.append(
                    _Segment(
                        Bezier(
                            outline.end(),
                            piece.control1,
                            piece.control2,
                            piece.end,
                        ),
                        straight=piece.straight,
                    )
                )
            outlines.append(outline.mapped(place))
    return outlines^


# What becomes an element


def _reads_below(c: RenderCommand, outlined: Bool) -> Bool:
    """Whether `c` is drawn from the pixels under it in a way no element
    is. `outlined` is what `_SvgWriter._is_outlined` says of it."""
    if c.payload.isa[FilterPayload]():
        return True
    if c.paint.blend_mode == BlendMode.NORMAL or not _has_finite_numbers(c):
        return False
    if not covers_pixels(c) or not (
        _paints(c) or casts_outer_shadow(c) or casts_inset_shadow(c)
    ):
        # It draws nothing, so it changes no pixel under it.
        return False
    if (
        not _svg_blend_mode(c.paint.blend_mode)
        or not outlined
        or not _draws_as_vectors(c)
    ):
        return True
    # A clipped group is blended as one, where Create blends a shadow and
    # then what casts it.
    return c.clip != 0 and casts_outer_shadow(c)


def _svg_blend_mode(mode: BlendMode) -> Optional[String]:
    """What SVG calls `mode`, if it has it."""
    if mode == BlendMode.MULTIPLY:
        return String("multiply")
    if mode == BlendMode.SCREEN:
        return String("screen")
    return None


def _paints(c: RenderCommand) -> Bool:
    """Whether `c` shows anything, its shadow aside."""
    if c.payload.isa[TextPayload]():
        return c.payload[TextPayload].style[].text_color.alpha > 0
    if c.payload.isa[ImagePayload]():
        ref image = c.payload[ImagePayload]
        return image.tint.alpha > 0 and image.w > 0.0 and image.h > 0.0
    return c.paint._stroke_visible() or (
        c.is_region() and c.paint._fill_visible()
    )


def _has_one_inside(c: RenderCommand) -> Bool:
    """Whether every edge of `c` has the inside along one side only, all the
    way. An edge of a polygon that crosses itself may run through its inside,
    where Create keeps its stroke centred whatever the alignment."""
    if not c.payload.isa[PolygonPayload]():
        return True
    var region = c.payload[PolygonPayload].region()
    var pieces = _pieces[inside_left=True](region)
    return _uncut(region, pieces[0], pieces[1])


def _draws_as_vectors(c: RenderCommand) -> Bool:
    """Whether the elements written for `c` look as it does. Anything else is
    embedded as an image."""
    if casts_inset_shadow(c) or not _draws_itself(c):
        return False
    if not casts_outer_shadow(c):
        return True
    if (
        c.paint.shadow_blur > 0.0
        and (blurs_analytically(c) or c.payload.isa[TextPayload]())
        and not _even_scale(c.transform)
    ):
        # Create stretches this blur with the shape or the letters.
        return False
    return Bool(_silhouette(c))


def _silhouette(c: RenderCommand) -> Optional[RenderCommand]:
    """What `c`'s outer shadow is before it is moved, blurred, and faded, as a
    command that casts none; none where no command draws it."""
    var s = c.copy()
    ref paint = s.paint
    var color = c.paint.shadow_color
    color.alpha = 255
    var spread = c.paint.shadow_spread
    paint.shadow_enabled = False
    paint.blend_mode = BlendMode.NORMAL
    paint.fill_source = None
    paint.fill_color = color
    if c.payload.isa[TextPayload]():
        s.payload[TextPayload].recolor(color)
        return s^
    if c.payload.isa[ImagePayload]():
        s.payload[ImagePayload].silhouette = True
        return s^
    paint.stroke_color = color
    if not c.is_region() or not c.paint._fill_visible():
        # The stroke alone, widened on both sides.
        if (
            spread != 0.0
            and c.is_region()
            and (
                c.paint.stroke_alignment != StrokeAlign.CENTER
                # Create widens a triangle's inwards only.
                or c.payload.isa[TrianglePayload]()
            )
        ):
            return None
        paint.fill_enabled = False
        paint.stroke_thickness += 2.0 * spread
        # Widened, a dashed stroke can cover the middle of its shape, where
        # its dashes have no outline to follow.
        if paint.stroke_thickness <= 0.0 or not _draws_itself(s):
            return None
        return s^
    # The whole shape, out to its stroke's outer edge, and the spread past it.
    var grow = spread
    if c.paint._stroke_visible():
        grow += (
            c.paint.stroke_alignment._offset_fraction()
            * c.paint.stroke_thickness
        )
    if grow < 0.0:
        return None
    paint.stroke_enabled = grow > 0.0
    paint.stroke_thickness = 2.0 * grow
    paint.stroke_alignment = StrokeAlign.CENTER
    paint.stroke_dash = StrokeDash.SOLID
    return s^


def _draws_itself(c: RenderCommand) -> Bool:
    """Whether the elements written for `c` look as it does, its shadow
    aside."""
    if not c.is_region():
        return True
    if c.paint._fill_visible() and c.paint._fill_shader():
        return False
    if not c.paint._stroke_visible():
        return True
    if _Box.of(c):
        if not c.paint._stroke_dashed():
            return True
        # Dashes follow the stroke's middle, so it has to be a box as well.
        var stroke = _BoxStroke.of(c)
        return Bool(stroke) and not stroke.value().inner.is_empty()
    if c.paint.stroke_alignment == StrokeAlign.CENTER:
        return not c.paint._stroke_dashed() or _has_one_inside(c)
    # A stroke clipped to one side of the edge has its dashes measured along
    # the edge, where Create measures them along the stroke's middle.
    return not c.paint._stroke_dashed() and _has_one_inside(c)


def _has_finite_numbers(c: RenderCommand) -> Bool:
    """Whether every number that places `c` is finite: what is placed at a NaN
    draws nothing. A corner radius may be infinite, since it is clamped to what
    the shape can hold, and so may the width text wraps at."""
    var m = c.transform
    if not _is_finite(
        [m._xx, m._xy, m._x0, m._yx, m._yy, m._y0, c.paint.stroke_thickness]
    ):
        return False
    if c.payload.isa[RectPayload]():
        ref rect = c.payload[RectPayload]
        return not isnan(rect.corner_radius) and _is_finite(
            [rect.center.x, rect.center.y, rect.w, rect.h]
        )
    if c.payload.isa[CirclePayload]():
        ref circle = c.payload[CirclePayload]
        return _is_finite([circle.center.x, circle.center.y, circle.r])
    if c.payload.isa[LinePayload]():
        ref line = c.payload[LinePayload]
        return _is_finite([line.start.x, line.start.y, line.end.x, line.end.y])
    if c.payload.isa[TrianglePayload]():
        ref triangle = c.payload[TrianglePayload]
        for value in triangle.corners:
            if not _is_finite([value]):
                return False
        return not isnan(triangle.corner_radius)
    if c.payload.isa[SectorPayload]():
        ref sector = c.payload[SectorPayload]
        return _is_finite(
            [
                sector.center.x,
                sector.center.y,
                sector.r,
                sector.start_angle,
                sector.sweep_angle,
            ]
        )
    if c.payload.isa[TextPayload]():
        ref text = c.payload[TextPayload]
        return _is_finite(
            [text.position.x, text.position.y, text.style[].font_size]
        )
    if c.payload.isa[ImagePayload]():
        ref image = c.payload[ImagePayload]
        return _is_finite([image.center.x, image.center.y, image.w, image.h])
    if c.payload.isa[CurvesPayload]():
        return _are_finite(c.payload[CurvesPayload].points)
    return _are_finite(c.payload[PolygonPayload].vertices)


def _are_finite(points: List[Point]) -> Bool:
    for p in points:
        if not _is_finite([p.x, p.y]):
            return False
    return True


# Dashes


def _segment_length(segment: _Segment) -> Float64:
    if segment.straight:
        return segment.curve.start.distance(segment.curve.end)
    return segment.curve.length()


def _start_of(segment: _Segment, length: Float64) -> _Segment:
    """The first `length` of `segment`, which is longer than that."""
    var curve = segment.curve
    if segment.straight:
        return _line(
            curve.start,
            curve.start.lerp(curve.end, length / _segment_length(segment)),
        )
    var low = 0.0
    var high = 1.0
    for _ in range(40):
        var middle = (low + high) / 2.0
        if curve._length_to(middle) < length:
            low = middle
        else:
            high = middle
    return _Segment(curve.split(low)[0], straight=False)


def _dashed(
    element: XML,
    var outline: _Outline,
    closed: Bool,
    dash: StrokeDash,
    placing: _Placing,
):
    """Make `element` the path along `outline`, broken into `dash` as Create
    breaks it. The lengths are measured where they are drawn, so `outline` is
    mapped first."""
    outline = outline.mapped(placing.points)
    if closed and not _ends_at_start(outline):
        outline.segments.append(_line(outline.end(), outline.start))
    var on_document = _Placing(Transform())
    var pattern = List[Float64]()
    for i in range(dash._len()):
        pattern.append(dash._length(i) * placing.unit)
    var length = 0.0
    for segment in outline.segments:
        length += _segment_length(segment)
    var start = dash.offset() * placing.unit
    if dash._fit:
        var on = pattern[0]
        var gap = _fitted(on, pattern[1], length, closed)
        if gap <= 0.0:
            # Not even one gap fits, so the stroke is solid.
            element.set("d", _path_data([outline^], on_document, closed=closed))
            return
        pattern[1] = gap
        if closed:
            start += on / 2.0
        else:
            var gaps = floor((length + gap) / (on + gap) + 0.5) - 1.0
            var slack = _FIT_SLACK
            for segment in outline.segments:
                if not segment.straight:
                    slack = _CURVED_FIT_SLACK
            pattern[1] = max(gap - slack / max(gaps, 1.0), 0.0)
    if closed:
        _run_past_the_start(outline, pattern, start)
    element.set("d", _path_data([outline^], on_document, closed=False))
    var lengths = String()
    for i in range(len(pattern)):
        if i > 0:
            lengths += " "
        lengths += _number(pattern[i], 5)
    element.set("stroke-dasharray", lengths)
    if start != 0.0:
        element.set("stroke-dashoffset", _number(start, 5))


def _run_past_the_start(
    mut outline: _Outline, pattern: List[Float64], offset: Float64
):
    """Carry the closed `outline` on past its start to the end of the dash it
    starts in, if it starts in one. SVG ends a path's last dash at its end,
    with a cap there and no corner, where Create runs it on into the first.
    The two overlap, but one path paints each point once."""
    var total = 0.0
    for length in pattern:
        total += length
    var phase = offset - floor(offset / total) * total
    var k = 0
    while k < len(pattern) - 1 and phase >= pattern[k] and phase > 0.0:
        phase -= pattern[k]
        k += 1
    if k % 2 != 0:
        return
    var left = pattern[k] - phase
    for i in range(len(outline.segments)):
        var segment = outline.segments[i]
        var length = _segment_length(segment)
        if left <= 0.0:
            return
        if left < length:
            outline.segments.append(_start_of(segment, left))
            return
        outline.segments.append(segment)
        left -= length


# The document


struct _SvgWriter(Movable):
    """The document being written, and where its next element goes."""

    var root: XML
    var defs: XML
    """What elements refer to: gradients, images, patterns, clips, and
    masks."""
    var defined: Dict[String, String]
    """The `url(…)` of each definition written, by its text, so that an equal
    one is written once."""
    var images: Dict[String, String]
    """The id of each image embedded at its own size, by its backend id and
    tint."""
    var base: XML
    """What holds everything: the document, or the group that keeps it to the
    screen."""
    var parent: XML
    """The element the next one is added to: `base`, or the innermost group
    of `groups`."""
    var groups: List[Tuple[Int, XML]]
    """The clips the next element is under, outermost first: each one's id,
    and the group clipped to it."""
    var width: Float64
    var height: Float64
    var region: Rectangle
    var to_document: Transform
    """Screen space to the document's coordinates."""
    var from_device: Transform
    """Window pixels, which commands are mapped to, to the document's
    coordinates."""
    var transparent: Bool
    var ids: Int
    """How many definitions have been named."""
    var waiting: List[RenderCommand]
    """Commands to embed as one image before the next element."""

    def __init__(out self, region: Rectangle, transparent: Bool):
        self.width = region.width
        self.height = region.height
        self.region = region
        self.to_document = (
            Transform(translation=Vector(region.width, region.height) / 2.0)
            @ Transform(scale_x=1.0, scale_y=-1.0)
            @ Transform(translation=-Vector(region.position))
        )
        self.from_device = Transform()
        self.transparent = transparent
        self.defined = Dict[String, String]()
        self.images = Dict[String, String]()
        self.groups = List[Tuple[Int, XML]]()
        self.ids = 0
        self.waiting = List[RenderCommand]()
        self.root = XML("svg")
        self.root.set("xmlns", "http://www.w3.org/2000/svg")
        self.root.set("width", _number(self.width))
        self.root.set("height", _number(self.height))
        self.root.set(
            "viewBox",
            String("0 0 ", _number(self.width), " ", _number(self.height)),
        )
        self.defs = self.root.append("defs")
        self.base = self.root
        self.parent = self.root

    def write(mut self, mut backend: Backend) raises:
        """Write every command `backend` has recorded for the frame."""
        var commands = backend.buffer.commands.copy()
        self.from_device = self.to_document @ backend.screen_inv
        for ref c in commands:
            self._thicken_hairline(c)
        self._keep_to_screen(backend)

        # An opaque background hides whatever came before it, so the file
        # starts there.
        var seeded = not backend.buffer.autoclear and not self.transparent
        var first = 0
        var last_barrier = -1
        for i in range(len(commands)):
            ref c = commands[i]
            if (
                c.payload.isa[ClearPayload]()
                and not self.transparent
                and c.clip == 0
                and _fill_is_opaque(c)
            ):
                first = i
                seeded = False
            elif _reads_below(c, self._is_outlined(backend, c)):
                last_barrier = i
        if seeded or last_barrier >= first:
            for i in range(first, last_barrier + 1):
                self.waiting.append(commands[i].copy())
            self._embed(backend, seeded)
            first = max(first, last_barrier + 1)

        for i in range(first, len(commands)):
            self._command(backend, commands[i])
        self._flush(backend)
        if len(self.defs.children()) == 0:
            self.root.remove(self.defs)

    def _thicken_hairline(self, mut c: RenderCommand):
        """Make `c`'s stroke at least a unit thick in the document, as
        `stroke_thickness_px` keeps a frame's to a pixel."""
        var unit = pixel_scale(self.from_device @ c.transform, 1.0)
        if c.paint._stroke_visible() and unit > 0.0:
            c.paint.stroke_thickness = max(c.paint.stroke_thickness, 1.0 / unit)

    def _keep_to_screen(mut self, backend: Backend) raises:
        """Clip a region that reaches past the screen to it: the frame has
        nothing there."""
        var half = Vector(backend.screen_w, backend.screen_h) / 2.0
        var top_left = self.to_document.apply(Point(-half.x, half.y))
        var bottom_right = self.to_document.apply(Point(half.x, -half.y))
        if (
            top_left.x <= 1e-9
            and top_left.y <= 1e-9
            and bottom_right.x >= self.width - 1e-9
            and bottom_right.y >= self.height - 1e-9
        ):
            return
        var clip = XML("clipPath")
        var screen = clip.append("rect")
        screen.set("x", _number(top_left.x))
        screen.set("y", _number(top_left.y))
        screen.set("width", _number(bottom_right.x - top_left.x))
        screen.set("height", _number(bottom_right.y - top_left.y))
        self.base = self.root.append("g")
        self.base.set("clip-path", self._define(clip, "clip"))
        self.parent = self.base

    def _define(mut self, definition: XML, name: String) -> String:
        """The `url(…)` that refers to `definition`, which is added to the
        document, with an id that starts with `name`, unless an equal one is
        there."""
        var text = String(definition)
        var known = self.defined.get(text)
        if known:
            return known.value()
        var url = String("url(#", self._keep(definition, name), ")")
        self.defined[text] = url
        return url

    def _keep(mut self, definition: XML, name: String) -> String:
        """Add `definition` to the document, and return its id, which starts
        with `name`."""
        self.ids += 1
        var id = String(name, self.ids)
        definition.set("id", id)
        self.defs.append(definition)
        return id

    def _command(mut self, mut backend: Backend, c: RenderCommand) raises:
        """Write `c`, or leave it waiting to be embedded."""
        if c.payload.isa[LetterboxPayload]():
            return
        if c.payload.isa[ClearPayload]():
            if self.transparent or not c.paint._fill_visible():
                return
            if not self._enter(backend, c.clip):
                return
            if c.paint._fill_shader():
                self._wait(c)
                return
            self._flush(backend)
            var background = self.parent.append("rect")
            background.set("width", _number(self.width))
            background.set("height", _number(self.height))
            var placing = _Placing.on_the_document(
                self.from_device @ c.transform
            )
            self._set_fill(background, c, placing)
            return
        if not covers_pixels(c):
            return
        if not _has_finite_numbers(c):
            return
        var outlined = self._is_outlined(backend, c)
        var as_vectors = outlined and _draws_as_vectors(c)
        if as_vectors and not _paints(c):
            return
        var blended = _svg_blend_mode(c.paint.blend_mode)
        if blended:
            self._leave_clips(backend)
        if not self._enter(backend, c.clip):
            return
        if not outlined:
            # A bitmap font has the same pixels at any scale, so its text is
            # the size a frame draws it only at a pixel to the unit.
            self._flush(backend)
            self._wait(c)
            self._embed(backend, seeded=False, scale=1.0)
            return
        if not as_vectors:
            self._wait(c)
            return
        self._flush(backend)
        var before = len(self.parent.children()) if blended else 0
        if casts_outer_shadow(c):
            self._shadow(backend, c)
        self._element(backend, c, self.from_device @ c.transform)
        if not blended:
            return
        var style = "mix-blend-mode:" + blended.value()
        if len(self.groups) > 0:
            # A clipped group is drawn apart and then blended, so what is
            # inside it would find nothing to blend with.
            self.groups[0][1].set("style", style)
            self._leave_clips(backend)
            return
        var children = self.parent.children()
        for i in range(before, len(children)):
            _add_style(children[i], style)

    def _is_outlined(
        self, mut backend: Backend, c: RenderCommand
    ) raises -> Bool:
        """Whether `c` has outlines to write: false only for text that shows
        letters its font holds as bitmaps alone."""
        if (
            not c.payload.isa[TextPayload]()
            or not _has_finite_numbers(c)
            or not covers_pixels(c)
            or not (_paints(c) or casts_outer_shadow(c))
        ):
            return True
        ref payload = c.payload[TextPayload]
        return backend.resources.text[].has_outlines(
            payload.text,
            payload.style[],
            text_pixel_scale(self.from_device @ c.transform, 1.0),
        )

    def _element(
        mut self, mut backend: Backend, c: RenderCommand, m: Transform
    ) raises:
        """Write `c`, mapped to the document by `m`, without its shadow."""
        if c.is_region():
            self._region(c, m)
        elif c.payload.isa[TextPayload]():
            self._text(backend.resources.text, c.payload[TextPayload], m)
        elif c.payload.isa[ImagePayload]():
            self._image(backend.resources, c, m)
        else:
            self._stroked_line(c, m)

    # Shadows

    def _shadow(mut self, mut backend: Backend, c: RenderCommand) raises:
        """`c`'s outer shadow, a group."""
        var silhouette = _silhouette(c)
        if not silhouette:
            return
        # The offset is in device pixels, at the frame's scale.
        var scale = 1.0 / abs(backend.screen_inv._xx)
        var m = self.from_device @ shadow_transform(c, scale)
        var group = self.parent.append("g")
        var alpha = c.paint.shadow_color.alpha
        if alpha < 255:
            group.set("opacity", _number(Float64(Int(alpha)) / 255.0))
        var unit = pixel_scale(m, 1.0)
        if c.payload.isa[TextPayload]():
            unit = text_pixel_scale(m, 1.0)
        elif blurs_analytically(c):
            unit = _even_scale(m).or_else(1.0)
            if c.payload.isa[LinePayload]() and c.paint.shadow_blur > 0.0:
                # A line's blurred shadow is scaled with it however it is
                # turned, though the line's own stroke isn't.
                silhouette.value().paint.stroke_thickness *= unit / pixel_scale(
                    m, 1.0
                )
        var deviation = c.paint.shadow_blur * unit / 2.0
        if deviation > 0.0:
            group.set("filter", self._blur(deviation))
        var parent = self.parent
        self.parent = group
        self._element(backend, silhouette.value(), m)
        self.parent = parent

    def _blur(mut self, deviation: Float64) -> String:
        """The `url(…)` of a Gaussian blur of the standard `deviation`. It
        takes in what lies outside the document near enough to blur into
        it."""
        var margin = 3.0 * deviation
        var filter = XML("filter")
        filter.set("filterUnits", "userSpaceOnUse")
        filter.set("x", _number(-margin))
        filter.set("y", _number(-margin))
        filter.set("width", _number(self.width + 2.0 * margin))
        filter.set("height", _number(self.height + 2.0 * margin))
        # Create mixes colours as they are stored, where a filter would mix
        # them as light.
        filter.set("color-interpolation-filters", "sRGB")
        var blur = filter.append("feGaussianBlur")
        blur.set("stdDeviation", _number(deviation))
        return self._define(filter, "blur")

    # Clips

    def _leave_clips(mut self, mut backend: Backend) raises:
        """Close every group, so that the next element opens its own."""
        self._flush(backend)
        self.groups.clear()
        self.parent = self.base

    def _enter(mut self, mut backend: Backend, clip: Int) raises -> Bool:
        """Make the next element's parent the group of `clip`, opening the
        groups it needs, or return False if nothing under it can show. What
        waits to be embedded was drawn under one clip, so it is embedded
        before the clip changes."""
        ref clips = backend.buffer.clips
        var chain = List[Int]()
        var level = clip
        while level != 0:
            ref c = clips[level - 1]
            # A region with no inside keeps nothing, or everything when it is
            # inverted.
            if covers_pixels(c.region) and _has_finite_numbers(c.region):
                chain.append(level)
            elif not c.invert:
                return False
            level = c.parent
        chain.reverse()
        var shared = 0
        while (
            shared < min(len(chain), len(self.groups))
            and self.groups[shared][0] == chain[shared]
        ):
            shared += 1
        if shared == len(chain) and shared == len(self.groups):
            return True
        self._flush(backend)
        while len(self.groups) > shared:
            _ = self.groups.pop()
        self.parent = self.base
        if shared > 0:
            self.parent = self.groups[shared - 1][1]
        for i in range(shared, len(chain)):
            var opened = backend.buffer.clips[chain[i] - 1].copy()
            var group = self.parent.append("g")
            self._clip(group, opened)
            self.groups.append((chain[i], group))
            self.parent = group
        return True

    def _clip(mut self, group: XML, clip: _Clip):
        """Show only what `clip` keeps of `group`."""
        ref region = clip.region
        var m = self.from_device @ region.transform
        if not clip.invert:
            var definition = XML("clipPath")
            var placing = _Placing(m)
            var box = _Box.of(region)
            if box:
                _ = self._box(definition, box.value(), placing)
            else:
                var path = definition.append("path")
                path.set(
                    "d",
                    _path_data(_region_outlines(region), placing, closed=True),
                )
                if _is_even_odd(region):
                    path.set("clip-rule", "evenodd")
                placing.place(path)
            group.set("clip-path", self._define(definition, "clip"))
            return
        var inside = _path_data(
            _region_outlines(region), _Placing.on_the_document(m), closed=True
        )
        if _is_even_odd(region) or _has_one_inside(region):
            # Every edge parts the inside from the outside, so one more
            # outline round it all swaps the two.
            var definition = XML("clipPath")
            var path = definition.append("path")
            path.set(
                "d",
                String(
                    "M0 0 H",
                    _number(self.width),
                    " V",
                    _number(self.height),
                    " H0 Z ",
                    inside,
                ),
            )
            path.set("clip-rule", "evenodd")
            group.set("clip-path", self._define(definition, "clip"))
            return
        var mask = _mask(
            _Placing(Transform()),
            Point(0.0, 0.0),
            Point(self.width, self.height),
        )
        var hidden = mask.append("path")
        hidden.set("d", inside)
        hidden.set("fill", "#000000")
        group.set("mask", self._define(mask, "mask"))

    # Images

    def _wait(mut self, c: RenderCommand):
        """Leave `c` to be embedded, inside the group of its clip, which cuts
        it sharply where the image's pixels couldn't."""
        var waiting = c.copy()
        waiting.clip = 0
        self.waiting.append(waiting^)

    def _flush(mut self, mut backend: Backend) raises:
        """Embed the commands waiting, if there are any."""
        if len(self.waiting) > 0:
            self._embed(backend, seeded=False)

    def _embed(
        mut self,
        mut backend: Backend,
        seeded: Bool,
        scale: Float64 = _EMBEDDED_PIXEL_SCALE,
    ) raises:
        """Add the commands waiting as an image of what they draw together,
        `scale` pixels to the unit, starting from the last frame's pixels if
        `seeded`."""
        var mem = MemorySurface(
            Int(ceil(self.width * scale)), Int(ceil(self.height * scale))
        )
        var to_image = Transform(scale=scale) @ self.to_document
        if seeded:
            var last = backend._window_frame()
            if last:
                _force_opaque(last.value().data)
                _seed(
                    mem,
                    last.value(),
                    backend.screen_inv.inverse(),
                    to_image,
                )
        backend.replay(
            mem.surface(),
            self.waiting,
            scale,
            pre=to_image @ backend.screen_inv,
            skip_letterbox=True,
            skip_clear=self.transparent,
        )
        self.waiting.clear()
        var ink = _ink_bounds(mem)
        if not ink:
            return
        var (x, y, width, height) = ink.value()
        var pixels = List[UInt8](capacity=width * height * 4)
        for row in range(y, y + height):
            var from_ = (row * mem.width + x) * 4
            for i in range(from_, from_ + width * 4):
                pixels.append(mem.data[i])
        var image = self.parent.append("image")
        image.set("x", _number(Float64(x) / scale))
        image.set("y", _number(Float64(y) / scale))
        image.set("width", _number(Float64(width) / scale))
        image.set("height", _number(Float64(height) / scale))
        self._set_pixels(image, pixels, width, height)

    def _set_pixels(
        self, image: XML, pixels: List[UInt8], width: Int, height: Int
    ) raises:
        """Put `width` x `height` RGBA `pixels` inside the `<image>`
        `image`. The link is an `xlink:href`, which older programs need and
        every program still reads."""
        self.root.set("xmlns:xlink", "http://www.w3.org/1999/xlink")
        image.set(
            "xlink:href",
            String(
                "data:image/png;base64,",
                encode_base64(encode_png(pixels, width, height)),
            ),
        )

    def _image(
        mut self, resources: Resources, c: RenderCommand, m: Transform
    ) raises:
        """An image, or the silhouette of one, as a `<use>` of its pixels."""
        ref payload = c.payload[ImagePayload]
        var kept = resources.images.get(payload.image)
        if not kept:
            return
        ref image = kept.value()
        var texel = Vector(
            payload.w / Float64(image.width), payload.h / Float64(image.height)
        )
        var use = self._use(
            self.parent,
            payload.image,
            image.pixels,
            image.width,
            image.height,
            c.paint.fill_color if payload.silhouette else payload.tint,
            silhouette=payload.silhouette,
        )
        var top_left = payload.center + Vector(-payload.w, payload.h) / 2.0
        var to_document = _texels_to(m, top_left, texel)
        _set_matrix(use, "transform", to_document)
        if (
            Vector(to_document._xx, to_document._yx).magnitude() > 1.0 + 1e-9
            or Vector(to_document._xy, to_document._yy).magnitude() > 1.0 + 1e-9
        ):
            # Create draws an enlarged image as sharp squares. Drawing
            # programs know the first name for that, and browsers the second.
            use.set("image-rendering", "optimizeSpeed")
            _add_style(use, "image-rendering:pixelated")

    def _use(
        mut self,
        var parent: XML,
        id: Int,
        pixels: ArcPointer[List[UInt8]],
        width: Int,
        height: Int,
        tint: Color,
        *,
        silhouette: Bool = False,
    ) raises -> XML:
        """Add to `parent` a `<use>` of the image whose backend id is `id`,
        a unit to the pixel, embedding it the first time. The tint is in the
        pixels, but for its alpha, so a fading image is embedded once. A
        `silhouette` is all in the colour `tint`."""
        var key = String(id, _hex(tint), silhouette)
        var embedded = self.images.get(key)
        if not embedded:
            var image = XML("image")
            image.set("width", width)
            image.set("height", height)
            if silhouette:
                var painted = pixels[].copy()
                for i in range(0, len(painted), 4):
                    painted[i] = tint.red
                    painted[i + 1] = tint.green
                    painted[i + 2] = tint.blue
                self._set_pixels(image, painted, width, height)
            elif tint.red & tint.green & tint.blue == 255:
                self._set_pixels(image, pixels[], width, height)
            else:
                var tinted = pixels[].copy()
                for i in range(0, len(tinted), 4):
                    tinted[i] = _multiplied(tinted[i], tint.red)
                    tinted[i + 1] = _multiplied(tinted[i + 1], tint.green)
                    tinted[i + 2] = _multiplied(tinted[i + 2], tint.blue)
                self._set_pixels(image, tinted, width, height)
            embedded = self._keep(image, "image")
            self.images[key] = embedded.value()
        var use = parent.append("use")
        use.set("xlink:href", "#" + embedded.value())
        if tint.alpha < 255:
            use.set("opacity", _number(Float64(Int(tint.alpha)) / 255.0))
        return use

    def _pattern(
        mut self, fill: _ImageFill, box: Tuple[Point, Vector], placing: _Placing
    ) raises -> Optional[String]:
        """The `url(…)` of `fill` as a pattern, in the units `placing` writes:
        its tiles, or, for an image covering the local `box`, one tile that
        reaches past every edge of it. None for a box with no size."""
        var width = Float64(fill.image.width())
        var height = Float64(fill.image.height())
        var corner = Point(0.0, 0.0)
        var texel = Vector(fill.width / width, fill.height / height)
        if fill.cover:
            var (center, half) = box
            var size = max(2.0 * half.x / width, 2.0 * half.y / height)
            if size < _DEGENERATE:
                return None
            texel = Vector(size, size)
            corner = center + Vector(-width, height) * (size / 2.0)
        var pattern = XML("pattern")
        pattern.set("patternUnits", "userSpaceOnUse")
        pattern.set("width", _number(width))
        pattern.set("height", _number(height))
        _set_matrix(
            pattern,
            "patternTransform",
            _texels_to(placing.points, corner, texel),
        )
        _ = self._use(
            pattern,
            fill.id,
            fill.image._pixels,
            fill.image.width(),
            fill.image.height(),
            fill.tint,
        )
        return self._define(pattern, "pattern")

    # Text

    def _text(
        mut self,
        text: ArcPointer[TextRenderer],
        payload: TextPayload,
        m: Transform,
    ) raises:
        """A string, as one path. It is laid out at the design size, whatever
        the window's, so its lines break in the same places in every file."""
        ref style = payload.style[]
        var scale = text_pixel_scale(m, 1.0)
        var glyphs = text[].layout_outlines(
            payload.text, style, scale, payload.wrap_pixels(scale)
        )
        if len(glyphs) == 0:
            return
        var path = self._path(
            self.parent,
            _text_outlines(glyphs, style.font_size, payload.position),
            False,
            _Placing(m),
        )
        _set_color(path, "fill", style.text_color)

    # Lines and curves

    def _stroked_line(mut self, c: RenderCommand, m: Transform):
        """A line or a chain of curves: a stroke alone."""
        var placing = _Placing.on_the_document(m)
        var element: XML
        if c.payload.isa[LinePayload]():
            ref line = c.payload[LinePayload]
            if c.paint._stroke_dashed():
                element = self.parent.append("path")
                var outline = _Outline(line.start)
                outline.segments.append(_line(line.start, line.end))
                _dashed(element, outline^, False, c.paint.stroke_dash, placing)
            else:
                element = self.parent.append("line")
                var start = m.apply(line.start)
                var end = m.apply(line.end)
                element.set("x1", _number(start.x))
                element.set("y1", _number(start.y))
                element.set("x2", _number(end.x))
                element.set("y2", _number(end.y))
        else:
            ref curves = c.payload[CurvesPayload]
            element = self.parent.append("path")
            var outline = _Outline(curves.points[0])
            for i in range(0, len(curves.points) - 1, 3):
                outline.segments.append(
                    _Segment(
                        Bezier(
                            curves.points[i],
                            curves.points[i + 1],
                            curves.points[i + 2],
                            curves.points[i + 3],
                        ),
                        straight=False,
                    )
                )
            if c.paint._stroke_dashed():
                _dashed(element, outline^, False, c.paint.stroke_dash, placing)
            else:
                var ring = not curves.open and _ends_at_start(outline)
                element.set("d", _path_data([outline^], placing, closed=ring))
        element.set("fill", "none")
        self._set_stroke(element, c, c.paint.stroke_thickness, placing)

    def _set_stroke(
        self,
        element: XML,
        c: RenderCommand,
        thickness: Float64,
        placing: _Placing,
        join: Optional[StrokeJoin] = None,
    ):
        """Stroke `element` as `c` is stroked, but `thickness` local units
        thick, and with `join` where it is given."""
        comptime assert (
            _MITER_LIMIT == 4.0
        ), "SVG's own stroke-miterlimit is 4, so the writer leaves it out"
        _set_color(element, "stroke", c.paint.stroke_color)
        element.set("stroke-width", placing.length(thickness))
        if c.paint.stroke_cap == StrokeCap.ROUND:
            element.set("stroke-linecap", "round")
        elif c.paint.stroke_cap == StrokeCap.SQUARE:
            element.set("stroke-linecap", "square")
        var turned = join.or_else(c.paint.stroke_join)
        if turned == StrokeJoin.ROUND:
            element.set("stroke-linejoin", "round")
        elif turned == StrokeJoin.BEVEL:
            element.set("stroke-linejoin", "bevel")

    # Regions

    def _set_fill(
        mut self, element: XML, c: RenderCommand, placing: _Placing
    ) raises:
        """Fill `element`, written by `placing`, as `c` is filled, or not at
        all."""
        if not c.paint._fill_visible():
            element.set("fill", "none")
            return
        var image = c.paint._fill_image()
        if image:
            var url = self._pattern(image.value(), _fill_box(c), placing)
            element.set("fill", url.or_else("none"))
            return
        var gradient = c.paint._fill_gradient()
        if not gradient:
            _set_color(element, "fill", c.paint.fill_color)
            return
        var definition = _gradient(gradient.value(), _fill_box(c), placing)
        if definition:
            var url = self._define(definition.value(), "gradient")
            element.set("fill", url)
        else:
            _set_color(element, "fill", gradient.value()._at(0.0))

    def _region(mut self, c: RenderCommand, m: Transform) raises:
        """A shape with an inside: its fill, its stroke, or both."""
        var placing = _Placing(m)
        if not c.paint._stroke_visible():
            var box = _Box.of(c)
            var element: XML
            if box:
                element = self._box(self.parent, box.value(), placing)
            else:
                element = self._path(
                    self.parent, _region_outlines(c), _is_even_odd(c), placing
                )
            self._set_fill(element, c, placing)
            return
        var stroke = _BoxStroke.of(c)
        if stroke:
            self._stroked_box(c, stroke.value(), m, placing)
        else:
            self._stroked_shape(c, m, placing)

    def _box(self, parent: XML, box: _Box, placing: _Placing) -> XML:
        """Add `box` to `parent` as a `<rect>` or a `<circle>`."""
        var center = placing.points.apply(box.center)
        if box.circle:
            var circle = parent.append("circle")
            circle.set("cx", placing.number(center.x))
            circle.set("cy", placing.number(center.y))
            circle.set("r", placing.length(box.width / 2.0))
            placing.place(circle)
            return circle
        var half = Vector(box.width, box.height) * (placing.unit / 2.0)
        var rect = parent.append("rect")
        rect.set("x", placing.number(center.x - half.x))
        rect.set("y", placing.number(center.y - half.y))
        rect.set("width", placing.length(box.width))
        rect.set("height", placing.length(box.height))
        if box.corner_radius > 0.0:
            rect.set("rx", placing.length(box.corner_radius))
        placing.place(rect)
        return rect

    def _path(
        self,
        parent: XML,
        outlines: List[_Outline],
        even_odd: Bool,
        placing: _Placing,
    ) -> XML:
        """Add the closed `outlines` to `parent` as a `<path>`."""
        var path = parent.append("path")
        path.set("d", _path_data(outlines, placing, closed=True))
        if even_odd and len(outlines) > 1:
            path.set("fill-rule", "evenodd")
        placing.place(path)
        return path

    def _stroked_box(
        mut self,
        c: RenderCommand,
        stroke: _BoxStroke,
        m: Transform,
        placing: _Placing,
    ) raises:
        """A rectangle or a circle whose stroke is one of its own kind."""
        var thickness = c.paint.stroke_thickness
        if stroke.inner.is_empty():
            # The stroke meets itself in the middle, and covers it all.
            _set_color(
                self._box(self.parent, stroke.outer, placing),
                "fill",
                c.paint.stroke_color,
            )
            return
        var dashed = c.paint._stroke_dashed()
        var filled = c.paint._fill_visible()
        if filled and (dashed or c.paint.stroke_color.alpha < 255):
            var inside = self._box(self.parent, stroke.inner, placing)
            self._set_fill(inside, c, placing)
            filled = False
        if dashed:
            self._dashed_outlines(c, stroke.middle.outlines(), m, stroke.join)
            return
        var element = self._box(self.parent, stroke.middle, placing)
        if filled:
            self._set_fill(element, c, placing)
        else:
            element.set("fill", "none")
        # A box's corners are square, so no cap is ever drawn: only the join
        # counts.
        self._set_stroke(element, c, thickness, placing, stroke.join)

    def _dashed_outlines(
        self,
        c: RenderCommand,
        outlines: List[_Outline],
        m: Transform,
        join: StrokeJoin,
    ):
        """Stroke `outlines` in dashes, the pattern starting afresh on
        each. Translucent ones are faded together, as a group, so that where
        two outlines' dashes overlap shows once."""
        var placing = _Placing.on_the_document(m)
        var stroked = c.copy()
        var parent = self.parent
        var alpha = c.paint.stroke_color.alpha
        if alpha < 255 and len(outlines) > 1:
            parent = self.parent.append("g")
            parent.set("opacity", _number(Float64(Int(alpha)) / 255.0))
            stroked.paint.stroke_color.alpha = 255
        for ref outline in outlines:
            var element = parent.append("path")
            _dashed(element, outline.copy(), True, c.paint.stroke_dash, placing)
            element.set("fill", "none")
            self._set_stroke(
                element, stroked, c.paint.stroke_thickness, placing, join
            )

    def _stroked_shape(
        mut self, c: RenderCommand, m: Transform, placing: _Placing
    ) raises:
        """Any region, its stroke drawn along its own edge."""
        var outlines = _region_outlines(c)
        var even_odd = _is_even_odd(c)
        var alignment = c.paint.stroke_alignment
        var dashed = c.paint._stroke_dashed()
        # A stroke on one side of the edge is one twice as thick, cut there.
        var thickness = c.paint.stroke_thickness
        if alignment != StrokeAlign.CENTER:
            thickness *= 2.0
        var filled = c.paint._fill_visible()
        var solid_stroke = c.paint.stroke_color.alpha == 255 and not dashed

        if alignment == StrokeAlign.OUTSIDE:
            var over = (
                filled
                and solid_stroke
                and _fill_is_opaque(c)
                and c.paint.blend_mode == BlendMode.NORMAL
            )
            if filled and not over:
                var fill = self._path(self.parent, outlines, even_odd, placing)
                self._set_fill(fill, c, placing)
            var ring = self._path(self.parent, outlines, False, placing)
            ring.set("fill", "none")
            self._set_stroke(ring, c, thickness, placing)
            if over:
                # An opaque fill hides the stroke's inner half by itself.
                var fill = self._path(self.parent, outlines, even_odd, placing)
                self._set_fill(fill, c, placing)
            else:
                ring.set(
                    "mask",
                    self._outside_mask(outlines, even_odd, thickness, placing),
                )
            return

        if filled and not solid_stroke:
            var fill = self._path(self.parent, outlines, even_odd, placing)
            self._set_fill(fill, c, placing)
            fill.set("mask", self._stroke_mask(c, outlines, thickness, placing))
            filled = False
        if dashed:
            self._dashed_outlines(c, outlines, m, c.paint.stroke_join)
            return
        var element = self._path(
            self.parent, outlines, even_odd and filled, placing
        )
        if filled:
            self._set_fill(element, c, placing)
        else:
            element.set("fill", "none")
        self._set_stroke(element, c, thickness, placing)
        if alignment == StrokeAlign.INSIDE:
            var clip = XML("clipPath")
            # The clip is in the units of the element it cuts, so its path
            # has no matrix of its own.
            var inside = clip.append("path")
            inside.set("d", _path_data(outlines, placing, closed=True))
            if even_odd:
                inside.set("clip-rule", "evenodd")
            element.set("clip-path", self._define(clip, "clip"))

    def _reach_mask(
        self,
        outlines: List[_Outline],
        thickness: Float64,
        placing: _Placing,
    ) -> XML:
        """A `_mask` showing everything a stroke `thickness` thick along
        `outlines` can reach."""
        var low = Point(Float64.MAX, Float64.MAX)
        var high = Point(-Float64.MAX, -Float64.MAX)
        for ref outline in outlines:
            var mapped = outline.mapped(placing.points)
            _reach(low, high, mapped.start)
            for segment in mapped.segments:
                _reach(low, high, segment.curve.control1)
                _reach(low, high, segment.curve.control2)
                _reach(low, high, segment.curve.end)
        # A mitred corner reaches furthest.
        var margin = thickness * placing.unit / 2.0 * _MITER_LIMIT + 1.0
        var out = Vector(margin, margin)
        return _mask(placing, low - out, high + out)

    def _outside_mask(
        mut self,
        outlines: List[_Outline],
        even_odd: Bool,
        thickness: Float64,
        placing: _Placing,
    ) -> String:
        """A mask hiding what `outlines` enclose."""
        var mask = self._reach_mask(outlines, thickness, placing)
        var inside = mask.append("path")
        inside.set("d", _path_data(outlines, placing, closed=True))
        if even_odd:
            inside.set("fill-rule", "evenodd")
        inside.set("fill", "#000000")
        return self._define(mask, "mask")

    def _stroke_mask(
        mut self,
        c: RenderCommand,
        outlines: List[_Outline],
        thickness: Float64,
        placing: _Placing,
    ) -> String:
        """A mask hiding what `c`'s stroke covers along `outlines`, its
        gaps included."""
        var mask = self._reach_mask(outlines, thickness, placing)
        var ring = mask.append("path")
        ring.set("d", _path_data(outlines, placing, closed=True))
        ring.set("fill", "none")
        self._set_stroke(ring, c, thickness, placing)
        ring.set("stroke", "#000000")
        if ring.has_attribute("stroke-opacity"):
            ring.set("stroke-opacity", "1")
        return self._define(mask, "mask")


def _texels_to(m: Transform, top_left: Point, texel: Vector) -> Transform:
    """An image's pixels, y down, to where `m` maps the local units it is
    drawn in, with its top left corner at `top_left` and each pixel the size of
    `texel`."""
    return (
        m
        @ Transform(translation=Vector(top_left))
        @ Transform(scale_x=texel.x, scale_y=-texel.y)
    )


def _mask(placing: _Placing, low: Point, high: Point) -> XML:
    """A mask showing everything from `low` to `high`, for a black shape to be
    added to that hides what it covers. Like a clip, it is in the units of the
    element it masks, which `placing` writes."""
    var mask = XML("mask")
    mask.set("maskUnits", "userSpaceOnUse")
    var everything = mask.append("rect")
    for element in [mask, everything]:
        element.set("x", placing.number(low.x))
        element.set("y", placing.number(low.y))
        element.set("width", placing.number(high.x - low.x))
        element.set("height", placing.number(high.y - low.y))
    everything.set("fill", "#ffffff")
    return mask


def _gradient(
    gradient: Gradient, box: Tuple[Point, Vector], placing: _Placing
) -> Optional[XML]:
    """`gradient` over the local `box`, its centre and half-extents, in the
    units `placing` writes; none where it has nothing to run along, and paints
    its first stop."""
    var (center, half) = box
    var element: XML
    if gradient._kind == _LINEAR:
        var length = gradient.direction.magnitude()
        if length < _DEGENERATE:
            return None
        var along = gradient.direction / length
        var reach = half.x * abs(along.x) + half.y * abs(along.y)
        if reach < _DEGENERATE:
            return None
        # `placing` turns and scales evenly at most, so the colours still run
        # square to the line between the two.
        var start = placing.points.apply(center - along * reach)
        var end = placing.points.apply(center + along * reach)
        element = XML("linearGradient")
        element.set("gradientUnits", "userSpaceOnUse")
        element.set("x1", placing.number(start.x))
        element.set("y1", placing.number(start.y))
        element.set("x2", placing.number(end.x))
        element.set("y2", placing.number(end.y))
    else:
        if half.x < _DEGENERATE or half.y < _DEGENERATE:
            return None
        # The box's unit space, where the last stop is a circle of radius 1.
        var to_box = (
            placing.points
            @ Transform(translation=Vector(center))
            @ Transform(scale_x=half.x, scale_y=half.y)
        )
        element = XML("radialGradient")
        element.set("gradientUnits", "userSpaceOnUse")
        var radius = _even_scale(to_box)
        if radius:
            var middle = to_box.apply(gradient.center)
            element.set("cx", placing.number(middle.x))
            element.set("cy", placing.number(middle.y))
            element.set("r", placing.number(radius.value()))
        else:
            element.set("cx", _number(gradient.center.x, 8))
            element.set("cy", _number(gradient.center.y, 8))
            element.set("r", "1")
            _set_matrix(element, "gradientTransform", to_box)
    _add_stops(element, gradient)
    return element


def _reach(mut low: Point, mut high: Point, p: Point):
    """Widen the box from `low` to `high` to hold `p`."""
    low = Point(min(low.x, p.x), min(low.y, p.y))
    high = Point(max(high.x, p.x), max(high.y, p.y))


def _ink_bounds(mem: MemorySurface) -> Optional[Tuple[Int, Int, Int, Int]]:
    """The box round every pixel of `mem` that isn't wholly transparent, as
    `(x, y, width, height)`; none if they all are."""
    var x0 = mem.width
    var x1 = -1
    var y0 = mem.height
    var y1 = -1
    for y in range(mem.height):
        var row = y * mem.width * 4 + 3
        var left = 0
        while left < mem.width and mem.data[row + left * 4] == 0:
            left += 1
        if left == mem.width:
            continue
        var right = mem.width - 1
        while mem.data[row + right * 4] == 0:
            right -= 1
        x0 = min(x0, left)
        x1 = max(x1, right)
        y0 = min(y0, y)
        y1 = y
    if x1 < 0:
        return None
    return (x0, y0, x1 - x0 + 1, y1 - y0 + 1)
