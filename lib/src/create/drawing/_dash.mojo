"""Dashed strokes, shared by both replays.

A dashed stroke is drawn along its middle: `dashed_stroke` finds the line the
solid stroke would be centred on, in device space, walks the pattern along
it, and strokes each dash with `stroke_pieces`, its ends finished by the
cap and its corners turned by the join. So a dash is a stroke of its own,
turning a corner as the solid stroke would, and both backends draw the same
pieces.

The middle of a line or a curve is the path itself. A region's stroke is an
inset band of the (aligned) shape, so its middle is the outline moved in by
half the thickness: worked out from the shape's own numbers for a
rectangle, a circle, and a triangle, whose rounding stays exact, and by
moving every edge in for a sector or a polygon (`_inset`), turning each
corner where the edges part by the join, less their `grow` (a shadow's
spread, an alignment), which moves it back out. The outline is built in local units
and mapped, so it lands where the solid band would.

A polygon of several loops, or one whose loops cross, has its inside on
one side of a loop in places and on the other elsewhere. Where no edge
crosses another, each loop keeps its inside on one side, and is moved that
way whole. Otherwise the middle follows the solid band piece by piece, as
`_polygon.mojo` cuts it: the rim, the pieces with the outside along one
side, joined into loops with the inside on their left and moved that way,
and the seams, running through the inside, dashed where they lie.

Each dash is then cut to the band the solid stroke covers
(`dashes_within`), so a dashed stroke is the solid one with gaps: a dash
as wide as the stroke would otherwise reach past a shape thinner than the
stroke, past the end of a flat one, or past a corner where the middle is
bevelled or rounded. A rectangle's or a circle's are cut only where the
shape is thinner than the stroke, so a square cap can reach a little past
a circle's rim, and a dash under an uneven scale past a squashed side.

The pattern's lengths are world units, scaled to device pixels as the
thickness is (`pixel_scale`); `StrokeDash._resolved` has already turned a
preset into lengths when the command was recorded.
"""

from std.math import atan2, floor, max, min, sqrt

from create.geometry._fillet import (
    _Turn,
    _corner_turn,
    flattened,
    rect_corner_radius,
    rounded_vertices,
    sector_vertices,
)
from create.geometry import Line
from create.geometry._rings import (
    _contains_point,
    _inside,
    _Pieces,
    _pieces,
    _Rings,
    _TOUCHING,
    _winding,
)
from create.math import TAU
from create.math.transform import Transform
from create.math.point import Point
from create.math.vector import Vector

from ._command import (
    CirclePayload,
    CurvesPayload,
    LinePayload,
    PolygonPayload,
    RectPayload,
    RenderCommand,
    SectorPayload,
    TrianglePayload,
    _grow_triangle,
)
from ._curve import (
    FLATTEN_TOLERANCE_PX,
    StrokePieces,
    bezier_device_points,
    circle_segments,
    device_x_axis,
    stroke_pieces,
)
from ._transform import pixel_scale, stroke_thickness_px
from ._join import join_corner
from ._pixel_box import PixelBox
from ._polygon import _signed_area2
from .stroke_cap import StrokeCap
from .stroke_join import StrokeJoin, _MITER_LIMIT

comptime _MIN_PERIOD_PX = 1.0
"""A pattern repeating in less than this many device pixels can't be told
from a solid stroke, and would cut it into needlessly many pieces: it is
drawn solid."""

comptime _SNAP_PX = 1e-6
"""Points closer than this many device pixels are one point."""

comptime _MAX_DASHES = 100_000
"""The most dashes one stroke is cut into; more is drawn solid. A long path
at a short period (a huge circle, a far zoom) would otherwise cost one
piece per pixel or less."""


def dashed_stroke(
    c: RenderCommand,
    m: Transform,
    scale: Float64,
    *,
    within: Optional[PixelBox] = None,
) -> StrokePieces:
    """The dashes of `c`'s stroke (`c.paint._stroke_dashed()`) mapped by the
    device matrix `m`, as convex device pieces: every one that can reach a
    pixel of `within`, or all of them without it."""
    var tangled = False
    var parted = List[_Corner]()
    return dashed_stroke(c, m, scale, tangled, parted, within=within)


def dashed_stroke(
    c: RenderCommand,
    m: Transform,
    scale: Float64,
    mut tangled: Bool,
    mut parted: List[_Corner],
    *,
    within: Optional[PixelBox] = None,
) -> StrokePieces:
    """The dashes of `c`'s stroke, as the other overload gives them, with
    `tangled` set to whether a region's middle line folds back on itself
    or crosses itself, and `parted` to the device corners a dash may reach
    past: where its join turns it with points of its own, for a dash along
    the join stroked as any other, not as the band's wedge, or a cap
    beside it; and, with caps, where the join meets the edges at a mitre.
    Only there can a dash leave the band between its corners (see
    `dashes_within`)."""
    tangled = False
    parted.clear()
    var width = Float64(stroke_thickness_px(c.paint, m, scale))
    var sf = pixel_scale(m, scale)
    # The first `closed` paths are closed, the rest open. `open` keeps an
    # open `Path` whose end meets its start from being stroked as a ring.
    var closed = 0
    var open = False
    var paths = List[List[Point]]()
    var pivots = List[List[Int]]()
    if c.payload.isa[LinePayload]():
        ref line = c.payload[LinePayload]
        paths.append([_mapped(m, line.start), _mapped(m, line.end)])
    elif c.payload.isa[CurvesPayload]():
        paths.append(bezier_device_points(c, m))
        open = c.payload[CurvesPayload].open
    else:
        # A region of several loops dashes each, the pattern starting
        # afresh on each one.
        var middles = _region_middles(c, width / sf, sf, c.paint.stroke_join)
        for local in middles.closed:
            paths.append(_mapped_all(m, local))
        closed = len(paths)
        for local in middles.open:
            paths.append(_mapped_all(m, local))
        tangled = middles.folded or _crosses_itself(paths, closed)
        for corner in middles.parted:
            parted.append(corner.mapped(m))
        pivots = middles.pivots.copy()
        if c.paint.stroke_cap != StrokeCap.FLAT:
            # A dash's sides turn at a mitre as the band's edges do, but a
            # cap beside one reaches past it.
            for corner in middles.mitred:
                parted.append(corner.mapped(m))
    var centres = List[Point](capacity=len(parted))
    for corner in parted:
        centres.append(corner.point)
    # Whether a dash may reach past each corner: so for every corner until
    # a loop's pivots show its dashes are wedges there, and again where one
    # isn't. A cap reaches past a corner from a dash ending beside it.
    var loose = List[Bool](length=len(parted), fill=True)
    if c.paint.stroke_cap == StrokeCap.FLAT:
        for turns in pivots:
            for k in turns:
                if k >= 0:
                    loose[k] = False
    ref dash = c.paint.stroke_dash
    var pattern = List[Float64](capacity=dash._len())
    for i in range(dash._len()):
        pattern.append(dash._length(i) * sf)
    var out = StrokePieces()
    while len(pivots) < len(paths):
        pivots.append(List[Int]())
    for k in range(len(paths)):
        var pieces = _dash_path(
            paths[k],
            k < closed,
            pattern,
            dash.offset() * sf,
            width,
            c.paint.stroke_cap,
            c.paint.stroke_join,
            device_x_axis(m),
            dash._fit,
            open,
            pivots[k],
            centres,
            loose,
            within,
        )
        _add_pieces(out, pieces)
    var corners = parted^
    parted = List[_Corner]()
    for k in range(len(corners)):
        if loose[k]:
            parted.append(corners[k])
    return out^


