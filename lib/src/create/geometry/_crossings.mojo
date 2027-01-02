"""Where the outlines of two shapes, or two curves, meet: what
`Geometry.intersection_points` does.

Each of the two is taken as a list of edges, straight lines and arcs, in
order along it. A `Line`, an `Arc`, and the outline of every shape made of
them, its rounded corners included, is its edges exactly; the other curves,
an `Ellipse`, and a `Shape` are followed by short lines, as `intersects`
follows them. Every edge of one is then tried against every edge of the
other.
"""

from std.math import max, min
from create.math import TAU, Point
from .arc import Arc
from .bezier import _curve_segments
from .capsule import Capsule
from .circle import Circle
from .curve import Curve
from .ellipse import Ellipse
from .geometry import Geometry
from .line import Line
from .polygon import Polygon
from .rectangle import Rectangle
from .region import Region
from .sector import Sector
from .shape import Shape
from .triangle import Triangle
from ._collider import _segment_distance_squared
from ._fillet import _SHARP, _Turn
from ._rings import _edges
from ._shared import _segments_meet


comptime _SAME_PLACE = 1e-7
"""How near each other, as a fraction of the larger shape's size, two
crossings may be and still be one. Two edges that meet at a corner each give
the corner, and where a line or a circle touches a circle, rounding parts the
one point into two about 1e-8 of the radius apart."""

comptime _PARALLEL = 1e-9
"""The sine of the angle below which two lines count as running along each
other, and how near, as a fraction of the longer one's length, they must be to
meet there: lines that share an edge of a turned shape are parted by
rounding."""


struct _Edge(ImplicitlyCopyable, Movable):
    """One edge of an outline: `line`, or `arc` where `is_arc`."""

    var line: Line
    var arc: Arc
    var is_arc: Bool

    def __init__(out self, line: Line):
        self.line = line
        self.arc = Arc(line.start, 0.0, 0.0, 0.0)
        self.is_arc = False

    def __init__(out self, arc: Arc):
        self.line = Line(arc.position, arc.position)
        self.arc = arc
        self.is_arc = True


@fieldwise_init
struct _Crossing(ImplicitlyCopyable, Movable):
    """A place where two edges meet, and how far along the first it is."""

    var t: Float64
    var point: Point


def _crossings[A: Geometry, B: Geometry](a: A, b: B) -> List[Point]:
    """Where the outlines of `a` and `b` meet, in order along `a`'s, each
    place once."""
    var edges = _outline_edges(a)
    var others = _outline_edges(b)
    var found = List[Point]()
    if len(edges) == 0 or len(others) == 0:
        return found^
    var bounds_a = a.bounds()
    var bounds_b = b.bounds()
    var size = max(
        max(bounds_a.width, bounds_a.height),
        max(bounds_b.width, bounds_b.height),
    )
    var near = _SAME_PLACE * size
    for edge in edges:
        var along = List[_Crossing]()
        for other in others:
            _cross(edge, other, along)
        sort(along, lambda (c, d): c.t < d.t)
        for crossing in along:
            var is_new = True
            for p in found:
                if p.distance_squared(crossing.point) <= near * near:
                    is_new = False
                    break
            if is_new:
                found.append(crossing.point)
    return found^


