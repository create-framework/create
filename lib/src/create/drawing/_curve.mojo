"""Stroke geometry for curves, shared by both replays.

A curve is flattened and stroked in *device* space at replay, not at record
time, so it stays smooth however far a camera zooms in. Both backends fill
the same quads (the CPU through `fill_quad`, the GPU as vertices), which is what keeps them in parity.

A stroke's open ends are finished by its `StrokeCap`: a square cap lengthens
the end quads, a round cap is a convex half disc whose base is exactly the end
quad's edge, which the CPU fills with `fill_convex` (walking edges as
`fill_quad` does, so the shared edge composites once) and the GPU fans. Its
corners are turned by its `StrokeJoin` (`_join.mojo`): a round or bevelled
join is another convex piece between the two quads' corners.

The strip, caps, and joins reach the replays as `Pieces` (`_pieces.mojo`),
through `shape_pieces`, so a curve is drawn and casts a blurred shadow as
every other lowered shape does.
"""

from std.math import atan2, ceil, cos, sin, sqrt

from create.math import PI

from create.geometry.bezier import Bezier
from create.math.transform import Transform
from create.math.point import Point
from create.math.vector import Vector

from ._command import CurvesPayload, RenderCommand
from ._join import join_corner, mitred_corner
from .stroke_cap import StrokeCap
from .stroke_join import StrokeJoin, _MITER_LIMIT

comptime _MIN_CIRCLE_SEGMENTS = 12
comptime _MAX_CIRCLE_SEGMENTS = 256


def circle_segments(radius_px: Float64) -> Int:
    """How many segments a circle of this device radius is worth.

    One segment per pixel of radius is far finer than the eye needs and still
    cheap; the floor keeps a tiny circle from becoming a triangle, and the cap
    keeps a huge one from flooding the batch.
    """
    if radius_px <= 0.0:
        return _MIN_CIRCLE_SEGMENTS
    return max(
        _MIN_CIRCLE_SEGMENTS, min(_MAX_CIRCLE_SEGMENTS, Int(ceil(radius_px)))
    )


comptime FLATTEN_TOLERANCE_PX = 0.25
"""How far, in device pixels, a flattened curve may stray from the true one:
well under the half-pixel that would move a pixel centre in or out."""


def bezier_device_points(c: RenderCommand, m: Transform) -> List[Point]:
    """`c`'s chain of curves (`c` a `CurvesPayload`) mapped by `m` and flattened
    to one polyline of device-space points, the point where one curve meets
    the next appearing once.

    The control points are mapped rather than the flattened points: a
    Bézier's shape survives an affine map, so each curve is flattened at the
    size it will actually be drawn.
    """
    ref controls = c.payload[CurvesPayload].points
    var mapped = List[Point](capacity=len(controls))
    for p in controls:
        mapped.append(m._apply_xy(p.x, p.y))
    var points = List[Point]()
    for i in range(0, len(mapped) - 3, 3):
        var part = Bezier(
            mapped[i], mapped[i + 1], mapped[i + 2], mapped[i + 3]
        ).to_points(tolerance=FLATTEN_TOLERANCE_PX)
        var first = 0 if len(points) == 0 else 1
        for j in range(first, len(part)):
            points.append(part[j])
    return points^


def device_x_axis(m: Transform) -> Vector:
    """The local x axis as `m` maps it, the way a `SQUARE` dot is turned."""
    var origin = m._apply_xy(0.0, 0.0)
    var x = m._apply_xy(1.0, 0.0)
    return Vector(x[0] - origin[0], x[1] - origin[1])


