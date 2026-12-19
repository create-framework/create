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
   their ends, or lie on each other.
3. **Group.** Pieces lying on each other are gathered into one, which
   remembers how much each region's winding changes across it.
4. **Classify.** Each region's winding on either side of a piece is
   counted, and the operation says which sides are inside the result. A
   piece with the inside on one side only is kept, turned so the inside
   is on its left.
5. **Chain.** The kept pieces are joined end to end into loops, which
   make the new shape.

Outer loops run counter-clockwise and holes clockwise, and loops only
touch, never cross, so the even-odd and nonzero rules fill the result
alike.
"""

from std.math import atan2, max, min
from create.math import Point, Vector
from .fill_rule import FillRule
from .region import Region
from .shape import Shape
from ._rings import _Bands, _Rings
from ._shared import _closest_on_segment, _cross, _orientation, _winds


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
    """`a` and `b` combined by `op` into a new shape of straight edges,
    each curve flattened as a `Shape`'s tests follow it."""
    return _overlay(_rings_of(a), _rings_of(b), op)


def _rings_of[R: Region](r: R) -> _Rings:
    """`r`'s outlines flattened, under its own fill rule: a `Shape`'s
    own, and the nonzero rule for every other region, which is filled
    solid as a `Polygon` is."""
    comptime if R == Shape:
        return rebind[Shape](r)._flat.copy()
    else:
        return Shape(r, fill_rule=FillRule.NONZERO)._flat.copy()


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
    """A piece of an edge, by the ids of its ends, the lower first.
    `forward` says whether its edge runs from `low` to `high`; `parent` is
    the edge it was cut from."""

    var low: Int
    var high: Int
    var forward: Bool
    var parent: Int

    def __init__(out self, low: Int, high: Int, forward: Bool, parent: Int):
        self.low = low
        self.high = high
        self.forward = forward
        self.parent = parent

    def same_place(self, other: Self) -> Bool:
        """Whether the two lie on each other."""
        return self.low == other.low and self.high == other.high

    def __eq__(self, other: Self) -> Bool:
        return self.same_place(other) and self.parent == other.parent

    def __ne__(self, other: Self) -> Bool:
        return not (self == other)

    def __lt__(self, other: Self) -> Bool:
        if self.low != other.low:
            return self.low < other.low
        if self.high != other.high:
            return self.high < other.high
        return self.parent < other.parent

    def __le__(self, other: Self) -> Bool:
        return not (other < self)

    def __gt__(self, other: Self) -> Bool:
        return other < self

    def __ge__(self, other: Self) -> Bool:
        return not (self < other)


def _snap(p: Point, grid: Float64) -> Point:
    return Point(round(p.x / grid) * grid, round(p.y / grid) * grid)


def _loops(rings: _Rings) -> List[List[Point]]:
    """Each of `rings`' loops as its points, in order."""
    var loops = List[List[Point]]()
    var n = len(rings.points)
    var i = 0
    while i < n:
        var loop = List[Point]()
        var j = i
        while True:
            loop.append(rings.points[j])
            var next = rings.nexts[j]
            if next <= j:
                break
            j = next
        loops.append(loop^)
        i = j + 1
    return loops^


def _add_snapped(mut into: _Rings, rings: _Rings, grid: Float64):
    """Add `rings`' loops to `into`, snapped to `grid`, leaving out points
    that snap onto the one before, and loops left with fewer than two."""
    for loop in _loops(rings):
        var kept = List[Point]()
        for p in loop:
            var q = _snap(p, grid)
            if len(kept) == 0 or kept[len(kept) - 1] != q:
                kept.append(q)
        while len(kept) > 1 and kept[len(kept) - 1] == kept[0]:
            _ = kept.pop()
        if len(kept) < 2:
            continue
        into.begin_loop(kept[0])
        for k in range(1, len(kept)):
            into.append_point(kept[k])


def _ends_inside(p: Point, a: Point, b: Point, grid: Float64) -> Bool:
    """Whether `p` lies on the segment from `a` to `b`, within `grid`,
    other than at its ends."""
    if p == a or p == b:
        return False
    return _closest_on_segment(p, a, b).distance(p) <= grid


