"""Fill and stroke geometry for polygons, shared by both replays.

A polygon is tiled at replay into convex quads, like a sector, and both
backends fill those same quads (the CPU through `fill_quad`, the GPU as
vertices), which keeps them in parity. Neighbouring quads share their
corners exactly, so under `fill_quad`'s half-open rule a translucent
polygon composites once everywhere, fill and stroke together, however it
folds over itself.

**The sweep.** The tiling cuts the plane into horizontal slabs at every y where
an edge ends or two edges cross. Inside a slab no edges cross, so they keep one
left-to-right order, and each stretch between two neighbours is one trapezoid of
fill, stroke, or nothing, told by the windings counted walking in from the left.

**The rim and the seams.** A polygon may have several loops, such as an outline
and its holes, and is filled by the nonzero rule or the even-odd one, as its
command says. Its edges are cut where others cross them (`_pieces`) into the
*rim*, pieces with the outside along one side, and the *seams*, pieces running
through the inside (a pentagram's inner pentagon). The stroke is an inset band
along the rim, what lies inside and within the stroke's thickness of it, and a
band centred on each seam, as thick in all, so every edge is stroked as thick.
A line that encloses nothing, as a flat polygon is, is a rim that runs there and
back.

**Offsets.** The stroke's inner edge is the polygon moved in by the stroke's
thickness. A shadow's spread and a stroke alignment move the outer edge too
(`grow`, zero for a plain render call). Each offset is a layer of its own in the
sweep, the outline of what the rim becomes when every point within the distance
of it is added to the polygon, or taken from it (`_add_offset`). That is a strip
along each of the rim's pieces, between it and where it is moved to, and at each
corner where the moved pieces part, a wedge closed by the stroke's join
(`join_corner`), so every offset turns its corners as the stroke does.

The layer's outline is the rim's with each strip's and wedge's added on, the
sides that two of them share left out. It may cross itself, fold, or run
backwards, and still **a point is inside the offset polygon exactly where the
outline winds round it more than zero times**. The rim winds once round what is
inside and not at all round what is outside. Moving out, each strip and wedge a
point is in adds one to that, and moving in each takes one away. So the count is
above zero in the polygon and all of its strips, or in the polygon but for its
strips. Nothing has to be found out about how the outline folds.

Where the moved pieces meet instead, both strips are cut along the line from the
corner to where they meet, and share that side. The part cut off a strip is
nearer to the other piece than to its own, so it is in the other strip, as long
as the other piece reaches that far along. Where it doesn't, the strips are left
whole, and the outline goes back to the corner between them. Where the lines at
a piece's two ends cross before its strip's far side, as along a tight inside
curve, the strip is the triangle they make with it.
"""

from std.math import atan2, cos, isfinite, max, min, nan, sin, sqrt
from create.math import TAU

from create.geometry import Line
from create.geometry._rings import _pieces
from create.math.transform import Transform
from create.math.point import Point
from create.math.vector import Vector

from ._command import PolygonPayload, RenderCommand
from ._pieces import Pieces
from ._curve import FLATTEN_TOLERANCE_PX, circle_segments
from ._join import join_corner
from .stroke_join import StrokeJoin
from ._transform import stroke_thickness_px, pixel_scale

comptime _NOTHING = 0
comptime _FILL = 1
comptime _STROKE = 2

# The layers an edge of the sweep can be in, each with a winding of its own.
comptime _POLYGON = 0
comptime _OUTER = 1
comptime _INNER = 2
comptime _SEAMS = 3