def dash_path(
    points: List[Point],
    closed: Bool,
    pattern: List[Float64],
    offset: Float64,
    width: Float64,
    cap: StrokeCap,
    join: StrokeJoin,
    axis: Vector,
    *,
    fit: Bool = False,
    open: Bool = False,
) -> StrokePieces:
    """The polyline `points` (round to its start again if `closed`) cut by
    `pattern` (on, off, on, off, ... lengths, in the points' units) starting
    `offset` into it, each dash stroked `width` wide with `cap` on both ends
    and its corners turned by `join`.

    With `fit`, an on/off `pattern`'s gap stretches or shrinks so the dashes
    fit the path evenly (`_fitted`): a whole number of them round a
    `closed` path, one centred on its start, or a dash at each end of an
    open one. A dash running on past the end of a `closed` path joins the
    one it started in, so the seam doesn't show.

    A dash of no length is a dot, turned along the path under `SQUARE`. A
    pattern too fine to see (`_MIN_PERIOD_PX`) or to cut into pieces
    (`_MAX_DASHES`) strokes the whole path solid, a `closed` one as a ring;
    `axis` turns a solid path of no length, as `stroke_pieces` does, and
    `open` keeps an open path that ends where it starts from being stroked
    as a ring, solid or as one dash.
    """
    var loose = List[Bool]()
    return _dash_path(
        points,
        closed,
        pattern,
        offset,
        width,
        cap,
        join,
        axis,
        fit,
        open,
        List[Int](),
        List[Point](),
        loose,
        None,
    )


def _dash_path(
    points: List[Point],
    closed: Bool,
    pattern: List[Float64],
    offset: Float64,
    width: Float64,
    cap: StrokeCap,
    join: StrokeJoin,
    axis: Vector,
    fit: Bool,
    open: Bool,
    pivots: List[Int],
    centres: List[Point],
    mut loose: List[Bool],
    within: Optional[PixelBox],
) -> StrokePieces:
    """`points` dashed as `dash_path` dashes them. `pivots` holds for each
    segment from `points[i]` the index in `centres` of the corner it turns
    about, or -1, as `_inset` gives them: a dash's stretch along such a
    turn is the wedge from the corner out twice as far (`_add_dash`).
    Sets `loose[k]` where a dash along corner `k`'s turn is stroked as any
    other instead.

    With `within`, only a dash that can reach a pixel of it is stroked, and
    the walk jumps over the whole periods of a segment that can't, so a path
    far longer than the box costs little more than the part near it."""
    var path = points.copy()
    if closed and len(path) > 0:
        path.append(path[0])
    var total = 0.0
    for length in pattern:
        total += length
    var path_length = 0.0
    for i in range(len(path) - 1):
        path_length += (path[i + 1] - path[i]).magnitude()
    if (
        len(pattern) < 2
        or total < _MIN_PERIOD_PX
        or path_length / total > Float64(_MAX_DASHES)
    ):
        _loosen(pivots, loose)
        return stroke_pieces(path, width, cap, join, axis, open=open)
    var lengths = pattern.copy()
    var start = offset
    if fit and len(lengths) == 2:
        var gap = _fitted(lengths[0], lengths[1], path_length, closed)
        if gap <= 0.0:
            _loosen(pivots, loose)
            return stroke_pieces(path, width, cap, join, axis, open=open)
        lengths[1] = gap
        total = lengths[0] + gap
        if closed:
            start += lengths[0] / 2

    # Find where in the pattern the path starts.
    var n = len(lengths)
    var phase = start - floor(start / total) * total
    var k = 0
    while phase >= lengths[k] and phase > 0.0:
        phase -= lengths[k]
        k = (k + 1) % n
    var remaining = max(lengths[k] - phase, 0.0)
    var on = k % 2 == 0

    var out = StrokePieces()
    var run = List[Point]()
    # The pivot of each of `run`'s segments.
    var turns = List[Int]()
    if on and len(path) > 0:
        run.append(path[0])
    # A closed path that starts in a dash holds that dash back, to join the
    # one the path ends in.
    var holding = closed and on
    var first = List[Point]()
    var first_turns = List[Int]()
    var first_direction = Vector(1.0, 0.0)
    var direction = Vector(1.0, 0.0)
    var travelled = 0.0
    for i in range(len(path) - 1):
        var a = path[i]
        var segment = path[i + 1] - a
        var length = segment.magnitude()
        if length == 0.0:
            continue
        direction = segment / length
        var pivot = pivots[i] if i < len(pivots) else -1
        var position = 0.0
        var last = path_length - travelled - length < _SNAP_PX
        var seen = (0.0, length)
        if within:
            seen = _seen_along(a, direction, length, width, within.value())
        # Every switch between dash and gap inside this segment.
        while remaining <= length - position:
            if not on and (position < seen[0] or position > seen[1]):
                # In a gap out of sight: a whole number of periods on is the
                # same place in the pattern. The segment's last period is
                # walked, so the path still ends as it would.
                var far = length - total
                if position < seen[0]:
                    far = min(far, seen[0])
                if far - position >= total:
                    position += floor((far - position) / total) * total
            # A closed path's end is its start, where the pattern already
            # began: a switch there would draw the start's dash twice.
            if closed and last and length - position - remaining < _SNAP_PX:
                break
            position += remaining
            # A switch on the segment's end is that end exactly: a point a
            # rounding error short of it would make a segment of no
            # direction, which the next joint would mitre wildly.
            var p = path[i + 1] if length - position < _SNAP_PX else (
                a + direction * position
            )
            if on:
                _extend(run, turns, p, pivot)
                if holding:
                    first = run^
                    first_turns = turns^
                    first_direction = direction
                    holding = False
                else:
                    _add_dash(
                        out,
                        run,
                        turns,
                        centres,
                        loose,
                        width,
                        cap,
                        join,
                        direction,
                        open,
                        within,
                    )
                run = List[Point]()
                turns = List[Int]()
            else:
                run = [p]
                turns = List[Int]()
            on = not on
            k = (k + 1) % n
            remaining = lengths[k]
        remaining -= length - position
        travelled += length
        if on:
            _extend(run, turns, path[i + 1], pivot)
    if fit and not closed and not on and remaining < _SNAP_PX:
        # The fitted pattern's last dash starts on the end itself, which
        # rounding can leave just past it: a dot there, as fitting meant.
        run = [path[len(path) - 1]]
        turns = List[Int]()
        on = True
    if len(first) > 0:
        if on:
            # The last dash runs on round the start into the first.
            for j in range(len(first)):
                _extend(
                    run, turns, first[j], first_turns[j - 1] if j > 0 else -1
                )
        else:
            _add_dash(
                out,
                first,
                first_turns,
                centres,
                loose,
                width,
                cap,
                join,
                first_direction,
                open,
                within,
            )
    if on and len(run) > 0:
        _add_dash(
            out,
            run,
            turns,
            centres,
            loose,
            width,
            cap,
            join,
            direction,
            open,
            within,
        )
    return out^


def _fitted(
    on: Float64, off: Float64, path_length: Float64, closed: Bool
) -> Float64:
    """The gap that fits dashes `on` long, about `off` apart, evenly along a
    path `path_length` long: a whole number of dash-and-gap periods round a
    `closed` path, or a dash at each end of an open one. Only the gap
    changes, so a dash keeps its length and a dot its roundness, and by at
    most half a period shared among every gap. Not positive when even one
    gap can't fit, so the path is better drawn solid."""
    var period = on + off
    if closed:
        var count = max(Int(round(path_length / period)), 1)
        return path_length / Float64(count) - on
    var count = max(Int(round((path_length + off) / period)), 2)
    return (path_length - Float64(count) * on) / Float64(count - 1)


