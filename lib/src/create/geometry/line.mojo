from std.math import min, max
from create.math import Number, Point, Vector
from .bezier import Bezier, _ON_CURVE_PRECISION
from .spline import Spline
from .curve import Curve
from ._curve_tests import _CurveTests
from ._collider import (
    _Collider,
    _Core,
    _overlaps,
    _segment_distance_squared,
)
from ._shared import (
    _closest_on_segment,
    _segments_meet,
)
from .arc import Arc
from .capsule import Capsule
from .circle import Circle
from .ellipse import Ellipse, _UNIT_CIRCLE
from .polygon import Polygon
from .path import Path
from .shape import Shape
from ._rings import _boundary_meets
from .rectangle import Rectangle
from .sector import Sector
from .triangle import Triangle


struct Line(
    Copyable,
    Curve,
    Equatable,
    ImplicitlyCopyable,
    Movable,
    Writable,
    _Collider,
    _CurveTests,
):
    """A line segment from `start` to `end`: `length`, `at`, `tangent`,
    `at_distance`, `split`, `midpoint`, `bounds`, `to_points`, `to_beziers`,
    `closest_point`, `intersects`, `center`, `move_to`, `move_by`, `rotate`,
    `scale`.

    A `Curve`, like `Arc`, `Bezier`, and `Spline`: a straight one, as in
    mathematics, with `t` proportional to distance. It has no interior, so
    unlike the `Region`s it has no `area()` or `contains`.

    `intersects` counts the ends, and any touch. It is exact against a
    shape or another line; a point counts as on the line within a billionth
    of the line's size, as on every curve, since a point worked out along a
    line, such as `at(0.3)`, rounds to just beside it. A zero-length line
    (`start == end`) is the one point, and meets only what covers it.
    """

    var start: Point
    var end: Point

    def __init__(out self, start: Point, end: Point):
        self.start = start
        self.end = end

    def __eq__(self, other: Line) -> Bool:
        return self.start == other.start and self.end == other.end

    def __ne__(self, other: Line) -> Bool:
        return not (self == other)

    def write_to[W: Writer](self, mut writer: W):
        writer.write("Line(start=", self.start, ", end=", self.end, ")")

    def length(self) -> Float64:
        """How long it is, from `start` to `end`."""
        return self.end.distance(self.start)

    def at(self, t: Number) -> Point:
        """The point at parameter `t`: `start` at 0, `end` at 1, and
        proportional to distance in between. Not clamped: outside 0..1 it
        carries on along the line, as `lerp` extrapolates."""
        return self.start.lerp(self.end, t)

    def tangent(self, t: Number) -> Vector:
        """The derivative at `t`: `end - start`, the same everywhere: the
        direction of travel, with the line's length as its magnitude. Zero
        for a zero-length line."""
        return self.end - self.start

    def at_distance(self, distance: Number) -> Point:
        """The point `distance` along the line from `start`, clamped to the
        line's ends. Exact, and as cheap as `at`."""
        var total = self.length()
        if Float64(distance) <= 0.0 or total == 0.0:
            return self.start
        if Float64(distance) >= total:
            return self.end
        return self.at(Float64(distance) / total)

    def split(self, t: Number) -> Tuple[Line, Line]:
        """The line cut at `t` into two, together tracing exactly the
        original: the first runs `start` to `at(t)`, the second `at(t)` to
        `end`."""
        var cut = self.at(t)
        return (Line(self.start, cut), Line(cut, self.end))

    def bounds(self) -> Rectangle:
        """The tightest axis-aligned rectangle around the line: the box its
        two ends span, zero-width or zero-height when it is axis-aligned."""
        var lo = Point(
            min(self.start.x, self.end.x), min(self.start.y, self.end.y)
        )
        var hi = Point(
            max(self.start.x, self.end.x), max(self.start.y, self.end.y)
        )
        return Rectangle(lo.lerp(hi, 0.5), hi.x - lo.x, hi.y - lo.y)

    def to_points(self, *, tolerance: Number) -> List[Point]:
        """`start` and `end`: a line is already straight, whatever the
        tolerance."""
        return [self.start, self.end]

    def to_beziers(self) -> List[Bezier]:
        """The line as one cubic Bézier, its controls at the thirds, so it
        traces the line exactly and at the same speed."""
        return [
            Bezier(
                self.start,
                self.start.lerp(self.end, 1.0 / 3.0),
                self.start.lerp(self.end, 2.0 / 3.0),
                self.end,
            )
        ]

    def intersects(self, other: Line) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        return _segments_meet(self.start, self.end, other.start, other.end)

    # Every test with a curve in it is one of that curve's `intersects`
    # overloads: a shape hands the test to the curve (`Region.intersects`),
    # so either way round runs the same code. Two curves meet
    # where they cross or touch: exactly for two `Line`s, within
    # `_RADIUS_EPSILON` once an `Arc` is involved, since its points are
    # rounded. A region is tested by the cheapest exact method for that
    # shape: `Circle` via `closest_point`-then-`contains` (exact only
    # because a circle's containment is radial from its centre), `Rectangle`
    # and `Triangle` via endpoint containment (covers a curve wholly inside,
    # which no edge test would catch) plus their edges as `Line`s, and
    # `Sector` and `Polygon` the same way, a sector's edges being two radii
    # and an `Arc`. `Bezier` and `Spline` have no exact test against most
    # shapes, so they flatten themselves and test the segments (see
    # `Bezier.intersects`); a `Line` or `Arc` hands a test against one back
    # to it.
    def intersects(self, p: Point) -> Bool:
        """Whether `p` lies on it, within a billionth of its size: a point
        worked out along a line, such as `at(0.3)`, rounds to just beside
        it."""
        var along = self.end - self.start
        var slack = _ON_CURVE_PRECISION * max(abs(along.x), abs(along.y))
        return (
            _segment_distance_squared(p, self.start, self.end) <= slack * slack
        )

    def intersects(self, a: Arc) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        return a.intersects(self)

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

    def intersects(self, s: Sector) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if s._is_rounded():
            return self.intersects(s._outline())
        if s.contains(self.start) or s.contains(self.end):
            return True
        return s._boundary_meets(self)

    def intersects(self, p: Polygon) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if p._is_rounded():
            return self.intersects(p._outline())
        if p.contains(self.start) or p.contains(self.end):
            return True
        return p._boundary_meets(self)

    def intersects(self, p: Shape) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if p.contains(self.start) or p.contains(self.end):
            return True
        return _boundary_meets(p._flat, self)

    def intersects(self, c: Circle) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        return _overlaps(self, c)

    def intersects(self, c: Capsule) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        return _overlaps(self, c)

    def intersects(self, e: Ellipse) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        # Mapped onto the unit circle with `e`, the line is still one.
        if e._is_flat():
            return self.intersects(e._segment())
        return e._to_unit(self).intersects(_UNIT_CIRCLE)

    def intersects(self, r: Rectangle) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        return _overlaps(self, r)

    def intersects(self, t: Triangle) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        return _overlaps(self, t)

    def closest_point(self, p: Point) -> Point:
        """The point on the line nearest `p`."""
        return _closest_on_segment(p, self.start, self.end)

    def midpoint(self) -> Point:
        """The point halfway between `start` and `end`."""
        return self.start.lerp(self.end, 0.5)

    def center(self) -> Point:
        """Its anchor, the point `move_to` places: its `midpoint()`."""
        return self.midpoint()

    def move_by(self, delta: Vector) -> Self:
        """It moved by `delta`; this one is unchanged."""
        var moved = self.copy()
        moved.start = moved.start + delta
        moved.end = moved.end + delta
        return moved^

    def rotate(self, angle: Number, *, about: Point) -> Self:
        """It turned by `angle` radians, counter-clockwise, about `about`;
        this one is unchanged. Both ends turn."""
        var moved = self.copy()
        moved.start = about + (self.start - about).rotate(angle)
        moved.end = about + (self.end - about).rotate(angle)
        return moved^

    def scale(self, factor: Number, *, about: Point) -> Self:
        """It scaled evenly by `factor` about `about`, and its distance from
        `about`. A factor below 0 scales as 0, collapsing it onto `about`; this
        one is unchanged."""
        var f = max(Float64(factor), 0.0)
        var moved = self.copy()
        moved.start = about + (self.start - about) * f
        moved.end = about + (self.end - about) * f
        return moved^

    comptime _corner_count = 2

    def _core(self) -> _Core[Self._corner_count]:
        """The segment itself, grown by nothing."""
        return _Core[2]([self.start, self.end], 0.0)
