"""Combining two regions into one `Shape`: what `Region.merge` and the
other set operations share.

Both regions are taken as their flattened outlines, closed loops of
straight edges, each under its own fill rule. The overlay works in five
steps:

1. **Snap.** Every point is rounded to a grid far finer than any shape,
   so a point worked out twice the same way is the same point, and edges
   lying on each other have equal ends.
2. **Split.** Every edge is cut wherever another edge, of either region,
   crosses it or ends on it, so no two pieces cross: they meet only at
   their ends, or lie on each other. The cuts are snapped too, which can
   bend an edge across another, so the pieces are split again until none
   are cut.
3. **Group.** Pieces lying on each other are gathered into one, which
   remembers how much each region's winding changes across it.
4. **Classify.** Each region's winding on either side of a piece is
   counted from the pieces themselves, not the edges they were cut from,
   which may pass on the other side of a vertex, and the operation says which sides are inside the result. A
   piece with the inside on one side only is kept, turned so the inside
   is on its left.
5. **Chain.** The kept pieces are joined end to end into loops, which
   make the new shape.

Every flattened edge remembers the curve it was cut from, and how far
along it, so a run of kept pieces from one curve becomes that part of the
curve again, and the result keeps its curves rather than many short
lines.

Outer loops run counter-clockwise and holes clockwise, and loops only
touch, never cross, so the even-odd and nonzero rules fill the result
alike.
"""

from std.math import atan2, max, min
from create.math import Point, Vector
from .bezier import Bezier, _INTERSECT_PRECISION
from .curve import Curve
from .fill_rule import FillRule
from .region import Region
from .shape import Shape
from ._outline import _Segment
from ._rings import _Bands, _Rings
from ._shared import _closest_on_segment, _orientation, _winds


struct _Op(Equatable, ImplicitlyCopyable, Movable):
    """Which set operation `_combine` makes."""

    var value: Int

    comptime MERGE = _Op(0)
    """Inside either."""
    comptime XOR = _Op(1)
    """Inside one but not the other."""
    comptime SUBTRACT = _Op(2)
    """Inside the first but not the second."""
    comptime CLIP = _Op(3)
    """Inside both."""

    def __init__(out self, value: Int):
        self.value = value

    def __eq__(self, other: _Op) -> Bool:
        return self.value == other.value

    def __ne__(self, other: _Op) -> Bool:
        return self.value != other.value

    def inside(self, in_a: Bool, in_b: Bool) -> Bool:
        """Whether a place inside the first region or not, and the second
        or not, is inside the result."""
        if self == _Op.XOR:
            return in_a != in_b
        if self == _Op.SUBTRACT:
            return in_a and not in_b
        if self == _Op.CLIP:
            return in_a and in_b
        return in_a or in_b


def _combine[A: Region, B: Region](a: A, b: B, op: _Op) -> Shape:
    """`a` and `b` combined by `op` into a new shape; see the module's
    docstring."""
    var overlay = _overlay(_Flat.of(a), _Flat.of(b))
    var kept = _Kept()
    for g in overlay.groups:
        var left = op.inside(g.left_a, g.left_b)
        var right = op.inside(g.right_a, g.right_b)
        if left and not right:
            _ = kept.add(g.low, g.high, g.source, g.t_low, g.t_high)
        elif right and not left:
            _ = kept.add(g.high, g.low, g.source, g.t_high, g.t_low)
    var shape = Shape()
    var traced = _trace(overlay.vertices, kept)
    ref loops = traced[0]
    ref closed = traced[1]
    for i in range(len(loops)):
        if len(loops[i]) < 3 and closed[i]:
            continue
        _add_loop(
            shape, loops[i], closed[i], overlay.vertices, kept, overlay.curves
        )
    return shape^


