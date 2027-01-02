from std.math import inf, max, min
from create.math import PI, TAU, Number, Point, Transform, Vector
from .arc import Arc
from .bezier import Bezier, _INTERSECT_PRECISION
from .capsule import Capsule
from .circle import Circle
from .ellipse import Ellipse
from .fill_rule import FillRule
from .geometry import Geometry
from .line import Line
from .path import Path
from .polygon import Polygon
from .rectangle import Rectangle
from .sector import Sector
from .region import Region
from ._region_tests import _RegionTests
from .spline import Spline
from .triangle import Triangle
from ._fillet import (
    _SHARP,
    _Turn,
    convex_rounded_corners,
    rounded_corners,
    rounded_sector_corners,
)
from ._apart import _apart
from ._measure import _measure
from ._outline import _Outline, _Segment, _arc, _line
from ._rings import (
    _Rings,
    _closest_point,
    _contains_arc,
    _contains_line,
    _contains_point,
    _edges,
    _holds_strictly,
    _mean_start,
    _rim,
)
from ._shared import _closed_outline


def _write_path[W: Writer](mut writer: W, outline: _Outline):
    """`outline` as the `Path` that builds it."""
    writer.write("Path(", outline.start, ")")
    outline.write_pieces(writer)


def _holds_circle(region: _Rings, c: Circle) -> Bool:
    """Whether `region` holds the whole of `c`: its circle inside, and no
    rim piece strictly inside it."""
    var outline = Arc(c.position, c._radius(), 0.0, TAU)
    if not _contains_arc(region, outline):
        return False
    for p in _rim(region, [], [outline]):
        if p.distance_squared(c.position) < c._radius() * c._radius():
            return False
    return True