def _extend(mut run: List[Point], mut turns: List[Int], p: Point, pivot: Int):
    """Add `p` to `run` unless it is within `_SNAP_PX` of the last point,
    and `pivot` to `turns` for the segment it ends."""
    if len(run) > 0 and (p - run[len(run) - 1]).magnitude() < _SNAP_PX:
        return
    if len(run) > 0:
        turns.append(pivot)
    run.append(p)


def _add_dash(
    mut out: StrokePieces,
    run: List[Point],
    turns: List[Int],
    centres: List[Point],
    mut loose: List[Bool],
    width: Float64,
    cap: StrokeCap,
    join: StrokeJoin,
    direction: Vector,
    open: Bool,
    within: Optional[PixelBox],
):
    """Stroke one dash, the polyline `run`, into `out`; a dot is turned
    along `direction`, the path's where it lies, and `open` keeps a dash
    that ends where it starts from being a ring.

    `turns` holds the pivot of each of `run`'s segments (see `dash_path`).
    A stretch of segments turning about the corner `centres[k]` runs
    halfway across the band, which there is the sector from the corner out
    to twice as far, so that stretch is the wedge of the sector between
    its ends: stroked like the rest, its inner edge would reach a little
    past the corner, and its outer edge past the band's. The wedge ends
    square across the dash, so only a `FLAT` end may lie on one; a dash
    stroked as any other instead sets `loose` for its corners, whether or not
    it can reach `within`: what reaches past a corner doesn't depend on what
    can be seen."""
    var unseen = within and _dash_misses(run, width, within.value())
    var plain = True
    for k in turns:
        if k >= 0:
            plain = False
    var last = len(turns) - 1
    if (
        plain
        or (not open and len(run) >= 4 and run[0] == run[len(run) - 1])
        or (cap != StrokeCap.FLAT and (turns[0] >= 0 or turns[last] >= 0))
    ):
        _loosen(turns, loose)
        if not unseen:
            _add_pieces(
                out, stroke_pieces(run, width, cap, join, direction, open=open)
            )
        return
    if unseen:
        return
    var start = 0
    while start <= last:
        var end = start
        while end < last and turns[end + 1] == turns[start]:
            end += 1
        if turns[start] < 0:
            var straight = List[Point](capacity=end - start + 2)
            for i in range(start, end + 2):
                straight.append(run[i])
            _add_pieces(
                out,
                stroke_pieces(
                    straight,
                    width,
                    cap,
                    join,
                    direction,
                    open=True,
                    cap_start=start == 0,
                    cap_end=end == last,
                ),
            )
        else:
            var corner = centres[turns[start]]
            var wedge = List[Point](capacity=end - start + 3)
            wedge.append(corner)
            for i in range(start, end + 2):
                wedge.append(corner + (run[i] - corner) * 2.0)
            _add_wedge(out, wedge^)
        start = end + 1


def _dash_reach(width: Float64) -> Float64:
    """How far from its middle a dash `width` wide can paint: a mitred corner
    reaches farthest, `_MITER_LIMIT` half widths, and a pixel more allows for
    the rounding of the corners' own arithmetic."""
    return width / 2.0 * _MITER_LIMIT + 1.0


def _seen_along(
    a: Point, direction: Vector, length: Float64, width: Float64, box: PixelBox
) -> Tuple[Float64, Float64]:
    """The stretch, from and to distances from `a`, of the segment `length`
    long from `a` along `direction` where a dash `width` wide can reach a pixel
    of `box`; one past the segment's end when there is none."""
    var reach = _dash_reach(width)
    var lo = 0.0
    var hi = length
    var starts = (a.x, a.y)
    var steps = (direction.x, direction.y)
    var lows = (Float64(box.x0) - reach, Float64(box.y0) - reach)
    var highs = (Float64(box.x1) + reach, Float64(box.y1) + reach)
    comptime for axis in range(2):
        var start = starts[axis]
        var step = steps[axis]
        if step == 0.0:
            if start < lows[axis] or start > highs[axis]:
                return (length + 1.0, length + 1.0)
            continue
        var t = (lows[axis] - start) / step
        var u = (highs[axis] - start) / step
        lo = max(lo, min(t, u))
        hi = min(hi, max(t, u))
    if lo > hi:
        return (length + 1.0, length + 1.0)
    return (lo, hi)


def _dash_misses(run: List[Point], width: Float64, within: PixelBox) -> Bool:
    """Whether no part of the dash `run`, stroked `width` wide, can reach a
    pixel of `within`."""
    var x0 = run[0].x
    var x1 = x0
    var y0 = run[0].y
    var y1 = y0
    for ref p in run:
        x0 = min(x0, p.x)
        x1 = max(x1, p.x)
        y0 = min(y0, p.y)
        y1 = max(y1, p.y)
    var reach = _dash_reach(width)
    return (
        x1 + reach < Float64(within.x0)
        or x0 - reach > Float64(within.x1)
        or y1 + reach < Float64(within.y0)
        or y0 - reach > Float64(within.y1)
    )


def _add_wedge(mut out: StrokePieces, var wedge: List[Point]):
    """Add the wedge from the corner `wedge[0]` round the rest to `out`,
    halved where it turns half round or more, so each piece is convex."""
    var n = len(wedge)
    var corner = wedge[0]
    if n > 3:
        var turn = (wedge[1] - corner).cross(wedge[2] - corner)
        if turn * (wedge[1] - corner).cross(wedge[n - 1] - corner) <= 0.0:
            var middle = n // 2
            var second = List[Point](capacity=n - middle + 1)
            second.append(corner)
            for i in range(middle, n):
                second.append(wedge[i])
            wedge.resize(middle + 1, corner)
            out.polygons.append(wedge^)
            out.polygons.append(second^)
            return
    out.polygons.append(wedge^)


def _loosen(turns: List[Int], mut loose: List[Bool]):
    """Set `loose` for every corner `turns` names."""
    for k in turns:
        if k >= 0:
            loose[k] = True


def _add_pieces(mut out: StrokePieces, pieces: StrokePieces):
    for p in pieces.quads:
        out.quads.append(p)
    for polygon in pieces.polygons:
        out.polygons.append(polygon.copy())


def _mapped(m: Transform, p: Point) -> Point:
    var q = m._apply_xy(p.x, p.y)
    return Point(q[0], q[1])


def _mapped_all(m: Transform, points: List[Point]) -> List[Point]:
    var out = List[Point](capacity=len(points))
    for p in points:
        out.append(_mapped(m, p))
    return out^


@fieldwise_init
struct _Corner(Copyable, ImplicitlyCopyable, Movable):
    """A corner of a region's outline where a dash may reach past the band:
    the outline's `point`, and the bounds from `lo` to `hi` of it and of
    the band's edge round it, where a dash reaching past leaves the band."""

    var point: Point
    var lo: Point
    var hi: Point

    def __init__(out self, point: Point, edge: List[Point]):
        """The corner at `point`, the band's edge round it through
        `edge`."""
        self.point = point
        self.lo = point
        self.hi = point
        for p in edge:
            self.lo = Point(min(self.lo.x, p.x), min(self.lo.y, p.y))
            self.hi = Point(max(self.hi.x, p.x), max(self.hi.y, p.y))

    def scaled(self, factor: Float64) -> Self:
        """The corner with its band's edge `factor` times as far from it."""
        return Self(
            self.point,
            self.point + (self.lo - self.point) * factor,
            self.point + (self.hi - self.point) * factor,
        )

    def mapped(self, m: Transform) -> Self:
        """The corner mapped by `m`, its bounds round all of the mapped
        ones'."""
        return Self(
            _mapped(m, self.point),
            [
                _mapped(m, self.lo),
                _mapped(m, Point(self.lo.x, self.hi.y)),
                _mapped(m, self.hi),
                _mapped(m, Point(self.hi.x, self.lo.y)),
            ],
        )


