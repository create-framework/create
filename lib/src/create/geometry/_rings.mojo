"""The region tests a `Polygon` makes, shared with regions of several loops.

A region here is a set of closed loops of straight edges and a fill rule:
a point is inside where the edges wind round it, by the nonzero rule (any
count but 0) or the even-odd rule (an odd count). `_Edges` is what the
tests need of one: its edges by index, which edge follows each in its loop,
and the rule. A `Polygon` is one loop under the nonzero rule; `_Rings` is
any number of loops under either rule.

Under the even-odd rule, crossing any edge changes whether a point is
inside, so every edge piece has the outside along one side: such a region
has a rim and no seams.
"""

from std.math import min, max
from create.math import Point, Vector
from .arc import Arc
from .line import Line
from ._collider import _segment_distance_squared
from ._shared import (
    _arc_middles,
    _circle_crossings,
    _closest_on_segment,
    _cut_at_circle,
    _cut_at_line,
    _orientation,
    _point_on_segment,
    _segment_middles,
    _swapped,
    _winds,
)


comptime _COORDINATE_ROUNDING = 1.0 / Float64(1 << 48)
"""How far, as a fraction of the largest coordinate, a point worked out in a
few steps may be from where it should be: 16 steps of a `Float64`."""

comptime _TOUCHING = 256.0 * _COORDINATE_ROUNDING
"""How far apart, as a fraction of the largest coordinate, edges and corners
may be and still be taken to touch: more than turning a shape moves apart two
that do."""


trait _Lines:
    """Straight edges by index, whether or not they join into loops."""

    def _edge_count(self) -> Int:
        """How many edges there are."""
        ...

    def _edge(self, i: Int) -> Line:
        """Edge `i`; in a region, from its loop's point `i` to the next."""
        ...


trait _Edges(_Lines):
    """A region as closed loops of edges, and the rule that says what they
    enclose."""

    def _next(self, i: Int) -> Int:
        """The edge after edge `i` in its loop: `i + 1`, but for the last,
        which wraps to the loop's first."""
        ...

    def _even_odd(self) -> Bool:
        """Whether an odd winding is inside, rather than any but 0."""
        ...


struct _Rings(Copyable, Movable, _Edges):
    """Closed loops of points, each edge running to the next point of its
    loop and the last back to the first, and the rule they are filled by.

    The points of every loop sit in one list, in order, and `nexts` holds
    the index each one's edge runs to, so an edge is found without looking
    up its loop. A loop of one point is one edge of no length."""

    var points: List[Point]
    var nexts: List[Int]
    var loop_start: Int
    """Where the last loop begins in `points`."""
    var even_odd: Bool

    def __init__(out self, *, even_odd: Bool):
        self.points = List[Point]()
        self.nexts = List[Int]()
        self.loop_start = 0
        self.even_odd = even_odd

    def __init__(out self, loops: List[List[Point]], *, even_odd: Bool):
        self = Self(even_odd=even_odd)
        for loop in loops:
            if len(loop) == 0:
                continue
            self.begin_loop(loop[0])
            for i in range(1, len(loop)):
                self.append_point(loop[i])

    def begin_loop(mut self, p: Point):
        """Start a new loop at `p`."""
        self.loop_start = len(self.points)
        self.points.append(p)
        self.nexts.append(self.loop_start)

    def append_point(mut self, p: Point):
        """Add `p` to the last loop, after its last point."""
        debug_assert(
            len(self.points) > 0, "a point is added to a region with no loop"
        )
        var i = len(self.points)
        self.nexts[i - 1] = i
        self.points.append(p)
        self.nexts.append(self.loop_start)

    def loop_starts(self) -> List[Point]:
        """The first point of every loop."""
        var starts = List[Point]()
        for i in range(len(self.points)):
            if i == 0 or self.nexts[i - 1] != i:
                starts.append(self.points[i])
        return starts^

    def _edge_count(self) -> Int:
        return len(self.points)

    def _edge(self, i: Int) -> Line:
        return Line(self.points[i], self.points[self.nexts[i]])

    def _next(self, i: Int) -> Int:
        return self.nexts[i]

    def _even_odd(self) -> Bool:
        return self.even_odd


