"""Stroke joins, shared by every stroker and both replays.

A join is how an edge offset from a path goes round the outside of a turn,
where the offsets of the two segments either side leave a gap: a mitre
carries both on to meet in a point, a bevel cuts straight across, and a
round join is an arc about the turn's own point. `join_corner` gives that
stretch of edge as points, so the curve strip (`stroke_pieces`), the
polygon tiler's bands (`_add_rim_band`) and a dash's middle line (`_inset`)
all turn their corners the same way. The inside of a turn needs no join: the
two offsets cross there, and every stroker meets them in that one point.

A turn so slight that a round or bevelled join would lie within `tolerance`
of the mitre's point is mitred: it looks the same, and a flattened curve,
which turns a little at every one of its many points, then gains no pieces.
"""

from std.math import acos, ceil, cos, sin

from create.math import TAU
from create.math.point import Point
from create.math.vector import Vector

from .stroke_join import StrokeJoin, _MITER_LIMIT


def mitred_corner(
    corner: Point,
    before: Vector,
    after: Vector,
    d: Float64,
    join: StrokeJoin,
    tolerance: Float64,
) -> Optional[Point]:
    """The mitre's point, where the edges `d` out from `corner` meet,
    if the turn's join is drawn as one: under `MITER` within the
    limit, or under another join that would lie within `tolerance` of it.
    None where the join needs points of its own (`join_corner`).

    Strokers ask this first at every joint, since a flattened curve has
    many and nearly all are mitred: it allocates nothing.
    """
    var bisector = before + after
    var length = bisector.magnitude()
    # `length` is twice the cosine of half the turn: how far short of
    # reaching out the mitre falls.
    var cosine = length / 2.0
    if cosine <= 0.0 or 1.0 / cosine > _MITER_LIMIT:
        return None
    var reach = d / cosine
    if join != StrokeJoin.MITER:
        # How far the mitre reaches past the join that replaces it.
        var short = d if join == StrokeJoin.ROUND else d * cosine
        if reach - short > tolerance:
            return None
    return corner + bisector / length * reach


def join_corner(
    corner: Point,
    before: Vector,
    after: Vector,
    along: Vector,
    d: Float64,
    join: StrokeJoin,
    tolerance: Float64,
    segments: Int,
) -> List[Point]:
    """The edge `d` out from `corner` on the outside of a turn, as points
    in order round it: one point, the mitre, where the edges meet;
    otherwise from `corner + before * d` round to `corner + after * d`.

    `before` and `after` are the unit normals of the segments either side,
    both pointing to the outside of the turn, and `along` the incoming
    segment's direction, which says which way a round join turns when the
    path doubles straight back. A mitre longer than `_MITER_LIMIT` times
    `d` is bevelled, as a `BEVEL` join is. `segments` is how many pieces a
    whole circle of radius `d` is cut into, which sets how finely a round
    join is drawn.
    """
    var mitre = mitred_corner(corner, before, after, d, join, tolerance)
    if mitre:
        return [mitre.value()]
    var start = corner + before * d
    var end = corner + after * d
    if join != StrokeJoin.ROUND:
        return [start, end]
    # The short way round, from `before` to `after`; straight back, the way
    # the path was heading.
    var turn = acos(max(min(before.dot(after), 1.0), -1.0))
    var cross = before.x * along.y - before.y * along.x
    if cross < 0.0:
        turn = -turn
    # A turn of a whole number of a circle's segments, such as a regular
    # polygon's, is that many steps: rounding error either way must not
    # make one more, or two strokers working the same corner apart would
    # turn it differently.
    var steps = max(Int(ceil(Float64(segments) * abs(turn) / TAU - 1e-9)), 1)
    var across = Vector(-before.y, before.x)
    var points = List[Point](capacity=steps + 1)
    points.append(start)
    for i in range(1, steps):
        var angle = turn * Float64(i) / Float64(steps)
        points.append(corner + (before * cos(angle) + across * sin(angle)) * d)
    points.append(end)
    return points^