def stroke_segment(
    a: Point, b: Point, width: Float64, cap: StrokeCap = StrokeCap.FLAT
) -> Optional[Array[Point, 4]]:
    """The one quad of `stroke_pieces([a, b], width, cap)`, without a list:
    `a`-`b` pushed out by half the width along its normal, left edge first,
    and lengthened by half the width at both ends under `SQUARE`. None when
    it has no width or no length, or `cap` is `ROUND` (whose half discs are
    more than a quad). Stroking lines is hot, so this allocates nothing; the
    arithmetic is the general path's."""
    var d = b - a
    if width <= 0.0 or (d.x == 0.0 and d.y == 0.0) or cap == StrokeCap.ROUND:
        return None
    var start = a
    var end = b
    if cap == StrokeCap.SQUARE:
        start = _pushed_out(a, b, width / 2.0)
        end = _pushed_out(b, a, width / 2.0)
        d = end - start
    var offset = Vector(-d.y, d.x) / d.magnitude() * (width / 2.0)
    var corners: Array[Point, 4] = [
        start + offset,
        end + offset,
        end - offset,
        start - offset,
    ]
    return corners^


struct StrokePieces(Movable):
    """A stroke as convex device pieces: `quads`, four corners each as
    `fill_quad` takes them, and `polygons`, each a convex polygon in order
    around its edge: the caps on its open ends and the joins at its
    corners. No two pieces overlap, except where two parts of the stroke
    itself overlap, which the replays paint once (`strokes_over_itself`)."""

    var quads: List[Point]
    var polygons: List[List[Point]]

    def __init__(out self):
        self.quads = List[Point]()
        self.polygons = List[List[Point]]()

    def take_quads(deinit self) -> List[Point]:
        """The quads alone, moved out; for a stroke with no caps or
        joins."""
        return self.quads^


def stroke_quads(points: List[Point], width: Float64) -> List[Point]:
    """The quads of `stroke_pieces` with flat ends and mitred corners,
    without the bevels on corners past the mitre limit."""
    return stroke_pieces(
        points, width, StrokeCap.FLAT, StrokeJoin.MITER
    ).take_quads()


