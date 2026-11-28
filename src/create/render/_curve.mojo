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

The strip, caps and joins reach the replays as `Pieces` (`_pieces.mojo`),
through `shape_pieces`, so a curve is drawn and casts a blurred shadow as
every other lowered shape does.
"""

from std.math import ceil, cos, sin, sqrt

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
        ).flatten(FLATTEN_TOLERANCE_PX)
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
    a: Point, b: Point, width: Float64, cap: StrokeCap = StrokeCap.BUTT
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
    corners. No two pieces overlap, so a translucent stroke composites
    once."""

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
    """The quads of `stroke_pieces` with butt ends and mitred corners,
    without the bevels on corners past the mitre limit."""
    return stroke_pieces(
        points, width, StrokeCap.BUTT, StrokeJoin.MITER
    ).take_quads()


def stroke_pieces(
    points: List[Point],
    width: Float64,
    cap: StrokeCap,
    join: StrokeJoin,
    axis: Vector = Vector(1.0, 0.0),
) -> StrokePieces:
    """The `width`-thick band along the polyline `points`, as quads (four
    corners each, in order around the quad's edge, quad after quad), the
    caps on its ends and the joins at its corners.

    At each joint the two neighbouring quads meet on the inside of the turn
    in one point, where their edges cross, and on the outside the gap
    between them is closed by `join` (`join_corner`): a mitre is a point
    both quads share, and a round or bevelled join a convex piece of its
    own, which starts and ends on exactly the quads' corners. So the band
    has no gap at a joint and no overlap either, and a translucent stroke
    composites once everywhere. A flattened curve's slight turns are
    mitred whatever the join, since the join wouldn't show there.

    The two open ends are finished by `cap`: `BUTT` flush, `SQUARE` with
    the end quads pushed out by half the width, `ROUND` with a half disc
    each, which starts and ends on exactly the end quad's two corners so
    the two share that edge. A polyline that ends where it starts, around
    at least three distinct points, is a ring instead: it has no ends, and
    its last quad meets its first at a joint like any other. Repeated
    points are skipped. A polyline of no length is a dot under `ROUND` (one
    disc), a square turned to `axis` (the local x axis in device space)
    under `SQUARE`, and nothing under `BUTT`.

    At a cusp the inside of the turn is clamped to `_MITER_LIMIT`, which
    lets the two quads either side overlap slightly there.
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
    var closed = len(path) >= 4 and path[0] == path[len(path) - 1]
    if closed:
        # The repeat of the first point; the ring wraps round to it instead.
        _ = path.pop()

    var n = len(path)
    var segments = n if closed else n - 1
    if not closed and cap == StrokeCap.SQUARE:
        path[0] = _pushed_out(path[0], path[1], half)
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
    var arc_segments = circle_segments(half)
    for j in range(n):
        var p = path[j]
        if not closed and (j == 0 or j == n - 1):
            var offset = normals[0 if j == 0 else segments - 1] * half
            left_in.append(p + offset)
            left_out.append(p + offset)
            right_in.append(p - offset)
            right_out.append(p - offset)
            continue
        var before = normals[(j - 1 + n) % n]
        var after = normals[j]
        var incoming = directions[(j - 1 + n) % n]
        # The outside of the turn is on the left when the path turns right.
        var turn = incoming.x * directions[j].y - incoming.y * directions[j].x
        var side = 1.0 if turn < 0.0 else -1.0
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

    out.quads.reserve(4 * segments)
    for i in range(segments):
        var k = (i + 1) % n
        out.quads.append(left_out[i])
        out.quads.append(left_in[k])
        out.quads.append(right_in[k])
        out.quads.append(right_out[i])

    if not closed and cap == StrokeCap.ROUND:
        out.polygons.append(_half_disc(path[0], normals[0] * half, half))
        out.polygons.append(
            _half_disc(path[n - 1], -normals[segments - 1] * half, half)
        )
    return out^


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
    `2 * half` along `axis` under `SQUARE`, nothing under `BUTT`."""
    if cap == StrokeCap.ROUND:
        var steps = circle_segments(half)
        var disc = List[Point](capacity=steps)
        for i in range(steps):
            var angle = 2.0 * PI * Float64(i) / Float64(steps)
            disc.append(center + Vector(cos(angle), sin(angle)) * half)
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
    normals `before` and `after`, clamped to `_MITER_LIMIT` half-widths:
    where the two segments' left edges cross, and minus it where their
    right edges do."""
    var bisector = before + after
    var length = bisector.magnitude()
    if length == 0.0:
        # The path doubles straight back: no bisector exists.
        return after * half
    bisector /= length
    var reach = half / bisector.dot(after)
    return bisector * min(reach, _MITER_LIMIT * half)