struct _Edge(ImplicitlyCopyable, Movable):
    """One edge of a layer that the sweep crosses, stored from its lower end
    up. `sign` is +1 if the layer's outline runs up along it, -1 if down."""

    var x0: Float64
    var y0: Float64
    var x1: Float64
    var y1: Float64
    var sign: Int
    var layer: Int
    var slope: Float64
    """How far x moves per unit of y, worked out once: the sweep asks every
    edge its x many times over."""

    def __init__(out self, start: Point, end: Point, layer: Int):
        """The edge from `start` to `end`, which differ in y."""
        var up = start.y < end.y
        self.x0 = start.x if up else end.x
        self.y0 = start.y if up else end.y
        self.x1 = end.x if up else start.x
        self.y1 = end.y if up else start.y
        self.sign = 1 if up else -1
        self.layer = layer
        self.slope = (self.x1 - self.x0) / (self.y1 - self.y0)

    def x_at(self, y: Float64) -> Float64:
        """The edge's x at `y`, from its lower end, so everything that asks
        at the same `y` gets the same answer."""
        if y <= self.y0:
            return self.x0
        if y >= self.y1:
            return self.x1
        return self.x0 + self.slope * (y - self.y0)


@fieldwise_init
struct _OutlineStep(ImplicitlyCopyable, Movable):
    """One straight step of a layer's outline."""

    var start: Point
    var end: Point
    var layer: Int


def polygon_quads(c: RenderCommand, m: Transform, scale: Float64) -> Pieces:
    """`c` (a `PolygonPayload`) mapped by `m` and tiled into fill and stroke
    quads.

    The tiling is built in local space and mapped per corner, so a
    non-uniform transform gives the sheared polygon it should. With no
    visible stroke everything is fill; a stroke too wide to leave any fill
    covers the whole polygon, as every shape's does. Its `grow` offsets
    the polygon by that many local units first, outwards if positive.
    """
    ref polygon = c.payload[PolygonPayload]
    # Two vertices enclose nothing, but a stroke on or outside the edge
    # still runs along it, as on any flat polygon; one runs along nothing.
    if len(polygon.vertices) < 2:
        return Pieces()
    var sf = pixel_scale(m, scale)
    var t = 0.0
    if c.paint._stroke_visible():
        t = Float64(stroke_thickness_px(c.paint, m, scale)) / sf

    # The polygon's outer edge is offset by `grow`, the fill's by `grow - t`;
    # each is a layer of its own, unless the offset is zero. The seams' band
    # is half the stroke's width, either side.
    var outer = polygon.grow
    var inner = polygon.grow - t
    var steps = List[_OutlineStep]()
    var loops = polygon.loops()
    for loop in loops:
        _add_loop(steps, loop, _POLYGON)
    if outer != 0.0 or t > 0.0:
        var rim = _simple_rim(loops)
        if not rim:
            var pieces = _pieces(polygon.region())
            if t > 0.0:
                _add_band(steps, _whole(pieces.seams), t / 2.0, sf, _SEAMS)
            rim = _Rim(pieces.rim, pieces.bare)
        var join = c.paint.stroke_join
        if outer != 0.0:
            _add_offset(steps, rim.value(), outer, join, sf, _OUTER)
        if t > 0.0 and inner != 0.0:
            _add_offset(steps, rim.value(), inner, join, sf, _INNER)
    var rule = _Rule(polygon.even_odd, outer, inner, t > 0.0)
    return _sweep(steps, rule, m)


@fieldwise_init
struct _Rule(ImplicitlyCopyable, Movable):
    """What the windings of a stretch say it is."""

    var even_odd: Bool
    """Whether the polygon's own winding is read by the even-odd rule."""
    var outer: Float64
    var inner: Float64
    var stroked: Bool

    def classify(self, counts: Array[Int, 4]) -> Int:
        """Whether a stretch with these windings is fill, stroke, or neither:
        inside the polygon offset by `outer` and, if stroked, inside it offset
        by `inner` and off the seams, or not."""
        if not self._holds(counts, self.outer, _OUTER):
            return _NOTHING
        if not self.stroked:
            return _FILL
        if counts[_SEAMS] != 0 or not self._holds(counts, self.inner, _INNER):
            return _STROKE
        return _FILL

    def _holds(
        self, counts: Array[Int, 4], offset: Float64, layer: Int
    ) -> Bool:
        """Whether the stretch is inside the polygon offset by `offset`, whose
        outline is `layer` unless the offset is zero."""
        if offset != 0.0:
            return counts[layer] > 0
        if self.even_odd:
            return counts[_POLYGON] % 2 != 0
        return counts[_POLYGON] != 0