def stroke_pieces(
    points: List[Point],
    width: Float64,
    cap: StrokeCap,
    join: StrokeJoin,
    axis: Vector = Vector(1.0, 0.0),
    *,
    open: Bool = False,
    cap_start: Bool = True,
    cap_end: Bool = True,
) -> StrokePieces:
    """The `width`-thick band along the polyline `points`, as quads (four
    corners each, in order around the quad's edge, quad after quad), the
    caps on its ends, and the joins at its corners.

    At each joint the two neighbouring quads meet on the inside of the turn
    in one point, where their edges cross, and on the outside the gap
    between them is closed by `join` (`join_corner`): a mitre is a point
    both quads share, and a round or bevelled join a convex piece of its
    own, which starts and ends on exactly the quads' corners. So the band
    has no gap at a joint and no overlap either, and a translucent stroke
    composites once everywhere. A flattened curve's slight turns are
    mitred whatever the join, since the join wouldn't show there.

    The two open ends are finished by `cap`: `FLAT` flush, `SQUARE` with
    the end quads pushed out by half the width, `ROUND` with a half disc
    each, which starts and ends on exactly the end quad's two corners so
    the two share that edge. An end without `cap_start` or `cap_end` is
    flush whatever `cap` is, to meet a piece built apart. A polyline that
    ends where it starts, around at least three distinct points, is a ring
    instead, unless it is `open`: it has no ends, and its last quad meets
    its first at a joint like any other. Repeated points are skipped. A
    polyline of no length is a dot under `ROUND` (one disc), a square
    turned to `axis` (the local x axis in device space) under `SQUARE`,
    and nothing under `FLAT`.

    Where the path bends more tightly than half the width, the inside of
    the bend would fold: each quad's inner edge would run backwards and
    overlap its neighbours. `_unfold` meets those quads' inner corners in
    the one point where the band's inner edge crosses itself instead.
    Where the edges cross further than `_MITER_LIMIT` half-widths from the
    joint, or a fold is left and a quad would cross itself (`_untwist`),
    the joint is built plainly: both quads end square on their own edges,
    overlapping on the inside, and a wedge from the joint turns the
    outside. Every piece is convex.
    """
    var path = List[Point](capacity=len(points))
    for p in points:
        if len(path) == 0 or path[len(path) - 1] != p:
            path.append(p)
    var out = StrokePieces()
    if len(path) == 0 or width <= 0.0:
        return out^
    var half = width / 2.0
    if len(path) == 1:
        _add_dot(out, path[0], half, cap, axis)
        return out^
    var closed = not open and len(path) >= 4 and path[0] == path[len(path) - 1]
    if closed:
        # The repeat of the first point; the ring wraps round to it instead.
        _ = path.pop()

    var n = len(path)
    var segments = n if closed else n - 1
    if not closed and cap == StrokeCap.SQUARE:
        if cap_start:
            path[0] = _pushed_out(path[0], path[1], half)
        if cap_end:
            path[n - 1] = _pushed_out(path[n - 1], path[n - 2], half)
    var directions = List[Vector](capacity=segments)
    var normals = List[Vector](capacity=segments)
    for i in range(segments):
        var d = path[(i + 1) % n] - path[i]
        d /= d.magnitude()
        directions.append(d)
        normals.append(Vector(-d.y, d.x))

    # Each vertex's corners on the band's left and right edges, as the
    # segment arriving there ends (`*_in`) and the one leaving starts
    # (`*_out`). They differ only on the outside of a turn with a join.
    var left_in = List[Point](capacity=n)
    var left_out = List[Point](capacity=n)
    var right_in = List[Point](capacity=n)
    var right_out = List[Point](capacity=n)
    # Which edge each vertex's turn has on its inside: 1.0 the left, -1.0
    # the right, 0.0 an open end. And the join piece at each vertex, if any.
    var inside = List[Float64](capacity=n)
    var join_piece = List[Int](length=n, fill=-1)
    var arc_segments = circle_segments(half)
    for j in range(n):
        var p = path[j]
        if not closed and (j == 0 or j == n - 1):
            var offset = normals[0 if j == 0 else segments - 1] * half
            left_in.append(p + offset)
            left_out.append(p + offset)
            right_in.append(p - offset)
            right_out.append(p - offset)
            inside.append(0.0)
            continue
        var before = normals[(j - 1 + n) % n]
        var after = normals[j]
        var incoming = directions[(j - 1 + n) % n]
        # The outside of the turn is on the left when the path turns right.
        var turn = incoming.x * directions[j].y - incoming.y * directions[j].x
        var side = 1.0 if turn < 0.0 else -1.0
        inside.append(-side)
        if _past_mitre_limit(before, after):
            # Too sharp for the inner corner to meet the edges' crossing
            # within the limit: the joint is built plainly instead.
            left_in.append(p)
            left_out.append(p)
            right_in.append(p)
            right_out.append(p)
            _plain_joint(
                j,
                left_in,
                left_out,
                right_in,
                right_out,
                path,
                directions,
                normals,
                join_piece,
                out.polygons,
                half,
                join,
                arc_segments,
            )
            continue
        var inner = p - _miter(before, after, half) * side
        var mitre = mitred_corner(
            p,
            before * side,
            after * side,
            half,
            join,
            FLATTEN_TOLERANCE_PX,
        )
        if mitre:
            var outer = mitre.value()
            var left = outer if side > 0.0 else inner
            var right = inner if side > 0.0 else outer
            left_in.append(left)
            left_out.append(left)
            right_in.append(right)
            right_out.append(right)
            continue
        var edge = join_corner(
            p,
            before * side,
            after * side,
            incoming,
            half,
            join,
            FLATTEN_TOLERANCE_PX,
            arc_segments,
        )
        var first = edge[0]
        var last = edge[len(edge) - 1]
        if len(edge) > 1:
            var piece = List[Point](capacity=len(edge) + 1)
            piece.append(inner)
            for q in edge:
                piece.append(q)
            join_piece[j] = len(out.polygons)
            out.polygons.append(piece^)
        if side > 0.0:
            left_in.append(first)
            left_out.append(last)
            right_in.append(inner)
            right_out.append(inner)
        else:
            left_in.append(inner)
            left_out.append(inner)
            right_in.append(first)
            right_out.append(last)

    _unfold(
        left_in,
        left_out,
        path,
        directions,
        normals,
        inside,
        join_piece,
        out.polygons,
        half,
        1.0,
        closed,
    )
    _unfold(
        right_in,
        right_out,
        path,
        directions,
        normals,
        inside,
        join_piece,
        out.polygons,
        half,
        -1.0,
        closed,
    )

    _untwist(
        left_in,
        left_out,
        right_in,
        right_out,
        path,
        directions,
        normals,
        join_piece,
        out.polygons,
        half,
        join,
        arc_segments,
        closed,
    )

    out.quads.reserve(4 * segments)
    for i in range(segments):
        var k = (i + 1) % n
        out.quads.append(left_out[i])
        out.quads.append(left_in[k])
        out.quads.append(right_in[k])
        out.quads.append(right_out[i])

    if not closed and cap == StrokeCap.ROUND:
        if cap_start:
            out.polygons.append(_half_disc(path[0], normals[0] * half, half))
        if cap_end:
            out.polygons.append(
                _half_disc(path[n - 1], -normals[segments - 1] * half, half)
            )
    return out^


