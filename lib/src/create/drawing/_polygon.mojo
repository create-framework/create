"""Fill and stroke geometry for polygons, shared by both replays.

A polygon is tiled at replay into convex quads, like a sector, and both
backends fill those same quads (the CPU through `fill_quad`, the GPU as
vertices), which keeps them in parity. Neighbouring quads share their
corners exactly, so under `fill_quad`'s half-open rule a translucent
polygon composites once everywhere, fill and stroke together, however it
folds over itself.

The tiling cuts the plane into horizontal slabs at every y where an edge
ends or two edges cross. Inside a slab no edges cross, so they keep one
left-to-right order, and each stretch between two neighbours is one
trapezoid whose winding is counted walking in from the left. A polygon may
have several loops, such as an outline and its holes, and is filled by the
nonzero rule or the even-odd one, as its command says.

The edges are cut where others cross them into the *rim*, pieces with the
outside along one side, and the *seams*, pieces running through the inside
(a pentagram's inner pentagon). The stroke is an inset band along the rim
-- what lies inside and within `stroke_thickness` of it, and a band
centred on each seam, as thick in all, so every edge is stroked as thick.
Points within `d` of some pieces make a *band*: a rectangle of half-width
`d` along every piece and a disc at every end, each wound once, so a point
is in the band where its count is not zero. The band pieces are cut into
the slabs with the edges, which keeps every trapezoid inside or outside
each piece whole.

The rim's bands are only ever read on one side of the rim: an inset is the
polygon *without* its band, so only the band's points inside count, and an
outset the polygon *with* it, so only those outside. A point on that side
whose nearest rim point is a corner lies in the corner's normal cone, the
wedge between its two pieces' normals, and that cone opens onto the side
only where the corner is reflex from it. So a rim corner needs no disc
where it is convex from that side, and only that wedge of one, a *pie*,
where it is reflex; and a piece needs only the half of its rectangle on
that side. A pie spans the corner's turn, so a polygon of many shallow
corners (a rounded one) adds a few edges per corner rather than a
whole disc. A half rectangle's base lies on the rim's own line, so the
walk across a slab passes over the stretches of no width between them.

A pie is what a round stroke join makes of the corner. The band takes the
stroke's join instead (`join_corner`): the wedge between the two half
rectangles closed by a mitre's point, a bevel's straight cut, or the pie's
arc, so every offset of the polygon turns its corners as the stroke does.
A slight turn is mitred whatever the join, which on a rounded polygon's
many shallow corners looks the same and costs one point each.

Most polygons are tiled more cheaply: the rim's offsets are drawn as
outlines of their own, its edges moved and turned by the join just as the
band turns them, so they are the band's edges. A polygon of one loop that
doesn't meet itself is offset as it is (`_add_outlines`), before its rim
is even cut; any other has its rim joined into loops (`_rim_loops`) and
offset, and only its seams banded. Where an outline would fold, meet
itself or another loop, or lie round another that its loop doesn't, the
rim's bands are used.

A shadow's spread offsets the whole polygon first (its `grow`, zero for a
render call), and so does a stroke alignment: outwards it is the polygon
or its rim's band, inwards the polygon without it. The fill is the polygon offset by the stroke's width
less, off the seams' band, so the stroke is an inset band of the offset
polygon. A shadow ring's thickness is the stroke's plus twice the spread,
so its seams' band grows by the spread as well.
"""

from std.math import cos, max, min, nan, sin, sqrt
from create.math import TAU

from create.geometry import Line
from create.geometry._rings import (
    _Bands,
    _contains_point_near,
    _pieces,
    _Rings,
)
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


struct _Edge(Copyable, ImplicitlyCopyable, Movable):
    """One non-level edge of the polygon or a band piece, stored from its
    lower end up. `sign` is +1 if the piece runs up along it, -1 if down;
    `layer` is 0 for the polygon, else the band it belongs to, from 1."""

    var x0: Float64
    var y0: Float64
    var x1: Float64
    var y1: Float64
    var sign: Int
    var layer: Int
    var slope: Float64
    """How far x moves per unit of y, worked out once: the sweep asks every
    edge its x many times over."""

    def __init__(
        out self,
        x0: Float64,
        y0: Float64,
        x1: Float64,
        y1: Float64,
        sign: Int,
        layer: Int,
    ):
        self.x0 = x0
        self.y0 = y0
        self.x1 = x1
        self.y1 = y1
        self.sign = sign
        self.layer = layer
        self.slope = (x1 - x0) / (y1 - y0)

    def x_at(self, y: Float64) -> Float64:
        """The edge's x at `y`, from its lower end, so every slab that asks
        at the same `y` gets the same answer."""
        if y <= self.y0:
            return self.x0
        if y >= self.y1:
            return self.x1
        return self.x0 + self.slope * (y - self.y0)


