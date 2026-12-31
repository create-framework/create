from std.math import (
    atan2,
    ceil,
    cos,
    max,
    min,
    sin,
    sqrt,
    tan,
)
from create.math import PI, TAU

from create.math import Point


comptime _MIN_CORNER_ANGLE = 1e-6
"""The narrowest corner, in radians, that rounds: one narrower is an edge
doubled back on itself, with no room inside it for a fillet."""


def rect_corner_radius(radius: Float64, w: Float64, h: Float64) -> Float64:
    """Clamp a requested corner radius so a rectangle's four corners never
    overrun its own width or height."""
    return max(min(radius, min(w / 2.0, h / 2.0)), 0.0)


def _dist(x1: Float64, y1: Float64, x2: Float64, y2: Float64) -> Float64:
    var dx = x2 - x1
    var dy = y2 - y1
    return sqrt(dx * dx + dy * dy)


def _vertex_max_radius(
    vx: Float64,
    vy: Float64,
    prev_x: Float64,
    prev_y: Float64,
    next_x: Float64,
    next_y: Float64,
) -> Float64:
    """The largest fillet radius one vertex can claim without overrunning
    more than half of either adjacent edge.

    This is the conservative bound, not CSS's tighter iterative one: two
    vertices sharing an edge can never together overrun it, so no coupling
    between vertices is needed. It collapses to exactly `min(L1, L2) / 2` at
    a right angle, matching `rect_corner_radius` at 90 degrees. A corner
    narrower than `_MIN_CORNER_ANGLE` claims none.
    """
    var l1 = _dist(vx, vy, prev_x, prev_y)
    var l2 = _dist(vx, vy, next_x, next_y)
    if l1 <= 0.0 or l2 <= 0.0:
        return 0.0
    var ux = (prev_x - vx) / l1
    var uy = (prev_y - vy) / l1
    var wx = (next_x - vx) / l2
    var wy = (next_y - vy) / l2
    var theta = atan2(abs(ux * wy - uy * wx), ux * wx + uy * wy)
    if theta < _MIN_CORNER_ANGLE:
        return 0.0
    return tan(theta / 2.0) * min(l1, l2) / 2.0


def triangle_corner_radius(
    radius: Float64,
    x1: Float64,
    y1: Float64,
    x2: Float64,
    y2: Float64,
    x3: Float64,
    y3: Float64,
) -> Float64:
    """Clamp a requested corner radius so all three of a triangle's corners
    can round without self-intersecting.

    One radius for the whole triangle, not one per corner: the requested
    radius is a single value, and a uniform fillet is what that reads as.
    The cost is that one thin vertex suppresses rounding on the whole
    triangle: the right failure direction, since no rounding is safer than
    a self-intersecting one. A degenerate (collinear) triangle has two
    corners with no angle, so it gets 0 and stays the segment it is.
    """
    # Every triangle recorded comes through here, and most are sharp: skip
    # the trigonometry for them.
    if radius <= 0.0:
        return 0.0
    var r1 = min(radius, _vertex_max_radius(x1, y1, x2, y2, x3, y3))
    var r2 = min(radius, _vertex_max_radius(x2, y2, x3, y3, x1, y1))
    var r3 = min(radius, _vertex_max_radius(x3, y3, x1, y1, x2, y2))
    return max(min(min(r1, r2), r3), 0.0)