def _untwist(
    mut left_in: List[Point],
    mut left_out: List[Point],
    mut right_in: List[Point],
    mut right_out: List[Point],
    path: List[Point],
    directions: List[Vector],
    normals: List[Vector],
    mut join_piece: List[Int],
    mut polygons: List[List[Point]],
    half: Float64,
    join: StrokeJoin,
    arc_segments: Int,
    closed: Bool,
):
    """Makes every quad of `stroke_pieces`'s band convex. Where a fold is
    left as `_unfold` leaves it, such as near an open end, a quad's inner
    edge runs backwards and the quad crosses itself, which no replay can
    fill. At each end of such a quad, the joint is rebuilt plainly: both
    quads end square on the segments' own edges, and a convex wedge from
    the joint, turned by `join`, closes the outside of the turn. The quads
    overlap on the inside of the turn there, as a fold's pieces do, for the
    replays to paint once (`strokes_over_itself`). Rebuilding a joint can
    leave its neighbour's quad crossed, so it goes on until none is; a
    band of only rebuilt joints is plain rectangles."""
    var n = len(path)
    var segments = len(directions)
    var plain = List[Bool](length=n, fill=False)
    var changed = True
    while changed:
        changed = False
        for i in range(segments):
            var k = (i + 1) % n
            if _is_convex_quad(
                left_out[i], left_in[k], right_in[k], right_out[i]
            ):
                continue
            for j in [i, k]:
                if plain[j] or (not closed and (j == 0 or j == n - 1)):
                    continue
                plain[j] = True
                changed = True
                _plain_joint(
                    j,
                    left_in,
                    left_out,
                    right_in,
                    right_out,
                    path,
                    directions,
                    normals,
                    join_piece,
                    polygons,
                    half,
                    join,
                    arc_segments,
                )