def _inside[E: _Edges](region: E, winding: Int) -> Bool:
    """Whether a point the edges wind round `winding` times is inside, by
    the region's rule."""
    if region._even_odd():
        return winding % 2 != 0
    return winding != 0


def _edges[E: _Edges](region: E) -> List[Line]:
    var edges = List[Line](capacity=region._edge_count())
    for i in range(region._edge_count()):
        edges.append(region._edge(i))
    return edges^


struct _Bands(Movable):
    """Edges, such as a region's, sorted into equal bands across y (x if
    `across_x`), each edge in every band its span touches: every edge whose span
    holds a value is in that value's band, so a test that reads only those edges
    reads that band alone rather than every edge. A region's edges are mostly
    short, so a band holds a few of them, and the tests that read every edge
    once per edge run in about linear time rather than quadratic."""

    var lo: Float64
    var per_unit: Float64
    var bands: List[List[Int]]
    var across_x: Bool
    var edge_count: Int

    def __init__[E: _Lines](out self, region: E, *, across_x: Bool = False):
        var n = region._edge_count()
        self.across_x = across_x
        self.edge_count = n
        self.lo = 0.0
        self.per_unit = 0.0
        self.bands = List[List[Int]]()
        var hi = 0.0
        for i in range(n):
            var span = _span(region._edge(i), across_x)
            if i == 0 or span[0] < self.lo:
                self.lo = span[0]
            if i == 0 or span[1] > hi:
                hi = span[1]
        var count = max(n, 1)
        self.per_unit = Float64(count) / (hi - self.lo) if hi > self.lo else 0.0
        self.bands = List[List[Int]](capacity=count)
        for _ in range(count):
            self.bands.append(List[Int]())
        for i in range(n):
            var span = _span(region._edge(i), across_x)
            for k in range(self.band(span[0]), self.band(span[1]) + 1):
                self.bands[k].append(i)

    def band(self, v: Float64) -> Int:
        """The band that holds `v`, the nearest one if it is outside them
        all."""
        var k = Int((v - self.lo) * self.per_unit)
        return min(max(k, 0), len(self.bands) - 1)

    def near(self, lo: Float64, hi: Float64) -> List[Int]:
        """Every edge whose span overlaps `lo` to `hi`, and some others,
        each once and in order."""
        var first = self.band(lo)
        var last = self.band(hi)
        if first == last:
            return self.bands[first].copy()
        # Bands full of long edges hold most of them over and over: reading
        # them all costs less than sorting out the repeats.
        var total = 0
        for k in range(first, last + 1):
            total += len(self.bands[k])
        if total > self.edge_count // 2:
            return List[Int](range(self.edge_count))
        var found = List[Int](capacity=total)
        for k in range(first, last + 1):
            for i in self.bands[k]:
                found.append(i)
        sort(found)
        var kept = 0
        for i in range(len(found)):
            if i == 0 or found[i] != found[kept - 1]:
                found[kept] = found[i]
                kept += 1
        while len(found) > kept:
            _ = found.pop()
        return found^


def _span(e: Line, across_x: Bool) -> Tuple[Float64, Float64]:
    """How far `e` reaches across y, or across x if `across_x`."""
    if across_x:
        return (min(e.start.x, e.end.x), max(e.start.x, e.end.x))
    return (min(e.start.y, e.end.y), max(e.start.y, e.end.y))


def _winding_near[E: _Edges](region: E, bands: _Bands, p: Point) -> Int:
    """`_winding`, reading only the edges in `p`'s band across y."""
    var w = 0
    for i in bands.bands[bands.band(p.y)]:
        var e = region._edge(i)
        w += _winds(e.start, e.end, p)
    return w