struct _Flat(Movable):
    """A region's outlines flattened into loops of straight edges, and
    where each edge came from: edge `i`, from point `i` to the next, lies
    along `curves[sources[i]]` from `t0s[i]` to `t1s[i]`, or is straight
    where `sources[i]` is -1."""

    var rings: _Rings
    var curves: List[Bezier]
    var sources: List[Int]
    var t0s: List[Float64]
    var t1s: List[Float64]

    def __init__(out self, *, even_odd: Bool):
        self.rings = _Rings(even_odd=even_odd)
        self.curves = List[Bezier]()
        self.sources = List[Int]()
        self.t0s = List[Float64]()
        self.t1s = List[Float64]()

    @staticmethod
    def of[R: Region](r: R) -> _Flat:
        """`r`'s outlines flattened, as a `Shape`'s tests flatten them,
        under its own fill rule: a `Shape`'s own, and the nonzero rule for
        every other region, which is filled solid as a `Polygon` is."""
        comptime if R == Shape:
            return _Flat._of_shape(rebind[Shape](r))
        else:
            return _Flat._of_shape(Shape(r, fill_rule=FillRule.NONZERO))

    @staticmethod
    def _of_shape(shape: Shape) -> _Flat:
        var flat = _Flat(even_odd=shape.fill_rule() == FillRule.EVEN_ODD)
        for outline in shape._outlines:
            flat.begin_loop(outline.start)
            for segment in outline.segments:
                flat.append_segment(segment)
        return flat^

    @staticmethod
    def of_curve[C: Curve](curve: C) -> _Flat:
        """`curve` flattened as a `Shape`'s tests flatten it, as one loop
        that runs along it and back again, so it winds round no point. An
        edge running the way the curve goes has `t0s[i] < t1s[i]`, straight
        or not, and one running back the other way round."""
        var along = _Flat(even_odd=False)
        var shape = Shape(curve)
        ref outlines = shape._outlines
        if len(outlines) == 0:
            return along^
        along.begin_loop(outlines[0].start)
        for segment in outlines[0].segments:
            along.append_segment(segment)
        # `along` is the way there; its last edge, back to the start, is
        # not part of the curve.
        var points = along.rings.points.copy()
        var flat = _Flat(even_odd=False)
        flat.curves = along.curves.copy()
        flat.begin_loop(points[0])
        for k in range(1, len(points)):
            flat.append_point(
                points[k],
                along.sources[k - 1],
                along.t0s[k - 1],
                along.t1s[k - 1],
            )
        # The way back, ending with the edge back to the start, which
        # closes the loop.
        for k in range(len(points) - 2, 0, -1):
            flat.append_point(
                points[k], along.sources[k], along.t1s[k], along.t0s[k]
            )
        if len(points) > 1:
            var closing = len(flat.rings.points) - 1
            flat.sources[closing] = along.sources[0]
            flat.t0s[closing] = along.t1s[0]
            flat.t1s[closing] = along.t0s[0]
        return flat^

    def append_segment(mut self, segment: _Segment):
        """Add `segment`, flattened, to the last loop: its end alone if
        straight, as a fraction 0 to 1 along it, else points along its
        curve."""
        if segment.straight:
            self.append_point(segment.curve.end, -1, 0.0, 1.0)
            return
        var c = segment.curve
        var source = len(self.curves)
        self.curves.append(c)
        var points = c.to_points(tolerance=_INTERSECT_PRECISION * c._size())
        var n = Float64(len(points) - 1)
        for k in range(1, len(points)):
            self.append_point(
                points[k],
                source,
                Float64(k - 1) / n,
                Float64(k) / n,
            )

    def begin_loop(mut self, p: Point):
        """Start a new loop at `p`; the edge back to it, closing the loop,
        is straight."""
        self.rings.begin_loop(p)
        self.sources.append(-1)
        self.t0s.append(0.0)
        self.t1s.append(0.0)

    def append_point(mut self, p: Point, source: Int, t0: Float64, t1: Float64):
        """Add `p` to the last loop, the edge to it from the point before
        lying along curve `source` from `t0` to `t1`."""
        self.set_last_edge(source, t0, t1)
        self.rings.append_point(p)
        self.sources.append(-1)
        self.t0s.append(0.0)
        self.t1s.append(0.0)

    def set_last_edge(mut self, source: Int, t0: Float64, t1: Float64):
        """Say that the last loop's last edge, back to its first point, lies
        along curve `source` from `t0` to `t1`."""
        var i = len(self.rings.points) - 1
        self.sources[i] = source
        self.t0s[i] = t0
        self.t1s[i] = t1

    def t_at(self, i: Int, s: Float64) -> Float64:
        """How far along its curve edge `i` is, a fraction `s` along it."""
        return self.t0s[i] + (self.t1s[i] - self.t0s[i]) * s