# ===----------------------------------------------------------------------=== #
# The sweep
# ===----------------------------------------------------------------------=== #


def _sweep(steps: List[_OutlineStep], rule: _Rule, m: Transform) -> Pieces:
    """Cut the plane into slabs along `steps` and tile each stretch of fill or
    stroke, mapped by `m`, as the module describes."""
    var out = Pieces()
    var edges = List[_Edge](capacity=len(steps))
    for step in steps:
        if not (isfinite(step.start.x) and isfinite(step.start.y)):
            # Every point starts a step. One that is no place at all, given or
            # overflowed, leaves nothing to draw.
            return Pieces()
        # A level edge crosses no slab, so it never changes a count.
        if step.start.y != step.end.y:
            edges.append(_Edge(step.start, step.end, step.layer))
    sort(edges, lambda (a, b): a.y0 < b.y0)
    var stops = List[Float64](capacity=2 * len(edges))
    for e in edges:
        stops.append(e.y0)
        stops.append(e.y1)
    sort(stops)

    # A sweep upwards, one slab at a time. The edges spanning the slab are
    # carried from one to the next in their order across it, which changes
    # little, so sorting them stays cheap.
    var active = List[_Active]()
    var next = 0
    var stop = 0
    while stop < len(stops):
        var y_lo = stops[stop]
        while stop < len(stops) and stops[stop] <= y_lo:
            stop += 1
        var kept = 0
        for i in range(len(active)):
            if edges[active[i].edge].y1 > y_lo:
                active[kept] = active[i]
                kept += 1
        active.shrink(kept)
        while next < len(edges) and edges[next].y0 <= y_lo:
            active.append(_Active(next, edges[next].x0))
            next += 1
        if len(active) == 0:
            continue
        # Up to the next stop, a slab at a time, each cut down to the lowest
        # crossing within it.
        while y_lo < stops[stop]:
            var y_hi = stops[stop]
            _order_slab(edges, active, y_lo, y_hi)
            _add_slab(out, edges, active, rule, y_lo, y_hi, m)
            for ref a in active:
                a.low = a.high
            y_lo = y_hi
    return out^


@fieldwise_init
struct _Active(ImplicitlyCopyable, Movable):
    """An edge spanning the slab, by its place in the sweep's edges, and its x
    at the slab's two ends."""

    var edge: Int
    var low: Float64
    var high: Float64

    def __init__(out self, edge: Int, low: Float64):
        self.edge = edge
        self.low = low
        self.high = low

    def middle(self) -> Float64:
        return 0.5 * (self.low + self.high)


def _order_slab(
    edges: List[_Edge],
    mut active: List[_Active],
    y_lo: Float64,
    mut y_hi: Float64,
):
    """Put `active` in order across the slab from `y_lo`, and bring `y_hi` down
    to the lowest crossing in it. Edges crossing inside the slab leave some
    neighbours in its middle's order crossing there too, so only neighbours
    are searched, the slab cut down until none do."""
    while True:
        for ref a in active:
            a.high = edges[a.edge].x_at(y_hi)
        # Insertion: neighbouring slabs mostly agree.
        for i in range(1, len(active)):
            var a = active[i]
            var j = i
            while j > 0 and active[j - 1].middle() > a.middle():
                active[j] = active[j - 1]
                j -= 1
            if j != i:
                active[j] = a
        # Neighbours cross in the slab only if their order flips between its
        # middle and one of its ends.
        var lowest = y_hi
        for i in range(len(active) - 1):
            ref a = active[i]
            ref b = active[i + 1]
            if a.low > b.low or a.high > b.high:
                var y = _crossing(edges[a.edge], edges[b.edge])
                if y > y_lo and y < lowest:
                    lowest = y
        if lowest == y_hi:
            return
        y_hi = lowest