def _contains_point_near[E: _Edges](region: E, bands: _Bands, p: Point) -> Bool:
    """`_contains_point`, reading only the edges in `p`'s band across y."""
    for i in bands.bands[bands.band(p.y)]:
        var e = region._edge(i)
        if _point_on_segment(p, e.start, e.end):
            return True
    return _inside(region, _winding_near(region, bands, p))


def _winding[E: _Edges](region: E, p: Point) -> Int:
    """How many times the edges wind counter-clockwise round `p`,
    clockwise counting negative. Each edge counts where it crosses the
    horizontal through `p` to its right, half-open in y so a vertex on
    that line is counted once; a point on an edge gets whatever the
    rounding of the crossing gives, so `_contains_point` settles edges
    first."""
    var w = 0
    for i in range(region._edge_count()):
        var e = region._edge(i)
        w += _winds(e.start, e.end, p)
    return w


def _contains_point[E: _Edges](region: E, p: Point) -> Bool:
    """Whether `p` is inside, its boundary included."""
    for i in range(region._edge_count()):
        var e = region._edge(i)
        if _point_on_segment(p, e.start, e.end):
            return True
    return _inside(region, _winding(region, p))


def _closest_point[E: _Edges](region: E, p: Point) -> Point:
    """`p` itself when inside, else the nearest point on an edge; `p` for a
    region with no edges."""
    if region._edge_count() == 0 or _contains_point(region, p):
        return p
    var best = region._edge(0).start
    for i in range(region._edge_count()):
        var e = region._edge(i)
        var q = _closest_on_segment(p, e.start, e.end)
        if p.distance_squared(q) < p.distance_squared(best):
            best = q
    return best


def _boundary_meets[E: _Edges](region: E, l: Line) -> Bool:
    for i in range(region._edge_count()):
        if l.intersects(region._edge(i)):
            return True
    return False


def _boundary_meets[E: _Edges](region: E, a: Arc) -> Bool:
    for i in range(region._edge_count()):
        if a.intersects(region._edge(i)):
            return True
    return False


def _reads_across_y(e: Line) -> Bool:
    """Whether the sides of `e` are above and below it, rather than left and
    right: it runs further across than up. A ray leaving a nearly horizontal
    edge sideways runs along it, and the rounding of a point on it could
    take the ray past the wrong side of the edge's end."""
    return abs(e.end.x - e.start.x) > abs(e.end.y - e.start.y)


def _sides[E: _Edges](region: E, i: Int, p: Point) -> Tuple[Bool, Bool]:
    """Whether the region is inside just left of edge `i` at `p`, and just
    right of it, facing along the edge; `p` is a point on it but on no edge
    crossing it. The windings just either side are exact: rays from there
    cross the same edges as the ray from `p`, save that the one from the
    left also crosses every edge running along edge `i` through `p`. The
    sides of an edge that runs further across than up are read across in y,
    the axes swapped (`_reads_across_y`)."""
    var e = region._edge(i)
    var swap = _reads_across_y(e)
    var counts = (0, 0)
    for j in range(region._edge_count()):
        _count_side(region, e, swap, p, i, j, counts)
    return _read_sides(region, e, swap, counts)


def _sides_near[
    E: _Edges
](
    region: E,
    across_y: _Bands,
    across_x: _Bands,
    i: Int,
    p: Point,
    near: Float64,
) -> Tuple[Bool, Bool]:
    """`_sides`, reading only the edges in `p`'s band: across y, or across
    x for an edge whose sides are read across in y. An edge within `near` of
    `p` runs along edge `i`."""
    var e = region._edge(i)
    var counts = _counts_near(region, across_y, across_x, i, p, near)
    return _read_sides(region, e, _reads_across_y(e), counts)


