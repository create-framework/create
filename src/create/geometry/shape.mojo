from std.math import max, min
from std.reflection import SourceLocation, call_location
from create._stop import _stop
from create.math import PI, TAU, Number, Point, Transform, Vector
from .arc import Arc
from .curve import Curve
from .bezier import Bezier, _INTERSECT_PRECISION, _curve_segments
from .capsule import Capsule
from .circle import Circle
from .ellipse import Ellipse
from .fill_rule import FillRule
from .geometry import Geometry
from .line import Line
from .polygon import Polygon
from .rectangle import Rectangle
from .sector import Sector
from .region import Region
from .spline import Spline
from .triangle import Triangle
from ._fillet import (
    _SHARP,
    _Turn,
    convex_rounded_corners,
    rounded_corners,
    rounded_sector_corners,
)
from ._overlap import _shapes_overlap
from ._rings import (
    _Rings,
    _area,
    _centroid,
    _closest_point,
    _contains_arc,
    _contains_line,
    _contains_point,
    _edges,
    _holds_strictly,
    _rim,
)
from ._shared import _closed_outline


def _holds_circle(region: _Rings, c: Circle) -> Bool:
    """Whether `region` holds the whole of `c`: its circle inside, and no
    rim piece strictly inside it."""
    var outline = Arc(c.position, c.radius, 0.0, TAU)
    if not _contains_arc(region, outline):
        return False
    for p in _rim(region, [], [outline]):
        if p.distance_squared(c.position) < c.radius * c.radius:
            return False
    return True


struct _Segment(Copyable, Equatable, ImplicitlyCopyable, Movable):
    """One piece of an outline, as the cubic Bézier it is: a straight one
    has its controls at its ends, and `straight` says so, so it flattens
    to its end alone and prints as `line_to`."""

    var curve: Bezier
    var straight: Bool

    def __init__(out self, curve: Bezier, straight: Bool):
        self.curve = curve
        self.straight = straight

    def __eq__(self, other: _Segment) -> Bool:
        return self.curve == other.curve and self.straight == other.straight

    def __ne__(self, other: _Segment) -> Bool:
        return not (self == other)


struct _Outline(Copyable, Equatable, Movable):
    """One closed outline: its first point and the segments after it, each
    starting where the last ends. A straight edge closes it from the last
    segment's end back to `start`."""

    var start: Point
    var segments: List[_Segment]

    def __init__(out self, start: Point):
        self.start = start
        self.segments = List[_Segment]()

    def __eq__(self, other: _Outline) -> Bool:
        return self.start == other.start and self.segments == other.segments

    def __ne__(self, other: _Outline) -> Bool:
        return not (self == other)

    def end(self) -> Point:
        """Where the next segment starts."""
        if len(self.segments) == 0:
            return self.start
        return self.segments[len(self.segments) - 1].curve.end


comptime _NEEDS_OUTLINE = (
    "needs an outline to add to: begin one with Shape(start) or begin_at,"
    " got an empty shape"
)