def _plain_joint(
    j: Int,
    mut left_in: List[Point],
    mut left_out: List[Point],
    mut right_in: List[Point],
    mut right_out: List[Point],
    path: List[Point],
    directions: List[Vector],
    normals: List[Vector],
    mut join_piece: List[Int],
    mut polygons: List[List[Point]],
    half: Float64,
    join: StrokeJoin,
    arc_segments: Int,
):
    """Rebuilds joint `j` of `stroke_pieces`'s band plainly, as `_untwist`
    describes: each quad's corners there on its own segment's edges, and
    the outside of the turn closed by a convex wedge from the joint."""
    var n = len(path)
    var p = path[j]
    var before = normals[(j - 1 + n) % n]
    var after = normals[j]
    var incoming = directions[(j - 1 + n) % n]
    left_in[j] = p + before * half
    right_in[j] = p - before * half
    left_out[j] = p + after * half
    right_out[j] = p - after * half
    var turn = incoming.x * directions[j].y - incoming.y * directions[j].x
    var side = 1.0 if turn < 0.0 else -1.0
    var start = p + before * (half * side)
    var end = p + after * (half * side)
    var wedge: List[Point] = [p, start]
    if turn != 0.0 or incoming.dot(directions[j]) < 0.0:
        var edge = join_corner(
            p,
            before * side,
            after * side,
            incoming,
            half,
            join,
            FLATTEN_TOLERANCE_PX,
            arc_segments,
        )
        for q in edge:
            if q != start and q != end:
                wedge.append(q)
    wedge.append(end)
    if join_piece[j] >= 0:
        polygons[join_piece[j]] = wedge^
    else:
        join_piece[j] = len(polygons)
        polygons.append(wedge^)


def _is_convex_quad(a: Point, b: Point, c: Point, d: Point) -> Bool:
    """Whether the quad through `a`, `b`, `c`, and `d`, in order, turns the
    same way at every corner, so it neither crosses itself nor dents in.
    A corner that doesn't turn, as where a quad is a triangle, counts
    either way."""
    var corners: List[Point] = [a, b, c, d]
    var sign = 0.0
    for i in range(4):
        var p = corners[i]
        var q = corners[(i + 1) % 4]
        var r = corners[(i + 2) % 4]
        var turn = (q - p).x * (r - q).y - (q - p).y * (r - q).x
        if turn == 0.0:
            continue
        if sign == 0.0:
            sign = turn
        elif turn * sign < 0.0:
            return False
    return True


comptime _MAX_UNFOLD_SEGMENTS = 64
"""How far `_unfold` looks either side of a fold, in segments, for where the
band's edge crosses itself."""