struct Shape(Copyable, Equatable, Movable, Region, Writable, _RegionTests):
    """The free-form shape, whose outlines mix straight lines and curves,
    and may have holes: a letter, a keyhole, a ring with a cut-out. `add`,
    `with`, `outlines`, `pieces`, `is_empty`, `merge`, `xor`, `subtract`,
    `clip`, `cut`, `area`, `bounds`,
    `center`, `closest_point`, `contains`, `intersects`, `move_to`,
    `move_by`, `rotate`, `scale`.

    An outline is built as a `Path` and closed into a shape, and more
    outlines are added to it, so the calls chain:

    ```mojo
    var tab = (
        Path((-50, 0))  # an outline begun at a point
        .line_to((50, 0))
        .line_to((50, 40))
        .bezier_to((50, 90), (-50, 90), (-50, 40))
        .close()
    )
    var ring = Shape(Circle((0, 0), 80)).add(Circle((0, 0), 40))
    ```

    It holds any number of outlines. **Every outline is closed**: a
    straight edge runs from its last point back to its first, as a
    `Polygon`'s does. Where outlines overlap or cross, its `fill_rule()`
    decides what is inside: under `FillRule.EVEN_ODD`, the default, an
    outline inside another is a hole.

    `Shape(geometry)` makes one of any shape or curve, a `Path` included,
    and `add` adds one to it, so shapes combine into one: a circle with a
    square added inside it is a ring with a square hole.

    It is a `Region`. Its tests (`contains`, `closest_point`, `area`,
    `center`, `intersects`) follow each curve flattened to within 1e-4 of its
    own size, as `Polygon.contains` follows a curve, so a point grazing a
    curved edge is decided only that closely. `bounds` is exact.
    """

    var _outlines: List[_Outline]
    var _flat: _Rings
    """The outlines flattened, kept up to date by every call that changes
    them, for the tests to read, with the fill rule: the one place it is
    kept, so drawing and the tests can't disagree on it."""

    def __init__(out self, *, fill_rule: FillRule = FillRule.EVEN_ODD):
        """An empty shape, with no outlines: it holds no points."""
        self._outlines = List[_Outline]()
        self._flat = _Rings(even_odd=fill_rule == FillRule.EVEN_ODD)

    def __init__[
        G: Geometry
    ](out self, shape: G, *, fill_rule: FillRule = FillRule.EVEN_ODD):
        """`shape`, any shape or curve, as a shape: a shape's outline
        exactly, rounded corners as arcs and an ellipse as four Béziers, and
        a curve, a `Path` included, as one outline closed back to its start
        by a straight edge. Another `Shape` keeps its outlines, but takes
        `fill_rule`.

        `fill_rule` is `FillRule.EVEN_ODD` by default, as for every shape, so
        a shape added to it later makes a hole. A `Polygon` that crosses
        itself, such as a five-pointed star drawn as one outline, then has a
        hole where it crosses: pass `fill_rule=FillRule.NONZERO` to keep it
        solid, as the polygon is."""
        self = Self(fill_rule=fill_rule)
        self._add_geometry(shape)

    def __eq__(self, other: Shape) -> Bool:
        return (
            self.fill_rule() == other.fill_rule()
            and self._outlines == other._outlines
        )

    def __ne__(self, other: Shape) -> Bool:
        return not (self == other)

    def write_to[W: Writer](self, mut writer: W):
        """The calls that build it: its first outline as the `Path` that
        outlines it, and each other one added, such as
        `Shape(Path(…).line_to(…)).add(Path(…).bezier_to(…))`.
        A quadratic and an arc are kept as the cubic Béziers they make, so
        they print as `bezier_to`: the printed calls build the same shape,
        though not always from the same calls."""
        var rule = self.fill_rule() != FillRule.EVEN_ODD
        writer.write("Shape(")
        if len(self._outlines) > 0:
            _write_path(writer, self._outlines[0])
            if rule:
                writer.write(", ")
        if rule:
            writer.write("fill_rule=", self.fill_rule())
        writer.write(")")
        for i in range(1, len(self._outlines)):
            writer.write(".add(")
            _write_path(writer, self._outlines[i])
            writer.write(")")

    def add[G: Geometry](self, other: G) -> Self:
        """It with `other`, any shape or curve, a `Path` included, added
        after its own outlines, converted as `Shape(other)` converts it,
        under this shape's own fill rule; this one is unchanged. An outline
        added inside one of this shape's is a hole under
        `FillRule.EVEN_ODD`."""
        var shape = self.copy()
        shape._add_geometry(other)
        return shape^

    def `with`(self, *, fill_rule: Optional[FillRule] = None) -> Self:
        """A copy with `fill_rule` changed; left out, it keeps its own."""
        var shape = self.copy()
        if fill_rule:
            shape._flat.even_odd = fill_rule.value() == FillRule.EVEN_ODD
        return shape^

    def fill_rule(self) -> FillRule:
        """What the outlines enclose where they overlap: `FillRule.EVEN_ODD`
        or `FillRule.NONZERO`. Change it with `with(fill_rule=)`."""
        if self._flat.even_odd:
            return FillRule.EVEN_ODD
        return FillRule.NONZERO

    def _add_geometry[G: Geometry](mut self, g: G):
        """Add `g`'s outline as new outlines; see `Shape(shape)`."""
        comptime if G == Path:
            self._add_outline(rebind[Path](g)._outline)
        elif G == Shape:
            for outline in rebind[Shape](g)._outlines:
                self._add_outline(outline)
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
                    s._radius(),
                    s.start_angle,
                    s.sweep_angle,
                    s.corner_radius,
                )
            )
        elif G == Circle:
            var c = rebind[Circle](g)
            var r = c._radius()
            self._begin_at(c.position + Vector(r, 0.0))
            self._arc_to(c.position, TAU)
        elif G == Ellipse:
            var e = rebind[Ellipse](g)
            var t = Transform(
                translation=Vector(e.position),
                rotation=e.rotation,
                scale_x=e._width() / 2.0,
                scale_y=e._height() / 2.0,
            )
            var curves = List[Bezier]()
            for c in Arc(Point(0.0, 0.0), 1.0, 0.0, TAU).to_beziers():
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
            if c._radius() <= 0.0:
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
            var curves = a.to_beziers()
            if len(curves) == 0:
                self._begin_at(a.at(0.0))
            else:
                self._add_curves(curves)
        elif G == Spline:
            ref spline = rebind[Spline](g)
            var curves = spline.to_beziers()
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

    def _begin_at(mut self, start: Point):
        self._outlines.append(_Outline(start))
        self._flat.begin_loop(start)

    def _arc_to(mut self, center: Point, sweep_angle: Float64):
        var start = self._outlines[len(self._outlines) - 1].end()
        for segment in _arc(start, center, sweep_angle):
            self._add(segment)

    def _line_to(mut self, end: Point):
        var start = self._outlines[len(self._outlines) - 1].end()
        self._add(_line(start, end))

    def _add(mut self, segment: _Segment):
        """Add `segment` to the last outline, and its flattening to
        `_flat`: its end alone if straight, else points within
        `_INTERSECT_PRECISION` of its own size, its start (already there)
        left out."""
        self._outlines[len(self._outlines) - 1].segments.append(segment)
        if segment.straight:
            self._flat.append_point(segment.curve.end)
            return
        var points = segment.curve.to_points(
            tolerance=_INTERSECT_PRECISION * segment.curve._size()
        )
        for i in range(1, len(points)):
            self._flat.append_point(points[i])

    def _add_outline(mut self, outline: _Outline):
        """Add a copy of `outline`."""
        self._begin_at(outline.start)
        for segment in outline.segments:
            self._add(segment)

    # What it is.

    def is_empty(self) -> Bool:
        """Whether it has no outlines, as the part of a `cut` with nothing in
        it, or a `clip` of two shapes that don't overlap, has none."""
        return len(self._outlines) == 0

    def outlines(self) -> List[Path]:
        """Its outlines, in the order they were added, each as the `Path` it
        was built as. The straight edge closing each one from its end back to
        its start is left out. `Path.to_beziers` gives the lines and curves an
        outline is made of, and adding every outline to an empty shape with the
        same `fill_rule` builds this shape again."""
        var paths = List[Path](capacity=len(self._outlines))
        for outline in self._outlines:
            paths.append(Path(outline.start))
            paths[len(paths) - 1]._outline = outline.copy()
        return paths^

    def pieces(self) -> List[Shape]:
        """Its separate pieces, each a shape of its own with the holes in it:
        the parts that can't be reached from each other without leaving the
        shape. Pieces that only touch at a corner are separate. What covers no
        room, such as an outline that runs along a line and back, is left out.

        ```mojo
        # In `update`, with a `plank: Shape` and a `saw: Path` field: the parts
        # above the cut, each able to fall on its own.
        for part in self.plank.cut(self.saw)[0].pieces():
            canvas.draw(part)
        ```

        Together they cover what this shape does, by its fill rule, so where
        its outlines cross or overlap, the pieces' run round the whole. A corner
        where two edges cross is found as `merge` finds it."""
        return _apart(self)

    def area(self) -> Float64:
        """How much room it encloses, holes taken out, by its fill rule;
        within the flattening of its curves."""
        return _measure(self._flat).area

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
        var center = _measure(self._flat).center()
        return center.value() if center else _mean_start(self._flat)

    def closest_point(self, p: Point) -> Point:
        """`p` itself when inside, else the nearest point on an outline. A
        shape with no outlines has no points, and returns `p`."""
        return _closest_point(self._flat, p)

    def distance(self, p: Point) -> Float64:
        """How far `p` is from it: 0 inside. Infinite from a shape with no
        outlines, which has no points."""
        if len(self._outlines) == 0:
            return inf[DType.float64]()
        return p.distance(self.closest_point(p))

    def contains(self, p: Point) -> Bool:
        """Whether `p` is inside, by the shape's fill rule, its outlines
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
        if c._radius() <= 0.0:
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
            outline = outline.mapped(t)
        for ref p in shape._flat.points:
            p = t.apply(p)
        return shape^
