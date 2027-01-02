"""The shortest move that takes one shape out of another: what
`Geometry.separation` does.

Moving `a` by a vector `v` makes it touch `b` exactly when `v` is the
difference between a point of `b` and a point of `a`. So the moves that leave
the two overlapping fill a shape of their own, their *difference*, and the
shortest move that separates them goes to the point of its edge nearest no
move at all, the origin.

The difference of two convex shapes is convex, with the edges of both in order
of their direction, and its nearest edge is found at once. That decides a
`Circle`, `Capsule`, `Rectangle`, `Triangle`, and `Line` against each other
exactly, as convex cores grown by a radius (see `_collider.mojo`).

Any other shape is followed by short lines, as its tests follow it. Wherever
two such shapes only touch, a corner of one lies on an edge of the other, so
the edge of their difference is made of the edges of each slid along the
corners of the other. The point of it nearest the origin is straight across
from the origin on one of those, or where two cross. Not all of those points
are on the edge of the difference, since another part of the shapes may still
overlap there, so each is tried, the nearest first.
"""

from std.math import atan2, max, min
from create.math import PI, Point, Vector
from .bezier import _curve_segments
from .curve import Curve
from .fill_rule import FillRule
from .geometry import Geometry
from .line import Line
from .region import Region
from .shape import Shape
from ._collider import _Collider
from ._rings import (
    _Bands,
    _Rings,
    _contains_point,
    _contains_point_near,
    _pieces,
)
from ._shared import _closest_on_segment, _segments_meet


comptime _ORIGIN = Point(0.0, 0.0)

comptime _STRAIGHT = 1e-9
"""How far, in radians, a corner may turn the wrong way and its outline still
count as convex: where a curve runs on into a line, rounding bends it."""

comptime _CLEAR = 1e-8
"""How far past a way out, as a fraction of the largest coordinate, is looked
at to tell whether it leads clear: further than rounding moves an edge."""

comptime _NARROWEST = 1e-3
"""How far from facing each other, as 1 plus the cosine of the angle between
them, two edges must be for the corner between them to count as a way out."""


def _separation[A: Geometry, B: Geometry](a: A, b: B) -> Vector:
    """The shortest move that takes `a` out of `b`; see the module's
    docstring."""
    comptime if conforms_to(A, _Collider) and conforms_to(B, _Collider):
        var core_a = a._core()
        var core_b = b._core()
        var points_a = List[Point]()
        for p in core_a.corners:
            points_a.append(p)
        var points_b = List[Point]()
        for p in core_b.corners:
            points_b.append(p)
        return _way_out(
            _difference(_hull(points_b), _hull(_negated(points_a))),
            core_a.radius + core_b.radius,
        )
    else:
        if not a.intersects(b):
            return Vector.ZERO
        return _way_clear(_flat(a), _flat(b))


def _flat[G: Geometry](g: G) -> _Rings:
    """`g` as loops of short lines. A curve is a loop there and back, which
    encloses nothing."""
    comptime if conforms_to(G, Curve):
        var rings = _Rings(even_odd=False)
        var segments = _curve_segments(g)
        if len(segments) > 0:
            rings.begin_loop(segments[0].start)
            for s in segments:
                rings.append_point(s.end)
            for i in range(len(segments) - 1, 0, -1):
                rings.append_point(segments[i].start)
        return rings^
    elif G == Shape:
        return rebind[Shape](g)._flat.copy()
    elif conforms_to(G, Region):
        return Shape(g, fill_rule=FillRule.NONZERO)._flat.copy()
    else:
        return _Rings(even_odd=False)


def _negated(points: List[Point]) -> List[Point]:
    return [Point(-p.x, -p.y) for p in points]


