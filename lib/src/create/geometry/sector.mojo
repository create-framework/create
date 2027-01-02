from std.math import min, max, sqrt
from create.math import TAU, Number, Point, Vector
from create.math import OptionalNumber
from ._fillet import rounded_sector_vertices, sector_corner_radii
from .bezier import _curve_segments
from .curve import Curve
from .region import Region
from ._shared import (
    _FILLET_STEP,
    _RADIUS_EPSILON,
    _arc_middles,
    _circle_crossings,
    _clamped,
    _closest_on_segment,
    _cut_at_circle,
    _cut_at_line,
    _in_sweep,
    _normalized_sweep,
    _segment_middles,
)
from .arc import Arc
from .capsule import Capsule
from .circle import Circle
from .ellipse import Ellipse
from .line import Line
from .polygon import Polygon
from ._rings import _edges
from .shape import Shape
from .rectangle import Rectangle
from .triangle import Triangle


struct Sector(
    Copyable, Equatable, ImplicitlyCopyable, Movable, Region, Writable
):
    """A sector, a slice of pie: the region between two radii of the circle
    around `position` with radius `radius`, from `start_angle` round by
    `sweep_angle`. `end_angle`, `center`, `area`, `arc`, `bounds`,
    `closest_point`, `contains`, `move_to`, `move_by`, `rotate`, `scale`, `with`.

    The angles are an `Arc`'s: radians, counter-clockwise from the +x axis,
    and a signed sweep, so a negative one runs clockwise and a full turn or
    more is the whole circle. The fields keep what was given.

    `center()` is `position`, the tip of the slice, as for `Circle`: not the
    centroid. `contains` treats the boundary as inside, within the slack
    `Arc.intersects` allows, so points found on the sector's own arc count;
    `closest_point` returns the query point itself when it is inside. A sweep wider than a
    half turn is not convex. A zero `radius` collapses the sector to its tip,
    and a zero sweep to the one radius at `start_angle`. A `radius` below 0
    counts as 0.

    `corner_radius` rounds the tip and both ends of the arc, as
    `canvas.sector` draws them, and every test here sees the rounded shape.
    An end rounds against the arc, tangent to it from inside. Each corner is
    clamped to half of what lies beside it, as a polygon's is; past a half
    turn the tip is concave and its rounding fills the notch. A whole disc
    has no corners. The tests use the rounded outline with each curve
    flattened, so a point within about 0.1% of the radii of the boundary
    may fall either way.
    """

    var position: Point
    var radius: Float64
    var start_angle: Float64
    var sweep_angle: Float64
    var corner_radius: Float64
    """How far each corner is rounded; 0 is sharp."""

    def __init__(
        out self,
        position: Point,
        radius: Number,
        start_angle: Number,
        sweep_angle: Number,
        *,
        corner_radius: OptionalNumber = 0.0,
    ):
        self.position = position
        self.radius = Float64(radius)
        self.start_angle = Float64(start_angle)
        self.sweep_angle = Float64(sweep_angle)
        self.corner_radius = corner_radius.or_else(0.0)

    def __eq__(self, other: Sector) -> Bool:
        return (
            self.position == other.position
            and self.radius == other.radius
            and self.start_angle == other.start_angle
            and self.sweep_angle == other.sweep_angle
            and self.corner_radius == other.corner_radius
        )

    def __ne__(self, other: Sector) -> Bool:
        return not (self == other)

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "Sector(position=",
            self.position,
            ", radius=",
            self.radius,
            ", start_angle=",
            self.start_angle,
            ", sweep_angle=",
            self.sweep_angle,
        )
        if self.corner_radius != 0.0:
            writer.write(", corner_radius=", self.corner_radius)
        writer.write(")")

    def end_angle(self) -> Float64:
        """`start_angle + sweep_angle`: where the sector ends, as an angle."""
        return self.start_angle + self.sweep_angle

    def center(self) -> Point:
        """Its circle's centre, the tip it sweeps round: `position`."""
        return self.position

    def area(self) -> Float64:
        """How much room it covers, its rounded corners taken into account."""
        if self._is_rounded():
            return self._outline().area()
        return 0.5 * self._radius() * self._radius() * abs(self.arc()._sweep())

    def arc(self) -> Arc:
        """The curved edge of the sector, running the same way round."""
        return Arc(
            self.position, self._radius(), self.start_angle, self.sweep_angle
        )

    def bounds(self) -> Rectangle:
        """The tightest axis-aligned rectangle around the sector: its arc's,
        widened to take in the tip."""
        if self._is_rounded():
            return self._outline().bounds()
        var b = self.arc().bounds()
        var lo = Point(
            min(b.left(), self.position.x), min(b.bottom(), self.position.y)
        )
        var hi = Point(
            max(b.right(), self.position.x), max(b.top(), self.position.y)
        )
        return Rectangle(lo.lerp(hi, 0.5), hi.x - lo.x, hi.y - lo.y)

    def closest_point(self, p: Point) -> Point:
        """Its point nearest `p`: `p` itself when inside, otherwise the
        nearest point on its edge."""
        if self._is_rounded():
            return self._outline().closest_point(p)
        if self.contains(p):
            return p
        # Outside, the nearest point is on the boundary: one of the two
        # radii or the arc.
        var a = self.arc()
        var best = a.closest_point(p)
        var ends: Array[Point, 2] = [a.at(0.0), a.at(1.0)]
        for end in ends:
            var q = _closest_on_segment(p, self.position, end)
            if p.distance_squared(q) < p.distance_squared(best):
                best = q
        return best

    def contains(self, p: Point) -> Bool:
        """Whether `p` is inside, its boundary included."""
        # The arc is found through `cos` and `sin`, as is its sweep, so both
        # boundaries get an arc's slack: the sector holds its own edge.
        if self._is_rounded():
            return self._outline().contains(p)
        var reach = self._radius() * (1.0 + _RADIUS_EPSILON)
        if p.distance_squared(self.position) > reach * reach:
            return False
        return self.arc()._spans(p)

    # A sector has no holes, so it holds a shape exactly when it holds the
    # shape's outline: a `Rectangle`, `Triangle`, or `Polygon` edge by edge,
    # a `Circle` as a whole-turn `Arc`, another `Sector` as its two radii
    # and its arc. A rounded sector, or a rounded shape it is given, is
    # tested as its outline polygon.
    def contains(self, r: Rectangle) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if self._is_rounded():
            return self._outline().contains(r)
        if r._radius() > 0.0:
            return self.contains(r._outline())
        return self._contains_polygon(r._points())

    def contains(self, t: Triangle) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if self._is_rounded():
            return self._outline().contains(t)
        if t._radius() > 0.0:
            return self.contains(t._outline())
        return self._contains_polygon(t._points())

    def contains(self, c: Circle) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if self._is_rounded():
            return self._outline().contains(c)
        return self._contains_arc(Arc(c.position, c._radius(), 0.0, TAU))

    def contains(self, other: Sector) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if self._is_rounded():
            return self._outline().contains(other)
        if other._is_rounded():
            return self.contains(other._outline())
        for radius in other._radii():
            if not self.contains(radius):
                return False
        return self._contains_arc(other.arc())

    # A segment or arc with both ends inside can still leave the sector:
    # across the missing wedge of one wider than a half turn, or bulging
    # out through a radius or the arc. Where it crosses the boundary (the
    # line of either radius, or the circle) cuts it into pieces that are
    # each wholly inside or wholly outside, so the sector holds it exactly
    # when it holds the middle of every piece. A piece that only touches
    # the boundary is inside, within the slack of `contains(Point)`.
    def contains(self, l: Line) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if self._is_rounded():
            return self._outline().contains(l)
        if not (self.contains(l.start) and self.contains(l.end)):
            return False
        var cuts = List[Float64]()
        for radius in self._radii():
            _cut_at_line(l, radius, cuts)
        _cut_at_circle(l, self.position, self._radius(), cuts)
        for middle in _segment_middles(l, cuts^):
            if not self.contains(middle):
                return False
        return True

    def contains[C: Curve](self, curve: C) -> Bool:
        """Whether the whole of `curve` (an `Arc`, `Bezier`, or `Spline`) is
        inside: every segment of it flattened to within 1e-4 of its size,
        as `intersects` follows it, so a curve grazing the edge from inside
        is decided only that closely."""
        for segment in _curve_segments(curve):
            if not self.contains(segment):
                return False
        return True

    def _contains_arc(self, a: Arc) -> Bool:
        if not (self.contains(a.at(0.0)) and self.contains(a.at(1.0))):
            return False
        var crossings = List[Point]()
        for radius in self._radii():
            _circle_crossings(radius, a.position, a._radius(), crossings)
        var between = self.position - a.position
        var d = between.magnitude()
        if (
            d > 0.0
            and d <= a._radius() + self._radius()
            and d >= abs(a._radius() - self._radius())
        ):
            var along = (
                d * d
                + a._radius() * a._radius()
                - self._radius() * self._radius()
            ) / (2.0 * d)
            var h = sqrt(max(0.0, a._radius() * a._radius() - along * along))
            var u = between * (1.0 / d)
            var mid = a.position + u * along
            var side = Vector(-u.y, u.x) * h
            crossings.append(mid + side)
            crossings.append(mid - side)
        for middle in _arc_middles(a, crossings):
            if not self.contains(middle):
                return False
        return True

    def contains(self, p: Polygon) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        if self._is_rounded():
            return self._outline().contains(p)
        if p._is_rounded():
            return self.contains(p._outline())
        for i in range(len(p.vertices)):
            if not self.contains(p._edge(i)):
                return False
        return True

    def contains(self, p: Shape) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both. A `Shape` is decided
        within the flattening of its curves."""
        # A sector has no holes, so it holds whatever the shape's edges
        # enclose once it holds the edges.
        if self._is_rounded():
            return self._outline().contains(p)
        for e in _edges(p._flat):
            if not self.contains(e):
                return False
        return True

    def _radius(self) -> Float64:
        """The radius as drawn: below 0, it is 0."""
        return _clamped(self.radius)

    def _is_rounded(self) -> Bool:
        if self.corner_radius <= 0.0:
            return False
        var radii = sector_corner_radii(
            self._radius(), self.sweep_angle, self.corner_radius
        )
        return radii[0] > 0.0 or radii[1] > 0.0

    def _outline(self) -> Polygon:
        """The rounded sector as a polygon, each curve flattened."""
        return Polygon(
            rounded_sector_vertices(
                self.position,
                self._radius(),
                self.start_angle,
                self.sweep_angle,
                self.corner_radius,
                _FILLET_STEP,
                _FILLET_STEP,
            )
        )

    def _contains_polygon[N: Int](self, pts: Array[Point, N]) -> Bool:
        for i in range(N):
            if not self.contains(Line(pts[i], pts[(i + 1) % N])):
                return False
        return True

    def _radii(self) -> Array[Line, 2]:
        """The two straight edges, from the tip out to where the arc starts
        and ends."""
        var a = self.arc()
        return [Line(self.position, a.at(0.0)), Line(self.position, a.at(1.0))]

    def _boundary_meets(self, l: Line) -> Bool:
        for radius in self._radii():
            if l.intersects(radius):
                return True
        return self.arc().intersects(l)

    def _boundary_meets(self, a: Arc) -> Bool:
        for radius in self._radii():
            if a.intersects(radius):
                return True
        return a.intersects(self.arc())

    def contains(self, e: Ellipse) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        # A sector's arc stays no arc mapped onto the ellipse's unit circle,
        # so the ellipse stands in as its outline polygon.
        if self._is_rounded():
            return self._outline().contains(e)
        if e._is_flat():
            return self.contains(e._segment())
        return self.contains(e._outline())

    def contains(self, c: Capsule) -> Bool:
        """Whether the whole of the other shape, or the line, lies inside, its
        boundary included. Rounded corners count, on both."""
        # No holes, so it holds the capsule when it holds its outline: two
        # straight edges and two half circles.
        if self._is_rounded():
            return self._outline().contains(c)
        if c._radius() <= 0.0:
            return self.contains(c._spine())
        for side in c._sides():
            if not self.contains(side):
                return False
        for cap in c._caps():
            if not self._contains_arc(cap):
                return False
        return True

    def `with`(
        self,
        *,
        position: Optional[Point] = None,
        radius: OptionalNumber = None,
        start_angle: OptionalNumber = None,
        sweep_angle: OptionalNumber = None,
        corner_radius: OptionalNumber = None,
    ) -> Self:
        """A copy with the parts named changed. A part left out keeps its
        value: `slice.with(sweep_angle=PI)`."""
        var changed = self
        changed.position = position.or_else(self.position)
        changed.radius = radius.or_else(self.radius)
        changed.start_angle = start_angle.or_else(self.start_angle)
        changed.sweep_angle = sweep_angle.or_else(self.sweep_angle)
        changed.corner_radius = corner_radius.or_else(self.corner_radius)
        return changed

    def move_to(self, position: Point) -> Self:
        """It moved so its `position` is at `position`; this one is
        unchanged."""
        var moved = self.copy()
        moved.position = position
        return moved^

    def move_by(self, delta: Vector) -> Self:
        """It moved by `delta`; this one is unchanged."""
        var moved = self.copy()
        moved.position = moved.position + delta
        return moved^

    def rotate(self, angle: Number, *, about: Point) -> Self:
        """It turned by `angle` radians, counter-clockwise, about `about`; this
        one is unchanged. It keeps its kind, its tip turning about `about` and
        `angle` added to its `start_angle`."""
        var moved = self.copy()
        moved.position = about + (self.position - about).rotate(angle)
        moved.start_angle = self.start_angle + Float64(angle)
        return moved^

    def scale(self, factor: Number, *, about: Point) -> Self:
        """It scaled evenly by `factor` about `about`: its radius and corner
        radius, and its distance from `about`. A factor below 0 scales as 0,
        collapsing it onto `about`; this one is unchanged."""
        var f = max(Float64(factor), 0.0)
        var moved = self.copy()
        moved.position = about + (self.position - about) * f
        moved.radius = self.radius * f
        moved.corner_radius = self.corner_radius * f
        return moved^

    def _holds_strictly(self, p: Point) -> Bool:
        """Whether everything close round `p` is inside: inside, and off the
        boundary, which gets its usual slack, taken inward."""
        var reach = self._radius() * (1.0 - _RADIUS_EPSILON)
        if p.distance_squared(self.position) >= reach * reach:
            return False
        var sweep = _normalized_sweep(self.start_angle, self.sweep_angle)
        if sweep[1] >= TAU:
            return True
        # Off the closed sweep that is left out, slack and all.
        return not _in_sweep(
            p - self.position, sweep[0] + sweep[1], TAU - sweep[1]
        )