def corner_fillet(
    vx: Float64,
    vy: Float64,
    prev_x: Float64,
    prev_y: Float64,
    next_x: Float64,
    next_y: Float64,
    r: Float64,
) -> Tuple[
    Float64, Float64, Float64, Float64, Float64, Float64, Float64, Float64
]:
    """The fillet circle tangent to both edges at one vertex.

    Returns `(center_x, center_y, tangent_in_x, tangent_in_y, tangent_out_x,
    tangent_out_y, angle_in, angle_out)`: the tangent points sit `r /
    tan(theta/2)` back from the vertex along each edge, the centre sits `r`
    from the first of them, square to its edge on the side the other edge
    leaves towards, and the two angles are `atan2` about that centre for
    whatever arc-rendering code sweeps between them. Edges running straight
    on have a centre too, on one side of them, and equal angles. Used
    unconditionally by both rect corners (theta fixed at PI/2) and triangle
    corners (theta from real geometry): no shape-specific special-casing.
    """
    var l1 = _dist(vx, vy, prev_x, prev_y)
    var l2 = _dist(vx, vy, next_x, next_y)
    var ux = (prev_x - vx) / l1
    var uy = (prev_y - vy) / l1
    var wx = (next_x - vx) / l2
    var wy = (next_y - vy) / l2
    var cross = ux * wy - uy * wx
    var theta = max(atan2(abs(cross), ux * wx + uy * wy), _MIN_CORNER_ANGLE)
    var half = theta / 2.0
    var tin_x = vx + ux * (r / tan(half))
    var tin_y = vy + uy * (r / tan(half))
    var tout_x = vx + wx * (r / tan(half))
    var tout_y = vy + wy * (r / tan(half))
    var side = r if cross >= 0.0 else -r
    var cx = tin_x - uy * side
    var cy = tin_y + ux * side
    var angle_in = atan2(tin_y - cy, tin_x - cx)
    var angle_out = atan2(tout_y - cy, tout_x - cx)
    return (cx, cy, tin_x, tin_y, tout_x, tout_y, angle_in, angle_out)


comptime _SHARP = 0
comptime _FILLET = 1
comptime _ARC = 2


struct _Turn(Copyable, ImplicitlyCopyable, Movable):
    """One corner of a rounded outline: an arc about `center` of `radius`,
    from the angle `start` round by `sweep` radians, or a sharp corner at
    `center`. An outline is a list of turns, each joined to the next by a
    straight edge, the last back to the first, so a rounded shape's corners
    are worked out once and then either flattened (`flattened`) or followed
    exactly (`Shape`).

    `kind` is `_SHARP`, `_FILLET` (a corner's rounding) or `_ARC` (a
    sector's own arc), since the two arcs are flattened at their own steps.
    """

    var center: Point
    var radius: Float64
    var start: Float64
    var sweep: Float64
    var kind: Int

    def __init__(
        out self,
        center: Point,
        radius: Float64,
        start: Float64,
        sweep: Float64,
        kind: Int,
    ):
        self.center = center
        self.radius = radius
        self.start = start
        self.sweep = sweep
        self.kind = kind

    @staticmethod
    def sharp(corner: Point) -> _Turn:
        return _Turn(corner, 0.0, 0.0, 0.0, _SHARP)

    def first(self) -> Point:
        """Where the turn begins: the corner itself if sharp."""
        if self.kind == _SHARP:
            return self.center
        return _on_circle(self.center, self.radius, self.start)

    def last(self) -> Point:
        """Where the turn ends: the corner itself if sharp."""
        if self.kind == _SHARP:
            return self.center
        return _on_circle(self.center, self.radius, self.start + self.sweep)


def _on_circle(center: Point, r: Float64, angle: Float64) -> Point:
    return Point(center.x + r * cos(angle), center.y + r * sin(angle))


def flattened(
    turns: List[_Turn], fillet_step: Float64, arc_step: Float64
) -> List[Point]:
    """The outline through `turns` as points: each sharp corner one point,
    each arc points at most `fillet_step` radians apart for a fillet and
    `arc_step` for a sector's arc, both ends included."""
    var out = List[Point]()
    for t in turns:
        if t.kind == _SHARP:
            out.append(t.center)
        else:
            _append_arc(
                out,
                t.center,
                t.radius,
                t.start,
                t.sweep,
                fillet_step if t.kind == _FILLET else arc_step,
            )
    return out^


def rounded_corners(vertices: List[Point], radius: Float64) -> List[_Turn]:
    """The closed outline through `vertices` with every corner rounded by
    `radius`, as turns.

    Each corner is clamped on its own (`_vertex_max_radius`), so a sharp
    tip rounds less without holding back the rest. A concave corner rounds
    too: its fillet sits in the notch and fills it, since the circle tangent
    to both edges lies on the side the edges open towards either way. A
    corner with no room to round, a zero-length edge beside it or none at
    all, stays the vertex it was.
    """
    var n = len(vertices)
    var turns = List[_Turn](capacity=n)
    if radius <= 0.0 or n < 3:
        for v in vertices:
            turns.append(_Turn.sharp(v))
        return turns^
    for i in range(n):
        var v = vertices[i]
        var before = vertices[(i + n - 1) % n]
        var after = vertices[(i + 1) % n]
        var r = min(
            radius,
            _vertex_max_radius(v.x, v.y, before.x, before.y, after.x, after.y),
        )
        if r <= 0.0:
            turns.append(_Turn.sharp(v))
            continue
        turns.append(_corner_turn(v, before, after, r))
    return turns^