def _is_convex(region: _Rings) -> Bool:
    """Whether `region` is one loop that goes once round, always turning the
    same way."""
    if len(region.loop_starts()) != 1:
        return False
    var points = List[Point](capacity=len(region.points))
    for p in region.points:
        if len(points) == 0 or points[len(points) - 1] != p:
            points.append(p)
    while len(points) > 1 and points[len(points) - 1] == points[0]:
        _ = points.pop()
    var n = len(points)
    var total = 0.0
    var least = 0.0
    var most = 0.0
    for i in range(n):
        var u = points[(i + 1) % n] - points[i]
        var v = points[(i + 2) % n] - points[(i + 1) % n]
        var turn = atan2(u.cross(v), u.dot(v))
        total += turn
        least = min(least, turn)
        most = max(most, turn)
    if abs(total) > 3.0 * PI:
        return False
    return least >= -_STRAIGHT if total > 0.0 else most <= _STRAIGHT


def _hull(points: List[Point]) -> List[Point]:
    """The smallest convex polygon round `points`: its corners
    counter-clockwise from the leftmost one, the lowest of those level. Two
    points for points in a line, and one for a single place. (Andrew's
    monotone chain.)"""
    var sorted = points.copy()
    sort(sorted, lambda (a, b): a.x < b.x or (a.x == b.x and a.y < b.y))
    var hull = List[Point](capacity=len(points) + 1)
    # Along the bottom from left to right, then back along the top.
    for way in range(2):
        var kept = len(hull)
        for i in range(len(sorted)):
            var p = sorted[i if way == 0 else len(sorted) - 1 - i]
            while (
                len(hull) >= kept + 2
                and (hull[len(hull) - 1] - hull[len(hull) - 2]).cross(
                    p - hull[len(hull) - 1]
                )
                <= 0.0
            ):
                _ = hull.pop()
            if len(hull) == kept or hull[len(hull) - 1] != p:
                hull.append(p)
        # The last point begins the other way, or is the first again.
        if len(hull) - kept > 1 or way == 1:
            _ = hull.pop()
    if len(hull) == 0 and len(sorted) > 0:
        hull.append(sorted[0])
    return hull^


def _difference(b: List[Point], negated_a: List[Point]) -> List[Point]:
    """Every point of the convex `b` plus every one of the convex `negated_a`:
    a convex polygon with the edges of both, in order of their direction. Each
    is as `_hull` gives it, so the edges of each already are in that order,
    from the same direction on."""
    var n = len(b)
    var m = len(negated_a)
    if n == 0 or m == 0:
        return []
    var sum = List[Point](capacity=n + m)
    var i = 0
    var j = 0
    # A single point has no edges.
    var edges_b = n if n > 1 else 0
    var edges_a = m if m > 1 else 0
    while True:
        sum.append(b[i % n] + Vector(negated_a[j % m]))
        if i == edges_b and j == edges_a:
            break
        if j == edges_a:
            i += 1
        elif i == edges_b:
            j += 1
        else:
            var u = b[(i + 1) % n] - b[i]
            var v = negated_a[(j + 1) % m] - negated_a[j]
            if u.cross(v) >= 0.0:
                i += 1
            else:
                j += 1
    # The last point is the first again, unless it is the only one.
    if len(sum) > 1:
        _ = sum.pop()
    return sum^


def _way_out(polygon: List[Point], radius: Float64) -> Vector:
    """The shortest way from the origin out of the convex `polygon` grown by
    `radius`, or zero where the origin isn't inside."""
    var n = len(polygon)
    if n == 0:
        return Vector.ZERO
    # Inside the polygon, the nearest edge is straight across one side.
    if n > 2:
        var depth = Float64.max
        var outward = Vector.ZERO
        for i in range(n):
            var along = polygon[(i + 1) % n] - polygon[i]
            var length = along.magnitude()
            if length == 0.0:
                continue
            var normal = Vector(along.y, -along.x) * (1.0 / length)
            var away = Vector(polygon[i]).dot(normal)
            if away < depth:
                depth = away
                outward = normal
        if depth >= 0.0:
            return outward * (depth + radius)
    # Outside it, within the radius: straight away from its nearest point.
    var nearest = _nearest_on(polygon)
    var distance = Vector(nearest).magnitude()
    if distance >= radius:
        return Vector.ZERO
    if distance > 0.0:
        return Vector(nearest) * (-(radius - distance) / distance)
    # On a polygon that is only a line or a point: square to it, or up.
    var along = polygon[n - 1] - polygon[0]
    if along.magnitude_squared() == 0.0:
        return Vector(0.0, radius)
    return Vector(-along.y, along.x).with_magnitude(radius)