def polygon_quads(c: RenderCommand, m: Transform, scale: Float64) -> Pieces:
    """`c` (a `PolygonPayload`) mapped by `m` and tiled into fill and stroke
    quads.

    The tiling is built in local space and mapped per corner, so a
    non-uniform transform gives the sheared polygon it should. With no
    visible stroke everything is fill; a stroke too wide to leave any fill
    covers the whole polygon, as every shape's does. Its `grow` offsets
    the polygon by that many local units first, outwards if positive.
    """
    var out = Pieces()
    ref polygon = c.payload[PolygonPayload]
    # Two vertices enclose nothing, but a stroke on or outside the edge
    # still runs along it, as on any flat polygon; one runs along nothing.
    if len(polygon.vertices) < 2:
        return out^
    var shape = polygon.region()
    var grow = polygon.grow
    var sf = pixel_scale(m, scale)
    var t = 0.0
    if c.paint._stroke_visible():
        t = Float64(stroke_thickness_px(c.paint, m, scale)) / sf

    # The polygon's outer edge is offset by `grow`, the fill's by `grow - t`;
    # each needs the rim's band of that radius, unless the offset is zero.
    # The seams' band is half the stroke's width, either side.
    var outer = grow
    var inner = grow - t
    var edges = List[_Edge]()
    var layers = _Layers()
    var outlines = _add_outlines(
        edges,
        polygon,
        outer,
        inner if t > 0.0 else 0.0,
        c.paint.stroke_join,
        sf,
        layers,
    )
    if outlines:
        _sweep(out, edges, polygon.even_odd, outer, inner, layers, t, True, m)
        return out^
    for loop in polygon.loops():
        _add_loop(edges, loop, 0)
    var pieces = (List[Line](), List[Line]())
    if outer != 0.0 or t > 0.0:
        pieces = _pieces(shape)
    ref rim = pieces[0]
    ref seams = pieces[1]
    var bands = _Bands(shape)
    if outer != 0.0 or t > 0.0:
        # A polygon that crosses itself or has holes: its rim offset as
        # outlines where they hold, and only its seams banded.
        var outline_edges = List[_Edge]()
        var outline_layers = _Layers()
        var loops = _rim_loops(rim, shape, bands)
        if len(loops) > 0 and _add_offset_outlines(
            outline_edges,
            loops,
            outer,
            inner if t > 0.0 else 0.0,
            c.paint.stroke_join,
            sf,
            outline_layers,
        ):
            if t > 0.0 and len(seams) > 0:
                outline_layers.seams = outline_layers.next()
                _add_band(
                    outline_edges,
                    seams,
                    _ends(seams),
                    t / 2.0,
                    sf,
                    outline_layers.seams,
                )
            _sweep(
                out,
                outline_edges,
                polygon.even_odd,
                outer,
                inner,
                outline_layers,
                t,
                True,
                m,
            )
            return out^
    var rim_corners = _rim_corners(rim, shape, bands)
    # Corners that get a whole disc in a rim band, whichever side it is on.
    var discs = List[Point]()
    if outer != 0.0:
        layers.outer = layers.next()
        _add_rim_band(
            edges,
            shape,
            bands,
            rim,
            rim_corners,
            abs(outer),
            outer > 0.0,
            c.paint.stroke_join,
            sf,
            layers.outer,
        )
    if t > 0.0 and inner != 0.0:
        layers.inner = layers.next()
        _add_rim_band(
            edges,
            shape,
            bands,
            rim,
            rim_corners,
            abs(inner),
            inner > 0.0,
            c.paint.stroke_join,
            sf,
            layers.inner,
        )
        for corner in rim_corners:
            if not corner.known:
                discs.append(corner.position)
    if t > 0.0 and len(seams) > 0:
        layers.seams = layers.next()
        var ends = List[Point]()
        for p in _ends(seams):
            # Inside a disc of the fill's own band, a seam's adds nothing.
            if not (inner <= -t / 2.0 and p in discs):
                ends.append(p)
        _add_band(edges, seams, ends, t / 2.0, sf, layers.seams)
    _sweep(out, edges, polygon.even_odd, outer, inner, layers, t, False, m)
    return out^