struct _Vertex(Comparable, ImplicitlyCopyable, Movable):
    """A point ordered by x, then y, so equal points sort together."""

    var point: Point

    def __init__(out self, point: Point):
        self.point = point

    def __eq__(self, other: Self) -> Bool:
        return self.point == other.point

    def __ne__(self, other: Self) -> Bool:
        return not (self == other)

    def __lt__(self, other: Self) -> Bool:
        if self.point.x != other.point.x:
            return self.point.x < other.point.x
        return self.point.y < other.point.y

    def __le__(self, other: Self) -> Bool:
        return not (other < self)

    def __gt__(self, other: Self) -> Bool:
        return other < self

    def __ge__(self, other: Self) -> Bool:
        return not (self < other)


struct _Piece(Comparable, ImplicitlyCopyable, Movable):
    """Edge `edge` of the split edges, by the ids of its ends, the lower
    first. `forward` says whether it runs from `low` to `high`. It lies along curve `source` from `t_low`
    at `low` to `t_high` at `high`, or is straight where `source` is -1.
    """

    var low: Int
    var high: Int
    var forward: Bool
    var edge: Int
    var source: Int
    var t_low: Float64
    var t_high: Float64

    def __init__(
        out self,
        low: Int,
        high: Int,
        forward: Bool,
        edge: Int,
        source: Int,
        t_low: Float64,
        t_high: Float64,
    ):
        self.low = low
        self.high = high
        self.forward = forward
        self.edge = edge
        self.source = source
        self.t_low = t_low
        self.t_high = t_high

    def same_place(self, other: Self) -> Bool:
        """Whether the two lie on each other."""
        return self.low == other.low and self.high == other.high

    def __eq__(self, other: Self) -> Bool:
        return self.same_place(other) and self.edge == other.edge

    def __ne__(self, other: Self) -> Bool:
        return not (self == other)

    def __lt__(self, other: Self) -> Bool:
        if self.low != other.low:
            return self.low < other.low
        if self.high != other.high:
            return self.high < other.high
        return self.edge < other.edge

    def __le__(self, other: Self) -> Bool:
        return not (other < self)

    def __gt__(self, other: Self) -> Bool:
        return other < self

    def __ge__(self, other: Self) -> Bool:
        return not (self < other)


def _snap(p: Point, grid: Float64) -> Point:
    return Point(round(p.x / grid) * grid, round(p.y / grid) * grid)


def _loops(rings: _Rings) -> List[List[Int]]:
    """Each of `rings`' loops as the indices of its points, in order."""
    var loops = List[List[Int]]()
    var n = len(rings.points)
    var i = 0
    while i < n:
        var loop = List[Int]()
        var j = i
        while True:
            loop.append(j)
            var next = rings.nexts[j]
            if next <= j:
                break
            j = next
        loops.append(loop^)
        i = j + 1
    return loops^


def _add_snapped(mut into: _Flat, flat: _Flat, grid: Float64):
    """Add `flat`'s loops and curves to `into`, snapped to `grid`, leaving
    out points that snap onto the one before, and loops left with fewer
    than two."""
    var offset = len(into.curves)
    for c in flat.curves:
        into.curves.append(c)
    for loop in _loops(flat.rings):
        # Each kept point, and the point whose edge it now begins.
        var kept = List[Point]()
        var edges = List[Int]()
        for i in loop:
            var q = _snap(flat.rings.points[i], grid)
            if len(kept) > 0 and kept[len(kept) - 1] == q:
                edges[len(edges) - 1] = i
                continue
            kept.append(q)
            edges.append(i)
        while len(kept) > 1 and kept[len(kept) - 1] == kept[0]:
            _ = kept.pop()
            _ = edges.pop()
        if len(kept) < 2:
            continue
        into.begin_loop(kept[0])
        for k in range(1, len(kept)):
            var e = edges[k - 1]
            var source = flat.sources[e]
            into.append_point(
                kept[k],
                source + offset if source >= 0 else -1,
                flat.t0s[e],
                flat.t1s[e],
            )
        var last = edges[len(edges) - 1]
        var closing = len(into.rings.points) - 1
        var source = flat.sources[last]
        into.sources[closing] = source + offset if source >= 0 else -1
        into.t0s[closing] = flat.t0s[last]
        into.t1s[closing] = flat.t1s[last]