def _nearest_on(polygon: List[Point]) -> Point:
    """The point on the edges of `polygon` nearest the origin."""
    var best = polygon[0]
    for i in range(len(polygon)):
        var q = _closest_on_segment(
            _ORIGIN, polygon[i], polygon[(i + 1) % len(polygon)]
        )
        if q.distance_squared(_ORIGIN) < best.distance_squared(_ORIGIN):
            best = q
    return best


@fieldwise_init
struct _Corner(ImplicitlyCopyable, Movable):
    """A corner that sticks out of an outline, from the edge that runs into it
    to the one that runs out. Zero vectors stand for a point on its own, which
    sticks out every way."""

    var point: Point
    var into: Vector
    var out_of: Vector

    def faces(self, along: Vector) -> Bool:
        """Whether an edge running `along` can slide round the corner: its
        direction is between those of the corner's two edges."""
        return self.into.cross(along) >= 0.0 and along.cross(self.out_of) >= 0.0


struct _Outline(Movable):
    """The edges of a region, each with the inside on its left, and the corners
    of them that stick out."""

    var edges: List[Line]
    var corners: List[_Corner]

    def __init__(out self, region: _Rings):
        var pieces = _pieces(region)
        self.edges = pieces.rim.copy()
        self.edges.extend(pieces.bare.copy())
        self.corners = List[_Corner]()
        # In order of where they start, to find those that leave a corner.
        sort(self.edges, lambda (a, b): a.start.x < b.start.x)
        for e in self.edges:
            var into = e.end - e.start
            # The first edge that starts no further left than this one ends.
            var lo = 0
            var hi = len(self.edges)
            while lo < hi:
                var middle = (lo + hi) // 2
                if self.edges[middle].start.x < e.end.x:
                    lo = middle + 1
                else:
                    hi = middle
            while lo < len(self.edges) and self.edges[lo].start.x == e.end.x:
                ref next = self.edges[lo]
                lo += 1
                var out_of = next.end - next.start
                if next.start == e.end and into.cross(out_of) >= 0.0:
                    self.corners.append(_Corner(e.end, into, out_of))
        # A loop may be a single point, which has no edges.
        for p in region.loop_starts():
            self.corners.append(_Corner(p, Vector.ZERO, Vector.ZERO))


@fieldwise_init
struct _Side(ImplicitlyCopyable, Movable):
    """An edge of one shape slid along a corner of the other: what may be part
    of the edge of their difference."""

    var line: Line
    var normal: Vector
    """The way out across it, of length 1."""
    var away: Float64
    """How far out the origin is from it, less than 0 when it is beyond."""

    def holds(self, p: Point, slack: Float64) -> Bool:
        """Whether `p`, which is in line with it, is between its ends."""
        var along = Vector(-self.normal.y, self.normal.x)
        return (p - self.line.start).dot(along) >= -slack and (
            p - self.line.end
        ).dot(along) <= slack


@fieldwise_init
struct _Way(ImplicitlyCopyable, Movable):
    """A move that may lead clear, and a little further past it."""

    var move: Vector
    var past: Vector


def _add_sides(
    edges: List[Line], corners: List[_Corner], mut sides: List[_Side]
):
    """Add to `sides` each of `edges` slid along every one of `corners` it can
    slide round."""
    for e in edges:
        var along = e.end - e.start
        var length = along.magnitude()
        if length == 0.0:
            continue
        var normal = Vector(along.y, -along.x) * (1.0 / length)
        for corner in corners:
            if corner.faces(along):
                var by = Vector(corner.point)
                var line = Line(e.start + by, e.end + by)
                sides.append(
                    _Side(line, normal, Vector(line.start).dot(normal))
                )