def _sweep(
    mut out: Pieces,
    mut edges: List[_Edge],
    even_odd: Bool,
    outer: Float64,
    inner: Float64,
    layers: _Layers,
    t: Float64,
    outlines: Bool,
    m: Transform,
):
    """Cut the plane into slabs along `edges` and add each stretch of fill
    or stroke to `out`, mapped by `m`, as `polygon_quads` describes. Each
    layer but the polygon's is a band, or with `outlines` the polygon's
    outline offset by `outer` or `inner` itself."""

    def starts_lower(a: _Edge, b: _Edge) -> Bool:
        return a.y0 < b.y0

    sort(edges, starts_lower)
    # A sweep upwards, one slab at a time. The edges spanning the slab are
    # carried from one to the next in their order across it, which changes
    # little, so sorting them stays cheap.
    var active = List[_Edge]()
    var middles = List[Float64]()
    var next = 0
    var y_lo = edges[0].y0 if len(edges) > 0 else 0.0
    while True:
        var kept = 0
        for i in range(len(active)):
            if active[i].y1 > y_lo:
                active[kept] = active[i]
                kept += 1
        while len(active) > kept:
            _ = active.pop()
        while next < len(edges) and edges[next].y0 <= y_lo:
            if edges[next].y1 > y_lo:
                active.append(edges[next])
            next += 1
        if len(active) == 0:
            if next == len(edges):
                break
            y_lo = edges[next].y0
            continue

        # The slab runs up to the next edge's start or end, or the lowest
        # crossing within it. Edges crossing inside the slab leave some
        # neighbours in its middle's order crossing there too, so only
        # neighbours are searched, the slab cut down to the lowest crossing
        # until none do.
        var y_hi = active[0].y1
        for e in active:
            y_hi = min(y_hi, e.y1)
        if next < len(edges):
            y_hi = min(y_hi, edges[next].y0)
        while True:
            var y_mid = 0.5 * (y_lo + y_hi)
            middles.clear()
            for e in active:
                middles.append(e.x_at(y_mid))
            _sort_by(active, middles)
            # Neighbours cross in the slab only if their order flips
            # between its middle and one of its ends.
            var lowest = y_hi
            var below = active[0].x_at(y_lo)
            var above = active[0].x_at(y_hi)
            for i in range(len(active) - 1):
                var next_below = active[i + 1].x_at(y_lo)
                var next_above = active[i + 1].x_at(y_hi)
                if below > next_below or above > next_above:
                    var y = _crossing(active[i], active[i + 1])
                    if y > y_lo and y < lowest:
                        lowest = y
                below = next_below
                above = next_above
            if lowest == y_hi:
                break
            y_hi = lowest

        # Walk in from the left, where every count is zero. The stretch
        # after edge `i` runs to edge `i + 1`; runs of one class merge. A
        # stretch with no width (a band's edge along the rim's, two pieces
        # meeting at a corner) paints nothing, so it changes no run.
        var counts = Array[Int, 4](fill=0)
        var run_class = _NOTHING
        var run_start = 0
        for i in range(len(active)):
            counts[active[i].layer] -= active[i].sign
            if i + 1 < len(active) and middles[i + 1] - middles[i] <= 1e-9 * (
                1.0 + abs(middles[i])
            ):
                continue
            var cls = _classify(
                counts, even_odd, outer, inner, layers, t > 0.0, outlines
            )
            if cls == run_class:
                continue
            if run_class != _NOTHING:
                _emit(
                    out, run_class, active[run_start], active[i], y_lo, y_hi, m
                )
            run_class = cls
            run_start = i
        y_lo = y_hi


@fieldwise_init
struct _Layers(Copyable, ImplicitlyCopyable, Movable):
    """Which count each band is wound into; 0, the polygon's own, for a band
    not needed."""

    var outer: Int
    var inner: Int
    var seams: Int

    def __init__(out self):
        self.outer = 0
        self.inner = 0
        self.seams = 0

    def next(self) -> Int:
        return max(self.outer, self.inner, self.seams) + 1


def _classify(
    counts: Array[Int, 4],
    even_odd: Bool,
    outer: Float64,
    inner: Float64,
    layers: _Layers,
    stroked: Bool,
    outlines: Bool,
) -> Int:
    """Whether a stretch with these winding counts is fill, stroke, or
    neither: inside the polygon offset by `outer` and, if stroked, inside
    it offset by `inner` and off the seams, or not. The polygon's own count
    is read by its rule, `even_odd` or nonzero; a band's or an offset
    outline's (`outlines`) is always nonzero."""
    var inside = counts[0] % 2 != 0 if even_odd else counts[0] != 0
    if not _offset_holds(inside, counts[layers.outer] != 0, outer, outlines):
        return _NOTHING
    if not stroked:
        return _FILL
    if layers.seams != 0 and counts[layers.seams] != 0:
        return _STROKE
    if _offset_holds(inside, counts[layers.inner] != 0, inner, outlines):
        return _FILL
    return _STROKE