def _ends_inside(p: Point, a: Point, b: Point, reach: Float64) -> Bool:
    """Whether `p` lies on the segment from `a` to `b`, within `reach`,
    other than at its ends."""
    if p == a or p == b:
        return False
    return _closest_on_segment(p, a, b).distance(p) <= reach


def _cut_pair(
    edges: _Rings,
    i: Int,
    j: Int,
    grid: Float64,
    reach: Float64,
    mut cuts: List[List[Point]],
):
    """Add to `cuts` where edges `i` and `j` cut each other: where an end
    of one lies on the other, within `reach`, and where they cross."""
    var e = edges._edge(i)
    var f = edges._edge(j)
    for q in [f.start, f.end]:
        if _ends_inside(q, e.start, e.end, reach):
            cuts[i].append(q)
    for p in [e.start, e.end]:
        if _ends_inside(p, f.start, f.end, reach):
            cuts[j].append(p)
    var o1 = _orientation(e.start, e.end, f.start)
    var o2 = _orientation(e.start, e.end, f.end)
    var o3 = _orientation(f.start, f.end, e.start)
    var o4 = _orientation(f.start, f.end, e.end)
    if o1 * o2 < 0 and o3 * o4 < 0:
        var d = e.end - e.start
        var g = f.end - f.start
        var t = (f.start - e.start).cross(g) / d.cross(g)
        var x = _snap(e.start + d * t, grid)
        if x != e.start and x != e.end:
            cuts[i].append(x)
        if x != f.start and x != f.end:
            cuts[j].append(x)


def _pieces_of(
    e_start: Point, e_end: Point, cuts: List[Point]
) -> Tuple[List[Point], List[Float64]]:
    """The points along the edge from `e_start` to `e_end`, its cuts
    between them in order, each once, and how far along the edge each is,
    as a fraction."""
    var d = e_end - e_start
    var length_squared = d.magnitude_squared()
    var along = List[Float64]()
    var points = List[Point]()
    for c in cuts:
        var t = (c - e_start).dot(d) / length_squared
        # Insertion sort: an edge is cut at few points.
        var k = len(along)
        along.append(t)
        points.append(c)
        while k > 0 and along[k - 1] > t:
            along[k] = along[k - 1]
            points[k] = points[k - 1]
            k -= 1
        along[k] = t
        points[k] = c
    var result: List[Point] = [e_start]
    var fractions: List[Float64] = [0.0]
    for k in range(len(points)):
        if result[len(result) - 1] != points[k]:
            result.append(points[k])
            fractions.append(min(max(along[k], 0.0), 1.0))
    if result[len(result) - 1] != e_end:
        result.append(e_end)
        fractions.append(1.0)
    return (result^, fractions^)


def _find_cuts(
    edges: _Rings, fresh: List[Bool], grid: Float64, reach: Float64
) -> Optional[List[List[Point]]]:
    """Where each of `edges` is cut by another, or none if none is. A pair
    of edges neither of which is `fresh` has been tried already."""
    var n = len(edges.points)
    var bands = _Bands(edges)
    var cuts = List[List[Point]](capacity=n)
    for _ in range(n):
        cuts.append(List[Point]())
    # Each pair of edges is tried in the first band they share, the
    # later of the bands each begins in, so no pair is tried twice.
    var first_bands = List[Int](capacity=n)
    for i in range(n):
        var e = edges._edge(i)
        first_bands.append(bands.band(min(e.start.y, e.end.y)))
    for k in range(len(bands.bands)):
        ref band = bands.bands[k]
        for u in range(len(band)):
            var i = band[u]
            var e = edges._edge(i)
            var x_lo = min(e.start.x, e.end.x) - grid
            var x_hi = max(e.start.x, e.end.x) + grid
            for v in range(u + 1, len(band)):
                var j = band[v]
                if not (fresh[i] or fresh[j]):
                    continue
                if max(first_bands[i], first_bands[j]) != k:
                    continue
                var f = edges._edge(j)
                if (
                    max(f.start.x, f.end.x) < x_lo
                    or min(f.start.x, f.end.x) > x_hi
                ):
                    continue
                _cut_pair(edges, i, j, grid, reach, cuts)
    for points in cuts:
        if len(points) > 0:
            return cuts^
    return None