@fieldwise_init
struct _Middles(Movable):
    """The middle lines of a region's stroke: `closed` loops, and `open`
    runs of a seam that end where it meets the rim."""

    var closed: List[List[Point]]
    var open: List[List[Point]]
    var folded: Bool
    """Whether moving the outline in dropped a stretch that folded back on
    itself, or the shape is a sector turning more than half round."""
    var parted: List[_Corner]
    """The corners of the outline where its moved edges part and the join
    turns the middle with points of its own, a bevel's or an arc's. A dash
    along that join reaches past the corner on the other side, where the
    band may not go (see `dashes_within`)."""
    var mitred: List[_Corner]
    """The corners of the outline where its moved edges part but the join
    meets them at one point, the mitre. A dash's sides turn there as the
    band's edges do, but a cap reaching past one leaves the band."""
    var pivots: List[List[Int]]
    """For each `closed` loop, the index in `parted` of the corner each of
    its segments turns about, or -1 (see `_inset`); empty where the band's
    edge doesn't run through those corners, and for a loop of a seam."""


def _region_middles(
    c: RenderCommand, thickness: Float64, sf: Float64, join: StrokeJoin
) -> _Middles:
    """The middle of the region `c`'s stroke, as `_region_middle`
    describes, along each of its loops; for a polygon whose inside changes
    side along a loop, along the pieces of its solid band instead (see the
    module's docstring)."""
    if not c.payload.isa[PolygonPayload]():
        var sector_concave = c.payload.isa[SectorPayload]() and (
            abs(c.payload[SectorPayload].sweep_angle) > TAU / 2.0
        )
        return _Middles(
            [_region_middle(c, thickness, sf, join)],
            [],
            sector_concave,
            List[_Corner](),
            List[_Corner](),
            [List[Int]()],
        )
    ref polygon = c.payload[PolygonPayload]
    var d = thickness / 2.0 - polygon.grow
    var middles = _Middles(
        List[List[Point]](),
        List[List[Point]](),
        False,
        List[_Corner](),
        List[_Corner](),
        List[List[Int]](),
    )
    # The band's edge runs through the outline's corners when the middle
    # lies halfway across it from the outline: the stroke wholly inside
    # or outside. Only then is a dash along a join the band's sector.
    var pivoted = abs(d) * 2.0 == thickness
    var pivots = List[Int]()
    # A flat loop, enclosing nothing, has no rim of its own: its band runs
    # either side of it, and its middle is the loop moved out both ways at
    # once. One inside another loop is a seam of that one's instead.
    var flat = List[List[Point]]()
    var loops = List[List[Point]]()
    for loop in polygon.loops():
        var there_and_back = _flat_outline(loop)
        if there_and_back:
            flat.append(there_and_back.take())
        else:
            loops.append(loop.copy())
    var others = _Rings(loops.copy(), even_odd=polygon.even_odd)
    for loop in flat:
        if len(loops) > 0 and _contains_point(others, _midpoint(loop)):
            loops.append(loop.copy())
        elif d <= 0.0:
            # Inside its edge (`d` above 0) there is nothing to follow.
            middles.closed.append(
                _inset(
                    loop,
                    d,
                    join,
                    sf,
                    middles.folded,
                    middles.parted,
                    middles.mitred,
                    pivots,
                )
            )
            middles.pivots.append(pivots.copy() if pivoted else List[Int]())
    if len(loops) == 0:
        return _reaching(middles^, d, thickness)
    var region = _Rings(loops.copy(), even_odd=polygon.even_odd)
    var pieces = _pieces(region)
    if _uncut(region, pieces):
        # No edge is cut, so each loop has the inside on one side all
        # along, and keeps its own start and direction.
        for loop in loops:
            # `_inset` moves a loop towards what it encloses, which for a
            # hole is the region's outside: a hole is moved the other way.
            var towards = _inside_on_left(region, loop) == (
                _signed_area2(loop) > 0.0
            )
            middles.closed.append(
                _inset(
                    loop,
                    d if towards else -d,
                    join,
                    sf,
                    middles.folded,
                    middles.parted,
                    middles.mitred,
                    pivots,
                )
            )
            middles.pivots.append(pivots.copy() if pivoted else List[Int]())
        return _reaching(middles^, d, thickness)
    for loop in _chains(pieces.rim, rim=True):
        # The inside is on its left: what it encloses if counter-clockwise.
        var towards = _signed_area2(loop) > 0.0
        middles.closed.append(
            _inset(
                loop,
                d if towards else -d,
                join,
                sf,
                middles.folded,
                middles.parted,
                middles.mitred,
                pivots,
            )
        )
        middles.pivots.append(pivots.copy() if pivoted else List[Int]())
    for var run in _chains(pieces.seams, rim=False):
        if len(run) > 3 and run[0] == run[len(run) - 1]:
            _ = run.pop()
            middles.closed.append(run^)
            middles.pivots.append(List[Int]())
        else:
            middles.open.append(run^)
    return _reaching(middles^, d, thickness)


def _reaching(
    var middles: _Middles, d: Float64, thickness: Float64
) -> _Middles:
    """`middles` with the bounds of each corner's band edge moved out from
    the far edge of a band `2 * d` wide, where `_inset` turns them, to the
    far edge of the band `thickness` wide about the middle `d` in."""
    if d == 0.0 or abs(d) * 2.0 == thickness:
        return middles^
    var factor = (abs(d) + thickness / 2.0) / (2.0 * abs(d))
    for ref corner in middles.parted:
        corner = corner.scaled(factor)
    for ref corner in middles.mitred:
        corner = corner.scaled(factor)
    return middles^


def _flat_outline(loop: List[Point]) -> Optional[List[Point]]:
    """The closed loop through `loop` cut where it runs back along itself, if
    it has no inside at all: every piece of it has the outside on both sides.
    None if it has an inside.

    Rounding can keep the points of a flat loop a little off one line. Its
    pieces still run there and back between the very same points, so the cut
    loop turns straight back at its ends, where `_inset` takes it round."""
    var largest = 0.0
    var length = 0.0
    for i in range(len(loop)):
        var p = loop[i]
        largest = max(largest, max(abs(p.x), abs(p.y)))
        length += p.distance(loop[(i + 1) % len(loop)])
    # An area well beyond what edges that only just touch could leave between
    # them is an inside, which is quick to see.
    if abs(_signed_area2(loop)) > 8.0 * _TOUCHING * largest * length:
        return None
    var pieces = _pieces(_Rings([loop.copy()], even_odd=False))
    if len(pieces.rim) > 0 or len(pieces.seams) > 0:
        return None
    if len(pieces.bare) == 0:
        # Every point is the same one.
        return loop.copy()
    var outline = [piece.start for piece in pieces.bare]
    return outline^