def _unfold(
    mut corners_in: List[Point],
    mut corners_out: List[Point],
    path: List[Point],
    directions: List[Vector],
    normals: List[Vector],
    inside: List[Float64],
    join_piece: List[Int],
    mut polygons: List[List[Point]],
    half: Float64,
    edge: Float64,
    closed: Bool,
):
    """Removes the folds from one edge of `stroke_pieces`'s band: the left
    when `edge` is 1.0, the right when it is -1.0.

    Segment `i`'s quad runs along that edge from `corners_out[i]` to
    `corners_in[i + 1]`. On the inside of a bend tighter than half the
    width, that edge points backwards, and the quad overlaps its
    neighbours: the band's edge there is a loop that crosses itself. For
    each run of such segments, this finds where the loop starts: walking
    along the edge towards the run, the first point where it meets the edge
    of a segment after the run. That is on the earliest segment, `first`,
    that meets one, `last`, nearest `first`'s start. The corners of every
    vertex between them move to that crossing, so the quads between become
    triangles fanned from it, and the join pieces on the other edge start
    from it. Then no two pieces overlap.

    A fold is left as it is where the only crossings are past an open end,
    would cover a join on this edge, or are reached by turning half a turn
    or more. Then the inside of the bend isn't a loop but two parts of the
    stroke overlapping, such as where a stroke is wider than its curve is
    tight or the path comes back on itself, and the pieces overlap there,
    for the replays to paint once (`strokes_over_itself`).
    """
    var n = len(path)
    var segments = len(directions)
    if segments < 3:
        return
    var offset = half * edge
    var reach = min(_MAX_UNFOLD_SEGMENTS, segments)

    for start in range(segments):
        if not _folded(corners_in, corners_out, directions, start):
            continue
        var stop = start
        while (
            stop + 1 - start < segments
            and (closed or stop + 1 < segments)
            and _folded(corners_in, corners_out, directions, stop + 1)
        ):
            stop += 1
        if not closed and stop + 1 >= segments:
            continue
        # How far the path turns, and whether a join on this edge would be
        # covered, from `first` through the run to `stop + 1`, and from
        # there on to `last`.
        var turned_run = 0.0
        var joined_run = False
        for k in range(start, stop + 2):
            turned_run += _turn(directions, k)
            joined_run = joined_run or _joined(inside, join_piece, edge, k)
        var found = False
        var best_first = 0
        var best_last = 0
        var best_along = 0.0
        var turned_before = 0.0
        var joined_before = False
        for back in range(reach):
            var first = start - 1 - back
            if not closed and first < 0:
                break
            if back > 0:
                turned_before += _turn(directions, first + 1)
                joined_before = joined_before or _joined(
                    inside, join_piece, edge, first + 1
                )
            if abs(turned_before + turned_run) >= PI:
                break
            var turned_after = 0.0
            var joined_after = False
            for ahead in range(reach - back):
                var last = stop + 1 + ahead
                if last - first >= segments:
                    break
                if not closed and last >= segments:
                    break
                if ahead > 0:
                    turned_after += _turn(directions, last)
                    joined_after = joined_after or _joined(
                        inside, join_piece, edge, last
                    )
                var turned = turned_before + turned_run + turned_after
                if abs(turned) >= PI:
                    break
                if joined_before or joined_run or joined_after:
                    continue
                var along = _offset_crossing(
                    path, directions, normals, offset, first, last
                )
                if not along:
                    continue
                if (
                    not found
                    or first < best_first
                    or (first == best_first and along.value() < best_along)
                ):
                    found = True
                    best_first = first
                    best_last = last
                    best_along = along.value()
        if not found:
            continue
        var a = _wrap(best_first, n)
        var x = path[a] + normals[a] * offset + directions[a] * best_along
        for k in range(best_first + 1, best_last + 1):
            var v = _wrap(k, n)
            corners_in[v] = x
            corners_out[v] = x
            # A join on the other edge starts from this one.
            if inside[v] == edge and join_piece[v] >= 0:
                polygons[join_piece[v]][0] = x


def _turn(directions: List[Vector], vertex: Int) -> Float64:
    """How far the path turns at `vertex`, counter-clockwise, in radians,
    from the segment arriving there to the one leaving. It wraps round a
    ring."""
    var n = len(directions)
    var before = directions[_wrap(vertex - 1, n)]
    var after = directions[_wrap(vertex, n)]
    return atan2(before.x * after.y - before.y * after.x, before.dot(after))


def _joined(
    inside: List[Float64], join_piece: List[Int], edge: Float64, vertex: Int
) -> Bool:
    """Whether `vertex` has a join piece on `edge`, the outside of its turn,
    which moving its corners would cover."""
    var v = _wrap(vertex, len(inside))
    return inside[v] != edge and join_piece[v] >= 0


def _offset_crossing(
    path: List[Point],
    directions: List[Vector],
    normals: List[Vector],
    offset: Float64,
    first: Int,
    last: Int,
) -> Optional[Float64]:
    """Where segments `first` and `last`, each moved `offset` along its
    left normal, cross, if they do, as segments rather than lines: how far
    along `first` it is. They wrap round a ring."""
    var n = len(path)
    var a = _wrap(first, n)
    var b = _wrap(last, n)
    var da = directions[a]
    var db = directions[b]
    var cross = da.x * db.y - da.y * db.x
    if abs(cross) <= 1e-12:
        return None
    var gap = (path[b] + normals[b] * offset) - (path[a] + normals[a] * offset)
    var along_a = (gap.x * db.y - gap.y * db.x) / cross
    var along_b = (gap.x * da.y - gap.y * da.x) / cross
    var length_a = (path[_wrap(a + 1, n)] - path[a]).magnitude()
    var length_b = (path[_wrap(b + 1, n)] - path[b]).magnitude()
    if along_a < 0.0 or along_a > length_a:
        return None
    if along_b < 0.0 or along_b > length_b:
        return None
    return along_a