def _counts_near[
    E: _Edges
](
    region: E,
    across_y: _Bands,
    across_x: _Bands,
    i: Int,
    p: Point,
    near: Float64,
    loop: Tuple[Int, Int] = (0, Int.max),
) -> Tuple[Int, Int]:
    """The counts `_sides_near` reads (see `_count_side`), of only the edges
    from the first to the last of `loop`."""
    var e = region._edge(i)
    var swap = _reads_across_y(e)
    var counts = (0, 0)
    ref bands = across_x if swap else across_y
    for j in bands.bands[bands.band(p.x if swap else p.y)]:
        if loop[0] <= j <= loop[1]:
            _count_side(region, e, swap, p, i, j, counts, near)
    return counts


def _count_side[
    E: _Edges
](
    region: E,
    e: Line,
    swap: Bool,
    p: Point,
    i: Int,
    j: Int,
    mut counts: Tuple[Int, Int],
    near: Float64 = 0.0,
):
    """Add edge `j` to `counts`, the winding to the right of `p` and that
    of the edges running along edge `e` (edge `i`) through it: exactly, or
    within `near` of it."""
    var q = _swapped(p) if swap else p
    var f = region._edge(j)
    var a = _swapped(f.start) if swap else f.start
    var b = _swapped(f.end) if swap else f.end
    if a.y == b.y:
        return
    if (
        j == i
        or (
            _orientation(e.start, e.end, f.start) == 0
            and _orientation(e.start, e.end, f.end) == 0
            and min(a.y, b.y) <= q.y <= max(a.y, b.y)
        )
        or (
            near > 0.0
            and _segment_distance_squared(p, f.start, f.end) <= near * near
        )
    ):
        counts[1] += 1 if b.y > a.y else -1
    else:
        counts[0] += _winds(a, b, q)


def _read_sides[
    E: _Edges
](region: E, e: Line, swap: Bool, counts: Tuple[Int, Int]) -> Tuple[Bool, Bool]:
    # `right` is the winding on the side towards +x (+y when swapped), and
    # `right + along` on the other; which is the edge's left depends on
    # which way it runs.
    var right = counts[0]
    var along = counts[1]
    var near = _inside(region, right)
    var far = _inside(region, right + along)
    var left_is_far = e.end.x < e.start.x if swap else e.end.y > e.start.y
    if left_is_far:
        return (far, near)
    return (near, far)


def _wound_beside[E: _Edges](region: E, i: Int, p: Point) -> Bool:
    """Whether the region is inside on both sides of edge `i` at `p`, a
    point on it but on no edge crossing it (see `_sides`)."""
    var sides = _sides(region, i, p)
    return sides[0] and sides[1]


def _holds_strictly[E: _Edges](region: E, p: Point) -> Bool:
    """Whether everything close round `p` is inside: `p` inside and off the
    boundary, which an edge through it is only when the region is inside
    on both sides of it."""
    for i in range(region._edge_count()):
        var e = region._edge(i)
        if e.start != e.end and _point_on_segment(p, e.start, e.end):
            return _wound_beside(region, i, p)
    return _inside(region, _winding(region, p))


def _rim[
    E: _Edges
](region: E, lines: List[Line], arcs: List[Arc]) -> List[Point]:
    """The middles of the edge pieces with the outside on one side, each
    edge cut where another edge, one of `lines` or a circle of `arcs`
    crosses it, so each piece lies wholly inside or wholly outside a shape
    with that boundary, and on one side of it or the other runs the
    outside all along.

    A piece running along one of `lines` is on that shape's boundary,
    never strictly inside it, so it is left out: its middle, computed, can
    land a rounding error inside, where a shape sharing an edge with this
    region would read it as held strictly. Running along is decided
    exactly, as `_cut_at_line` decides it, which also cut the edge at the
    line's ends."""
    var rim = List[Point]()
    for i in range(region._edge_count()):
        var e = region._edge(i)
        # A repeated point, such as where a full arc closes its outline,
        # is an edge with no length and no sides.
        if e.start == e.end:
            continue
        var cuts = List[Float64]()
        for j in range(region._edge_count()):
            if j != i:
                _cut_at_line(e, region._edge(j), cuts)
        for l in lines:
            _cut_at_line(e, l, cuts)
        for a in arcs:
            _cut_at_circle(e, a.position, a._radius(), cuts)
        for middle in _segment_middles(e, cuts^):
            if not _wound_beside(region, i, middle) and not _runs_along(
                e, middle, lines
            ):
                rim.append(middle)
    return rim^