def _offset_holds(
    inside: Bool, counted: Bool, offset: Float64, outlines: Bool
) -> Bool:
    """Whether a point is inside the polygon offset by `offset`, given
    whether it is inside the polygon and counted in the layer of that
    offset: its band, or with `outlines` its offset outline."""
    if offset == 0.0:
        return inside
    if outlines:
        return counted
    if offset > 0.0:
        return inside or counted
    return inside and not counted


def _emit(
    mut out: Pieces,
    cls: Int,
    left: _Edge,
    right: _Edge,
    y_lo: Float64,
    y_hi: Float64,
    m: Transform,
):
    """The trapezoid between `left` and `right` across the slab, mapped by
    `m`, counter-clockwise from its lower left."""
    var a = Point(m._apply_xy(left.x_at(y_lo), y_lo))
    var b = Point(m._apply_xy(right.x_at(y_lo), y_lo))
    var c = Point(m._apply_xy(right.x_at(y_hi), y_hi))
    var d = Point(m._apply_xy(left.x_at(y_hi), y_hi))
    if cls == _FILL:
        _append_quad(out.fill_quads, a, b, c, d)
    else:
        _append_quad(out.stroke_quads, a, b, c, d)


def _add_outlines(
    mut edges: List[_Edge],
    polygon: PolygonPayload,
    outer: Float64,
    inner: Float64,
    join: StrokeJoin,
    sf: Float64,
    mut layers: _Layers,
) -> Bool:
    """Add the edges of a polygon of one loop that doesn't meet itself, and
    of that loop offset by `outer` and by `inner` (each where not zero), and
    say so; or add nothing and return false where an offset outline would
    not be the polygon offset exactly: where it folds or meets itself or
    another loop. Then the polygon is tiled through its rim's bands
    instead, which hold everywhere. An offset outline is the edge of the
    band: its edges moved, met where they cross and turned by `join` where
    they part, as `_add_rim_band` turns the band's corners. Tiling the few
    edges of the outlines is much quicker than the many of the bands."""
    if len(polygon.loop_ends) > 1:
        return False
    var loop = List[Point](capacity=len(polygon.vertices))
    for p in polygon.vertices:
        if len(loop) == 0 or loop[len(loop) - 1] != p:
            loop.append(p)
    if len(loop) > 1 and loop[0] == loop[len(loop) - 1]:
        _ = loop.pop()
    if len(loop) < 3:
        return False
    var area = _signed_area2(loop)
    if area == 0.0:
        return False
    if area < 0.0:
        loop.reverse()
    return _add_offset_outlines(edges, [loop^], outer, inner, join, sf, layers)


def _add_offset_outlines(
    mut edges: List[_Edge],
    loops: List[List[Point]],
    outer: Float64,
    inner: Float64,
    join: StrokeJoin,
    sf: Float64,
    mut layers: _Layers,
) -> Bool:
    """Add the edges of `loops`, each running with the inside on its left,
    and of every loop offset by `outer` and by `inner` (each where not
    zero), and say so; or add nothing and return false where an offset
    outline folds, any two loops' edges touch or cross, or the offsets of
    two loops don't lie one in the other as the loops do, such as a hole's
    grown round all of a thin ring's shrunk outer loop."""
    var all = loops.copy()
    var outer_start = len(all)
    if outer != 0.0:
        for loop in loops:
            var outline = _offset_loop(loop, outer, join, sf)
            if not outline:
                return False
            all.append(outline.value().copy())
    var inner_start = len(all)
    if inner != 0.0:
        for loop in loops:
            var outline = _offset_loop(loop, inner, join, sf)
            if not outline:
                return False
            all.append(outline.value().copy())
    if _loops_meet(all):
        return False
    for start in range(len(loops), len(all), len(loops)):
        for i in range(len(loops)):
            for j in range(len(loops)):
                if i != j and _encloses(loops[j], loops[i][0]) != _encloses(
                    all[start + j], all[start + i][0]
                ):
                    return False
    for k in range(len(loops)):
        _add_loop(edges, all[k], 0)
    if outer != 0.0:
        layers.outer = layers.next()
        for k in range(outer_start, inner_start):
            _add_loop(edges, all[k], layers.outer)
    if inner != 0.0:
        layers.inner = layers.next()
        for k in range(inner_start, len(all)):
            _add_loop(edges, all[k], layers.inner)
    return True