def _crossing(p: _Edge, q: _Edge) -> Float64:
    """The y where `p` and `q` cross, or NaN if they don't: where their x
    difference changes sign across the span they share, the same whichever
    way round they are passed."""
    var y_lo = max(p.y0, q.y0)
    var y_hi = min(p.y1, q.y1)
    if y_hi <= y_lo:
        return nan[DType.float64]()
    var lo = p.x_at(y_lo) - q.x_at(y_lo)
    var hi = p.x_at(y_hi) - q.x_at(y_hi)
    if (lo < 0.0 and hi > 0.0) or (lo > 0.0 and hi < 0.0):
        return y_lo + (y_hi - y_lo) * lo / (lo - hi)
    return nan[DType.float64]()


def _add_slab(
    mut out: Pieces,
    edges: List[_Edge],
    active: List[_Active],
    rule: _Rule,
    y_lo: Float64,
    y_hi: Float64,
    m: Transform,
):
    """Tile the slab from `y_lo` to `y_hi`. Walk in from the left, where every
    count is zero. The stretch after an edge runs to the next one, and runs of
    one class merge. A stretch with no width (two layers' edges along one line,
    two pieces meeting at a corner) paints nothing, so it changes no run."""
    var counts = Array[Int, 4](fill=0)
    var run_class = _NOTHING
    var run_start = 0
    for i in range(len(active)):
        ref edge = edges[active[i].edge]
        counts[edge.layer] -= edge.sign
        if i + 1 < len(active):
            var here = active[i].middle()
            if active[i + 1].middle() - here <= 1e-9 * (1.0 + abs(here)):
                continue
        var cls = rule.classify(counts)
        if cls == run_class:
            continue
        if run_class != _NOTHING:
            ref left = edges[active[run_start].edge]
            ref quads = (
                out.fill_quads if run_class == _FILL else out.stroke_quads
            )
            # Counter-clockwise from its lower left.
            quads.append(m._apply_xy(left.x_at(y_lo), y_lo))
            quads.append(m._apply_xy(edge.x_at(y_lo), y_lo))
            quads.append(m._apply_xy(edge.x_at(y_hi), y_hi))
            quads.append(m._apply_xy(left.x_at(y_hi), y_hi))
        run_class = cls
        run_start = i


# ===----------------------------------------------------------------------=== #
# The outlines
# ===----------------------------------------------------------------------=== #


struct _Rim(Movable):
    """The pieces of a polygon's rim, each with the inside on its left, and
    which follows which round its corners."""

    var pieces: List[Line]
    var after_outside: List[Int]
    """For each piece, the one that leaves its end with nothing but outside
    between them, or -1."""
    var after_inside: List[Int]
    """The one that leaves its end with nothing but inside between them, or
    -1: the same piece, but where the polygon touches itself at a point."""

    def __init__(out self, var loop: List[Line]):
        """The rim that is the closed `loop`, which doesn't meet itself."""
        self.pieces = loop^
        var n = len(self.pieces)
        self.after_outside = List[Int](capacity=n)
        for i in range(n):
            self.after_outside.append((i + 1) % n)
        self.after_inside = self.after_outside.copy()

    def __init__(out self, rim: List[Line], bare: List[Line]):
        """The rim of any polygon, from its `rim` pieces and `bare` lines."""
        var all = rim.copy()
        for line in bare:
            # Its outline runs along it and back.
            all.append(line)
            all.append(Line(line.end, line.start))
        # A piece that repeats another, as where two loops share an edge, adds
        # nothing.
        sort(all, _comes_before)
        self.pieces = List[Line](capacity=len(all))
        for piece in all:
            var n = len(self.pieces)
            if n == 0 or self.pieces[n - 1] != piece:
                self.pieces.append(piece)
        self.after_outside = List[Int](length=len(self.pieces), fill=-1)
        self.after_inside = List[Int](length=len(self.pieces), fill=-1)

        var rays = List[_Ray](capacity=2 * len(self.pieces))
        for i in range(len(self.pieces)):
            var piece = self.pieces[i]
            rays.append(_Ray(piece.start, piece.end - piece.start, i, True))
            rays.append(_Ray(piece.end, piece.start - piece.end, i, False))
        sort(rays, _Ray.comes_before)
        var first = 0
        for k in range(1, len(rays) + 1):
            if k < len(rays) and rays[k].corner == rays[first].corner:
                continue
            # Counter-clockwise round the corner, the inside comes after each
            # piece leaving it, and the outside after each one arriving.
            for i in range(first, k):
                ref ray = rays[i]
                ref next = rays[i + 1 if i + 1 < k else first]
                if ray.leaves and not next.leaves:
                    self.after_inside[next.piece] = ray.piece
                elif next.leaves and not ray.leaves:
                    self.after_outside[ray.piece] = next.piece
            first = k