def _cut_pair(
    edges: _Rings, i: Int, j: Int, grid: Float64, mut cuts: List[List[Point]]
):
    """Add to `cuts` where edges `i` and `j` cut each other: where an end
    of one lies on the other, and where they cross."""
    var e = edges._edge(i)
    var f = edges._edge(j)
    for q in [f.start, f.end]:
        if _ends_inside(q, e.start, e.end, grid):
            cuts[i].append(q)
    for p in [e.start, e.end]:
        if _ends_inside(p, f.start, f.end, grid):
            cuts[j].append(p)
    var o1 = _orientation(e.start, e.end, f.start)
    var o2 = _orientation(e.start, e.end, f.end)
    var o3 = _orientation(f.start, f.end, e.start)
    var o4 = _orientation(f.start, f.end, e.end)
    if o1 * o2 < 0 and o3 * o4 < 0:
        var d = e.end - e.start
        var g = f.end - f.start
        var t = _cross(f.start - e.start, g) / _cross(d, g)
        var x = _snap(e.start + d * t, grid)
        if x != e.start and x != e.end:
            cuts[i].append(x)
        if x != f.start and x != f.end:
            cuts[j].append(x)


def _pieces_of(e_start: Point, e_end: Point, cuts: List[Point]) -> List[Point]:
    """The points along the edge from `e_start` to `e_end`, its cuts
    between them in order, each once."""
    var d = e_end - e_start
    var along = List[Float64]()
    var points = List[Point]()
    for c in cuts:
        var t = (c - e_start).dot(d)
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
    for p in points:
        if result[len(result) - 1] != p:
            result.append(p)
    if result[len(result) - 1] != e_end:
        result.append(e_end)
    return result^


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


def _overlay(a: _Rings, b: _Rings, op: _Op) -> Shape:
    """The shape `op` makes of `a` and `b`; see the module's docstring."""
    # Snap to a grid about 1e-10 of the shapes' size, the size of the box
    # around them both, so shapes far from the origin are snapped as
    # finely as shapes near it. The grid is never finer than a few steps
    # of a `Float64` at the largest coordinate, where rounding it would
    # not move a point. It is a power of 2, so a coordinate already on it,
    # such as a whole number, stays put.
    var lo = Point(Float64.MAX, Float64.MAX)
    var hi = Point(-Float64.MAX, -Float64.MAX)
    for p in a.points:
        lo = Point(min(lo.x, p.x), min(lo.y, p.y))
        hi = Point(max(hi.x, p.x), max(hi.y, p.y))
    for p in b.points:
        lo = Point(min(lo.x, p.x), min(lo.y, p.y))
        hi = Point(max(hi.x, p.x), max(hi.y, p.y))
    var size = max(hi.x - lo.x, hi.y - lo.y)
    if not (size > 0.0):
        return Shape()
    var largest = max(max(abs(lo.x), abs(lo.y)), max(abs(hi.x), abs(hi.y)))
    var grid = max(
        _power_of_two_near(size) / Float64(1 << 34),
        _power_of_two_near(largest) / Float64(1 << 50),
    )
    var edges = _Rings(even_odd=False)
    _add_snapped(edges, a, grid)
    var a_count = len(edges.points)
    _add_snapped(edges, b, grid)
    var n = len(edges.points)
    if n == 0:
        return Shape()
    var bands = _Bands(edges)

    # Split every edge where another crosses it or ends on it.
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
                if max(first_bands[i], first_bands[j]) != k:
                    continue
                var f = edges._edge(j)
                if (
                    max(f.start.x, f.end.x) < x_lo
                    or min(f.start.x, f.end.x) > x_hi
                ):
                    continue
                _cut_pair(edges, i, j, grid, cuts)

    # Number the points, and list the pieces by the ids of their ends.
    var runs = List[List[Point]](capacity=n)
    var vertices = List[_Vertex]()
    for i in range(n):
        var e = edges._edge(i)
        var run = _pieces_of(e.start, e.end, cuts[i])
        for p in run:
            vertices.append(_Vertex(p))
        runs.append(run^)
    sort(vertices)
    var unique = 0
    for i in range(len(vertices)):
        if i == 0 or vertices[i] != vertices[unique - 1]:
            vertices[unique] = vertices[i]
            unique += 1
    while len(vertices) > unique:
        _ = vertices.pop()
    var pieces = List[_Piece]()
    for i in range(n):
        for k in range(len(runs[i]) - 1):
            var s = _vertex_id(vertices, runs[i][k])
            var t = _vertex_id(vertices, runs[i][k + 1])
            if s < t:
                pieces.append(_Piece(s, t, True, i))
            elif t < s:
                pieces.append(_Piece(t, s, False, i))
    sort(pieces)

    # Classify each group of pieces lying on each other.
    var from_ids = List[Int]()
    var to_ids = List[Int]()
    var first = 0
    while first < len(pieces):
        var last = first
        while last + 1 < len(pieces) and pieces[last + 1].same_place(
            pieces[first]
        ):
            last += 1
        var delta_a = 0
        var delta_b = 0
        for k in range(first, last + 1):
            var step = 1 if pieces[k].forward else -1
            if pieces[k].parent < a_count:
                delta_a += step
            else:
                delta_b += step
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
                if pieces[k].parent == j:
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
        var left = op.inside(
            _is_inside(left_a, a.even_odd), _is_inside(left_b, b.even_odd)
        )
        var right = op.inside(
            _is_inside(right_a, a.even_odd), _is_inside(right_b, b.even_odd)
        )
        if left and not right:
            from_ids.append(pieces[first].low)
            to_ids.append(pieces[first].high)
        elif right and not left:
            from_ids.append(pieces[first].high)
            to_ids.append(pieces[first].low)
        first = last + 1

    return _chain(vertices, from_ids, to_ids)