def _split(
    mut flat: _Flat,
    cuts: List[List[Point]],
    a_count: Int,
    mut fresh: List[Bool],
) -> Int:
    """Split every edge of `flat` at its `cuts`, marking in `fresh` the ones
    that were cut, and say how many edges the first `a_count` became."""
    var split = _Flat(even_odd=flat.rings.even_odd)
    split.curves = flat.curves.copy()
    var fresh_now = List[Bool]()
    var a_count_now = 0
    for loop in _loops(flat.rings):
        split.begin_loop(flat.rings.points[loop[0]])
        for i in loop:
            var e = flat.rings._edge(i)
            var run = _pieces_of(e.start, e.end, cuts[i])
            ref points = run[0]
            ref fractions = run[1]
            var t = flat.t0s[i]
            for k in range(1, len(points)):
                var is_last = k == len(points) - 1
                var t_end = flat.t1s[i] if is_last else flat.t_at(
                    i, fractions[k]
                )
                if is_last and i == loop[len(loop) - 1]:
                    # The edge back to the loop's first point.
                    split.set_last_edge(flat.sources[i], t, t_end)
                else:
                    split.append_point(points[k], flat.sources[i], t, t_end)
                t = t_end
                fresh_now.append(len(cuts[i]) > 0)
        if loop[0] < a_count:
            a_count_now = len(split.rings.points)
    flat = split^
    fresh = fresh_now^
    return a_count_now


def _vertex_id(vertices: List[_Vertex], p: Point) -> Int:
    """Where `p` is in `vertices`, which are sorted and hold it."""
    var key = _Vertex(p)
    var lo = 0
    var hi = len(vertices)
    while lo < hi:
        var mid = (lo + hi) // 2
        if vertices[mid] < key:
            lo = mid + 1
        else:
            hi = mid
    return lo


def _is_inside(winding: Int, even_odd: Bool) -> Bool:
    if even_odd:
        return winding % 2 != 0
    return winding != 0


def _power_of_two_near(x: Float64) -> Float64:
    """The power of 2 at least `x` and less than twice it, for `x > 0`."""
    var p = 1.0
    while p < x:
        p *= 2.0
    while p >= x * 2.0:
        p /= 2.0
    return p