def rounded_vertices(
    vertices: List[Point], radius: Float64, max_step: Float64
) -> List[Point]:
    """The closed outline through `vertices` with every corner rounded by
    `radius` (`rounded_corners`), its fillets flattened into points at most
    `max_step` radians apart."""
    if radius <= 0.0 or len(vertices) < 3:
        return vertices.copy()
    return flattened(rounded_corners(vertices, radius), max_step, max_step)


def _corner_turn(v: Point, before: Point, after: Point, r: Float64) -> _Turn:
    """The fillet of radius `r` at the corner `v` between the lines to
    `before` and `after`, from the first's side to the second's; the sharp
    corner `v` where the lines run straight on."""
    var f = corner_fillet(v.x, v.y, before.x, before.y, after.x, after.y, r)
    # The arc facing the vertex, the shorter way round.
    var sweep = _shorter(f[7] - f[6])
    if abs(sweep) < 1e-9:
        return _Turn.sharp(v)
    return _Turn(Point(f[0], f[1]), r, f[6], sweep, _FILLET)


def _shorter(sweep: Float64) -> Float64:
    """`sweep` the shorter way round, in `[-PI, PI]`."""
    if sweep > PI:
        return sweep - TAU
    if sweep < -PI:
        return sweep + TAU
    return sweep


def _append_arc(
    mut out: List[Point],
    center: Point,
    r: Float64,
    start: Float64,
    sweep: Float64,
    max_step: Float64,
):
    """Points along the arc about `center`, both ends included, at most
    `max_step` radians apart."""
    var steps = max(Int(ceil(abs(sweep) / max_step)), 1)
    for k in range(steps + 1):
        var a = start + sweep * Float64(k) / Float64(steps)
        out.append(_on_circle(center, r, a))


def convex_rounded_corners[
    N: Int
](inner: Array[Point, N], corners: Array[Point, N], r: Float64) -> List[_Turn]:
    """The convex shape with `corners`, each rounded by `r`, as turns
    counter-clockwise.

    `inner` is the shape with every edge moved in by `r`: its corners are
    the centres of the fillets. Each fillet turns from one edge's outward
    normal to the next's, taken from `corners` so they stay defined when
    `inner` collapses to a segment or a point.
    """
    var area2 = 0.0
    for i in range(N):
        var a = corners[i]
        var b = corners[(i + 1) % N]
        area2 += a.x * b.y - b.x * a.y
    var turns = List[_Turn](capacity=N)
    for k in range(N):
        # Counter-clockwise, so the outward normal is the edge turned right.
        var i = k if area2 > 0.0 else N - 1 - k
        var before = (i + N - 1) % N if area2 > 0.0 else (i + 1) % N
        var after = (i + 1) % N if area2 > 0.0 else (i + N - 1) % N
        var e0 = corners[i] - corners[before]
        var e1 = corners[after] - corners[i]
        var a0 = atan2(-e0.x, e0.y)
        var sweep = atan2(-e1.x, e1.y) - a0
        while sweep < 0.0:
            sweep += TAU
        turns.append(_Turn(inner[i], r, a0, sweep, _FILLET))
    return turns^


def sector_corner_radii(
    r: Float64, sweep: Float64, radius: Float64
) -> Tuple[Float64, Float64]:
    """How far a sector of radius `r` and signed `sweep` can round its tip
    and each end of its arc for a requested `radius`, as `(tip, ends)`.

    Each corner claims at most half of what lies beside it, as a polygon's
    does: the tip half of each radius, an end the other half and half the
    arc. A tip running straight on (a half turn) or a whole disc has no
    corner to round.
    """
    var turn = abs(sweep)
    if radius <= 0.0 or r <= 0.0 or turn >= TAU or turn == 0.0:
        return (0.0, 0.0)
    # The narrower wedge between the two radii.
    var wedge = min(turn, TAU - turn)
    var tip = 0.0
    if abs(wedge - PI) > 1e-9:
        tip = min(radius, tan(wedge / 2.0) * r / 2.0)
    # An end's fillet touches its radius sqrt(r^2 - 2 r f) out from the tip,
    # at least halfway for f <= 3r/8, and the arc atan(f / that) round from
    # the end, at most half the sweep.
    var ends = min(radius, 3.0 * r / 8.0)
    var half = turn / 2.0
    if half < PI / 2.0:
        var t2 = tan(half) * tan(half)
        ends = min(ends, r * (sqrt(t2 * t2 + t2) - t2))
    return (max(tip, 0.0), max(ends, 0.0))