def _way_clear(a: _Rings, b: _Rings) -> Vector:
    """The shortest way to move the region `a` clear of the region `b`, or zero
    where they don't overlap."""
    var bands = _Bands(b)
    if not _meet_moved(a, b, bands, Vector.ZERO):
        return Vector.ZERO
    var negated = a.copy()
    for ref p in negated.points:
        p = Point(-p.x, -p.y)

    # Out of the smallest convex shapes round the two always leads clear. Where
    # the two are those shapes, it is the shortest way, and otherwise only a
    # shorter one is looked for.
    var best = _way_out(
        _difference(_hull(b.points), _hull(negated.points)), 0.0
    )
    if _is_convex(a) and _is_convex(b):
        return best
    var reach = best.magnitude()

    var largest = 0.0
    for p in a.points:
        largest = max(largest, max(abs(p.x), abs(p.y)))
    for p in b.points:
        largest = max(largest, max(abs(p.x), abs(p.y)))
    var clear = _CLEAR * largest

    var sides = List[_Side]()
    var outline_a = _Outline(negated)
    var outline_b = _Outline(b)
    _add_sides(outline_a.edges, outline_b.corners, sides)
    _add_sides(outline_b.edges, outline_a.corners, sides)

    # Straight across from the origin.
    var ways = List[_Way]()
    for side in sides:
        var move = side.normal * max(side.away, 0.0)
        if (
            side.away >= -clear
            and side.away < reach
            and side.holds(_ORIGIN + move, 0.0)
        ):
            ways.append(_Way(move, side.normal * clear))
    _take_shortest(ways, a, b, bands, best)
    reach = best.magnitude()

    # In the corner between two of them that both hold the way back, which is
    # where the way out is between the ways out across the two.
    var near = List[_Side]()
    for side in sides:
        var q = _closest_on_segment(_ORIGIN, side.line.start, side.line.end)
        if Vector(q).magnitude() < reach:
            near.append(side)
    ways.clear()
    for i in range(len(near)):
        ref m = near[i]
        for j in range(i + 1, len(near)):
            ref n = near[j]
            var across = m.normal.cross(n.normal)
            var facing = 1.0 + m.normal.dot(n.normal)
            if across == 0.0 or facing < _NARROWEST:
                continue
            var move = (
                Vector(n.normal.y, -n.normal.x) * m.away
                - Vector(m.normal.y, -m.normal.x) * n.away
            ) * (1.0 / across)
            if (
                move.magnitude() < reach
                and move.cross(n.normal) * across >= 0.0
                and m.normal.cross(move) * across >= 0.0
                and m.holds(_ORIGIN + move, clear)
                and n.holds(_ORIGIN + move, clear)
            ):
                ways.append(
                    _Way(move, (m.normal + n.normal) * (clear / facing))
                )
    _take_shortest(ways, a, b, bands, best)
    return best


def _take_shortest(
    mut ways: List[_Way], a: _Rings, b: _Rings, bands: _Bands, mut best: Vector
):
    """Make `best` the shortest of `ways` that leads `a` clear of `b`, if any
    does."""
    sort(
        ways,
        lambda (v, w): v.move.magnitude_squared() < w.move.magnitude_squared(),
    )
    for way in ways:
        if not _meet_moved(a, b, bands, way.move + way.past):
            best = way.move
            return


def _meet_moved(a: _Rings, b: _Rings, bands: _Bands, move: Vector) -> Bool:
    """Whether `a`, moved by `move`, shares any point with `b`, whose bands are
    `bands`."""
    for i in range(a._edge_count()):
        var e = a._edge(i)
        var start = e.start + move
        var end = e.end + move
        for j in bands.near(min(start.y, end.y), max(start.y, end.y)):
            var other = b._edge(j)
            if max(other.start.x, other.end.x) < min(start.x, end.x) or min(
                other.start.x, other.end.x
            ) > max(start.x, end.x):
                continue
            if _segments_meet(start, end, other.start, other.end):
                return True
    # No edges meet, so a loop is all inside the other region or all outside.
    for p in a.loop_starts():
        if _contains_point_near(b, bands, p + move):
            return True
    for p in b.loop_starts():
        if _contains_point(a, p - move):
            return True
    return False