def _overlay(a: _Flat, b: _Flat) -> _Overlay:
    """`a` and `b` split where they cross and grouped where they lie on
    each other; see the module's docstring."""
    # Snap to a grid about 1e-10 of the shapes' size, the size of the box
    # around them both, so shapes far from the origin are snapped as
    # finely as shapes near it. The grid is never finer than a few steps
    # of a `Float64` at the largest coordinate, where rounding it would
    # not move a point. It is a power of 2, so a coordinate already on it,
    # such as a whole number, stays put.
    var lo = Point(Float64.MAX, Float64.MAX)
    var hi = Point(-Float64.MAX, -Float64.MAX)
    for p in a.rings.points:
        lo = Point(min(lo.x, p.x), min(lo.y, p.y))
        hi = Point(max(hi.x, p.x), max(hi.y, p.y))
    for p in b.rings.points:
        lo = Point(min(lo.x, p.x), min(lo.y, p.y))
        hi = Point(max(hi.x, p.x), max(hi.y, p.y))
    var size = max(hi.x - lo.x, hi.y - lo.y)
    if not (size > 0.0):
        return _Overlay()
    var largest = max(max(abs(lo.x), abs(lo.y)), max(abs(hi.x), abs(hi.y)))
    var grid = max(
        _power_of_two_near(size) / Float64(1 << 34),
        _power_of_two_near(largest) / Float64(1 << 50),
    )
    var flat = _Flat(even_odd=False)
    _add_snapped(flat, a, grid)
    var a_count = len(flat.rings.points)
    _add_snapped(flat, b, grid)
    if len(flat.rings.points) == 0:
        return _Overlay()

    # Split every edge where another crosses it or ends on it. Moving a cut
    # onto the grid bends the edge there, which can take it across another
    # edge or onto another's end, so split again until nothing is cut. An
    # end within a step of an edge counts as on it at first, so edges lying
    # on each other are one however they were rounded; after that, within
    # half a step. Two points of the grid are at least a step apart, so
    # every later split leaves only shorter edges, and the splitting ends.
    var fresh = List[Bool](length=len(flat.rings.points), fill=True)
    var reach = grid
    while True:
        var cuts = _find_cuts(flat.rings, fresh, grid, reach)
        if not cuts:
            break
        a_count = _split(flat, cuts.value(), a_count, fresh)
        reach = grid / 2.0
    ref edges = flat.rings
    var n = len(edges.points)
    var bands = _Bands(edges)

    # Number the points, and list the edges, now pieces, by the ids of
    # their ends.
    var vertices = List[_Vertex](capacity=n)
    for p in edges.points:
        vertices.append(_Vertex(p))
    sort(vertices)
    var unique = 0
    for i in range(len(vertices)):
        if i == 0 or vertices[i] != vertices[unique - 1]:
            vertices[unique] = vertices[i]
            unique += 1
    while len(vertices) > unique:
        _ = vertices.pop()
    var pieces = List[_Piece](capacity=n)
    for i in range(n):
        var e = edges._edge(i)
        var s = _vertex_id(vertices, e.start)
        var t = _vertex_id(vertices, e.end)
        var source = flat.sources[i]
        if s < t:
            pieces.append(
                _Piece(s, t, True, i, source, flat.t0s[i], flat.t1s[i])
            )
        elif t < s:
            pieces.append(
                _Piece(t, s, False, i, source, flat.t1s[i], flat.t0s[i])
            )
    sort(pieces)

    # Classify each group of pieces lying on each other.
    var overlay = _Overlay()
    var first = 0
    while first < len(pieces):
        var last = first
        while last + 1 < len(pieces) and pieces[last + 1].same_place(
            pieces[first]
        ):
            last += 1
        var delta_a = 0
        var delta_b = 0
        var along_b = 0
        for k in range(first, last + 1):
            ref p = pieces[k]
            var step = 1 if p.forward else -1
            if p.edge < a_count:
                delta_a += step
            else:
                delta_b += step
                if p.t_low != p.t_high:
                    along_b = 1 if p.t_low < p.t_high else -1
        var low = vertices[pieces[first].low].point
        var high = vertices[pieces[first].high].point
        var middle = low.lerp(high, 0.5)

        # The winding with the group's own edges left out is the winding
        # on the piece's +x side, or its +y side when it is horizontal, by
        # `_winds`'s half-open rule. From `low` to `high`, that side is
        # the left when the piece runs down or across.
        var winding_a = 0
        var winding_b = 0
        for j in bands.bands[bands.band(middle.y)]:
            var own = False
            for k in range(first, last + 1):
                if pieces[k].edge == j:
                    own = True
                    break
            if own:
                continue
            var e = edges._edge(j)
            var w = _winds(e.start, e.end, middle)
            if j < a_count:
                winding_a += w
            else:
                winding_b += w
        var left_a = winding_a
        var left_b = winding_b
        var right_a = winding_a - delta_a
        var right_b = winding_b - delta_b
        if high.y - low.y > 0.0:
            left_a = winding_a + delta_a
            left_b = winding_b + delta_b
            right_a = winding_a
            right_b = winding_b
        ref piece = pieces[first]
        overlay.groups.append(
            _Group(
                piece.low,
                piece.high,
                piece.source,
                piece.t_low,
                piece.t_high,
                _is_inside(left_a, a.rings.even_odd),
                _is_inside(right_a, a.rings.even_odd),
                _is_inside(left_b, b.rings.even_odd),
                _is_inside(right_b, b.rings.even_odd),
                along_b,
            )
        )
        first = last + 1

    overlay.vertices = vertices^
    overlay.curves = flat.curves.copy()
    return overlay^