def _chain(
    vertices: List[_Vertex], from_ids: List[Int], to_ids: List[Int]
) -> Shape:
    """The kept pieces, each from `from_ids[k]` to `to_ids[k]`, joined
    into loops, as a shape."""
    var count = len(from_ids)
    var outgoing = List[List[Int]](capacity=len(vertices))
    for _ in range(len(vertices)):
        outgoing.append(List[Int]())
    for k in range(count):
        outgoing[from_ids[k]].append(k)
    var used = List[Bool](length=count, fill=False)
    var shape = Shape()
    for start in range(count):
        if used[start]:
            continue
        used[start] = True
        var loop: List[Point] = [vertices[from_ids[start]].point]
        var current = start
        var closed = False
        while True:
            var at = to_ids[current]
            if at == from_ids[start]:
                closed = True
                break
            # Of the ways on, take the one turning furthest left, so loops
            # that touch at a point come apart there.
            var heading = vertices[at].point - vertices[from_ids[current]].point
            var best = -1
            var best_turn = 0.0
            for k in outgoing[at]:
                if used[k]:
                    continue
                var way = vertices[to_ids[k]].point - vertices[at].point
                var turn = atan2(_cross(heading, way), heading.dot(way))
                if best == -1 or turn > best_turn:
                    best = k
                    best_turn = turn
            if best == -1:
                break
            used[best] = True
            loop.append(vertices[at].point)
            current = best
        if not closed:
            continue
        var corners = _corners(loop)
        if len(corners) < 3:
            continue
        shape._begin_at(corners[0])
        for k in range(1, len(corners)):
            shape._line_to(corners[k])
    return shape^


def _runs_straight(a: Point, b: Point, c: Point) -> Bool:
    """Whether the way from `a` through `b` to `c` runs straight on at
    `b`."""
    var u = b - a
    var v = c - b
    return _cross(u, v) == 0.0 and u.dot(v) > 0.0


def _corners(loop: List[Point]) -> List[Point]:
    """`loop` without the points where it runs straight on, which the
    splitting left."""
    var kept = List[Point]()
    for p in loop:
        while len(kept) >= 2 and _runs_straight(
            kept[len(kept) - 2], kept[len(kept) - 1], p
        ):
            _ = kept.pop()
        kept.append(p)
    while len(kept) >= 3 and _runs_straight(
        kept[len(kept) - 2], kept[len(kept) - 1], kept[0]
    ):
        _ = kept.pop()
    var start = 0
    while len(kept) - start >= 3 and _runs_straight(
        kept[len(kept) - 1], kept[start], kept[start + 1]
    ):
        start += 1
    var corners = List[Point](capacity=len(kept) - start)
    for k in range(start, len(kept)):
        corners.append(kept[k])
    return corners^