def _encloses(loop: List[Point], p: Point) -> Bool:
    """Whether the closed `loop` goes round `p` an odd number of times."""
    var inside = False
    var n = len(loop)
    for i in range(n):
        var a = loop[i]
        var b = loop[(i + 1) % n]
        if (a.y > p.y) != (b.y > p.y):
            var x = a.x + (p.y - a.y) / (b.y - a.y) * (b.x - a.x)
            if x > p.x:
                inside = not inside
    return inside


def _rim_loops(
    rim: List[Line], shape: _Rings, bands: _Bands
) -> List[List[Point]]:
    """The pieces of `rim` joined end to end into closed loops, each turned
    to run with the inside on its left; empty unless every end is where
    exactly two pieces meet, so the rim is the edge of what it encloses."""
    var ends = List[_End](capacity=2 * len(rim))
    for i in range(len(rim)):
        ends.append(_End(rim[i].start, 2 * i))
        ends.append(_End(rim[i].end, 2 * i + 1))

    def before(a: _End, b: _End) -> Bool:
        if a.point.x != b.point.x:
            return a.point.x < b.point.x
        if a.point.y != b.point.y:
            return a.point.y < b.point.y
        return a.number < b.number

    sort(ends, before)
    # The end each end meets: the one other end at its point.
    var partner = List[Int](length=len(ends), fill=-1)
    var k = 0
    while k < len(ends):
        if (
            k + 1 >= len(ends)
            or ends[k + 1].point != ends[k].point
            or (k + 2 < len(ends) and ends[k + 2].point == ends[k].point)
            or ends[k].number // 2 == ends[k + 1].number // 2
        ):
            return List[List[Point]]()
        partner[ends[k].number] = ends[k + 1].number
        partner[ends[k + 1].number] = ends[k].number
        k += 2
    var loops = List[List[Point]]()
    var used = List[Bool](length=len(rim), fill=False)
    for first in range(len(rim)):
        if used[first]:
            continue
        var loop = List[Point]()
        # Walk from the piece's start to its end, then on through the
        # piece meeting that end, until back at the first.
        var piece = first
        var leaving = 2 * first + 1
        while not used[piece]:
            used[piece] = True
            var arriving = leaving ^ 1
            loop.append(
                rim[piece].start if arriving % 2 == 0 else rim[piece].end
            )
            var next = partner[leaving]
            piece = next // 2
            leaving = next ^ 1
        if piece != first:
            return List[List[Point]]()
        # The inside is on the left of every piece or of none.
        var a = loop[0]
        var along = loop[1] - a
        var probe = (
            a
            + along * 0.5
            + Vector(-along.y, along.x)
            * (1e-4 * min(1.0, along.magnitude()) / along.magnitude())
        )
        if not _contains_point_near(shape, bands, probe):
            loop.reverse()
        loops.append(loop^)
    return loops^


def _offset_loop(
    loop: List[Point], d: Float64, join: StrokeJoin, sf: Float64
) -> Optional[List[Point]]:
    """The counter-clockwise `loop` with every edge moved `d` outwards
    (inwards if negative), counter-clockwise too: where two moved edges
    cross, the corner is the point they cross at, and where they part,
    `join` turns it (`join_corner`). None where that isn't the edge of the
    band within `d` of the loop: where a moved edge runs backwards, past
    the point its neighbour crosses it, or the loop turns straight back."""
    var n = len(loop)
    var side = 1.0 if d > 0.0 else -1.0
    var distance = abs(d)
    var directions = List[Vector](capacity=n)
    var normals = List[Vector](capacity=n)
    for i in range(n):
        var e = loop[(i + 1) % n] - loop[i]
        e /= e.magnitude()
        directions.append(e)
        # The right of a counter-clockwise loop is its outside.
        normals.append(Vector(e.y, -e.x) * side)
    var segments = circle_segments(distance * sf)
    var tolerance = FLATTEN_TOLERANCE_PX / sf
    var out = List[Point]()
    # Where each vertex's corner starts in `out`.
    var firsts = List[Int](capacity=n + 1)
    for i in range(n):
        var p = loop[i]
        var before = normals[(i + n - 1) % n]
        var after = normals[i]
        var incoming = directions[(i + n - 1) % n]
        var outgoing = directions[i]
        var turn = incoming.x * outgoing.y - incoming.y * outgoing.x
        firsts.append(len(out))
        if turn == 0.0:
            if incoming.dot(outgoing) < 0.0:
                return None
            out.append(p + after * distance)
            continue
        var towards = incoming.x * before.y - incoming.y * before.x
        if turn * towards < 0.0:
            # Moving to the outside of the turn: the edges part. The join is
            # worked out from the corner as `_add_rim_band` works it, so
            # the two turn every corner through the very same points.
            var a = (loop[(i + n - 1) % n] - p).normalize()
            var b = (loop[(i + 1) % n] - p).normalize()
            var na = Vector(-a.y, a.x)
            if na.dot(b) > 0.0:
                na = -na
            var nb = Vector(-b.y, b.x)
            if nb.dot(a) > 0.0:
                nb = -nb
            for q in join_corner(
                p, na, nb, -(a + b), distance, join, tolerance, segments
            ):
                out.append(q)
            continue
        var bisector = before + after
        bisector /= bisector.magnitude()
        out.append(p + bisector * (distance / bisector.dot(after)))
    firsts.append(len(out))
    for i in range(n):
        var last = out[firsts[i + 1] - 1]
        var next = out[firsts[(i + 1) % n]]
        if (next - last).dot(directions[i]) < 0.0:
            return None
    return out^