@fieldwise_init
struct _Group(Copyable, ImplicitlyCopyable, Movable):
    """Pieces lying on each other, as one piece from vertex `low` to
    `high`, along curve `source` from `t_low` at `low` to `t_high` at
    `high`, or straight where `source` is -1, and whether each region's
    inside is on its left and on its right, looking from `low` to `high`.
    `along_b` is 1 where a piece of the second region runs from `low` to
    `high` with its `t` rising, -1 where it runs the other way, and 0
    where none of the second region's pieces lies there."""

    var low: Int
    var high: Int
    var source: Int
    var t_low: Float64
    var t_high: Float64
    var left_a: Bool
    var right_a: Bool
    var left_b: Bool
    var right_b: Bool
    var along_b: Int


struct _Overlay(Movable):
    """Two regions' edges split where they cross: the points they meet at,
    the curves the edges came from, and each group of pieces lying on each
    other, classified."""

    var vertices: List[_Vertex]
    var curves: List[Bezier]
    var groups: List[_Group]

    def __init__(out self):
        self.vertices = List[_Vertex]()
        self.curves = List[Bezier]()
        self.groups = List[_Group]()


struct _Kept(Movable):
    """The pieces kept for the result, each running from vertex
    `from_ids[k]` to `to_ids[k]` with the inside on its left, along curve
    `sources[k]` from `t_from[k]` to `t_to[k]`, or straight where
    `sources[k]` is -1."""

    var from_ids: List[Int]
    var to_ids: List[Int]
    var sources: List[Int]
    var t_from: List[Float64]
    var t_to: List[Float64]
    var twins: List[Int]
    """The piece lying on each one the other way round, kept as well, or
    -1."""

    def __init__(out self):
        self.from_ids = List[Int]()
        self.to_ids = List[Int]()
        self.sources = List[Int]()
        self.t_from = List[Float64]()
        self.t_to = List[Float64]()
        self.twins = List[Int]()

    def add(
        mut self,
        from_id: Int,
        to_id: Int,
        source: Int,
        t_from: Float64,
        t_to: Float64,
    ) -> Int:
        """Keep the piece, and say which it is."""
        self.from_ids.append(from_id)
        self.to_ids.append(to_id)
        self.sources.append(source)
        self.t_from.append(t_from)
        self.t_to.append(t_to)
        self.twins.append(-1)
        return len(self.from_ids) - 1

    def add_both_ways(
        mut self,
        from_id: Int,
        to_id: Int,
        source: Int,
        t_from: Float64,
        t_to: Float64,
    ) -> Tuple[Int, Int]:
        """Keep the piece and its twin, run the other way round, and say
        which they are."""
        var there = self.add(from_id, to_id, source, t_from, t_to)
        var back = self.add(to_id, from_id, source, t_to, t_from)
        self.twins[there] = back
        self.twins[back] = there
        return (there, back)


@fieldwise_init
struct _Run(Copyable, ImplicitlyCopyable, Movable):
    """Kept pieces joined end to end into one piece of the result: a
    straight line from vertex `from_id` to `to_id`, or, where `source` is
    a curve's index, that curve from `t_from` to `t_to`."""

    var from_id: Int
    var to_id: Int
    var source: Int
    var t_from: Float64
    var t_to: Float64


def _continues(run: _Run, next: _Run, vertices: List[_Vertex]) -> Bool:
    """Whether `next`, beginning where `run` ends, carries it on: both
    straight and running straight on, or both along one curve, the same
    way, from where `run` stops."""
    if run.source == -1 and next.source == -1:
        return _runs_straight(
            vertices[run.from_id].point,
            vertices[run.to_id].point,
            vertices[next.to_id].point,
        )
    return (
        run.source == next.source
        and run.t_to == next.t_from
        and (run.t_from < run.t_to) == (next.t_from < next.t_to)
    )