def _midpoint(loop: List[Point]) -> Point:
    """The middle of the loop's first edge with any length, or its first
    point if none has."""
    for i in range(len(loop)):
        var a = loop[i]
        var b = loop[(i + 1) % len(loop)]
        if a != b:
            return a + (b - a) * 0.5
    return loop[0]


def _uncut(region: _Rings, pieces: _Pieces) -> Bool:
    """Whether `_pieces` cut no edge of `region`: every piece of the rim is
    a whole edge, in the edges' order, and there are no seams."""
    if len(pieces.seams) > 0:
        return False
    ref rim = pieces.rim
    var k = 0
    for i in range(region._edge_count()):
        var e = region._edge(i)
        if e.start == e.end:
            continue
        if k == len(rim):
            return False
        var r = rim[k]
        if r != e and (r.start != e.end or r.end != e.start):
            return False
        k += 1
    return k == len(rim)


def _chains(pieces: List[Line], *, rim: Bool) -> List[List[Point]]:
    """`pieces` joined end to start into runs of points, leaving out a piece
    that repeats another. Each run begins at the first piece not yet in one,
    and ends where no piece goes on, or back at its start. Where several
    pieces leave a point, a `rim` run, whose pieces have the inside on their
    left, turns furthest left, so it follows the edge of one stretch of
    inside, as the band does; a seam goes on as straight as it can."""
    # The pieces leaving each point, as lists threaded through `next`:
    # `first[key]` is the last piece added with its start under that key.
    # A piece that repeats another, as where two loops share an edge, is
    # marked used from the start: the band is the same along both.
    var first = Dict[Int, Int]()
    var next = List[Int](capacity=len(pieces))
    var used = List[Bool](length=len(pieces), fill=False)
    for i in range(len(pieces)):
        var key = _point_key(pieces[i].start)
        var head = first.get(key).or_else(-1)
        var j = head
        while j >= 0:
            if pieces[j] == pieces[i]:
                used[i] = True
                break
            j = next[j]
        next.append(head)
        first[key] = i
    var chains = List[List[Point]]()
    for begin in range(len(pieces)):
        if used[begin]:
            continue
        used[begin] = True
        var run: List[Point] = [pieces[begin].start, pieces[begin].end]
        var at = begin
        while True:
            var here = pieces[at].end
            var t = here - pieces[at].start
            var best = -1
            var best_score = 0.0
            var j = first.get(_point_key(here)).or_else(-1)
            while j >= 0:
                if (not used[j] or j == begin) and pieces[j].start == here:
                    var score = _turn_score(t, pieces[j].end - here, rim)
                    if best < 0 or score < best_score:
                        best = j
                        best_score = score
                j = next[j]
            if best < 0 or best == begin:
                break
            used[best] = True
            run.append(pieces[best].end)
            at = best
        chains.append(run^)
    return chains^


def _point_key(p: Point) -> Int:
    """A key equal for equal points, to find the pieces leaving one."""
    return Int(p.x * 64.0) * 1_000_003 + Int(p.y * 64.0)


def _turn_score(t: Vector, u: Vector, rim: Bool) -> Float64:
    """How little a run arriving along `t` wants to leave along `u`. On the
    rim, the clockwise angle from back along `t` round to `u`, so the
    sharpest left turn scores least and going straight back most; on a
    seam, how far `u` turns from `t` either way."""
    var counter = atan2(t.x * u.y - t.y * u.x, t.dot(u))
    if not rim:
        return abs(counter)
    # From back along `t`, clockwise: the counter-clockwise turn from `t`
    # is PI less it.
    var clockwise = TAU / 2.0 - counter
    return clockwise if clockwise > 0.0 else TAU


def _inside_on_left(region: _Rings, loop: List[Point]) -> Bool:
    """Whether `region`'s inside lies to the left of `loop`, one of its
    loops, judged just beside its longest edge."""
    var n = len(loop)
    var longest = 0.0
    var at = 0
    for i in range(n):
        var length = (loop[(i + 1) % n] - loop[i]).magnitude()
        if length > longest:
            longest = length
            at = i
    if longest == 0.0:
        return True
    var along = loop[(at + 1) % n] - loop[at]
    # The winding alone: `_contains_point` counts a point this close to
    # the edge as on it.
    var left = Vector(-along.y, along.x) * 1e-6
    return _inside(region, _winding(region, loop[at] + along * 0.5 + left))


def _region_middle(
    c: RenderCommand, thickness: Float64, sf: Float64, join: StrokeJoin
) -> List[Point]:
    """The middle of the region `c`'s stroke, a closed outline in local
    units with no repeat of its first point: the shape's edge moved in by
    half of `thickness` (local units), its corners turned by `join`. A
    rectangle, a circle, or a triangle thinner than the stroke is moved in
    only halfway to its middle, so the dashes still cover it once cut to
    the band (`dashes_within`). `sf` is the pixel scale, which sets how
    finely a curve is flattened."""
    var half = thickness / 2.0
    if c.payload.isa[RectPayload]():
        ref rect = c.payload[RectPayload]
        # No further in than halfway to the middle of the shorter side, so
        # a stroke thicker than the rectangle still has a middle to dash.
        var inset = min(half, min(rect.w, rect.h) / 4.0)
        var r = max(
            rect_corner_radius(rect.corner_radius, rect.w, rect.h) - inset,
            0.0,
        )
        var hw = rect.w / 2.0 - inset
        var hh = rect.h / 2.0 - inset
        var x = rect.center.x
        var y = rect.center.y
        # From the top-left corner, counter-clockwise.
        var corners: List[Point] = [
            Point(x - hw, y + hh),
            Point(x - hw, y - hh),
            Point(x + hw, y - hh),
            Point(x + hw, y + hh),
        ]
        return rounded_vertices(corners, r, _step(r * sf))
    if c.payload.isa[CirclePayload]():
        ref circle = c.payload[CirclePayload]
        # No further in than halfway to the centre, so a stroke thicker
        # than the circle still has a middle to dash, as wide as the band.
        return _circle(
            circle.center, max(circle.r - half, circle.r / 2.0), 0.0, 1.0, sf
        )
    if c.payload.isa[TrianglePayload]():
        ref triangle = c.payload[TrianglePayload]
        var g = triangle.corners.copy()
        var a = Point(g[0], g[1])
        var b = Point(g[2], g[3])
        var d = Point(g[4], g[5])
        var area = abs((b - a).cross(d - a)) / 2.0
        var perimeter = (
            (b - a).magnitude() + (d - b).magnitude() + (a - d).magnitude()
        )
        # No further in than halfway to the incircle's centre, so a
        # stroke thicker than the triangle still has a middle to dash.
        var inradius = 2.0 * area / perimeter if perimeter > 0.0 else 0.0
        var inset = min(half, inradius / 2.0)
        _grow_triangle(g, -inset)
        var corners: List[Point] = [
            Point(g[0], g[1]),
            Point(g[2], g[3]),
            Point(g[4], g[5]),
        ]
        var rounded = min(triangle.corner_radius, inradius) - inset
        if rounded <= 0.0:
            return corners^
        # Not `rounded_vertices`, which would clamp the radius of a triangle
        # its alignment has grown (see `TrianglePayload`).
        var turns: List[_Turn] = [
            _corner_turn(corners[0], corners[2], corners[1], rounded),
            _corner_turn(corners[1], corners[0], corners[2], rounded),
            _corner_turn(corners[2], corners[1], corners[0], rounded),
        ]
        var step = _step(rounded * sf)
        return flattened(turns, step, step)
    if c.payload.isa[SectorPayload]():
        ref sector = c.payload[SectorPayload]
        var sweep = max(min(sector.sweep_angle, TAU), -TAU)
        if abs(sweep) >= TAU:
            # A whole disc has no tip: its middle is a circle.
            return _circle(
                sector.center,
                max(sector.r + sector.grow - half, 0.0),
                sector.start_angle,
                1.0 if sweep > 0.0 else -1.0,
                sf,
            )
        var step = _step(sector.r * sf)
        var outline = sector_vertices(
            sector.center, sector.r, sector.start_angle, sweep, step
        )
        return _inset(outline, half - sector.grow, join, sf)
    return List[Point]()