@fieldwise_init
struct _Segment(Copyable, ImplicitlyCopyable, Movable):
    """One edge of a loop, for `_loops_meet`: its ends, its lowest y, and
    where it lies along which loop."""

    var a: Point
    var b: Point
    var low: Float64
    var high: Float64
    var loop: Int
    var index: Int


def _loops_meet(loops: List[List[Point]]) -> Bool:
    """Whether any two edges of the closed `loops` that don't follow one
    another touch or cross. Edges are taken in order of their lowest point,
    so each is compared only with those whose height overlaps it."""
    var segments = List[_Segment]()
    for k in range(len(loops)):
        ref loop = loops[k]
        var n = len(loop)
        for i in range(n):
            var a = loop[i]
            var b = loop[(i + 1) % n]
            segments.append(_Segment(a, b, min(a.y, b.y), max(a.y, b.y), k, i))

    def lower(s: _Segment, t: _Segment) -> Bool:
        return s.low < t.low

    sort(segments, lower)
    for x in range(len(segments)):
        ref s = segments[x]
        for z in range(x + 1, len(segments)):
            ref t = segments[z]
            if t.low > s.high:
                break
            if s.loop == t.loop:
                var gap = abs(s.index - t.index)
                if gap <= 1 or gap == len(loops[s.loop]) - 1:
                    continue
            if _segments_meet(s.a, s.b, t.a, t.b):
                return True
    return False


def _segments_meet(a: Point, b: Point, c: Point, d: Point) -> Bool:
    """Whether segments `a`-`b` and `c`-`d` share a point, ends included."""
    var d1 = _orient(c, d, a)
    var d2 = _orient(c, d, b)
    var d3 = _orient(a, b, c)
    var d4 = _orient(a, b, d)
    if ((d1 > 0.0) != (d2 > 0.0) or d1 == 0.0 or d2 == 0.0) and (
        (d3 > 0.0) != (d4 > 0.0) or d3 == 0.0 or d4 == 0.0
    ):
        # Opposite sides both ways, or one on the other's line: they meet
        # unless all four lie on one line apart.
        if d1 == 0.0 and d2 == 0.0 and d3 == 0.0 and d4 == 0.0:
            return max(min(a.x, b.x), min(c.x, d.x)) <= min(
                max(a.x, b.x), max(c.x, d.x)
            ) and max(min(a.y, b.y), min(c.y, d.y)) <= min(
                max(a.y, b.y), max(c.y, d.y)
            )
        return True
    return False


def _orient(a: Point, b: Point, c: Point) -> Float64:
    """Twice the signed area of the triangle `a`, `b`, `c`: positive where
    it turns counter-clockwise."""
    return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)


def _add_loop(mut edges: List[_Edge], points: List[Point], layer: Int):
    """Every edge of the closed loop through `points`, level ones left out:
    they never cross a slab, so they never change a count."""
    var n = len(points)
    for i in range(n):
        var a = points[i]
        var b = points[(i + 1) % n]
        if a.y < b.y:
            edges.append(_Edge(a.x, a.y, b.x, b.y, 1, layer))
        elif a.y > b.y:
            edges.append(_Edge(b.x, b.y, a.x, a.y, -1, layer))


def _ends(lines: List[Line]) -> List[Point]:
    """Every end of `lines`, once."""
    var ends = List[Point]()
    for l in lines:
        for p in [l.start, l.end]:
            if p not in ends:
                ends.append(p)
    return ends^


