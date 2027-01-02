from std.math import acos, ceil, cos, floor, min, max, sin, sqrt, tan
from create.math import TAU, Number, Point, Vector
from .bezier import Bezier, _curve_segments
from .spline import Spline
from .curve import Curve
from ._curve_tests import _CurveTests
from ._shared import (
    _MAX_ARC_BEZIER_ANGLE,
    _MAX_ARC_FLATTEN_SEGMENTS,
    _RADIUS_EPSILON,
    _clamped,
    _in_sweep,
    _normalized_sweep,
)
from .capsule import Capsule, _spine_distance
from .circle import Circle
from .ellipse import Ellipse
from .line import Line
from .polygon import Polygon
from .path import Path
from .shape import Shape
from ._rings import _boundary_meets
from .rectangle import Rectangle
from .sector import Sector
from .triangle import Triangle


struct Arc(
    Copyable,
    Curve,
    Equatable,
    ImplicitlyCopyable,
    Movable,
    Writable,
    _CurveTests,
):
    """A circular arc: part of the circle around `position` with `radius`, from
    `start_angle` round by `sweep_angle`. `end_angle`, `at`, `tangent`,
    `length`, `at_distance`, `split`, `bounds`, `to_points`, `to_beziers`,
    `closest_point`, `intersects`, `center`, `move_to`, `move_by`, `rotate`,
    `scale`.

    Angles are radians, counted counter-clockwise from the +x axis: y is up,
    so this is the direction `rotate` turns. The sweep is signed (positive
    runs counter-clockwise, negative clockwise), so every arc has one
    spelling and reversing one is negating its sweep. A sweep of a full turn
    (`TAU`) or more is the whole circle. The fields keep what was given; the
    methods read the sweep clamped to a turn.

    Like `Line` and `Bezier`, an arc is a curve with no interior: there is
    no `area` or `contains` for it. `position` is the circle's
    centre, which the arc passes through only when `radius` is zero, and
    `move_to` moves that centre. A zero `radius` or sweep collapses the arc to a
    point, and a `radius` below 0 counts as 0.
    """

    var position: Point
    var radius: Float64
    var start_angle: Float64
    var sweep_angle: Float64

    def __init__(
        out self,
        position: Point,
        radius: Number,
        start_angle: Number,
        sweep_angle: Number,
    ):
        self.position = position
        self.radius = Float64(radius)
        self.start_angle = Float64(start_angle)
        self.sweep_angle = Float64(sweep_angle)

    def __eq__(self, other: Arc) -> Bool:
        return (
            self.position == other.position
            and self.radius == other.radius
            and self.start_angle == other.start_angle
            and self.sweep_angle == other.sweep_angle
        )

    def __ne__(self, other: Arc) -> Bool:
        return not (self == other)

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "Arc(position=",
            self.position,
            ", radius=",
            self.radius,
            ", start_angle=",
            self.start_angle,
            ", sweep_angle=",
            self.sweep_angle,
            ")",
        )

    def end_angle(self) -> Float64:
        """`start_angle + sweep_angle`: where the arc ends, as an angle."""
        return self.start_angle + self.sweep_angle

    def _radius(self) -> Float64:
        """The radius as drawn: below 0, it is 0."""
        return _clamped(self.radius)

    def _sweep(self) -> Float64:
        """The signed sweep, clamped to a full turn either way."""
        return max(-TAU, min(self.sweep_angle, TAU))

    def _point_at_angle(self, angle: Float64) -> Point:
        return self.position + Vector.from_angle(angle, self._radius())

    def at(self, t: Number) -> Point:
        """The point at parameter `t`: 0 at the start, 1 at the end, and
        proportional to distance along the arc in between. Not clamped:
        outside 0..1 it carries on round the circle."""
        return self._point_at_angle(
            self.start_angle + self._sweep() * Float64(t)
        )

    def tangent(self, t: Number) -> Vector:
        """The derivative at `t`: the direction of travel, with a magnitude
        that is the arc's length (the speed per unit of `t`, the same
        everywhere). Zero for a collapsed arc."""
        var sweep = self._sweep()
        var angle = self.start_angle + sweep * Float64(t)
        return Vector(-sin(angle), cos(angle)) * (self._radius() * sweep)

    def length(self) -> Float64:
        """The distance along the arc from start to end. Exact."""
        return self._radius() * abs(self._sweep())

    def at_distance(self, distance: Number) -> Point:
        """The point `distance` along the arc from its start, clamped to the
        arc's ends. An arc has constant speed, so this is `at` with `t`
        scaled: exact, and as cheap as `at`."""
        var total = self.length()
        if Float64(distance) <= 0.0 or total == 0.0:
            return self.at(0.0)
        if Float64(distance) >= total:
            return self.at(1.0)
        return self.at(Float64(distance) / total)

    def split(self, t: Number) -> Tuple[Arc, Arc]:
        """The arc cut at `t` into two on the same circle, together tracing
        exactly the original: the first runs from the start to `at(t)`, the
        second from `at(t)` to the end. A sweep past a full turn is clamped
        to one first, as everywhere else."""
        var sweep = self._sweep()
        var u = Float64(t)
        var cut = self.start_angle + sweep * u
        return (
            Arc(self.position, self._radius(), self.start_angle, sweep * u),
            Arc(self.position, self._radius(), cut, sweep * (1.0 - u)),
        )

    def bounds(self) -> Rectangle:
        """The tightest axis-aligned rectangle around the arc: its two ends,
        widened to each of the circle's four extremes the arc passes."""
        var s = _normalized_sweep(self.start_angle, self.sweep_angle)
        var a = self.at(0.0)
        var b = self.at(1.0)
        var lo = Point(min(a.x, b.x), min(a.y, b.y))
        var hi = Point(max(a.x, b.x), max(a.y, b.y))
        if _in_sweep(Vector(1.0, 0.0), s[0], s[1]):
            hi.x = self.position.x + self._radius()
        if _in_sweep(Vector(0.0, 1.0), s[0], s[1]):
            hi.y = self.position.y + self._radius()
        if _in_sweep(Vector(-1.0, 0.0), s[0], s[1]):
            lo.x = self.position.x - self._radius()
        if _in_sweep(Vector(0.0, -1.0), s[0], s[1]):
            lo.y = self.position.y - self._radius()
        return Rectangle(lo.lerp(hi, 0.5), hi.x - lo.x, hi.y - lo.y)

    def to_points(self, *, tolerance: Number) -> List[Point]:
        """Points along the arc, from start to end inclusive, such that the
        straight segments between them stray from the arc by at most
        `tolerance`.

        The points are evenly spaced, as few as the tolerance allows, and
        capped at 1024 segments. A collapsed arc still gives two points.
        """
        var sweep = abs(self._sweep())
        var stray = Float64(tolerance)
        var n = 1
        if stray > 0.0 and stray < self._radius() and sweep > 0.0:
            # A chord spanning angle `a` strays r * (1 - cos(a / 2)) from
            # the circle at its middle.
            var widest = 2.0 * acos(1.0 - stray / self._radius())
            n = Int(ceil(sweep / widest))
            n = max(1, min(n, _MAX_ARC_FLATTEN_SEGMENTS))
        var points = List[Point](capacity=n + 1)
        for i in range(n + 1):
            points.append(self.at(Float64(i) / Float64(n)))
        return points^

    def to_beziers(self) -> List[Bezier]:
        """The arc as cubic Béziers, each ending where the next starts, in
        pieces of at most 45°. An approximation (no cubic is exactly a
        circle), but within about 4e-6 of the radius. A full circle ends
        exactly where it starts. A collapsed arc gives no curves.
        """
        var curves = List[Bezier]()
        var sweep = self._sweep()
        if self._radius() == 0.0 or sweep == 0.0:
            return curves^
        var n = Int(ceil(abs(sweep) / _MAX_ARC_BEZIER_ANGLE))
        var step = sweep / Float64(n)
        # Each control sits on the tangent at its end, this far out along
        # it: the length that makes the cubic's midpoint land on the circle.
        var reach = self._radius() * 4.0 / 3.0 * tan(step / 4.0)
        var first = self.at(0.0)
        var start = first
        for i in range(n):
            var a0 = self.start_angle + step * Float64(i)
            var a1 = a0 + step
            var end = self._point_at_angle(a1)
            if i == n - 1 and abs(sweep) == TAU:
                end = first
            curves.append(
                Bezier(
                    start,
                    start + Vector(-sin(a0), cos(a0)) * reach,
                    end - Vector(-sin(a1), cos(a1)) * reach,
                    end,
                )
            )
            start = end
        return curves^

    def closest_point(self, p: Point) -> Point:
        """The point on the arc nearest `p`: straight out from the centre
        when `p` lies within the sweep, otherwise the nearer end. From the
        centre itself every point is as near, and the start is returned."""
        var v = p - self.position
        if v.magnitude_squared() == 0.0:
            return self.at(0.0)
        var s = _normalized_sweep(self.start_angle, self.sweep_angle)
        if _in_sweep(v, s[0], s[1]):
            return self.position + v * (self._radius() / v.magnitude())
        var a = self.at(0.0)
        var b = self.at(1.0)
        return a if p.distance_squared(a) <= p.distance_squared(b) else b

    def _furthest_along(self, direction: Vector) -> Point:
        """The point on the arc furthest in `direction`: straight out that
        way from the centre when the sweep reaches it, otherwise the end
        further that way. A zero `direction` gives the start."""
        if direction.magnitude_squared() > 0.0 and self._spans(
            self.position + direction
        ):
            return self.position + direction * (
                self._radius() / direction.magnitude()
            )
        var a = self.at(0.0)
        var b = self.at(1.0)
        return a if (a - b).dot(direction) >= 0.0 else b

    def _spans(self, p: Point) -> Bool:
        """Whether the direction from the centre to `p` lies within the
        sweep, however far `p` is from the circle."""
        var s = _normalized_sweep(self.start_angle, self.sweep_angle)
        return _in_sweep(p - self.position, s[0], s[1])

    # The `intersects` family is documented above `Line.intersects`.
    def intersects(self, p: Point) -> Bool:
        """Whether `p` lies on it."""
        var off = abs((p - self.position).magnitude() - self._radius())
        return off <= _RADIUS_EPSILON * self._radius() and self._spans(p)

    def intersects(self, l: Line) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if l.start == l.end:
            return self.intersects(l.start)
        var near = self._nearings(l)
        if not near:
            return False
        return self.intersects(l.at(near.value()[0])) or self.intersects(
            l.at(near.value()[1])
        )

    def _nearings(self, l: Line) -> Optional[Tuple[Float64, Float64]]:
        """How far along `l`, as fractions of it, its line enters and leaves
        the circle, each pulled back onto `l`, or none where the line misses
        the circle. `l` meets the arc exactly where one of the two is on it. A
        line touching the circle, just short of it after rounding, still gets
        its one touching point. `l` must have a length."""
        var d = l.end - l.start
        var len_sq = d.magnitude_squared()
        var f = l.start - self.position
        var r = self._radius()
        # The line comes nearest the centre at `t_near` along it, `h` away,
        # and crosses the circle `half` either side of there.
        var length = sqrt(len_sq)
        var h = abs(d.cross(f)) / length
        if h > r * (1.0 + _RADIUS_EPSILON):
            return None
        var t_near = -f.dot(d) / len_sq
        var half = sqrt(max(0.0, r * r - h * h)) / length
        return (
            max(0.0, min(t_near - half, 1.0)),
            max(0.0, min(t_near + half, 1.0)),
        )

    def intersects(self, other: Arc) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        return len(self._meetings(other)) > 0

    def _meetings(self, other: Arc) -> List[Point]:
        """Where the two arcs meet: where they cross or touch, or for arcs of
        one circle, the ends of each that lie on the other, which are the
        ends of what they share. A point may be given twice."""
        var r = self._radius()
        var other_r = other._radius()
        if r == 0.0:
            if other.intersects(self.position):
                return [self.position]
            return []
        if other_r == 0.0:
            if self.intersects(other.position):
                return [other.position]
            return []
        var between = other.position - self.position
        var d = between.magnitude()
        var slack = _RADIUS_EPSILON * (r + other_r)
        if d <= slack:
            if abs(r - other_r) > slack:
                return []
            var shared = List[Point]()
            for p in [other.at(0.0), other.at(1.0)]:
                if self._spans(p):
                    shared.append(p)
            for p in [self.at(0.0), self.at(1.0)]:
                if other._spans(p):
                    shared.append(p)
            return shared^
        if d > r + other_r + slack or d < abs(r - other_r) - slack:
            return []
        # The circles cross on the chord `along` from this centre towards
        # the other, `h` either side of the line between them.
        var along = (d * d + r * r - other_r * other_r) / (2.0 * d)
        var h = sqrt(max(0.0, r * r - along * along))
        var u = between * (1.0 / d)
        var mid = self.position + u * along
        var side = Vector(-u.y, u.x) * h
        var crossings = List[Point]()
        for p in [mid + side, mid - side]:
            if self._spans(p) and other._spans(p):
                crossings.append(p)
        return crossings^

    def _fraction_to(self, p: Point) -> Float64:
        """How far along the arc `p`, a point on it, is, from 0 to 1."""
        var sweep = self._sweep()
        if sweep == 0.0:
            return 0.0
        var turn = (p - self.position).angle() - self.start_angle
        if sweep < 0.0:
            turn = -turn
        turn -= TAU * floor(turn / TAU)
        if turn > abs(sweep):
            # Just off an end, by rounding: the nearer of the two.
            return 1.0 if turn - abs(sweep) < TAU - turn else 0.0
        return turn / abs(sweep)

    def intersects(self, c: Circle) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        return c.contains(self.closest_point(c.position))

    def intersects(self, c: Capsule) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        return _spine_distance(c._spine(), self) <= c._radius()

    def intersects(self, e: Ellipse) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        # An arc mapped onto the ellipse's unit circle is no arc, so it is
        # followed as a curve is, by its segments.
        if not self.bounds().intersects(e.bounds()):
            return False
        for segment in _curve_segments(self):
            if segment.intersects(e):
                return True
        return False

    def intersects(self, r: Rectangle) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if r._radius() > 0.0:
            return self.intersects(r._outline())
        if r.contains(self.at(0.0)) or r.contains(self.at(1.0)):
            return True
        var pts = r._points()
        for i in range(4):
            if self.intersects(Line(pts[i], pts[(i + 1) % 4])):
                return True
        return False

    def intersects(self, t: Triangle) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if t._radius() > 0.0:
            return self.intersects(t._outline())
        if t.contains(self.at(0.0)) or t.contains(self.at(1.0)):
            return True
        var pts = t._points()
        for i in range(3):
            if self.intersects(Line(pts[i], pts[(i + 1) % 3])):
                return True
        return False

    def intersects(self, s: Sector) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if s._is_rounded():
            return self.intersects(s._outline())
        if s.contains(self.at(0.0)) or s.contains(self.at(1.0)):
            return True
        return s._boundary_meets(self)

    def intersects(self, p: Polygon) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if p._is_rounded():
            return self.intersects(p._outline())
        if p.contains(self.at(0.0)) or p.contains(self.at(1.0)):
            return True
        return p._boundary_meets(self)

    def intersects(self, p: Shape) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if p.contains(self.at(0.0)) or p.contains(self.at(1.0)):
            return True
        return _boundary_meets(p._flat, self)

    def intersects(self, b: Bezier) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        return b.intersects(self)

    def intersects(self, p: Path) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        return p.intersects(self)

    def intersects(self, s: Spline) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        return s.intersects(self)

    def center(self) -> Point:
        """Its anchor, the point `move_to` places: `position`, the centre of
        its circle, as a `Sector`'s is."""
        return self.position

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
        """It turned by `angle` radians, counter-clockwise, about `about`;
        this one is unchanged. It keeps its kind, the centre of
        its circle turning about `about` and `angle` added to its
        `start_angle`."""
        var moved = self.copy()
        moved.position = about + (self.position - about).rotate(angle)
        moved.start_angle = self.start_angle + Float64(angle)
        return moved^

    def scale(self, factor: Number, *, about: Point) -> Self:
        """It scaled evenly by `factor` about `about`: its radius, and its
        distance from `about`. A factor below 0 scales as 0, collapsing it onto
        `about`; this one is unchanged."""
        var f = max(Float64(factor), 0.0)
        var moved = self.copy()
        moved.position = about + (self.position - about) * f
        moved.radius = self.radius * f
        return moved^