@fieldwise_init
struct _Ray(ImplicitlyCopyable, Movable):
    """A rim piece as seen from the corner at one of its ends."""

    var corner: Point
    var angle: Float64
    var piece: Int
    var leaves: Bool
    """Whether the piece starts at the corner, rather than ending there."""

    def __init__(
        out self, corner: Point, towards: Vector, piece: Int, leaves: Bool
    ):
        self.corner = corner
        self.angle = atan2(towards.y, towards.x)
        self.piece = piece
        self.leaves = leaves

    @staticmethod
    def comes_before(a: Self, b: Self) -> Bool:
        """Whether `a` is sorted before `b`: by corner, and then
        counter-clockwise round it. Of a bare line's two sides the one that
        leaves comes first, so that the inside between them has no width."""
        if a.corner != b.corner:
            return _is_before(a.corner, b.corner)
        if a.angle != b.angle:
            return a.angle < b.angle
        return a.leaves and not b.leaves


def _is_before(a: Point, b: Point) -> Bool:
    return a.x < b.x or (a.x == b.x and a.y < b.y)


def _comes_before(a: Line, b: Line) -> Bool:
    if a.start != b.start:
        return _is_before(a.start, b.start)
    return _is_before(a.end, b.end)


def _simple_rim(loops: List[List[Point]]) -> Optional[_Rim]:
    """The rim of a polygon of one loop that doesn't meet itself, which is that
    loop, without cutting its edges; or none for any other."""
    if len(loops) != 1:
        return None
    var points = List[Point](capacity=len(loops[0]))
    for p in loops[0]:
        if len(points) == 0 or points[len(points) - 1] != p:
            points.append(p)
    if len(points) > 1 and points[0] == points[len(points) - 1]:
        _ = points.pop()
    if len(points) < 3:
        return None
    if _signed_area2(points) < 0.0:
        points.reverse()
    var n = len(points)
    var edges = List[Line](capacity=n)
    for i in range(n):
        edges.append(Line(points[i], points[(i + 1) % n]))
    if _meets_itself(edges):
        return None
    return _Rim(edges^)


def _meets_itself(loop: List[Line]) -> Bool:
    """Whether two edges of the closed `loop` touch or cross, but for each
    meeting the next at their corner."""
    var n = len(loop)
    var lo = loop[0].start
    var hi = lo
    for i in range(n):
        var d = loop[i].end - loop[i].start
        var next = loop[(i + 1) % n].end - loop[(i + 1) % n].start
        if d.cross(next) == 0.0 and d.dot(next) < 0.0:
            # It turns straight back along itself.
            return True
        var p = loop[i].start
        lo = Point(min(lo.x, p.x), min(lo.y, p.y))
        hi = Point(max(hi.x, p.x), max(hi.y, p.y))
    # Edges are taken in order along the longer side of the box round them, so
    # each is compared only with those it could reach.
    var wide = hi.x - lo.x > hi.y - lo.y
    var spans = List[_Span](capacity=n)
    for i in range(n):
        var a = loop[i].start.x if wide else loop[i].start.y
        var b = loop[i].end.x if wide else loop[i].end.y
        spans.append(_Span(min(a, b), max(a, b), i))
    sort(spans, lambda (a, b): a.low < b.low)
    for k in range(n):
        for j in range(k + 1, n):
            if spans[j].low > spans[k].high:
                break
            var gap = abs(spans[k].edge - spans[j].edge)
            if gap == 1 or gap == n - 1:
                continue
            if loop[spans[k].edge].intersects(loop[spans[j].edge]):
                return True
    return False