@fieldwise_init
struct _Pieces(Movable):
    """A region's edges cut wherever another edge crosses them, by what lies
    beside each piece. Where edges lie on each other, each has its own piece
    there, the same but for its direction."""

    var rim: List[Line]
    """The pieces with the inside along one side only, each running with it
    on its left, so the rim winds counter-clockwise round what it encloses."""
    var seams: List[Line]
    """The pieces inside on both sides, running through the inside."""
    var bare: List[Line]
    """The pieces outside on both sides that their own loop runs along there
    and back: a loop that is flat there, or a spike, whether it points away
    from the shape or into a hole that another loop makes. Where two loops
    cancel out instead, as along an edge they share under the even-odd rule,
    there is no edge at all, and no piece."""


def _pieces[E: _Edges](region: E) -> _Pieces:
    """The edges of `region` cut into its rim, its seams, and its bare
    lines.

    Edges and corners that only rounding keeps apart are taken to touch, so
    that the edges a shape's outlines share still lie on each other once the
    shape is turned."""
    var pieces = _Pieces(List[Line](), List[Line](), List[Line]())
    var n = region._edge_count()
    var largest = 0.0
    for i in range(n):
        var p = region._edge(i).start
        largest = max(largest, max(abs(p.x), abs(p.y)))
    var near = _TOUCHING * largest
    var across_y = _Bands(region)
    var across_x = _Bands(region, across_x=True)
    var cuts = List[List[Point]](capacity=n)
    for i in range(n):
        cuts.append(_cuts(region, across_y, i, near))
    var corners = _join_cuts(region, cuts, near)
    for i in range(n):
        var e = Line(corners[i], corners[region._next(i)])
        var d = e.end - e.start
        if e.start == e.end:
            continue
        ref points = cuts[i]
        # In order along the edge; there are only a handful.
        var along = List[Float64](capacity=len(points))
        for p in points:
            along.append((p - e.start).dot(d) / d.magnitude_squared())
        for k in range(1, len(points)):
            var m = k
            while m > 0 and along[m - 1] > along[m]:
                along.swap_elements(m - 1, m)
                points.swap_elements(m - 1, m)
                m -= 1
        var start = e.start
        var at = 0.0
        for k in range(len(points) + 1):
            var end = e.end
            if k < len(points):
                if along[k] <= at or along[k] >= 1.0 or points[k] == e.end:
                    continue
                at = along[k]
                end = points[k]
            if end == start:
                continue
            var piece = Line(start, end)
            var middle = piece.midpoint()
            var sides = _sides_near(region, across_y, across_x, i, middle, near)
            if sides[0] and sides[1]:
                pieces.seams.append(piece)
            elif sides[0]:
                pieces.rim.append(piece)
            elif sides[1]:
                pieces.rim.append(Line(end, start))
            else:
                # Its own loop's edges along it cancel out, so that crossing
                # them all changes nothing, or another loop's cancel them.
                var counts = _counts_near(
                    region,
                    across_y,
                    across_x,
                    i,
                    middle,
                    near,
                    _loop_of(region, i),
                )
                if not _inside(region, counts[1]):
                    pieces.bare.append(piece)
            start = end
    return pieces^


def _loop_of[E: _Edges](region: E, i: Int) -> Tuple[Int, Int]:
    """The first and the last edge of the loop that edge `i` is in."""
    var last = i
    while region._next(last) == last + 1:
        last += 1
    return (region._next(last), last)