def _step(radius_px: Float64) -> Float64:
    """The most radians apart a flattened arc of this device radius puts
    its points, as finely as `circle_segments` cuts a whole circle."""
    return TAU / Float64(circle_segments(radius_px))


def _circle(
    center: Point, r: Float64, start: Float64, turn: Float64, sf: Float64
) -> List[Point]:
    """The circle of radius `r` about `center` from the angle `start`,
    counter-clockwise for a `turn` of 1 and clockwise for -1."""
    var n = circle_segments(r * sf)
    var out = List[Point](capacity=n)
    for i in range(n):
        var angle = start + turn * TAU * Float64(i) / Float64(n)
        out.append(center + Vector.from_angle(angle) * r)
    return out^


def _inset(
    points: List[Point], d: Float64, join: StrokeJoin, sf: Float64
) -> List[Point]:
    """`points` moved in by `d`, as the other overload moves them."""
    var dropped = False
    var parted = List[_Corner]()
    var mitred = List[_Corner]()
    var pivots = List[Int]()
    return _inset(points, d, join, sf, dropped, parted, mitred, pivots)


def _inset(
    points: List[Point],
    d: Float64,
    join: StrokeJoin,
    sf: Float64,
    mut dropped: Bool,
    mut parted: List[_Corner],
    mut mitred: List[_Corner],
    mut pivots: List[Int],
) -> List[Point]:
    """The closed outline `points` with every edge moved `d` towards its
    inside (outwards if negative). Where two moved edges cross, the corner
    is the one point they cross at, mitred no further than `_MITER_LIMIT`
    times `d`; where they part, `join` turns the corner between them
    (`join_corner`), as a stroke's edge is turned. `sf` is the pixel scale,
    which sets how finely a round join is drawn. Sets `dropped` if it drops
    a stretch that folded back on itself, and leaves it as it is if not,
    and adds to `parted` each corner where the join adds points, and to
    `mitred` each where the edges part but the join meets them at one
    point.

    A join is turned halfway along the one `join_corner` turns `2 * d` out:
    the far edge of a band `2 * d` wide, which a stroke's band turns
    through the very same points. Sets `pivots[i]` to the index in
    `parted` of the corner the segment from point `i` to the next turns
    about, or -1 for a segment along a moved edge."""
    var path = List[Point](capacity=len(points))
    for p in points:
        if len(path) == 0 or path[len(path) - 1] != p:
            path.append(p)
    if len(path) > 1 and path[0] == path[len(path) - 1]:
        _ = path.pop()
    var n = len(path)
    if n < 2 or d == 0.0:
        pivots = List[Int](length=n, fill=-1)
        return path^
    var area = 0.0
    for i in range(n):
        var q = path[(i + 1) % n]
        area += path[i].x * q.y - q.x * path[i].y
    # Counter-clockwise, the inside is on each edge's left; each normal
    # points the way its edge moves.
    var side = 1.0 if area > 0.0 else -1.0
    if d < 0.0:
        side = -side
    var distance = abs(d)
    var directions = List[Vector](capacity=n)
    var normals = List[Vector](capacity=n)
    for i in range(n):
        var e = path[(i + 1) % n] - path[i]
        e /= e.magnitude()
        directions.append(e)
        normals.append(Vector(-e.y, e.x) * side)
    var segments = circle_segments(2.0 * distance * sf)
    var tolerance = FLATTEN_TOLERANCE_PX / sf
    # Each vertex's moved corner: one point, or the join's stretch of edge,
    # and the index in `parted` of a corner the join turns about.
    var corners = List[List[Point]](capacity=n)
    var pivot = List[Int](length=n, fill=-1)
    for i in range(n):
        var before = normals[(i + n - 1) % n]
        var after = normals[i]
        var incoming = directions[(i + n - 1) % n]
        var turn = incoming.x * directions[i].y - incoming.y * directions[i].x
        var towards = incoming.x * before.y - incoming.y * before.x
        # Doubled straight back, the edges part right round the end. Rounding
        # can leave even exact opposites a turn that isn't quite 0.
        var back = abs(turn) <= _TOUCHING and incoming.dot(directions[i]) < 0.0
        if turn * towards < 0.0 or back:
            # Turning away from the side the edges move to: they part.
            var far = join_corner(
                path[i],
                before,
                after,
                incoming,
                2.0 * distance,
                join,
                tolerance,
                segments,
            )
            var turned = List[Point](capacity=len(far))
            for q in far:
                turned.append(path[i] + (q - path[i]) * 0.5)
            if len(turned) > 1:
                pivot[i] = len(parted)
                parted.append(_Corner(path[i], far))
            else:
                mitred.append(_Corner(path[i], far))
            corners.append(turned^)
            continue
        var bisector = before + after
        var length = bisector.magnitude()
        if length == 0.0:
            corners.append([path[i] + after * distance])
            continue
        bisector /= length
        var reach = min(1.0 / bisector.dot(after), _MITER_LIMIT)
        corners.append([path[i] + bisector * (reach * distance)])

    # An edge shorter than the inset beside a sharp corner folds back on
    # itself: its inset runs the wrong way. Drop the smoother of its two
    # vertices until none does, so the corner's mitre stands alone.
    var kept = List[Int](capacity=n)
    for i in range(n):
        kept.append(i)
    var folded = True
    while folded and len(kept) > 3:
        folded = False
        for a in range(len(kept)):
            var i = kept[a]
            var j = kept[(a + 1) % len(kept)]
            ref from_corner = corners[i]
            var start = from_corner[len(from_corner) - 1]
            if (corners[j][0] - start).dot(path[j] - path[i]) < 0.0:
                var turn_i = normals[(i + n - 1) % n].dot(normals[i])
                var turn_j = normals[(j + n - 1) % n].dot(normals[j])
                _ = kept.pop(a if turn_i > turn_j else (a + 1) % len(kept))
                folded = True
                break
    if len(kept) < n:
        dropped = True
    var out = List[Point]()
    pivots.clear()
    for i in kept:
        ref corner = corners[i]
        for j in range(len(corner)):
            out.append(corner[j])
            pivots.append(pivot[i] if j + 1 < len(corner) else -1)
    return out^


@fieldwise_init
struct _Segment(Copyable, ImplicitlyCopyable, Movable):
    """One segment of a middle line, for `_crosses_itself`: its ends, its
    lowest and highest y, and where it lies along which path."""

    var a: Point
    var b: Point
    var low: Float64
    var high: Float64
    var path: Int
    var index: Int