def _wrap(i: Int, n: Int) -> Int:
    """`i` wrapped into `0..n`, from either side."""
    return ((i % n) + n) % n


def _folded(
    corners_in: List[Point],
    corners_out: List[Point],
    directions: List[Vector],
    segment: Int,
) -> Bool:
    """Whether `segment`'s quad, along one edge of the band, runs backwards
    there: the sign of a fold. `segment` wraps round a ring."""
    var n = len(corners_in)
    var k = _wrap(segment, n)
    var edge = corners_in[_wrap(k + 1, n)] - corners_out[k]
    return edge.dot(directions[k]) < 0.0


def _pushed_out(end: Point, inner: Point, half: Float64) -> Point:
    """`end` moved `half` further from `inner`, along the segment: a square
    cap's lengthening, shared so `stroke_segment` matches `stroke_pieces`."""
    var d = end - inner
    return end + d / d.magnitude() * half


def _half_disc(
    center: Point, from_offset: Vector, half: Float64
) -> List[Point]:
    """The half disc of radius `half` about `center`, from
    `center + from_offset` round to `center - from_offset`, bulging a
    quarter turn on from `from_offset` (counter-clockwise, x right and y
    up). Given the start's left offset or the end's right one, as
    `stroke_pieces` passes them, that is away from the band. The two ends
    are those exact values, so the base is the end quad's own edge."""
    var steps = max(circle_segments(half) // 2, 2)
    var across = Vector(-from_offset.y, from_offset.x)
    var corners = List[Point](capacity=steps + 1)
    corners.append(center + from_offset)
    for i in range(1, steps):
        var angle = PI * Float64(i) / Float64(steps)
        corners.append(center + from_offset * cos(angle) + across * sin(angle))
    corners.append(center - from_offset)
    return corners^


def _add_dot(
    mut out: StrokePieces,
    center: Point,
    half: Float64,
    cap: StrokeCap,
    axis: Vector,
):
    """A stroke of no length: a disc under `ROUND`, a square of side
    `2 * half` along `axis` under `SQUARE`, nothing under `FLAT`."""
    if cap == StrokeCap.ROUND:
        var steps = circle_segments(half)
        var disc = List[Point](capacity=steps)
        for i in range(steps):
            var angle = 2.0 * PI * Float64(i) / Float64(steps)
            disc.append(center + Vector.from_angle(angle, half))
        out.polygons.append(disc^)
    elif cap == StrokeCap.SQUARE:
        var length = axis.magnitude()
        var along = Vector(1.0, 0.0) if length == 0.0 else axis / length
        along = along * half
        var across = Vector(-along.y, along.x)
        out.quads.append(center - along - across)
        out.quads.append(center + along - across)
        out.quads.append(center + along + across)
        out.quads.append(center - along + across)


def _miter(before: Vector, after: Vector, half: Float64) -> Vector:
    """The offset to the left edge at a joint between segments with unit
    normals `before` and `after`: where the two segments' left edges cross,
    and minus it where their right edges do. The turn is no sharper than
    `_past_mitre_limit` allows."""
    var bisector = before + after
    bisector /= bisector.magnitude()
    return bisector * (half / bisector.dot(after))


def _past_mitre_limit(before: Vector, after: Vector) -> Bool:
    """Whether a joint between segments with unit normals `before` and
    `after` turns so sharply that their edges cross further than
    `_MITER_LIMIT` half-widths from it, or never, where the path doubles
    straight back."""
    var bisector = before + after
    var length = bisector.magnitude()
    return length == 0.0 or bisector.dot(after) / length * _MITER_LIMIT < 1.0