def _cuts[
    E: _Edges
](region: E, across_y: _Bands, i: Int, near: Float64) -> List[Point]:
    """Where the other edges meet edge `i` of `region`, in no order: each
    corner within `near` of it, and each crossing."""
    var cuts = List[Point]()
    var e = region._edge(i)
    if e.start == e.end:
        return cuts^
    var limit = near * near
    # An edge that meets this one shares some y with it.
    for j in across_y.near(
        min(e.start.y, e.end.y) - near, max(e.start.y, e.end.y) + near
    ):
        var other = region._edge(j)
        if (
            j == i
            or min(other.start.x, other.end.x) > max(e.start.x, e.end.x) + near
            or max(other.start.x, other.end.x) < min(e.start.x, e.end.x) - near
        ):
            continue
        var touches = False
        for p in [other.start, other.end]:
            if _segment_distance_squared(p, e.start, e.end) <= limit:
                cuts.append(p)
                touches = True
        for p in [e.start, e.end]:
            if _segment_distance_squared(p, other.start, other.end) <= limit:
                touches = True
        # Edges that touch at a corner of either, or run along each other,
        # don't cross.
        if touches or not e.intersects(other):
            continue
        # Found along the lower of the two edges, so both are cut at the
        # very same point and their pieces share their ends.
        var first = e if i < j else other
        var second = other if i < j else e
        var fraction = List[Float64]()
        _cut_at_line(first, second, fraction)
        cuts.append(first.start + (first.end - first.start) * fraction[0])
    return cuts^


struct _Cut(ImplicitlyCopyable, Movable):
    """A point of a region, for `_join_cuts`: a corner of it, with an `edge`
    of -1, or cut number `number` of an edge."""

    var point: Point
    var edge: Int
    var number: Int
    var order: Float64
    """How far the point lies along a direction that no shape's edges are
    likely to share, so that few points are level in it. It is kept rather
    than worked out as points are compared, which could round it differently
    for each of the two."""
    var joined: Bool
    """Whether `_join_cuts` has settled where the point goes."""

    def __init__(out self, point: Point, edge: Int, number: Int):
        self.point = point
        self.edge = edge
        self.number = number
        self.order = point.x * 0.7548776662466927 + (
            point.y * 0.5698402909980532
        )
        self.joined = False


def _join_cuts[
    E: _Edges
](region: E, mut cuts: List[List[Point]], near: Float64) -> List[Point]:
    """Make those of `cuts` within `near` of each other, or of a corner of
    `region`, the very same point, and give the corner each edge starts at,
    joined likewise. Where three edges meet in one place, each two of them
    give a point of their own, and pieces that end there have to share their
    ends."""
    var found = List[_Cut]()
    var corners = List[Point](capacity=len(cuts))
    for i in range(len(cuts)):
        corners.append(region._edge(i).start)
        found.append(_Cut(corners[i], -1, i))
        for k in range(len(cuts[i])):
            found.append(_Cut(cuts[i][k], i, k))
    if len(found) == len(corners):
        return corners^
    sort(found, lambda (a, b): a.order < b.order)
    # Corners take the place of cuts near them, and otherwise the first point
    # found that of those after it. A point that has been joined to another
    # takes no others, so however many points lie in one place, each is joined
    # once rather than compared with all the rest.
    for by_corners in [True, False]:
        for k in range(len(found)):
            if found[k].joined or by_corners != (found[k].edge < 0):
                continue
            found[k].joined = True
            var p = found[k].point
            for way in [-1, 1]:
                var m = k + way
                while (
                    0 <= m < len(found)
                    and abs(found[m].order - found[k].order) <= 2.0 * near
                ):
                    ref other = found[m]
                    if (
                        not other.joined
                        and abs(other.point.x - p.x) <= near
                        and abs(other.point.y - p.y) <= near
                    ):
                        other.joined = True
                        if other.edge >= 0:
                            cuts[other.edge][other.number] = p
                        else:
                            corners[other.number] = p
                    m += way
    return corners^


