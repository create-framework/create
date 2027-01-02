"""`Path`, an open line of straight lines and curves."""

from std.math import max
from create.math import Number, Point, Transform, Vector
from .arc import Arc
from .bezier import Bezier
from .capsule import Capsule
from .circle import Circle
from .curve import Curve
from ._curve_tests import _CurveTests
from .ellipse import Ellipse
from .line import Line
from .polygon import Polygon
from .rectangle import Rectangle
from .sector import Sector
from .shape import Shape
from .spline import Spline
from .triangle import Triangle
from ._chain import (
    _chain_at,
    _chain_at_distance,
    _chain_bounds,
    _chain_center,
    _chain_closest_point,
    _chain_flatten,
    _chain_length,
    _chain_tangent,
)
from ._outline import _Outline, _Segment, _arc, _line, _quadratic


struct Path(Copyable, Curve, Equatable, Movable, Writable, _CurveTests):
    """An open line of straight lines and curves, one after another: a wave,
    a signature, a road on a map. `line_to`, `quadratic_to`, `bezier_to`,
    `arc_to`, `lines_to`, `beziers_to`, `close`, `at`, `tangent`, `length`,
    `at_distance`, `bounds`, `to_points`, `to_beziers`, `closest_point`,
    `intersects`, `center`, `move_to`, `move_by`, `rotate`, `scale`.

    A path is built a piece at a time from its start, each call returning a
    new path with the piece added, so the calls chain:

    ```mojo
    var hook = (
        Path((-50, 0))  # begun at a point
        .line_to((50, 0))
        .bezier_to((80, 0), (80, 60), (50, 60))
    )
    ```

    It is a `Curve`, traced from its start to its end, so it is stroked and
    never filled: the stroke's join where one piece meets the next, and its
    cap at both ends. `close()` gives the `Shape` it outlines, closed by a
    straight edge from its end back to its start, to fill.

    `t` runs from 0 at the start to 1 at the end, each piece taking an equal
    share whatever its length, as a `Spline`'s stretches do, so equal steps
    in `t` are not equal distances; `at_distance` is. A path with no pieces
    is its one point: `at` and `at_distance` give it, and `length` is 0.

    Each call copies the path, so building one of many pieces a piece at a
    time costs more the longer it gets: add a list of them at once with
    `lines_to` or `beziers_to` instead.
    """

    var _outline: _Outline

    def __init__(out self, start: Point, *points: Point):
        """A path begun at `start`, with a straight line to each of `points` in
        turn, such as `Path((0, 0), (50, 0), (50, 80))`. Given `start` alone, it
        has no pieces yet, for the calls after it to add to."""
        self._outline = _Outline(start)
        for p in points:
            self._line_to(p)

    def __init__(out self, points: List[Point]):
        """A path of straight lines through a list of `points`, in order, such
        as one built at run time. One of no points is a path of one point, the
        origin, as a `Spline` of none is."""
        self._outline = _Outline(points[0] if points else Point(0.0, 0.0))
        for i in range(1, len(points)):
            self._line_to(points[i])

    def __init__[C: Curve](out self, curve: C):
        """`curve`, any curve, as a path: a `Line` as one straight piece, and
        an `Arc`, `Bezier`, or `Spline` as the Béziers its `to_beziers` gives.
        A curve with none, such as an empty `Spline`, is a path of its one
        point, and an `Arc` with a negative radius, which draws nothing, the
        path of its centre."""
        comptime if C == Path:
            self = rebind[Path](curve).copy()
        elif C == Line:
            var l = rebind[Line](curve)
            self = Self(l.start)
            self._line_to(l.end)
        else:
            self = Path._from_beziers(curve.to_beziers(), curve.at(0.0))

    @staticmethod
    def _from_beziers(curves: List[Bezier], start: Point) -> Path:
        """`curves` as a path, or a path of the one point `start` when there
        are none."""
        var path = Path(start)
        if len(curves) > 0:
            path = Path(curves[0].start)
            path._beziers_to(curves)
        return path^

    def __eq__(self, other: Path) -> Bool:
        return self._outline == other._outline

    def __ne__(self, other: Path) -> Bool:
        return not (self == other)

    def write_to[W: Writer](self, mut writer: W):
        """The calls that build it, such as
        `Path(Point(0.0, 0.0)).line_to(Point(10.0, 0.0))`. A quadratic and
        an arc are kept as the cubic Béziers they make, so they print as
        `bezier_to`: the printed calls build the same path, though not
        always from the same calls."""
        writer.write("Path(", self._outline.start, ")")
        self._outline.write_pieces(writer)

    # Building: each call adds to a copy through its `_` twin.

    def line_to(self, end: Point) -> Self:
        """It with a straight line from its end to `end`; this one is
        unchanged."""
        var path = self.copy()
        path._line_to(end)
        return path^

    def quadratic_to(self, control: Point, end: Point) -> Self:
        """It with a quadratic Bézier from its end to `end`, pulled towards
        `control`; this one is unchanged. Kept as the cubic Bézier that
        traces the same curve."""
        var path = self.copy()
        path._outline.segments.append(
            _quadratic(path._outline.end(), control, end)
        )
        return path^

    def bezier_to(self, control1: Point, control2: Point, end: Point) -> Self:
        """It with a cubic Bézier from its end to `end`, shaped by
        `control1` and `control2` as a `Bezier` is; this one is
        unchanged."""
        var path = self.copy()
        path._outline.segments.append(
            _Segment(
                Bezier(path._outline.end(), control1, control2, end), False
            )
        )
        return path^

    def arc_to(self, center: Point, sweep_angle: Number) -> Self:
        """It with an arc from its end round the circle about `center`
        through it, by `sweep_angle` radians: counter-clockwise if positive,
        clockwise if negative. A sweep of more than a whole turn either way
        is a whole turn, as for an `Arc`. This one is unchanged. Kept as the
        Béziers `Arc.to_beziers` makes; an end at `center`, or a sweep of 0,
        adds nothing."""
        var path = self.copy()
        path._outline.segments.extend(
            _arc(path._outline.end(), center, Float64(sweep_angle))
        )
        return path^

    def lines_to(self, points: List[Point]) -> Self:
        """It with a straight line to each of `points` in turn, from its
        end; this one is unchanged. One call for many lines, so a long path
        isn't copied once for each."""
        var path = self.copy()
        for p in points:
            path._line_to(p)
        return path^

    def beziers_to(self, beziers: List[Bezier]) -> Self:
        """It with each of `beziers` in turn, from its end; this one is
        unchanged. Where one doesn't start where the path ends, a straight
        line joins them. One call for many curves, such as
        `spline.to_beziers()`, so a long path isn't copied once for each."""
        var path = self.copy()
        path._beziers_to(beziers)
        return path^

    def close(self) -> Shape:
        """The `Shape` it outlines: the path closed by a straight edge from
        its end back to its start, filled by `FillRule.EVEN_ODD`. The same
        as `Shape(path)`."""
        return Shape(self)

    def _line_to(mut self, end: Point):
        self._outline.segments.append(_line(self._outline.end(), end))

    def _beziers_to(mut self, beziers: List[Bezier]):
        for curve in beziers:
            if self._outline.end() != curve.start:
                self._line_to(curve.start)
            self._outline.segments.append(_Segment(curve, False))

    # As a curve: the chain of its pieces' Béziers, or its one point when it
    # has none.

    def to_beziers(self) -> List[Bezier]:
        """Its pieces as cubic Béziers, each ending where the next starts:
        a straight one with its controls at its thirds, so it traces the
        line at an even speed, as `Line.to_beziers` does."""
        return self._outline.to_beziers()

    def at(self, t: Number) -> Point:
        """The point at parameter `t`, clamped to 0..1: a path has no
        natural continuation past its ends."""
        if len(self._outline.segments) == 0:
            return self._outline.start
        return _chain_at(self.to_beziers(), Float64(t))

    def tangent(self, t: Number) -> Vector:
        """The derivative with respect to `t` at `t`, clamped to 0..1: the
        direction of travel, with a magnitude that is the speed `t` moves at.
        A joint belongs to the piece that starts there. Zero for a path with
        no pieces."""
        if len(self._outline.segments) == 0:
            return Vector(0.0, 0.0)
        return _chain_tangent(self.to_beziers(), Float64(t))

    def length(self) -> Float64:
        """The distance along it from its start to its end, as each piece's
        `Bezier.length` summed."""
        return _chain_length(self.to_beziers())

    def at_distance(self, distance: Number) -> Point:
        """The point `distance` along it from its start, clamped to its
        ends. Equal steps in `distance` are equal steps along it. Measures
        every piece per call; sample once per frame per entity, not in a
        tight loop."""
        if len(self._outline.segments) == 0:
            return self._outline.start
        return _chain_at_distance(self.to_beziers(), Float64(distance))

    def bounds(self) -> Rectangle:
        """The tightest axis-aligned rectangle around it, exactly: around
        its curves, not their control points. A rectangle of no size at its
        one point for a path with no pieces."""
        if len(self._outline.segments) == 0:
            return Rectangle(self._outline.start, 0.0, 0.0)
        return _chain_bounds(self.to_beziers())

    def to_points(self, *, tolerance: Number) -> List[Point]:
        """Points along it, from its start to its end inclusive, straying
        from it by at most `tolerance` between them: a straight piece adds
        its end alone. A path with no pieces gives its one point."""
        var points: List[Point] = [self._outline.start]
        var t = Float64(tolerance)
        for segment in self._outline.segments:
            if segment.straight:
                points.append(segment.curve.end)
                continue
            var part = segment.curve.to_points(tolerance=t)
            for i in range(1, len(part)):
                points.append(part[i])
        return points^

    def closest_point(self, p: Point) -> Point:
        """The point on it nearest `p`: the nearest of each piece's. A path
        with no pieces gives its one point."""
        if len(self._outline.segments) == 0:
            return self._outline.start
        return _chain_closest_point(self.to_beziers(), p)

    def center(self) -> Point:
        """Its anchor, the point `move_to` places: the centroid of the path
        as a thin wire, each piece weighed by its length, as `Bezier.center`
        describes, so turning or scaling it turns or scales it exactly, to
        rounding. A path of no length gives its start."""
        var centroid = _chain_center(self.to_beziers())
        if centroid:
            return centroid.value()
        return self._outline.start

    # A path meets something where one of its pieces does: see
    # `Bezier.intersects` for how closely each follows its curve. A path
    # with no pieces is its one point, a line of no length.

    def intersects(self, p: Point) -> Bool:
        """Whether `p` lies on it."""
        if len(self._outline.segments) == 0:
            return self._as_line().intersects(p)
        for curve in self.to_beziers():
            if curve.intersects(p):
                return True
        return False

    def intersects(self, l: Line) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if len(self._outline.segments) == 0:
            return self._as_line().intersects(l)
        for curve in self.to_beziers():
            if curve.intersects(l):
                return True
        return False

    def intersects(self, a: Arc) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if len(self._outline.segments) == 0:
            return self._as_line().intersects(a)
        for curve in self.to_beziers():
            if curve.intersects(a):
                return True
        return False

    def intersects(self, b: Bezier) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if len(self._outline.segments) == 0:
            return self._as_line().intersects(b)
        for curve in self.to_beziers():
            if curve.intersects(b):
                return True
        return False

    def intersects(self, s: Spline) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if len(self._outline.segments) == 0:
            return self._as_line().intersects(s)
        for curve in self.to_beziers():
            if curve.intersects(s):
                return True
        return False

    def intersects(self, c: Circle) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if len(self._outline.segments) == 0:
            return self._as_line().intersects(c)
        for curve in self.to_beziers():
            if curve.intersects(c):
                return True
        return False

    def intersects(self, c: Capsule) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if len(self._outline.segments) == 0:
            return self._as_line().intersects(c)
        for curve in self.to_beziers():
            if curve.intersects(c):
                return True
        return False

    def intersects(self, e: Ellipse) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if len(self._outline.segments) == 0:
            return self._as_line().intersects(e)
        for curve in self.to_beziers():
            if curve.intersects(e):
                return True
        return False

    def intersects(self, r: Rectangle) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if len(self._outline.segments) == 0:
            return self._as_line().intersects(r)
        for curve in self.to_beziers():
            if curve.intersects(r):
                return True
        return False

    def intersects(self, t: Triangle) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if len(self._outline.segments) == 0:
            return self._as_line().intersects(t)
        for curve in self.to_beziers():
            if curve.intersects(t):
                return True
        return False

    def intersects(self, s: Sector) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if len(self._outline.segments) == 0:
            return self._as_line().intersects(s)
        for curve in self.to_beziers():
            if curve.intersects(s):
                return True
        return False

    def intersects(self, p: Polygon) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if len(self._outline.segments) == 0:
            return self._as_line().intersects(p)
        for curve in self.to_beziers():
            if curve.intersects(p):
                return True
        return False

    def intersects(self, s: Shape) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if len(self._outline.segments) == 0:
            return self._as_line().intersects(s)
        for curve in self.to_beziers():
            if curve.intersects(s):
                return True
        return False

    def intersects(self, other: Path) -> Bool:
        """Whether it crosses or touches the other curve or shape: shares a
        point with it, a shape's inside included."""
        if len(self._outline.segments) == 0:
            return other.intersects(self._as_line())
        for curve in self.to_beziers():
            if other.intersects(curve):
                return True
        return False

    def _as_line(self) -> Line:
        """A path with no pieces, as the line of no length at its point."""
        return Line(self._outline.start, self._outline.start)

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
        """It scaled evenly by `factor` about `about`: its pieces, and their
        distance from `about`. A factor below 0 scales as 0, collapsing it
        onto `about`; this one is unchanged."""
        var f = max(Float64(factor), 0.0)
        return self._mapped(
            Transform(translation=Vector(about) * (1.0 - f), scale=f)
        )

    def _mapped(self, t: Transform) -> Self:
        var path = self.copy()
        path._outline = path._outline.mapped(t)
        return path^