def _trace(
    vertices: List[_Vertex], kept: _Kept
) -> Tuple[List[List[Int]], List[Bool]]:
    """The kept pieces joined into loops, each round one face of the
    pieces, with the face on its left: each loop as the pieces in order,
    and whether it closed."""
    var count = len(kept.from_ids)
    var outgoing = List[List[Int]](capacity=len(vertices))
    for _ in range(len(vertices)):
        outgoing.append(List[Int]())
    for k in range(count):
        outgoing[kept.from_ids[k]].append(k)
    var used = List[Bool](length=count, fill=False)
    var loops = List[List[Int]]()
    var closed_loops = List[Bool]()
    for start in range(count):
        if used[start]:
            continue
        used[start] = True
        var loop: List[Int] = [start]
        var current = start
        var closed = False
        while True:
            var at = kept.to_ids[current]
            # Of the ways on, take the one turning furthest left, so loops
            # that touch at a point come apart there. Going back along the
            # piece's twin is the way on only where there is no other.
            var heading = (
                vertices[at].point - vertices[kept.from_ids[current]].point
            )
            var best = -1
            var best_turn = 0.0
            for k in outgoing[at]:
                if used[k] and k != start:
                    continue
                var turn = -4.0
                if k != kept.twins[current]:
                    var way = (
                        vertices[kept.to_ids[k]].point - vertices[at].point
                    )
                    turn = atan2(heading.cross(way), heading.dot(way))
                if best == -1 or turn > best_turn:
                    best = k
                    best_turn = turn
            if best == start:
                closed = True
                break
            if best == -1:
                # A piece too many or too few was kept at `at`, as can
                # happen where edges lie almost on each other.
                break
            used[best] = True
            loop.append(best)
            current = best
        # A chain that can't be closed is kept, to be closed with a
        # straight edge rather than dropped, so a numerical slip leaves a
        # sliver at worst instead of losing a part of the shape.
        if closed or len(loop) >= 2:
            loops.append(loop^)
            closed_loops.append(closed)
    return (loops^, closed_loops^)


def _add_loop(
    mut shape: Shape,
    loop: List[Int],
    closed: Bool,
    vertices: List[_Vertex],
    kept: _Kept,
    curves: List[Bezier],
):
    """Add the loop of kept pieces `loop` to `shape` as one outline: each
    run of pieces along one curve as that part of the curve, and each run
    of straight pieces running straight on as one line. `closed` says
    whether the last piece ends where the first begins; when it doesn't,
    the outline is closed with a straight edge."""
    var runs = List[_Run]()
    for k in loop:
        var run = _Run(
            kept.from_ids[k],
            kept.to_ids[k],
            kept.sources[k],
            kept.t_from[k],
            kept.t_to[k],
        )
        if len(runs) > 0 and _continues(runs[len(runs) - 1], run, vertices):
            ref last = runs[len(runs) - 1]
            last.to_id = run.to_id
            last.t_to = run.t_to
        else:
            runs.append(run)
    # A closed loop may begin partway along a run: join its two ends.
    while (
        closed
        and len(runs) > 1
        and _continues(runs[len(runs) - 1], runs[0], vertices)
    ):
        var last = runs.pop()
        runs[0].from_id = last.from_id
        runs[0].t_from = last.t_from

    shape._begin_at(vertices[runs[0].from_id].point)
    for k in range(len(runs)):
        ref run = runs[k]
        var end = vertices[run.to_id].point
        if run.source == -1 or run.t_from == run.t_to:
            # The outline closes itself with a straight edge.
            if k < len(runs) - 1 or not closed:
                shape._line_to(end)
            continue
        var part = _part_of(
            curves[run.source],
            run.t_from,
            run.t_to,
            vertices[run.from_id].point,
            end,
        )
        shape._add(_Segment(part, False))


def _part_of(
    curve: Bezier, t_from: Float64, t_to: Float64, start: Point, end: Point
) -> Bezier:
    """`curve` from `t_from` to `t_to`, run backwards when `t_to` comes
    first, its ends moved onto `start` and `end`: the points the flattened
    pieces ran between, which lie within the flattening of the curve."""
    var low = min(t_from, t_to)
    var high = max(t_from, t_to)
    var part = curve
    if high < 1.0:
        part = part.split(high)[0]
    if low > 0.0:
        part = part.split(low / high)[1]
    if t_from > t_to:
        part = Bezier(part.end, part.control2, part.control1, part.start)
    return Bezier(
        start,
        part.control1 + (start - part.start),
        part.control2 + (end - part.end),
        end,
    )


def _runs_straight(a: Point, b: Point, c: Point) -> Bool:
    """Whether the way from `a` through `b` to `c` runs straight on at
    `b`."""
    var u = b - a
    var v = c - b
    return u.cross(v) == 0.0 and u.dot(v) > 0.0