def _contains_line[E: _Edges](region: E, l: Line) -> Bool:
    """Whether the whole of `l` is inside, its boundary included: its ends
    inside, and the middle of every piece between where it crosses the
    lines of the edges inside, or running along an edge."""
    if not (
        _contains_point(region, l.start) and _contains_point(region, l.end)
    ):
        return False
    var edges = _edges(region)
    var cuts = List[Float64]()
    for edge in edges:
        _cut_at_line(l, edge, cuts)
    # A piece along an edge is on the boundary, so inside, though its
    # computed middle may land a rounding error outside.
    for middle in _segment_middles(l, cuts^):
        if not (
            _contains_point(region, middle) or _runs_along(l, middle, edges)
        ):
            return False
    return True


def _contains_arc[E: _Edges](region: E, a: Arc) -> Bool:
    """Whether the whole of `a` is inside: its ends, and the middle of every
    piece between where it crosses an edge."""
    if not (
        _contains_point(region, a.at(0.0))
        and _contains_point(region, a.at(1.0))
    ):
        return False
    var crossings = List[Point]()
    for i in range(region._edge_count()):
        _circle_crossings(region._edge(i), a.position, a._radius(), crossings)
    for middle in _arc_middles(a, crossings):
        if not _contains_point(region, middle):
            return False
    return True


def _runs_along(e: Line, middle: Point, lines: List[Line]) -> Bool:
    """Whether the piece of `e` with middle `middle` lies on one of
    `lines`: `e` runs along its line, by the exact test `_cut_at_line`
    makes, and the middle falls between its ends. A line of no length has
    no direction to run along, and is a single point no piece lies on."""
    var d = e.end - e.start
    for l in lines:
        var f = l.end - l.start
        if f.magnitude_squared() == 0.0:
            continue
        if d.cross(f) != 0.0 or (l.start - e.start).cross(d) != 0.0:
            continue
        var along = (middle - l.start).dot(f)
        if 0.0 <= along <= f.magnitude_squared():
            return True
    return False


def _center_of_area(edges: List[Line]) -> Optional[Point]:
    """The centroid of the area the closed loops of `edges` wind round, by
    Green's theorem, or none where they wind round no area: none beyond what
    rounding their points could make of points in a line."""
    if len(edges) == 0:
        return None
    # Measured from a point of the loops, so that their distance from the
    # origin adds no rounding of its own.
    var origin = edges[0].start
    var area2 = 0.0
    var x = 0.0
    var y = 0.0
    var length = 0.0
    var largest = 0.0
    for e in edges:
        var a = e.start - origin
        var b = e.end - origin
        var cross = a.cross(b)
        area2 += cross
        x += (a.x + b.x) * cross
        y += (a.y + b.y) * cross
        length += a.distance(b)
        largest = max(largest, max(abs(e.start.x), abs(e.start.y)))
    if abs(area2) <= _COORDINATE_ROUNDING * largest * length:
        return None
    return origin + Vector(x, y) * (1.0 / (3.0 * area2))


def _mean_start[E: _Edges](region: E) -> Point:
    """The mean of the edges' starts, or the origin for no edges."""
    var n = region._edge_count()
    if n == 0:
        return Point(0.0, 0.0)
    var x = 0.0
    var y = 0.0
    for i in range(n):
        var p = region._edge(i).start
        x += p.x
        y += p.y
    return Point(x / Float64(n), y / Float64(n))


def _regions_meet(a: _Rings, b: _Rings) -> Bool:
    """Whether two regions share any point, boundaries included: an edge of
    one meets an edge of the other, or one holds a loop of the other.
    While no edges meet, each loop lies wholly inside the other region or
    wholly outside it, so a loop's first point stands for the whole loop;
    and if the regions share a point, some loop of one lies in the other."""
    for i in range(a._edge_count()):
        if _boundary_meets(b, a._edge(i)):
            return True
    for p in b.loop_starts():
        if _contains_point(a, p):
            return True
    for p in a.loop_starts():
        if _contains_point(b, p):
            return True
    return False