def rounded_sector_corners(
    position: Point,
    r: Float64,
    start: Float64,
    sweep: Float64,
    radius: Float64,
) -> List[_Turn]:
    """The outline of the sector at `position` with radius `r`, from
    `start` round by `sweep`, its tip and both ends of its arc rounded by
    `radius` (clamped by `sector_corner_radii`), as turns: the tip, the
    start's fillet, the arc, the end's fillet.

    The ends' fillets are tangent to their radius and, from inside, to the
    sector's circle. The tip's is a polygon corner's, so past a half turn,
    where the tip is concave, it fills the notch.
    """
    var radii = sector_corner_radii(r, sweep, radius)
    var tip_r = radii[0]
    var end_r = radii[1]
    var side = 1.0 if sweep > 0.0 else -1.0
    var u0 = (cos(start), sin(start))
    var end_angle = start + sweep
    var u1 = (cos(end_angle), sin(end_angle))
    var turns = List[_Turn]()
    # The tip, from the end radius round to the start one.
    var on_end = Point(position.x + r * u1[0], position.y + r * u1[1])
    var on_start = Point(position.x + r * u0[0], position.y + r * u0[1])
    if tip_r > 0.0:
        turns.append(_corner_turn(position, on_end, on_start, tip_r))
    else:
        turns.append(_Turn.sharp(position))
    # Out along the start radius, round the arc, back down the end radius.
    var along = sqrt(max(r * r - 2.0 * r * end_r, 0.0))
    var offset = atan2(end_r, along) if end_r > 0.0 else 0.0
    if end_r > 0.0:
        # Into the sector: the start radius turned towards the sweep.
        var c = Point(
            position.x + along * u0[0] - side * end_r * u0[1],
            position.y + along * u0[1] + side * end_r * u0[0],
        )
        var on_line = atan2(
            position.y + along * u0[1] - c.y, position.x + along * u0[0] - c.x
        )
        var on_arc = start + side * offset
        turns.append(
            _Turn(c, end_r, on_line, _shorter(on_arc - on_line), _FILLET)
        )
    turns.append(
        _Turn(
            position,
            r,
            start + side * offset,
            sweep - 2.0 * side * offset,
            _ARC,
        )
    )
    if end_r > 0.0:
        var c = Point(
            position.x + along * u1[0] + side * end_r * u1[1],
            position.y + along * u1[1] - side * end_r * u1[0],
        )
        var on_arc = end_angle - side * offset
        var on_line = atan2(
            position.y + along * u1[1] - c.y, position.x + along * u1[0] - c.x
        )
        turns.append(
            _Turn(c, end_r, on_arc, _shorter(on_line - on_arc), _FILLET)
        )
    return turns^


def sector_vertices(
    position: Point,
    r: Float64,
    start: Float64,
    sweep: Float64,
    max_step: Float64,
) -> List[Point]:
    """The outline of the sharp sector at `position` with radius `r`, from
    `start` round by `sweep`: its tip, then its arc in points at most
    `max_step` radians apart.

    Not `rounded_sector_vertices` with no radius: when the compiled library
    called that with a constant 0.0 as well as a real radius, Mojo 1.2
    compiled it as if the radius were always 0.0. Whether Mojo 1.3 still does
    is unknown: the tests pass without this function on both, so passing
    tests don't show that it can go."""
    return flattened(
        [_Turn.sharp(position), _Turn(position, r, start, sweep, _ARC)],
        max_step,
        max_step,
    )


def rounded_sector_vertices(
    position: Point,
    r: Float64,
    start: Float64,
    sweep: Float64,
    radius: Float64,
    fillet_step: Float64,
    arc_step: Float64,
) -> List[Point]:
    """The outline of the sector `rounded_sector_corners` describes,
    flattened: the fillets at most `fillet_step` radians between points,
    the arc at most `arc_step`."""
    return flattened(
        rounded_sector_corners(position, r, start, sweep, radius),
        fillet_step,
        arc_step,
    )