struct Shape(Copyable, Equatable, Movable, Region, Writable):
    """The free-form shape, whose outlines mix straight lines and curves,
    and may have holes: a letter, a keyhole, a ring with a cut-out. `begin_at`,
    `line_to`, `quadratic_to`, `bezier_to`, `arc_to`, `lines_to`,
    `beziers_to`, `add`, `with`, `area`, `bounds`, `center`,
    `closest_point`, `contains`, `overlaps`, `move_to`, `move_by`,
    `rotate`, `scale`.

    A shape is built a piece at a time, each call returning a new shape with
    the piece added, so the calls chain:

    ```mojo
    var tab = (
        Shape((-50, 0))  # an outline begun at a point
        .line_to((50, 0))
        .line_to((50, 40))
        .bezier_to((50, 90), (-50, 90), (-50, 40))
    )
    ```

    It holds any number of outlines, each begun with `Shape(start)` or
    `begin_at`. **Every outline is closed**: a straight edge runs from its
    last point back to its first, as a `Polygon`'s does, so there is no
    open outline. Where outlines overlap or cross, its `fill_rule` decides
    what is inside: under `FillRule.EVEN_ODD`, the default, an outline
    inside another is a hole.

    `Shape(geometry)` makes one of any shape or curve, and `add` adds one
    to it, so shapes combine into one: a circle with a square added inside
    it is a ring with a square hole.

    It is a `Region`. Its tests (`contains`, `closest_point`, `area`,
    `center`, `overlaps`) follow each curve flattened to within 1e-4 of its
    own size, as `Polygon.contains` follows a curve, so a point grazing a
    curved edge is decided only that closely. `bounds` is exact.

    Each call copies the shape, so building one of many pieces a piece at a
    time costs more the longer it gets: add a list of them at once with
    `lines_to` or `beziers_to` instead.
    """

    var fill_rule: FillRule
    """What the outlines enclose where they overlap: `FillRule.EVEN_ODD`
    or `FillRule.NONZERO`."""
    var _outlines: List[_Outline]
    var _flat: _Rings
    """The outlines flattened, kept up to date by every call that changes
    them, for the tests to read."""

    def __init__(out self, *, fill_rule: FillRule = FillRule.EVEN_ODD):
        """An empty shape, with no outlines: it holds no points."""
        self.fill_rule = fill_rule
        self._outlines = List[_Outline]()
        self._flat = _Rings(even_odd=fill_rule == FillRule.EVEN_ODD)

    def __init__(
        out self, start: Point, *, fill_rule: FillRule = FillRule.EVEN_ODD
    ):
        """A shape with one outline begun at `start`, for the calls after it
        to add to."""
        self = Self(fill_rule=fill_rule)
        self._begin_at(start)

    def __init__[
        G: Geometry
    ](out self, shape: G, *, fill_rule: FillRule = FillRule.EVEN_ODD):
        """`shape`, any shape or curve, as a shape: a shape's outline
        exactly, rounded corners as arcs and an ellipse as four Béziers, and
        a curve as one outline closed back to its start by a straight edge.
        Another `Shape` keeps its outlines, but takes `fill_rule`.

        `fill_rule` is `FillRule.EVEN_ODD` by default, as for every shape, so
        a shape added to it later makes a hole. A `Polygon` that crosses
        itself, such as a five-pointed star drawn as one outline, then has a
        hole where it crosses: pass `fill_rule=FillRule.NONZERO` to keep it
        solid, as the polygon is."""
        self = Self(fill_rule=fill_rule)
        self._add_geometry(shape)

    def __eq__(self, other: Shape) -> Bool:
        return (
            self.fill_rule == other.fill_rule
            and self._outlines == other._outlines
        )

    def __ne__(self, other: Shape) -> Bool:
        return not (self == other)

    def write_to[W: Writer](self, mut writer: W):
        """The calls that build it, such as
        `Shape(Point(0.0, 0.0)).line_to(Point(10.0, 0.0))`. A quadratic and
        an arc are kept as the cubic Béziers they make, so they print as
        `bezier_to`: the printed calls build the same shape, though not
        always from the same calls."""
        var rule = self.fill_rule != FillRule.EVEN_ODD
        writer.write("Shape(")
        if len(self._outlines) > 0:
            writer.write(self._outlines[0].start)
            if rule:
                writer.write(", ")
        if rule:
            writer.write("fill_rule=", self.fill_rule)
        writer.write(")")
        for i in range(len(self._outlines)):
            ref outline = self._outlines[i]
            if i > 0:
                writer.write(".begin_at(", outline.start, ")")
            for segment in outline.segments:
                if segment.straight:
                    writer.write(".line_to(", segment.curve.end, ")")
                else:
                    writer.write(
                        ".bezier_to(",
                        segment.curve.control1,
                        ", ",
                        segment.curve.control2,
                        ", ",
                        segment.curve.end,
                        ")",
                    )

    # Building: each public call checks there is an outline to add to,
    # then adds to a copy through its `_` twin.

    def begin_at(self, start: Point) -> Self:
        """It with a new outline begun at `start`, for the calls after it
        to add to; this one is unchanged."""
        var shape = self.copy()
        shape._begin_at(start)
        return shape^

    @always_inline
    def line_to(self, end: Point) -> Self:
        """It with a straight line from the current point to `end`; this
        one is unchanged. Stops the program on a shape with no outline."""
        self._needs_outline("Shape.line_to", call_location())
        return self._with_line_to(end)

    @always_inline
    def quadratic_to(self, control: Point, end: Point) -> Self:
        """It with a quadratic Bézier from the current point to `end`,
        pulled towards `control`; this one is unchanged. Kept as the cubic
        Bézier that traces the same curve. Stops the program on a shape with
        no outline."""
        self._needs_outline("Shape.quadratic_to", call_location())
        return self._with_quadratic_to(control, end)

    @always_inline
    def bezier_to(self, control1: Point, control2: Point, end: Point) -> Self:
        """It with a cubic Bézier from the current point to `end`, shaped
        by `control1` and `control2` as a `Bezier` is; this one is
        unchanged. Stops the program on a shape with no outline."""
        self._needs_outline("Shape.bezier_to", call_location())
        return self._with_bezier_to(control1, control2, end)

    @always_inline
    def arc_to(self, center: Point, sweep_angle: Number) -> Self:
        """It with an arc from the current point round the circle about
        `center` through it, by `sweep_angle` radians: counter-clockwise if
        positive, clockwise if negative. A sweep of more than a whole turn
        either way is a whole turn, as for an `Arc`. This one is unchanged.
        Kept as the Béziers `Arc.beziers` makes; a current point at
        `center`, or a sweep of 0, adds nothing. Stops the program on a
        shape with no outline."""
        self._needs_outline("Shape.arc_to", call_location())
        return self._with_arc_to(center, Float64(sweep_angle))

    @always_inline
    def lines_to(self, points: List[Point]) -> Self:
        """It with a straight line to each of `points` in turn, from the
        current point; this one is unchanged. One call for many lines, so
        a long outline isn't copied once for each. Stops the program on a
        shape with no outline."""
        self._needs_outline("Shape.lines_to", call_location())
        return self._with_lines_to(points)

    @always_inline
    def beziers_to(self, beziers: List[Bezier]) -> Self:
        """It with each of `beziers` in turn, from the current point; this
        one is unchanged. Where one doesn't start at the current point, a
        straight line joins them, as one closes an outline. One call for
        many curves, such as `spline.beziers()`, so a long outline isn't
        copied once for each. Stops the program on a shape with no
        outline."""
        self._needs_outline("Shape.beziers_to", call_location())
        return self._with_beziers_to(beziers)

    def _with_line_to(self, end: Point) -> Self:
        var shape = self.copy()
        shape._line_to(end)
        return shape^

    def _with_quadratic_to(self, control: Point, end: Point) -> Self:
        var shape = self.copy()
        var start = shape._outlines[len(shape._outlines) - 1].end()
        shape._add(
            _Segment(
                Bezier(
                    start,
                    start + (control - start) * (2.0 / 3.0),
                    end + (control - end) * (2.0 / 3.0),
                    end,
                ),
                False,
            )
        )
        return shape^

    def _with_bezier_to(
        self, control1: Point, control2: Point, end: Point
    ) -> Self:
        var shape = self.copy()
        var start = shape._outlines[len(shape._outlines) - 1].end()
        shape._add(_Segment(Bezier(start, control1, control2, end), False))
        return shape^

    def _with_arc_to(self, center: Point, sweep_angle: Float64) -> Self:
        var shape = self.copy()
        shape._arc_to(center, sweep_angle)
        return shape^

    def _with_lines_to(self, points: List[Point]) -> Self:
        var shape = self.copy()
        for p in points:
            shape._line_to(p)
        return shape^

    def _with_beziers_to(self, beziers: List[Bezier]) -> Self:
        var shape = self.copy()
        for curve in beziers:
            if shape._outlines[len(shape._outlines) - 1].end() != curve.start:
                shape._line_to(curve.start)
            shape._add(_Segment(curve, False))
        return shape^

    def add[G: Geometry](self, other: G) -> Self:
        """It with `other`, any shape or curve, a `Path` included, added
        after its own outlines, converted as `Shape(other)` converts it, under
        this shape's own `fill_rule`; this one is unchanged. An outline added inside one
        of this shape's is a hole under `FillRule.EVEN_ODD`."""
        var shape = self.copy()
        shape._add_geometry(other)
        return shape^

    def `with`(self, *, fill_rule: Optional[FillRule] = None) -> Self:
        """A copy with `fill_rule` changed; left out, it keeps its own."""
        var shape = self.copy()
        if fill_rule:
            shape.fill_rule = fill_rule.value()
            shape._flat.even_odd = shape.fill_rule == FillRule.EVEN_ODD
        return shape^

    def _add_geometry[G: Geometry](mut self, g: G):
        """Add `g`'s outline as new outlines; see `Shape(shape)`."""
        comptime if G == Shape:
            for outline in rebind[Shape](g)._outlines:
                self._begin_at(outline.start)
                for segment in outline.segments:
                    self._add(segment)
        elif G == Rectangle:
            var r = rebind[Rectangle](g)
            var radius = r._radius()
            if radius > 0.0:
                self._add_turns(
                    convex_rounded_corners(
                        r._inner()._points(), r._points(), radius
                    )
                )
            else:
                self._add_corners(r._points())
        elif G == Triangle:
            var t = rebind[Triangle](g)
            var radius = t._radius()
            if radius > 0.0:
                self._add_turns(
                    convex_rounded_corners(
                        t._inner()._points(), t._points(), radius
                    )
                )
            else:
                self._add_corners(t._points())
        elif G == Polygon:
            ref p = rebind[Polygon](g)
            self._add_turns(rounded_corners(p.vertices, p.corner_radius))
        elif G == Sector:
            var s = rebind[Sector](g)
            self._add_turns(
                rounded_sector_corners(
                    s.position,
                    max(s.radius, 0.0),
                    s.start_angle,
                    s.sweep_angle,
                    s.corner_radius,
                )
            )
        elif G == Circle:
            var c = rebind[Circle](g)
            var r = max(c.radius, 0.0)
            self._begin_at(c.position + Vector(r, 0.0))
            self._arc_to(c.position, TAU)
        elif G == Ellipse:
            var e = rebind[Ellipse](g)
            var t = Transform(
                translation=Vector(e.position),
                rotation=e.rotation,
                scale_x=max(e.width, 0.0) / 2.0,
                scale_y=max(e.height, 0.0) / 2.0,
            )
            var curves = List[Bezier]()
            for c in Arc(Point(0.0, 0.0), 1.0, 0.0, TAU).beziers():
                curves.append(
                    Bezier(
                        t.apply(c.start),
                        t.apply(c.control1),
                        t.apply(c.control2),
                        t.apply(c.end),
                    )
                )
            self._add_curves(curves)
        elif G == Capsule:
            var c = rebind[Capsule](g)
            if c.radius <= 0.0:
                self._begin_at(c.start)
                self._line_to(c.end)
            else:
                # Counter-clockwise: a side, the cap about `end`, the other
                # side, the cap about `start`.
                var sides = c._sides()
                self._begin_at(sides[0].start)
                self._line_to(sides[0].end)
                self._arc_to(c.end, PI)
                self._line_to(sides[1].end)
                self._arc_to(c.start, PI)
        elif G == Line:
            var l = rebind[Line](g)
            self._begin_at(l.start)
            self._line_to(l.end)
        elif G == Bezier:
            self._add_curves([rebind[Bezier](g)])
        elif G == Arc:
            var a = rebind[Arc](g)
            var curves = a.beziers()
            if len(curves) == 0:
                self._begin_at(a.at(0.0))
            else:
                self._add_curves(curves)
        elif G == Spline:
            ref spline = rebind[Spline](g)
            var curves = spline.beziers()
            if len(curves) > 0:
                self._add_curves(curves)
            elif len(spline.points) > 0:
                self._begin_at(spline.points[0])
        else:
            comptime assert (
                False
            ), "a Shape is made from the library's shapes and curves"

    def _add_corners[N: Int](mut self, corners: Array[Point, N]):
        """A new outline through `corners`, each sharp."""
        self._begin_at(corners[0])
        for i in range(1, N):
            self._line_to(corners[i])

    def _add_turns(mut self, turns: List[_Turn]):
        """A new outline through `turns`: each sharp corner a point, each
        arc followed exactly, joined by straight lines."""
        if len(turns) == 0:
            return
        self._begin_at(turns[0].first())
        for i in range(len(turns)):
            ref t = turns[i]
            var at = self._outlines[len(self._outlines) - 1].end()
            # An arc ends a rounding error from where the next turn begins,
            # both found through `cos` and `sin`: no edge joins those.
            var gap = t.first().distance(at)
            if i > 0 and gap > 1e-12 * (1.0 + abs(at.x) + abs(at.y)):
                self._line_to(t.first())
            if t.kind != _SHARP:
                self._arc_to(t.center, t.sweep)

    def _add_curves(mut self, curves: List[Bezier]):
        """A new outline along `curves`, from the first's start."""
        self._begin_at(curves[0].start)
        for c in curves:
            if self._outlines[len(self._outlines) - 1].end() != c.start:
                self._line_to(c.start)
            self._add(_Segment(c, False))

    @always_inline
    def _needs_outline(self, subject: StaticString, at: SourceLocation):
        if len(self._outlines) == 0:
            _stop(subject, _NEEDS_OUTLINE, at)

    def _begin_at(mut self, start: Point):
        self._outlines.append(_Outline(start))
        self._flat.begin_loop(start)

    def _arc_to(mut self, center: Point, sweep_angle: Float64):
        var start = self._outlines[len(self._outlines) - 1].end()
        var arc = Arc(
            center,
            start.distance(center),
            (start - center).angle(),
            sweep_angle,
        )
        for curve in arc.beziers():
            # Each starts exactly where the last ended, which `cos` and `sin`
            # would miss by a rounding error.
            var first = self._outlines[len(self._outlines) - 1].end()
            self._add(
                _Segment(
                    Bezier(first, curve.control1, curve.control2, curve.end),
                    False,
                )
            )

    def _line_to(mut self, end: Point):
        var start = self._outlines[len(self._outlines) - 1].end()
        self._add(_Segment(Bezier(start, start, end, end), True))

    def _add(mut self, segment: _Segment):
        """Add `segment` to the last outline, and its flattening to
        `_flat`: its end alone if straight, else points within
        `_INTERSECT_PRECISION` of its own size, its start (already there)
        left out."""
        self._outlines[len(self._outlines) - 1].segments.append(segment)
        if segment.straight:
            self._flat.append_point(segment.curve.end)
            return
        var points = segment.curve.flatten(
            _INTERSECT_PRECISION * segment.curve._size()
        )
        for i in range(1, len(points)):
            self._flat.append_point(points[i])

    # What it is.

    def area(self) -> Float64:
        """How much room it encloses, holes taken out, by its `fill_rule`;
        within the flattening of its curves."""
        return _area(self._flat)

    def bounds(self) -> Rectangle:
        """The tightest axis-aligned rectangle around its outlines, exactly:
        around the curves, not their control points. A zero-size one at the
        origin for no outlines."""
        if len(self._outlines) == 0:
            return Rectangle(Point(0.0, 0.0), 0.0, 0.0)
        var lo = self._outlines[0].start
        var hi = lo
        for outline in self._outlines:
            lo = Point(min(lo.x, outline.start.x), min(lo.y, outline.start.y))
            hi = Point(max(hi.x, outline.start.x), max(hi.y, outline.start.y))
            for segment in outline.segments:
                var b = segment.curve.bounds()
                var half = Vector(b.width / 2.0, b.height / 2.0)
                var low = b.position - half
                var high = b.position + half
                lo = Point(min(lo.x, low.x), min(lo.y, low.y))
                hi = Point(max(hi.x, high.x), max(hi.y, high.y))
        return Rectangle(lo.lerp(hi, 0.5), hi.x - lo.x, hi.y - lo.y)

    def center(self) -> Point:
        """The centroid of the area it encloses, holes taken out; with no
        area, the mean of its flattened points (the origin for none)."""
        return _centroid(self._flat)

    def closest_point(self, p: Point) -> Point:
        """`p` itself when inside, else the nearest point on an outline. A
        shape with no outlines has no points, and returns `p`."""
        return _closest_point(self._flat, p)

    def contains(self, p: Point) -> Bool:
        """Whether `p` is inside, by the shape's `fill_rule`, its outlines
        included."""
        return _contains_point(self._flat, p)

    # As for `Polygon`: a shape holds a shape when it holds the shape's
    # outline, and no rim piece strictly inside the shape has the outside
    # along it, so a shape round a hole or bridging a notch isn't held.
    def contains(self, l: Line) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside,
        its boundary included, within the flattening of the shape's curves.
        Rounded corners count."""
        return _contains_line(self._flat, l)

    def contains[C: Curve](self, curve: C) -> Bool:
        """Whether the whole of `curve` (an `Arc`, `Bezier` or `Spline`) is
        inside: every segment of it flattened to within 1e-4 of its size,
        as `intersects` follows it, so a curve grazing the edge from inside
        is decided only that closely."""
        for segment in _curve_segments(curve):
            if not self.contains(segment):
                return False
        return True

    def contains(self, r: Rectangle) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside,
        its boundary included, within the flattening of the shape's curves.
        Rounded corners count."""
        if r._radius() > 0.0:
            return self.contains(r._outline())
        var outline = _closed_outline(r._points())
        if not self._holds_outline(outline, []):
            return False
        for p in _rim(self._flat, outline, []):
            if r._holds_strictly(p):
                return False
        return True

    def contains(self, t: Triangle) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside,
        its boundary included, within the flattening of the shape's curves.
        Rounded corners count."""
        if t._radius() > 0.0:
            return self.contains(t._outline())
        var outline = _closed_outline(t._points())
        if not self._holds_outline(outline, []):
            return False
        for p in _rim(self._flat, outline, []):
            if t._holds_strictly(p):
                return False
        return True

    def contains(self, c: Circle) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside,
        its boundary included, within the flattening of the shape's curves.
        Rounded corners count."""
        return _holds_circle(self._flat, c)

    def contains(self, s: Sector) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside,
        its boundary included, within the flattening of the shape's curves.
        Rounded corners count."""
        if s._is_rounded():
            return self.contains(s._outline())
        var radii = s._radii()
        var outline: List[Line] = [radii[0], radii[1]]
        if not self._holds_outline(outline, [s.arc()]):
            return False
        for p in _rim(self._flat, outline, [s.arc()]):
            if s._holds_strictly(p):
                return False
        return True

    def contains(self, other: Polygon) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside,
        its boundary included, within the flattening of the shape's curves.
        Rounded corners count."""
        if other._is_rounded():
            return self.contains(other._outline())
        var outline = other._edges()
        if not self._holds_outline(outline, []):
            return False
        for p in _rim(self._flat, outline, []):
            if other._holds_strictly(p):
                return False
        return True

    def contains(self, e: Ellipse) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside,
        its boundary included, within the flattening of the shape's curves.
        Rounded corners count."""
        # With `e` mapped onto the unit circle, the shape mapped alike is
        # still one, its flattening with it.
        if e._is_flat():
            return self.contains(e._segment())
        var unit = self._flat.copy()
        for i in range(len(unit.points)):
            unit.points[i] = e._to_unit(unit.points[i])
        return _holds_circle(unit, Circle(Point(0.0, 0.0), 1.0))

    def contains(self, c: Capsule) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside,
        its boundary included, within the flattening of the shape's curves.
        Rounded corners count."""
        if c.radius <= 0.0:
            return self.contains(c._spine())
        var sides = c._sides()
        var caps = c._caps()
        if not self._holds_outline(sides, caps):
            return False
        for p in _rim(self._flat, sides, caps):
            if c._holds_strictly(p):
                return False
        return True

    def contains(self, other: Shape) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside,
        its boundary included, within the flattening of the shape's curves.
        Rounded corners count."""
        var outline = _edges(other._flat)
        if not self._holds_outline(outline, []):
            return False
        for p in _rim(self._flat, outline, []):
            if _holds_strictly(other._flat, p):
                return False
        return True

    def _holds_outline(self, lines: List[Line], arcs: List[Arc]) -> Bool:
        """Whether every one of `lines` and `arcs` is inside."""
        for l in lines:
            if not _contains_line(self._flat, l):
                return False
        for a in arcs:
            if not _contains_arc(self._flat, a):
                return False
        return True

    def overlaps[S: Region](self, other: S) -> Bool:
        """Whether this and `other` share any point, their boundaries
        included: shapes that only touch overlap, and a shape wholly inside
        a hole doesn't. Symmetric: `other.overlaps(self)` gives the same
        answer."""
        return _shapes_overlap(self, other)

    # Moving it.

    def move_by(self, delta: Vector) -> Self:
        """It moved by `delta`; this one is unchanged."""
        return self._mapped(Transform(translation=delta))

    def rotate(self, angle: Number, *, about: Point) -> Self:
        """It turned by `angle` radians, counter-clockwise, about `about`;
        this one is unchanged."""
        var around = Vector(about)
        return self._mapped(
            Transform(translation=around - around.rotate(angle), rotation=angle)
        )

    def scale(self, factor: Number, *, about: Point) -> Self:
        """It scaled evenly by `factor` about `about`: its outlines, and
        their distance from `about`. A factor below 0 scales as 0,
        collapsing it onto `about`; this one is unchanged."""
        var f = max(Float64(factor), 0.0)
        return self._mapped(
            Transform(translation=Vector(about) * (1.0 - f), scale=f)
        )

    def _mapped(self, t: Transform) -> Self:
        """Every point mapped by `t`, the flattening with them: `t` keeps
        straight lines straight, so the flattened curves stay as close to
        the mapped ones, scaled with them."""
        var shape = self.copy()
        for ref outline in shape._outlines:
            outline.start = t.apply(outline.start)
            for ref segment in outline.segments:
                ref c = segment.curve
                c = Bezier(
                    t.apply(c.start),
                    t.apply(c.control1),
                    t.apply(c.control2),
                    t.apply(c.end),
                )
        for ref p in shape._flat.points:
            p = t.apply(p)
        return shape^
