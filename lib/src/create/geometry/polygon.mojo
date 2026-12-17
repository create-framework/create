from std.math import min, max
from create.math import PI, TAU, Number, Point, Vector
from create.math import OptionalNumber
from ._fillet import rounded_vertices
from .bezier import _curve_segments
from ._overlap import _shapes_overlap
from .curve import Curve
from .region import Region
from ._shared import _FILLET_STEP, _closed_outline
from ._rings import (
    _Edges,
    _boundary_meets,
    _closest_point,
    _contains_arc,
    _contains_line,
    _contains_point,
    _edges,
    _holds_strictly,
    _pieces,
    _rim,
    _winding,
    _wound_beside,
)
from .arc import Arc
from .capsule import Capsule
from .circle import Circle
from .ellipse import Ellipse, _UNIT_CIRCLE
from .line import Line
from .shape import Shape
from .rectangle import Rectangle
from .sector import Sector
from .triangle import Triangle


struct Polygon(Copyable, Equatable, Movable, Region, Writable, _Edges):
    """A polygon through `vertices`, in order, closed back to the first:
    `regular`, `star`, `center`, `area`, `bounds`, `closest_point`, `contains`,
    `move_to`, `move_by`, `rotate`, `scale`.

    Any vertices make a polygon, concave or crossing itself. What is inside
    follows the nonzero rule: a point is inside when the edges wind round
    it, either way, so a pentagram given as five crossing vertices is solid
    through its middle. Vertex winding does not matter, and the boundary
    counts as inside. With fewer than three vertices, or all of them in
    line, the polygon collapses to its edges.

    It is a `Region`: in every `overlaps` pair, `contains` both ways, and
    met by `Line.intersects` and `Arc.intersects`.

    Like a `Triangle`'s, the fields are the vertices and `center()` (the
    centroid) is derived; `move_to` moves the centroid. The centroid and
    `area` are those of a simple polygon: one whose edges do not cross.

    `corner_radius` rounds every corner, as `canvas.polygon` draws it, and
    every test here sees the rounded shape. Each corner is clamped on its
    own so its rounding takes at most half of either edge beside it: a
    sharp tip rounds less without holding back the rest. A concave corner
    rounds too, filling its notch. The tests use the rounded outline with
    each fillet flattened, so a point within about 0.1% of the radius of a
    fillet may fall either way.
    """

    var vertices: List[Point]
    var corner_radius: Float64
    """How far each corner is rounded; 0 is sharp."""

    def __init__(
        out self, *vertices: Point, corner_radius: OptionalNumber = 0.0
    ):
        self.vertices = List[Point](capacity=len(vertices))
        for v in vertices:
            self.vertices.append(v)
        self.corner_radius = corner_radius.or_else(0.0)

    def __init__(
        out self,
        var vertices: List[Point],
        *,
        corner_radius: OptionalNumber = 0.0,
    ):
        self.vertices = vertices^
        self.corner_radius = corner_radius.or_else(0.0)

    @staticmethod
    def regular(
        position: Point,
        radius: Number,
        sides: Int,
        start_angle: Number = TAU / 4.0,
        *,
        corner_radius: OptionalNumber = 0.0,
    ) -> Polygon:
        """A regular polygon of `sides` vertices on the circle around
        `position` with radius `radius`, the first at `start_angle` (radians
        counter-clockwise from +x; straight up by default), the rest
        following counter-clockwise."""
        var vertices = List[Point](capacity=max(sides, 0))
        for i in range(sides):
            var angle = Float64(start_angle) + TAU * Float64(i) / Float64(sides)
            vertices.append(position + Vector.from_angle(angle, radius))
        return Polygon(vertices^, corner_radius=corner_radius)

    @staticmethod
    def star(
        position: Point,
        radius: Number,
        inner_radius: Number,
        tips: Int,
        start_angle: Number = TAU / 4.0,
        *,
        corner_radius: OptionalNumber = 0.0,
    ) -> Polygon:
        """A star of `tips` points about `position`: its tips on `radius`, the
        first at `start_angle` (straight up by default), and between each two
        tips a vertex on `inner_radius`, halfway round. The outline does not
        cross itself, so it is a simple polygon."""
        var vertices = List[Point](capacity=max(2 * tips, 0))
        for i in range(2 * tips):
            var angle = Float64(start_angle) + PI * Float64(i) / Float64(tips)
            vertices.append(
                position
                + Vector.from_angle(
                    angle, radius if i % 2 == 0 else inner_radius
                )
            )
        return Polygon(vertices^, corner_radius=corner_radius)

    def __eq__(self, other: Polygon) -> Bool:
        return (
            self.vertices == other.vertices
            and self.corner_radius == other.corner_radius
        )

    def __ne__(self, other: Polygon) -> Bool:
        return not (self == other)

    def write_to[W: Writer](self, mut writer: W):
        writer.write("Polygon(vertices=[")
        for i in range(len(self.vertices)):
            if i > 0:
                writer.write(", ")
            writer.write(self.vertices[i])
        writer.write("]")
        if self.corner_radius != 0.0:
            writer.write(", corner_radius=", self.corner_radius)
        writer.write(")")

    def center(self) -> Point:
        """The centroid of the enclosed area; with no area, the mean of the
        vertices (the origin for none)."""
        if self._is_rounded():
            return self._outline().center()
        var n = len(self.vertices)
        if n == 0:
            return Point(0.0, 0.0)
        var area2 = self._signed_area2()
        if area2 == 0.0:
            var sx = 0.0
            var sy = 0.0
            for v in self.vertices:
                sx += v.x
                sy += v.y
            return Point(sx / Float64(n), sy / Float64(n))
        var cx = 0.0
        var cy = 0.0
        for i in range(n):
            var a = self.vertices[i]
            var b = self.vertices[(i + 1) % n]
            var cross = a.x * b.y - b.x * a.y
            cx += (a.x + b.x) * cross
            cy += (a.y + b.y) * cross
        return Point(cx / (3.0 * area2), cy / (3.0 * area2))

    def _signed_area2(self) -> Float64:
        """Twice the signed area by the shoelace formula: positive for
        counter-clockwise vertices."""
        var n = len(self.vertices)
        var sum = 0.0
        for i in range(n):
            var a = self.vertices[i]
            var b = self.vertices[(i + 1) % n]
            sum += a.x * b.y - b.x * a.y
        return sum

    def area(self) -> Float64:
        """How much room it encloses, its rounded corners taken into account."""
        if self._is_rounded():
            return self._outline().area()
        return abs(self._signed_area2()) / 2.0

    def bounds(self) -> Rectangle:
        """The tightest axis-aligned rectangle around the polygon; a
        zero-size one at the origin for none."""
        if self._is_rounded():
            return self._outline().bounds()
        if len(self.vertices) == 0:
            return Rectangle(Point(0.0, 0.0), 0.0, 0.0)
        var lo = self.vertices[0]
        var hi = self.vertices[0]
        for v in self.vertices:
            lo = Point(min(lo.x, v.x), min(lo.y, v.y))
            hi = Point(max(hi.x, v.x), max(hi.y, v.y))
        return Rectangle(lo.lerp(hi, 0.5), hi.x - lo.x, hi.y - lo.y)

    def closest_point(self, p: Point) -> Point:
        """`p` itself when inside, else the nearest point on an edge. A
        polygon with no vertices has no points, and returns `p`."""
        if self._is_rounded():
            return self._outline().closest_point(p)
        return _closest_point(self, p)

    def contains(self, p: Point) -> Bool:
        """Whether `p` is inside, its boundary included."""
        if self._is_rounded():
            return self._outline().contains(p)
        return _contains_point(self, p)

    # A polygon may be concave, so a shape with its outline inside can
    # still bridge a notch; and it may wind round a hole, which a shape
    # can enclose with its whole outline inside. So it holds a shape when
    # it holds the shape's outline (cut where it crosses the lines of the
    # edges, the middle of every piece inside, as for `Sector`), and no
    # edge piece strictly inside the shape has the outside along it. A
    # rounded polygon does all this as its outline.
    def contains(self, l: Line) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if self._is_rounded():
            return self._outline().contains(l)
        return _contains_line(self, l)

    def contains[C: Curve](self, curve: C) -> Bool:
        """Whether the whole of `curve` (an `Arc`, `Bezier`, or `Spline`) is
        inside: every segment of it flattened to within 1e-4 of its size,
        as `intersects` follows it, so a curve grazing the edge from inside
        is decided only that closely."""
        for segment in _curve_segments(curve):
            if not self.contains(segment):
                return False
        return True

    def contains(self, r: Rectangle) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if self._is_rounded():
            return self._outline().contains(r)
        if r._radius() > 0.0:
            return self.contains(r._outline())
        var outline = _closed_outline(r._points())
        for edge in outline:
            if not self.contains(edge):
                return False
        for p in self._rim(outline, []):
            if r._holds_strictly(p):
                return False
        return True

    def contains(self, t: Triangle) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if self._is_rounded():
            return self._outline().contains(t)
        if t._radius() > 0.0:
            return self.contains(t._outline())
        var outline = _closed_outline(t._points())
        for edge in outline:
            if not self.contains(edge):
                return False
        for p in self._rim(outline, []):
            if t._holds_strictly(p):
                return False
        return True

    def contains(self, c: Circle) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if self._is_rounded():
            return self._outline().contains(c)
        var outline = Arc(c.position, c.radius, 0.0, TAU)
        if not self._contains_arc(outline):
            return False
        for p in self._rim([], [outline]):
            if p.distance_squared(c.position) < c.radius * c.radius:
                return False
        return True

    def contains(self, s: Sector) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if self._is_rounded():
            return self._outline().contains(s)
        if s._is_rounded():
            return self.contains(s._outline())
        var radii = s._radii()
        var outline: List[Line] = [radii[0], radii[1]]
        for radius in outline:
            if not self.contains(radius):
                return False
        if not self._contains_arc(s.arc()):
            return False
        for p in self._rim(outline, [s.arc()]):
            if s._holds_strictly(p):
                return False
        return True

    def contains(self, other: Polygon) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if self._is_rounded():
            return self._outline().contains(other)
        if other._is_rounded():
            return self.contains(other._outline())
        var outline = other._edges()
        for edge in outline:
            if not self.contains(edge):
                return False
        for p in self._rim(outline, []):
            if other._holds_strictly(p):
                return False
        return True

    def contains(self, p: Shape) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both. A `Shape` is decided
        within the flattening of its curves."""
        if self._is_rounded():
            return self._outline().contains(p)
        var outline = _edges(p._flat)
        for edge in outline:
            if not self.contains(edge):
                return False
        for point in self._rim(outline, []):
            if _holds_strictly(p._flat, point):
                return False
        return True

    def contains(self, e: Ellipse) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        # With `e` mapped onto the unit circle, the polygon mapped alike is
        # still one.
        if self._is_rounded():
            return self._outline().contains(e)
        if e._is_flat():
            return self.contains(e._segment())
        return e._to_unit(self).contains(_UNIT_CIRCLE)

    def contains(self, c: Capsule) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if self._is_rounded():
            return self._outline().contains(c)
        if c.radius <= 0.0:
            return self.contains(c._spine())
        var sides = c._sides()
        var caps = c._caps()
        for side in sides:
            if not self.contains(side):
                return False
        for cap in caps:
            if not self._contains_arc(cap):
                return False
        for p in self._rim(sides, caps):
            if c._holds_strictly(p):
                return False
        return True

    def overlaps[S: Region](self, other: S) -> Bool:
        """Whether this and `other`, any shape, share any point, their
        boundaries included: shapes that only touch, along an edge or at a
        corner, overlap. Symmetric: `other.overlaps(self)` gives the same
        answer."""
        return _shapes_overlap(self, other)

    def move_by(self, delta: Vector) -> Self:
        """It moved by `delta`; this one is unchanged."""
        var moved = self.copy()
        for i in range(len(moved.vertices)):
            moved.vertices[i] = moved.vertices[i] + delta
        return moved^

    def rotate(self, angle: Number, *, about: Point) -> Self:
        """It turned by `angle` radians, counter-clockwise, about `about`; this
        one is unchanged. Every vertex turns."""
        var moved = self.copy()
        for i in range(len(moved.vertices)):
            moved.vertices[i] = about + (self.vertices[i] - about).rotate(angle)
        return moved^

    def scale(self, factor: Number, *, about: Point) -> Self:
        """It scaled evenly by `factor` about `about`: its sides and corner
        radius, and its distance from `about`. A factor below 0 scales as 0,
        collapsing it onto `about`; this one is unchanged."""
        var f = max(Float64(factor), 0.0)
        var moved = self.copy()
        for i in range(len(moved.vertices)):
            moved.vertices[i] = about + (self.vertices[i] - about) * f
        moved.corner_radius = self.corner_radius * f
        return moved^

    def _is_rounded(self) -> Bool:
        return self.corner_radius > 0.0 and len(self.vertices) >= 3

    def _outline(self) -> Polygon:
        """The rounded polygon as a sharp one, each fillet flattened."""
        return Polygon(
            rounded_vertices(self.vertices, self.corner_radius, _FILLET_STEP)
        )

    def _edge(self, i: Int) -> Line:
        """Edge `i`, from vertex `i` to the next, the last closing back to
        the first."""
        return Line(
            self.vertices[i], self.vertices[(i + 1) % len(self.vertices)]
        )

    def _edge_count(self) -> Int:
        return len(self.vertices)

    def _next(self, i: Int) -> Int:
        return (i + 1) % len(self.vertices)

    def _even_odd(self) -> Bool:
        return False

    def _boundary_meets(self, l: Line) -> Bool:
        return _boundary_meets(self, l)

    def _boundary_meets(self, a: Arc) -> Bool:
        return _boundary_meets(self, a)

    def _winding(self, p: Point) -> Int:
        return _winding(self, p)

    def _wound_beside(self, i: Int, p: Point) -> Bool:
        return _wound_beside(self, i, p)

    def _rim(self, lines: List[Line], arcs: List[Arc]) -> List[Point]:
        return _rim(self, lines, arcs)

    def _pieces(self) -> Tuple[List[Line], List[Line]]:
        """The edges cut wherever another edge crosses them: the rim, then
        the seams (see `_rings._pieces`)."""
        return _pieces(self)

    def _holds_strictly(self, p: Point) -> Bool:
        return _holds_strictly(self, p)

    def _edges(self) -> List[Line]:
        return _edges(self)

    def _contains_arc(self, a: Arc) -> Bool:
        return _contains_arc(self, a)