def _crosses_itself(paths: List[List[Point]], closed: Int) -> Bool:
    """Whether any two segments of `paths` that don't follow one another
    meet: the first `closed` paths close back to their start. Segments are
    taken in order of their lowest point, so each is compared only with
    those whose height overlaps it."""
    var segments = List[_Segment]()
    var sizes = List[Int](capacity=len(paths))
    for k in range(len(paths)):
        ref path = paths[k]
        var n = len(path)
        var count = n if k < closed else n - 1
        sizes.append(count)
        for i in range(max(count, 0)):
            var a = path[i]
            var b = path[(i + 1) % n]
            segments.append(_Segment(a, b, min(a.y, b.y), max(a.y, b.y), k, i))

    sort(segments, lambda (s, t): s.low < t.low)
    for x in range(len(segments)):
        ref s = segments[x]
        for z in range(x + 1, len(segments)):
            ref t = segments[z]
            if t.low > s.high:
                break
            if s.path == t.path:
                var gap = abs(s.index - t.index)
                var wraps = s.path < closed
                if gap <= 1 or (wraps and gap == sizes[s.path] - 1):
                    continue
            if Line(s.a, s.b).intersects(Line(t.a, t.b)):
                return True
    return False


def dashes_within(
    dashes: StrokePieces,
    band_quads: List[Point],
    band_polygons: List[List[Point]],
    *,
    notched: Bool,
    parted: List[_Corner],
) -> StrokePieces:
    """`dashes` cut to the solid stroke's band, given as its convex device
    pieces: a dash wholly in the band is kept as it is, and one that leaves
    it keeps only its parts within each piece. Every dash is convex, as
    `stroke_pieces` builds it. A dash runs along the
    band's middle as wide as the band, so it leaves it only where the
    shape is thinner than the stroke, past an end the band stops at, or
    across a notch narrower than the stroke; there it stops where the
    solid stroke does. `notched` says whether the stroke's middle line
    folds back or crosses itself in a shape that isn't convex: then any
    dash can leave the band between its corners, and each is cut to check.
    Otherwise only a dash beside one of the `parted` corners can, where
    the middle is bevelled or rounded, or a cap reaches past the corner:
    its edge can cross the band's edge round the corner, though its own
    corners lie in the band."""
    var band = _Band(band_quads, band_polygons, notched, parted)
    var near = List[Int]()
    var src = List[Point]()
    var dst = List[Point]()
    var out = StrokePieces()
    var dash = List[Point](capacity=4)
    for i in range(0, len(dashes.quads), 4):
        dash.clear()
        for j in range(4):
            dash.append(dashes.quads[i + j])
        if band.add_within(out, dash, near, src, dst):
            for p in dash:
                out.quads.append(p)
    for polygon in dashes.polygons:
        if band.add_within(out, polygon, near, src, dst):
            out.polygons.append(polygon.copy())
    return out^


def dashes_within(dashes: StrokePieces, shape: List[Point]) -> StrokePieces:
    """`dashes` cut to the convex device outline `shape`: the band of a
    shape thinner than its stroke, which the stroke covers whole."""
    var out = StrokePieces()
    for i in range(0, len(dashes.quads), 4):
        _add_clipped(
            out,
            [
                dashes.quads[i],
                dashes.quads[i + 1],
                dashes.quads[i + 2],
                dashes.quads[i + 3],
            ],
            shape,
        )
    for dash in dashes.polygons:
        _add_clipped(out, dash, shape)
    return out^


def _add_clipped(mut out: StrokePieces, dash: List[Point], shape: List[Point]):
    """Add to `out` the parts of the convex `dash` within the convex
    `shape`."""
    var part = _clip_convex(dash, shape)
    if len(part) >= 3:
        out.polygons.append(part^)


comptime _ROW_PX = 8.0
"""The least height of a row of `_Band`'s index, in device pixels."""

comptime _MAX_ROWS = 256
"""The most rows `_Band`'s index has: a taller band has taller rows, so a
shape far bigger than the screen costs no more to index."""

comptime _ON_EDGE_PX = 1e-3
"""How far outside a band piece, in device pixels, a dash's corner may lie
and still count as in it: a dash's edge and the band's are worked out
apart, so one on the other may land a rounding error off it."""


comptime _AREA_SLACK_PX = 1e-6
"""How far within its edge, in device pixels, a dash's parts in the band
may fall short of the dash and still add up to all of it: the rounding
error of working its parts out apart. A dash reaching past the band by
more, even over less area than `_ON_EDGE_PX` along its edge would allow,
is cut."""