def _add_band(
    mut edges: List[_Edge],
    lines: List[Line],
    ends: List[Point],
    d: Float64,
    sf: Float64,
    layer: Int,
):
    """The pieces of the band within `d` of `lines`: a rectangle along
    each and a disc at each of `ends`, each wound counter-clockwise so the
    band's count is how many cover a point."""
    var segments = circle_segments(d * sf)
    var disc = List[Point](capacity=segments)
    for a in ends:
        disc.clear()
        for k in range(segments):
            var angle = TAU * Float64(k) / Float64(segments)
            disc.append(Point(a.x + d * cos(angle), a.y + d * sin(angle)))
        _add_loop(edges, disc, layer)
    for l in lines:
        var a = l.start
        var b = l.end
        var dx = b.x - a.x
        var dy = b.y - a.y
        var length = sqrt(dx * dx + dy * dy)
        if length == 0.0:
            continue
        # The normal to the right of a → b, so the rectangle below runs
        # counter-clockwise.
        var nx = dy / length * d
        var ny = -dx / length * d
        var rectangle: List[Point] = [
            Point(a.x + nx, a.y + ny),
            Point(b.x + nx, b.y + ny),
            Point(b.x - nx, b.y - ny),
            Point(a.x - nx, a.y - ny),
        ]
        _add_loop(edges, rectangle, layer)


@fieldwise_init
struct _End(Copyable, ImplicitlyCopyable, Movable):
    """A point and a number sorted with it."""

    var point: Point
    var number: Int


@fieldwise_init
struct _Run(Copyable, ImplicitlyCopyable, Movable):
    """The ends from `start` up to `stop` in a sorted list, all one point;
    `number` is the first one's."""

    var start: Int
    var stop: Int
    var number: Int


@fieldwise_init
struct _RimCorner(Copyable, ImplicitlyCopyable, Movable):
    """Where two rim pieces meet, seen from the corner: `a` and `b` are the
    unit directions along them, `inside_between` whether the polygon fills
    the narrower wedge between them. `known` is false where the corner is
    not two pieces meeting at an angle, and it takes a whole disc."""

    var position: Point
    var a: Vector
    var b: Vector
    var inside_between: Bool
    var known: Bool


def _rim_corners(
    rim: List[Line], shape: _Rings, bands: _Bands
) -> List[_RimCorner]:
    """Every end of `rim`, with how the polygon lies about it, in the order
    the ends first appear along `rim`. The ends are sorted to find the
    pieces meeting at each, so a rim of many pieces costs little more than
    sorting them."""
    # Each piece's start then end, numbered 2 * piece and 2 * piece + 1,
    # sorted by place and then number, so the pieces meeting at an end sit
    # together in the rim's order.
    var ends = List[_End](capacity=2 * len(rim))
    for i in range(len(rim)):
        ends.append(_End(rim[i].start, 2 * i))
        ends.append(_End(rim[i].end, 2 * i + 1))

    def before(a: _End, b: _End) -> Bool:
        if a.point.x != b.point.x:
            return a.point.x < b.point.x
        if a.point.y != b.point.y:
            return a.point.y < b.point.y
        return a.number < b.number

    sort(ends, before)
    # The runs of equal ends, in the order each first appears.
    var runs = List[_Run]()
    var first = 0
    for k in range(1, len(ends) + 1):
        if k == len(ends) or ends[k].point != ends[first].point:
            runs.append(_Run(first, k, ends[first].number))
            first = k

    def appears_first(a: _Run, b: _Run) -> Bool:
        return a.number < b.number

    sort(runs, appears_first)
    var corners = List[_RimCorner](capacity=len(runs))
    for run in runs:
        var p = ends[run.start].point
        var directions = List[Vector]()
        var shortest = Float64.MAX
        var last_piece = -1
        for k in range(run.start, run.stop):
            # A piece with both ends here counts once, by its start, as a
            # scan along the rim would find it.
            var piece = ends[k].number // 2
            if piece == last_piece:
                continue
            last_piece = piece
            ref l = rim[piece]
            directions.append((l.end if l.start == p else l.start) - p)
            shortest = min(
                shortest, directions[len(directions) - 1].magnitude()
            )
        var none = Vector(0.0, 0.0)
        if len(directions) != 2 or shortest <= 0.0:
            corners.append(_RimCorner(p, none, none, False, False))
            continue
        var a = directions[0].normalize()
        var b = directions[1].normalize()
        var between = a + b
        if between.magnitude() < 1e-9:
            # Straight on: the rectangles meet flush on both sides.
            corners.append(_RimCorner(p, a, b, False, True))
            continue
        if (a - b).magnitude() < 1e-9:
            # Doubled straight back, as at a flat polygon's end or a
            # spike's tip: the join turns right round the end, on the side
            # of whatever lies beyond it, as if the polygon filled the
            # wedge between the pieces whenever it leaves that side empty.
            var beyond = p - a * (shortest * 1e-4)
            corners.append(
                _RimCorner(
                    p,
                    a,
                    b,
                    not _contains_point_near(shape, bands, beyond),
                    True,
                )
            )
            continue
        var probe = p + between.normalize() * (shortest * 1e-4)
        corners.append(
            _RimCorner(p, a, b, _contains_point_near(shape, bands, probe), True)
        )
    return corners^