def _outline_edges[G: Geometry](g: G) -> List[_Edge]:
    """The edges of `g`, in order along it."""
    comptime if G == Arc:
        return [_Edge(rebind[Arc](g))]
    elif conforms_to(G, Curve):
        return [_Edge(line) for line in _curve_segments(g)]
    elif G == Circle:
        var c = rebind[Circle](g)
        return [_Edge(Arc(c.position, c.radius, 0.0, TAU))]
    elif G == Capsule:
        var c = rebind[Capsule](g)
        if c.radius <= 0.0:
            return [_Edge(c._spine())]
        var sides = c._sides()
        var caps = c._caps()
        return [
            _Edge(sides[0]),
            _Edge(caps[0]),
            _Edge(sides[1]),
            _Edge(caps[1]),
        ]
    elif G == Rectangle:
        return _turn_edges(rebind[Rectangle](g)._turns())
    elif G == Triangle:
        return _turn_edges(rebind[Triangle](g)._turns())
    elif G == Polygon:
        return _turn_edges(rebind[Polygon](g)._turns())
    elif G == Sector:
        var s = rebind[Sector](g)
        # A whole disc has no straight edges: its two radii lie inside it.
        if abs(s.sweep_angle) >= TAU:
            return [_Edge(s.arc())]
        return _turn_edges(s._turns())
    elif G == Ellipse:
        var e = rebind[Ellipse](g)
        if e._is_flat():
            return [_Edge(e._segment()._spine())]
        return _turn_edges(e._outline()._turns())
    else:
        return [_Edge(line) for line in _edges(rebind[Shape](g)._flat)]


def _turn_edges(turns: List[_Turn]) -> List[_Edge]:
    """The arcs of `turns` and the straight edges that join them, the last
    back to the first. An edge of no length is left out, unless it is all
    there is."""
    var edges = List[_Edge]()
    for i in range(len(turns)):
        ref turn = turns[i]
        if turn.kind != _SHARP:
            edges.append(
                _Edge(Arc(turn.center, turn.radius, turn.start, turn.sweep))
            )
        var side = Line(turn.last(), turns[(i + 1) % len(turns)].first())
        if side.start != side.end:
            edges.append(_Edge(side))
    if len(edges) == 0 and len(turns) > 0:
        edges.append(_Edge(Line(turns[0].first(), turns[0].first())))
    return edges^


def _cross(a: _Edge, b: _Edge, mut found: List[_Crossing]):
    """Add where `a` and `b` meet to `found`."""
    if a.is_arc and b.is_arc:
        for p in a.arc._meetings(b.arc):
            found.append(_Crossing(a.arc._fraction_to(p), p))
    elif a.is_arc:
        for crossing in _line_meets_arc(b.line, a.arc):
            found.append(
                _Crossing(a.arc._fraction_to(crossing.point), crossing.point)
            )
    elif b.is_arc:
        found.extend(_line_meets_arc(a.line, b.arc))
    else:
        _cross_lines(a.line, b.line, found)


def _line_meets_arc(l: Line, a: Arc) -> List[_Crossing]:
    """Where `l` meets `a`, by how far along `l` it is."""
    if l.start == l.end:
        if a.intersects(l.start):
            return [_Crossing(0.0, l.start)]
        return []
    var found = List[_Crossing]()
    var near = a._nearings(l)
    if near:
        for t in [near.value()[0], near.value()[1]]:
            var p = l.at(t)
            if a.intersects(p):
                found.append(_Crossing(t, p))
    return found^


def _cross_lines(a: Line, b: Line, mut found: List[_Crossing]):
    """Add where `a` crosses `b` to `found`, or where they run along each
    other, both ends of what they share."""
    var d = a.end - a.start
    var e = b.end - b.start
    var across = d.cross(e)
    var lengths = d.magnitude() * e.magnitude()
    if abs(across) > _PARALLEL * lengths:
        if _segments_meet(a.start, a.end, b.start, b.end):
            var t = (b.start - a.start).cross(e) / across
            t = max(0.0, min(t, 1.0))
            found.append(_Crossing(t, a.at(t)))
        return
    var near = _PARALLEL * max(d.magnitude(), e.magnitude())
    for p in [a.start, a.end]:
        if _segment_distance_squared(p, b.start, b.end) <= near * near:
            found.append(_Crossing(0.0 if p == a.start else 1.0, p))
    for p in [b.start, b.end]:
        if _segment_distance_squared(p, a.start, a.end) <= near * near:
            var length_squared = d.magnitude_squared()
            var t = (p - a.start).dot(
                d
            ) / length_squared if length_squared > 0.0 else 0.0
            found.append(_Crossing(t, p))