struct _Band(Movable):
    """A stroke's band as convex device pieces, indexed by rows of
    `row_px`, so finding the pieces near a dash looks at few. Piece `k`
    is `points[starts[k]:starts[k + 1]]`, `sides[k]` the way round it
    runs (1 counter-clockwise, -1 clockwise, 0 for no area)."""

    var points: List[Point]
    var starts: List[Int]
    var sides: List[Float64]
    var boxes: List[Tuple[Point, Point]]
    var notched: Bool
    var parted: List[_Corner]
    var row_px: Float64
    var row_lo: Int
    var row_starts: List[Int]
    var row_pieces: List[Int]

    def __init__(
        out self,
        quads: List[Point],
        polygons: List[List[Point]],
        notched: Bool,
        parted: List[_Corner],
    ):
        self.notched = notched
        self.parted = parted.copy()
        self.points = quads.copy()
        self.starts = List[Int](capacity=len(quads) // 4 + len(polygons) + 1)
        for i in range(0, len(quads), 4):
            self.starts.append(i)
        for polygon in polygons:
            self.starts.append(len(self.points))
            for p in polygon:
                self.points.append(p)
        var count = len(self.starts)
        self.starts.append(len(self.points))
        self.sides = List[Float64](capacity=count)
        self.boxes = List[Tuple[Point, Point]](capacity=count)
        var y_lo = Float64.max
        var y_hi = -Float64.max
        for k in range(count):
            var a = self.starts[k]
            var b = self.starts[k + 1]
            var area = 0.0
            var box_lo = self.points[a]
            var box_hi = self.points[a]
            for i in range(a, b):
                var p = self.points[i]
                var q = self.points[i + 1 if i + 1 < b else a]
                area += p.x * q.y - q.x * p.y
                box_lo = Point(min(box_lo.x, p.x), min(box_lo.y, p.y))
                box_hi = Point(max(box_hi.x, p.x), max(box_hi.y, p.y))
            self.sides.append(
                1.0 if area > 0.0 else (-1.0 if area < 0.0 else 0.0)
            )
            self.boxes.append((box_lo, box_hi))
            y_lo = min(y_lo, box_lo.y)
            y_hi = max(y_hi, box_hi.y)
        var row_px = max(_ROW_PX, (y_hi - y_lo) / Float64(_MAX_ROWS - 1))
        var lo = _row(y_lo, row_px) if count > 0 else 0
        var hi = _row(y_hi, row_px) if count > 0 else 0
        self.row_px = row_px
        self.row_lo = lo
        # Row `r`'s pieces are `row_pieces[row_starts[r]:row_starts[r + 1]]`:
        # counted, then placed.
        var rows = hi - lo + 1 if count > 0 else 0
        self.row_starts = List[Int](length=rows + 1, fill=0)
        for k in range(count):
            for r in range(
                _row(self.boxes[k][0].y, self.row_px),
                _row(self.boxes[k][1].y, self.row_px) + 1,
            ):
                self.row_starts[r - lo + 1] += 1
        for r in range(rows):
            self.row_starts[r + 1] += self.row_starts[r]
        var filled = self.row_starts.copy()
        self.row_pieces = List[Int](length=self.row_starts[rows], fill=0)
        for k in range(count):
            for r in range(
                _row(self.boxes[k][0].y, self.row_px),
                _row(self.boxes[k][1].y, self.row_px) + 1,
            ):
                self.row_pieces[filled[r - lo]] = k
                filled[r - lo] += 1

    def near(self, dash: List[Point], mut out: List[Int]):
        """Set `out` to the pieces with area whose bounds meet `dash`'s,
        each once."""
        out.clear()
        var rows = len(self.row_starts) - 1
        if rows <= 0:
            return
        var box = _box(dash)
        var first = max(_row(box[0].y, self.row_px) - self.row_lo, 0)
        var last = min(_row(box[1].y, self.row_px) - self.row_lo, rows - 1)
        for r in range(first, last + 1):
            for i in range(self.row_starts[r], self.row_starts[r + 1]):
                var k = self.row_pieces[i]
                ref b = self.boxes[k]
                # A piece spanning rows is met in each: keep it in the
                # first row both share.
                if r > first and _row(b[0].y, self.row_px) - self.row_lo < r:
                    continue
                if (
                    self.sides[k] == 0.0
                    or b[0].x > box[1].x
                    or b[1].x < box[0].x
                    or b[0].y > box[1].y
                    or b[1].y < box[0].y
                ):
                    continue
                out.append(k)

    def _over_parted(self, dash: List[Point]) -> Bool:
        """Whether `dash`'s bounds meet those of a `parted` corner and the
        band's edge round it, where a dash reaching past the corner leaves
        the band."""
        if len(self.parted) == 0:
            return False
        var box = _box(dash)
        for corner in self.parted:
            if (
                corner.lo.x <= box[1].x + _ON_EDGE_PX
                and corner.hi.x >= box[0].x - _ON_EDGE_PX
                and corner.lo.y <= box[1].y + _ON_EDGE_PX
                and corner.hi.y >= box[0].y - _ON_EDGE_PX
            ):
                return True
        return False

    def _holds_corners(self, dash: List[Point], near: List[Int]) -> Bool:
        """Whether every corner of `dash` lies in one of the pieces `near`
        it, or within `_ON_EDGE_PX` of one: quick to see, and true of any
        dash the band holds."""
        for p in dash:
            var found = False
            for k in near:
                if self._has(k, p):
                    found = True
                    break
            if not found:
                return False
        return True

    def _has(self, k: Int, p: Point) -> Bool:
        var a = self.starts[k]
        var b = self.starts[k + 1]
        var side = self.sides[k]
        for i in range(a, b):
            var q = self.points[i]
            var edge = self.points[i + 1 if i + 1 < b else a] - q
            var length = edge.magnitude()
            if (
                length > 0.0
                and side * edge.cross(p - q) < -_ON_EDGE_PX * length
            ):
                return False
        return True

    def _clip(
        self,
        k: Int,
        dash: List[Point],
        mut src: List[Point],
        mut dst: List[Point],
    ):
        """Set `src` to the part of the convex `dash` within piece `k`: the
        polygon `_clip_convex` would give, built in the buffers `src` and
        `dst` in turn rather than in new lists."""
        var a = self.starts[k]
        var b = self.starts[k + 1]
        var side = self.sides[k]
        src.clear()
        for p in dash:
            src.append(p)
        for i in range(a, b):
            if len(src) == 0:
                return
            var q = self.points[i]
            var edge = self.points[i + 1 if i + 1 < b else a] - q
            if edge.x == 0.0 and edge.y == 0.0:
                continue
            dst.clear()
            for j in range(len(src)):
                var p = src[j]
                var r = src[(j + 1) % len(src)]
                var dp = side * edge.cross(p - q)
                var dr = side * edge.cross(r - q)
                if dp >= 0.0:
                    dst.append(p)
                if (dp >= 0.0) != (dr >= 0.0):
                    dst.append(p + (r - p) * (dp / (dp - dr)))
            swap(src, dst)

    def add_within(
        self,
        mut out: StrokePieces,
        dash: List[Point],
        mut near: List[Int],
        mut src: List[Point],
        mut dst: List[Point],
    ) -> Bool:
        """Add to `out` the parts of the convex `dash` within the band, or
        add nothing and return true if the band holds all of it, for the
        caller to keep it whole. The pieces don't overlap, so the band
        holds the dash when their parts of it add up to all of it: its
        corners alone can lie in the band while it crosses a notch, where
        the band has one (`notched`), or beside a `parted` corner. `near`,
        `src`, and `dst` are scratch space."""
        self.near(dash, near)
        var corners = self._holds_corners(dash, near)
        if corners and not self.notched and not self._over_parted(dash):
            # With no notch for a dash to cross and no join for it to
            # reach past, its corners are enough.
            return True
        if corners:
            # Measured in two reused buffers, so a dash the band holds
            # allocates nothing.
            var covered = 0.0
            for k in near:
                self._clip(k, dash, src, dst)
                if len(src) >= 3:
                    covered += abs(_signed_area2(src))
            var whole = abs(_signed_area2(dash))
            if covered >= whole - 2.0 * _AREA_SLACK_PX * _perimeter(dash):
                return True
        for k in near:
            self._clip(k, dash, src, dst)
            if len(src) >= 3:
                out.polygons.append(src.copy())
        return False


def _row(y: Float64, row_px: Float64) -> Int:
    """The index row `y` falls in, rows `row_px` high."""
    return Int(floor(y / row_px))


def is_convex(points: List[Point]) -> Bool:
    """Whether `points` turn the same way at every corner, so the polygon
    through them is convex and doesn't cross itself."""
    var n = len(points)
    var turns = 0.0
    var sign = 0.0
    for i in range(n):
        var a = points[i]
        var b = points[(i + 1) % n]
        var c = points[(i + 2) % n]
        var turn = (b - a).cross(c - b)
        if turn == 0.0:
            continue
        if sign == 0.0:
            sign = 1.0 if turn > 0.0 else -1.0
        elif turn * sign < 0.0:
            return False
        # Turning the same way all round, a crossed outline turns twice.
        turns += atan2(abs(turn), (b - a).dot(c - b))
    return turns < 1.5 * TAU


def _perimeter(points: List[Point]) -> Float64:
    var length = 0.0
    for i in range(len(points)):
        length += (points[(i + 1) % len(points)] - points[i]).magnitude()
    return length


def _box(points: List[Point]) -> Tuple[Point, Point]:
    """The lowest and highest corner of `points`' bounds."""
    var lo = points[0]
    var hi = points[0]
    for p in points:
        lo = Point(min(lo.x, p.x), min(lo.y, p.y))
        hi = Point(max(hi.x, p.x), max(hi.y, p.y))
    return (lo, hi)


def _clip_convex(subject: List[Point], clip: List[Point]) -> List[Point]:
    """The convex polygon `subject` cut to the convex polygon `clip`, each
    in order round its edge either way: kept on the inner side of every
    edge of `clip` in turn. Empty, or fewer than three points, where they
    don't overlap."""
    var area = _signed_area2(clip)
    if area == 0.0:
        return List[Point]()
    var side = 1.0 if area > 0.0 else -1.0
    var out = subject.copy()
    var n = len(clip)
    for i in range(n):
        if len(out) == 0:
            break
        var a = clip[i]
        var edge = clip[(i + 1) % n] - a
        if edge.x == 0.0 and edge.y == 0.0:
            continue
        var input = out^
        out = List[Point](capacity=len(input) + 1)
        for j in range(len(input)):
            var p = input[j]
            var q = input[(j + 1) % len(input)]
            var dp = side * edge.cross(p - a)
            var dq = side * edge.cross(q - a)
            if dp >= 0.0:
                out.append(p)
            if (dp >= 0.0) != (dq >= 0.0):
                out.append(p + (q - p) * (dp / (dp - dq)))
    return out^