def _add_rim_band(
    mut edges: List[_Edge],
    shape: _Rings,
    bands: _Bands,
    rim: List[Line],
    corners: List[_RimCorner],
    d: Float64,
    outside: Bool,
    join: StrokeJoin,
    sf: Float64,
    layer: Int,
):
    """The band within `d` of the rim, exact on one side of it (outside
    the polygon if `outside`, else inside), its corners turned by `join`,
    and nowhere else that matters: along each piece the half of its
    rectangle on that side, and at each corner nothing, the join's wedge,
    or (where unknown) a whole disc."""
    var ends = List[Point]()
    for corner in corners:
        if not corner.known:
            ends.append(corner.position)
    # Whole discs where a corner is unknown.
    _add_band(edges, List[Line](), ends, d, sf, layer)
    # Along each piece, the half of its rectangle on the side.
    for l in rim:
        var along = l.end - l.start
        var length = along.magnitude()
        if length == 0.0:
            continue
        var n = Vector(along.y, -along.x) * (d / length)
        var middle = l.start + along * 0.5
        var probe = middle + n * (1e-4 * min(length, d) / d)
        if _contains_point_near(shape, bands, probe) == outside:
            n = -n
        var half: List[Point] = [l.start, l.end, l.end + n, l.start + n]
        if _signed_area2(half) < 0.0:
            half.reverse()
        _add_loop(edges, half, layer)
    var segments = circle_segments(d * sf)
    var tolerance = FLATTEN_TOLERANCE_PX / sf
    for corner in corners:
        if not corner.known:
            continue
        var between = corner.a + corner.b
        # The side fills the narrower wedge: covered by the rectangles.
        if between.magnitude() < 1e-9 or corner.inside_between != outside:
            continue
        # Normals turned away from the other piece, into the wider wedge.
        var na = Vector(-corner.a.y, corner.a.x)
        if na.dot(corner.b) > 0.0:
            na = -na
        var nb = Vector(-corner.b.y, corner.b.x)
        if nb.dot(corner.a) > 0.0:
            nb = -nb
        if (corner.a - corner.b).magnitude() < 1e-9:
            # Doubled back, the pieces lie on top of each other: their
            # normals point either side of them.
            nb = -na
        # The wedge between the two half rectangles, closed by the join:
        # the stroke turning round the corner, away from both pieces.
        var p = corner.position
        var edge = join_corner(
            p, na, nb, -between, d, join, tolerance, segments
        )
        var piece = List[Point](capacity=len(edge) + 3)
        piece.append(p)
        if len(edge) == 1:
            piece.append(p + na * d)
            piece.append(edge[0])
            piece.append(p + nb * d)
        else:
            for q in edge:
                piece.append(q)
        # Wound counter-clockwise, like every band piece.
        if _signed_area2(piece) < 0.0:
            piece.reverse()
        _add_loop(edges, piece, layer)


def _signed_area2(points: List[Point]) -> Float64:
    var n = len(points)
    var sum = 0.0
    for i in range(n):
        var a = points[i]
        var b = points[(i + 1) % n]
        sum += a.x * b.y - b.x * a.y
    return sum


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


def _sort_by(mut edges: List[_Edge], mut keys: List[Float64]):
    """Sort `edges` by `keys`, in step. Insertion: a slab holds few edges,
    and neighbouring slabs mostly agree."""
    for i in range(1, len(keys)):
        var key = keys[i]
        var edge = edges[i]
        var j = i
        while j > 0 and keys[j - 1] > key:
            keys[j] = keys[j - 1]
            edges[j] = edges[j - 1]
            j -= 1
        keys[j] = key
        edges[j] = edge


def _append_quad(
    mut corners: List[Point], a: Point, b: Point, c: Point, d: Point
):
    corners.append(a)
    corners.append(b)
    corners.append(c)
    corners.append(d)