@fieldwise_init
struct _Span(ImplicitlyCopyable, Movable):
    """How far an edge reaches along one axis."""

    var low: Float64
    var high: Float64
    var edge: Int


def _add_offset(
    mut steps: List[_OutlineStep],
    rim: _Rim,
    d: Float64,
    join: StrokeJoin,
    sf: Float64,
    layer: Int,
):
    """Add the outline of the polygon with `rim` moved out by `d`, or in if it
    is negative, its corners turned by `join`: `layer`'s winding is above zero
    exactly inside it, as the module describes."""
    var side = 1.0 if d > 0.0 else -1.0
    var distance = abs(d)
    var segments = circle_segments(distance * sf)
    var tolerance = FLATTEN_TOLERANCE_PX / sf
    var n = len(rim.pieces)
    ref after = rim.after_outside if d > 0.0 else rim.after_inside
    var before = List[Int](length=n, fill=-1)
    var directions = List[Vector](capacity=n)
    var normals = List[Vector](capacity=n)
    var lengths = List[Float64](capacity=n)
    for i in range(n):
        var direction = rim.pieces[i].end - rim.pieces[i].start
        var length = direction.magnitude()
        direction /= length
        directions.append(direction)
        # The outside is on the piece's right.
        normals.append(Vector(direction.y, -direction.x) * side)
        lengths.append(length)
        if after[i] >= 0:
            before[after[i]] = i

    # The corner at the end of each piece: how far along the piece the moved
    # ones meet for each unit moved, or -1 where they part or none follows.
    var slants = List[Float64](capacity=n)
    for i in range(n):
        var j = after[i]
        if j < 0:
            slants.append(-1.0)
            continue
        var turn = directions[i].cross(directions[j])
        var along = directions[i].dot(directions[j])
        # Straight back, as round the end of a bare line, they part outside.
        var straight_back = turn == 0.0 and along < 0.0
        if turn * side > 0.0 or (straight_back and d > 0.0):
            slants.append(-1.0)
        elif straight_back:
            slants.append(Float64.max)
        elif along > 0.0:
            # The tangent of half the turn, worked out whichever way doesn't
            # take one number from another close to it.
            slants.append(abs(turn) / (1.0 + along))
        else:
            slants.append((1.0 - along) / abs(turn))

    # Each strip's far side, from its start to its end.
    var strips = List[_Strip](capacity=n)
    for i in range(n):
        var piece = rim.pieces[i]
        var normal = normals[i]
        var strip = _Strip(
            piece.start + normal * distance, piece.end + normal * distance
        )
        var last = before[i]
        var next = after[i]
        var at_start = slants[last] if last >= 0 else -1.0
        var at_end = slants[i]
        var total = max(at_start, 0.0) + max(at_end, 0.0)
        var height = distance
        if total * distance > lengths[i]:
            height = lengths[i] / total
        # The lines to where the pieces meet cut the strip while they reach no
        # further along it than the next piece is long.
        var cut_start = at_start >= 0.0 and at_start * height <= lengths[last]
        var cut_end = at_end >= 0.0 and at_end * height <= lengths[next]
        if height < distance:
            # They cross before the far side: all of it is cut away, or where
            # only one can cut, nothing.
            if cut_start and cut_end:
                var tip = (
                    piece.start
                    + directions[i] * (at_start * height)
                    + normal * height
                )
                strip = _Strip(tip, tip)
                strip.start_cut = True
                strip.end_cut = True
        else:
            if cut_start:
                strip.start = _meeting(
                    piece.start, normals[last], normal, distance
                )
                strip.start_cut = True
            if cut_end:
                strip.end = _meeting(piece.end, normal, normals[next], distance)
                strip.end_cut = True
        strips.append(strip)

    for i in range(n):
        var p = rim.pieces[i].end
        var j = after[i]
        if j < 0:
            steps.append(_OutlineStep(strips[i].end, p, layer))
        elif slants[i] < 0.0:
            var corner = join_corner(
                p,
                normals[i],
                normals[j],
                directions[i],
                distance,
                join,
                tolerance,
                segments,
            )
            strips[i].end = corner[0]
            strips[j].start = corner[len(corner) - 1]
            for k in range(len(corner) - 1):
                steps.append(_OutlineStep(corner[k], corner[k + 1], layer))
        elif strips[i].end_cut and strips[j].start_cut:
            # Both sides lie along the one line from the corner.
            if strips[i].end != strips[j].start:
                steps.append(
                    _OutlineStep(strips[i].end, strips[j].start, layer)
                )
        else:
            steps.append(_OutlineStep(strips[i].end, p, layer))
            steps.append(_OutlineStep(p, strips[j].start, layer))
    for i in range(n):
        if before[i] < 0:
            var start = rim.pieces[i].start
            steps.append(_OutlineStep(start, strips[i].start, layer))
        if strips[i].start != strips[i].end:
            steps.append(_OutlineStep(strips[i].start, strips[i].end, layer))


