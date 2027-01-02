from std.math import atan2, min, sqrt
from create.math import PI, Number, OptionalNumber, Point, Vector
from .bezier import _curve_segments
from .curve import Curve
from .geometry import Geometry
from .region import Region
from ._collider import _Collider, _Core, _contains
from ._shared import _clamped
from .arc import Arc
from .circle import Circle
from .ellipse import Ellipse
from .line import Line
from .polygon import Polygon
from .shape import Shape
from .rectangle import Rectangle
from .sector import Sector
from .triangle import Triangle


struct Capsule(
    Copyable,
    Equatable,
    ImplicitlyCopyable,
    Movable,
    Region,
    Writable,
    _Collider,
):
    """A capsule: every point within `radius` of the segment from `start` to
    `end`: a rectangle along the segment, capped by a half disc at each end.
    `center`, `area`, `bounds`, `closest_point`, `contains`, `move_to`,
    `move_by`, `rotate`, `scale`, `with`.

    Like a `Line`, it lies along any direction and is placed by its ends,
    so `center()` is the segment's midpoint and `move_to` moves that. A
    stadium is also a `Rectangle` with `corner_radius=height / 2`, turned by
    `rotation=angle`; a capsule is the one placed by its ends, the usual round
    collider for a moving body. With `start == end` it is the `Circle` of
    `radius` there, and a zero `radius` collapses it to the segment.

    `contains` treats the boundary as inside, and `closest_point` returns
    the query point itself when it is inside. Every test is a distance from
    the segment, so they are exact: against a point, a line, a circle,
    another capsule, an arc, an ellipse, and every straight-edged shape,
    rounded rectangles and triangles included. A shape inside it only needs
    its corners (or its ends' discs) inside, since a capsule is convex.
    Holding a `Sector`'s arc or an `Ellipse`, it follows them as a curve is
    followed, within 1e-4 of their size, and a rounded polygon or sector is
    tested as its outline, as everywhere. A `radius` below 0 counts as 0.
    """

    var start: Point
    var end: Point
    var radius: Float64

    def __init__(out self, start: Point, end: Point, radius: Number):
        self.start = start
        self.end = end
        self.radius = Float64(radius)

    def __eq__(self, other: Capsule) -> Bool:
        return (
            self.start == other.start
            and self.end == other.end
            and self.radius == other.radius
        )

    def __ne__(self, other: Capsule) -> Bool:
        return not (self == other)

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "Capsule(start=",
            self.start,
            ", end=",
            self.end,
            ", radius=",
            self.radius,
            ")",
        )

    def center(self) -> Point:
        """The middle of its spine, halfway between its two ends."""
        return self._spine().midpoint()

    def area(self) -> Float64:
        """How much room it covers: the rectangle along its spine and the
        half circle at each end."""
        return (
            2.0 * self._radius() * self._spine().length()
            + PI * self._radius() * self._radius()
        )

    def bounds(self) -> Rectangle:
        """The tightest axis-aligned rectangle around the capsule: the
        segment's, grown by `radius` all round."""
        return Rectangle(
            self.center(),
            abs(self.end.x - self.start.x) + 2.0 * self._radius(),
            abs(self.end.y - self.start.y) + 2.0 * self._radius(),
        )

    def closest_point(self, p: Point) -> Point:
        """Its point nearest `p`: `p` itself when inside, otherwise the
        nearest point on its edge."""
        var q = self._spine().closest_point(p)
        var d = p - q
        var distance_squared = d.magnitude_squared()
        if distance_squared <= self._radius() * self._radius():
            return p
        return q + d * (self._radius() / sqrt(distance_squared))

    def contains(self, p: Point) -> Bool:
        """Whether `p` is inside, its boundary included."""
        return self._spine().closest_point(p).distance_squared(p) <= (
            self._radius() * self._radius()
        )

    # A `Circle`, `Capsule`, `Rectangle`, or `Triangle`, rounded or not, or
    # a `Line`, is a convex core grown by a radius, and is held exactly when
    # a disc of its radius round every corner of its core is (`_contains`).
    def contains[G: Geometry](self, other: G) -> Bool:
        """Whether the whole of `other`, any shape or curve, lies inside, its
        boundary included. Rounded corners count, on both. A curve (an `Arc`,
        `Bezier`, or `Spline`) is followed as `intersects` follows it, every
        segment of it flattened to within 1e-4 of its size, so a curve
        grazing the edge from inside is decided only that closely."""
        comptime if conforms_to(G, _Collider):
            return _contains(self, other)
        elif conforms_to(G, Curve):
            for segment in _curve_segments(other):
                if not self.contains(segment):
                    return False
            return True
        elif G == Sector:
            return self.contains(rebind[Sector](other))
        elif G == Polygon:
            return self.contains(rebind[Polygon](other))
        elif G == Shape:
            return self.contains(rebind[Shape](other))
        else:
            return self.contains(rebind[Ellipse](other))

    def contains(self, s: Sector) -> Bool:
        """Whether `s` is inside: its tip and its arc are, since every point
        of a sector lies between the two and the capsule is convex."""
        if s._is_rounded():
            return self.contains(s._outline())
        return self.contains(s.position) and self.contains(s.arc())

    def contains(self, p: Polygon) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if p._is_rounded():
            return self.contains(p._outline())
        for v in p.vertices:
            if not self.contains(v):
                return False
        return True

    def contains(self, p: Shape) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both. A `Shape` is decided
        within the flattening of its curves."""
        # It is convex, so it holds the shape when it holds every point of
        # the shape's outlines, flattened.
        for v in p._flat.points:
            if not self.contains(v):
                return False
        return True

    def contains(self, e: Ellipse) -> Bool:
        """Whether `e` is inside, its curve followed by its outline
        polygon."""
        if e._is_flat():
            return self.contains(e._segment())
        return self.contains(e._outline())

    def `with`(
        self,
        *,
        start: Optional[Point] = None,
        end: Optional[Point] = None,
        radius: OptionalNumber = None,
    ) -> Self:
        """A copy with its `start`, `end`, or `radius` changed. A part left out
        keeps its value: `capsule.with(radius=4)`."""
        var changed = self
        changed.start = start.or_else(self.start)
        changed.end = end.or_else(self.end)
        changed.radius = radius.or_else(self.radius)
        return changed

    def move_by(self, delta: Vector) -> Self:
        """It moved by `delta`; this one is unchanged."""
        var moved = self.copy()
        moved.start = moved.start + delta
        moved.end = moved.end + delta
        return moved^

    def rotate(self, angle: Number, *, about: Point) -> Self:
        """It turned by `angle` radians, counter-clockwise, about `about`; this
        one is unchanged. Both ends turn."""
        var moved = self.copy()
        moved.start = about + (self.start - about).rotate(angle)
        moved.end = about + (self.end - about).rotate(angle)
        return moved^

    def scale(self, factor: Number, *, about: Point) -> Self:
        """It scaled evenly by `factor` about `about`: its radius, and its
        distance from `about`. A factor below 0 scales as 0, collapsing it onto
        `about`; this one is unchanged."""
        var f = max(Float64(factor), 0.0)
        var moved = self.copy()
        moved.start = about + (self.start - about) * f
        moved.end = about + (self.end - about) * f
        moved.radius = self.radius * f
        return moved^

    def _radius(self) -> Float64:
        """The radius as drawn: below 0, it is 0."""
        return _clamped(self.radius)

    comptime _corner_count = 2

    def _core(self) -> _Core[Self._corner_count]:
        """The spine, grown by the radius."""
        return _Core[2]([self.start, self.end], self._radius())

    def _spine(self) -> Line:
        """The segment the capsule is the points within `radius` of."""
        return Line(self.start, self.end)

    def _ends(self) -> Array[Circle, 2]:
        """The discs at either end, whose hull the capsule is: a convex
        region holds the capsule when it holds both."""
        return [
            Circle(self.start, self._radius()),
            Circle(self.end, self._radius()),
        ]

    def _direction(self) -> Vector:
        """The unit direction from `start` to `end`, +x when they meet."""
        var along = self.end - self.start
        var length = along.magnitude()
        if length == 0.0:
            return Vector(1.0, 0.0)
        return along * (1.0 / length)

    def _sides(self) -> List[Line]:
        """The two straight edges, counter-clockwise round the capsule."""
        var u = self._direction()
        var n = Vector(-u.y, u.x) * self._radius()
        return [
            Line(self.start - n, self.end - n),
            Line(self.end + n, self.start + n),
        ]

    def _caps(self) -> List[Arc]:
        """The two half circles, counter-clockwise round the capsule: about
        `end`, then about `start`."""
        var u = self._direction()
        var angle = atan2(u.y, u.x)
        return [
            Arc(self.end, self._radius(), angle - PI / 2.0, PI),
            Arc(self.start, self._radius(), angle + PI / 2.0, PI),
        ]

    def _vertices(self, steps: Int) -> List[Point]:
        """The capsule's outline as a polygon, counter-clockwise: each half
        circle in `steps` chords, its ends on the straight edges. With the
        ends meeting, the circle once round."""
        var u = self._direction()
        var angle = atan2(u.y, u.x)
        var points = List[Point](capacity=2 * steps + 2)
        for i in range(steps + 1):
            var t = angle - PI / 2.0 + PI * Float64(i) / Float64(steps)
            points.append(self.end + Vector.from_angle(t, self._radius()))
        var first = 1 if self.start == self.end else 0
        var last = steps - 1 if self.start == self.end else steps
        for i in range(first, last + 1):
            var t = angle + PI / 2.0 + PI * Float64(i) / Float64(steps)
            points.append(self.start + Vector.from_angle(t, self._radius()))
        return points^

    def _holds_strictly(self, p: Point) -> Bool:
        """Whether everything close round `p` is inside: inside, and off the
        boundary."""
        return self._spine().closest_point(p).distance_squared(p) < (
            self._radius() * self._radius()
        )


# How far a segment (a capsule's spine, or a `Line` meeting a capsule)
# comes to each kind of shape: zero where they meet, so a capsule overlaps a
# shape exactly when its spine comes within its radius. Two convex pieces
# that don't meet are nearest at an end of one, or where the gap between
# them is perpendicular to both; for a segment and a circle's arc or an
# ellipse, those are the curve's points facing straight across the
# segment, which each function tries alongside the ends.
def _spine_distance(l: Line, p: Point) -> Float64:
    return l.closest_point(p).distance(p)


def _spine_distance(l: Line, other: Line) -> Float64:
    if l.intersects(other):
        return 0.0
    return min(
        min(_spine_distance(l, other.start), _spine_distance(l, other.end)),
        min(_spine_distance(other, l.start), _spine_distance(other, l.end)),
    )


def _across(l: Line, p: Point) -> Float64:
    """The distance from `p` straight across to the segment, or the
    largest `Float64` when the perpendicular foot falls off it."""
    var along = l.end - l.start
    var length_squared = along.dot(along)
    if length_squared == 0.0:
        return Float64.max
    var t = (p - l.start).dot(along) / length_squared
    if t < 0.0 or t > 1.0:
        return Float64.max
    return p.distance(l.start + along * t)


def _spine_distance(l: Line, a: Arc) -> Float64:
    if l.intersects(a):
        return 0.0
    var best = min(
        min(
            a.closest_point(l.start).distance(l.start),
            a.closest_point(l.end).distance(l.end),
        ),
        min(_spine_distance(l, a.at(0.0)), _spine_distance(l, a.at(1.0))),
    )
    var along = l.end - l.start
    var length = along.magnitude()
    if length > 0.0:
        var n = Vector(-along.y, along.x) * (a._radius() / length)
        for k in range(2):
            var p = a.position + (n if k == 0 else -n)
            if a._spans(p):
                best = min(best, _across(l, p))
    return best


def _spine_distance(l: Line, e: Ellipse) -> Float64:
    if e._is_flat():
        return _spine_distance(l, e._segment()._spine())
    if l.intersects(e):
        return 0.0
    var best = min(
        e.closest_point(l.start).distance(l.start),
        e.closest_point(l.end).distance(l.end),
    )
    # The segment's direction in the ellipse's own upright frame.
    var along = e._unturn(l.end) - e._unturn(l.start)
    var a = e._width() / 2.0
    var b = e._height() / 2.0
    # The points of the curve whose normal is the segment's: the support
    # points across it, `(a^2 nx, b^2 ny)` scaled onto the curve, then
    # turned back with the ellipse.
    var reach = sqrt(a * a * along.y * along.y + b * b * along.x * along.x)
    if reach > 0.0:
        var offset = e._turn(
            Vector(-a * a * along.y, b * b * along.x) * (1.0 / reach)
        )
        for k in range(2):
            best = min(
                best, _across(l, e.position + (offset if k == 0 else -offset))
            )
    return best


def _spine_distance(l: Line, p: Polygon) -> Float64:
    if p._is_rounded():
        return _spine_distance(l, p._outline())
    if l.intersects(p):
        return 0.0
    var best = Float64.max
    for i in range(len(p.vertices)):
        best = min(best, _spine_distance(l, p._edge(i)))
    return best


def _spine_distance(l: Line, s: Sector) -> Float64:
    if s._is_rounded():
        return _spine_distance(l, s._outline())
    if l.intersects(s):
        return 0.0
    var radii = s._radii()
    return min(
        min(_spine_distance(l, radii[0]), _spine_distance(l, radii[1])),
        _spine_distance(l, s.arc()),
    )