struct _Strip(ImplicitlyCopyable, Movable):
    """The far side of the strip between a piece of the rim and where it is
    moved to, and whether the strip is cut at each end by the line from the
    corner there to where the pieces either side of it meet."""

    var start: Point
    var end: Point
    var start_cut: Bool
    var end_cut: Bool

    def __init__(out self, start: Point, end: Point):
        self.start = start
        self.end = end
        self.start_cut = False
        self.end_cut = False


def _meeting(p: Point, a: Vector, b: Vector, distance: Float64) -> Point:
    """Where the pieces either side of the corner `p`, with unit normals `a`
    and `b`, meet once moved `distance` along them."""
    return p + (a + b) * (distance / (1.0 + a.dot(b)))


def _whole(seams: List[Line]) -> List[Line]:
    """`seams` with each run of pieces along one edge made one again, so an
    edge that many others cross is one line to band rather than many."""
    var whole = List[Line]()
    for seam in seams:
        var n = len(whole)
        if n > 0 and whole[n - 1].end == seam.start:
            var a = whole[n - 1].end - whole[n - 1].start
            var b = seam.end - seam.start
            var length = a.magnitude() * b.magnitude()
            if abs(a.cross(b)) <= 1e-9 * length and a.dot(b) > 0.0:
                whole[n - 1] = Line(whole[n - 1].start, seam.end)
                continue
        whole.append(seam)
    return whole^


def _add_band(
    mut steps: List[_OutlineStep],
    lines: List[Line],
    d: Float64,
    sf: Float64,
    layer: Int,
):
    """Add the outlines of what lies within `d` of `lines`: a rectangle along
    each and a disc at each end, each wound counter-clockwise so `layer`'s
    winding is how many cover a point."""
    var ends = List[Point](capacity=2 * len(lines))
    for line in lines:
        ends.append(line.start)
        ends.append(line.end)
        var along = line.end - line.start
        var n = Vector(along.y, -along.x) * (d / along.magnitude())
        _add_loop(
            steps,
            [line.start + n, line.end + n, line.end - n, line.start - n],
            layer,
        )
    sort(ends, _is_before)
    var segments = circle_segments(d * sf)
    var disc = List[Point](capacity=segments)
    for i in range(len(ends)):
        if i > 0 and ends[i] == ends[i - 1]:
            continue
        disc.clear()
        for k in range(segments):
            var angle = TAU * Float64(k) / Float64(segments)
            disc.append(ends[i] + Vector(cos(angle), sin(angle)) * d)
        _add_loop(steps, disc, layer)


def _add_loop(mut steps: List[_OutlineStep], points: List[Point], layer: Int):
    """Add every step of the closed loop through `points`."""
    var n = len(points)
    for i in range(n):
        steps.append(_OutlineStep(points[i], points[(i + 1) % n], layer))


def _signed_area2(points: List[Point]) -> Float64:
    var n = len(points)
    var sum = 0.0
    for i in range(n):
        var a = points[i]
        var b = points[(i + 1) % n]
        sum += a.x * b.y - b.x * a.y
    return sum
