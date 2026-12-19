"""Cutting a region along a curve into two `Shape`s: what `Region.cut`
does.

The curve is flattened into a loop that runs along it and back again, so
it winds round no point and leaves the region's inside as it is. The
overlay `Region.merge` uses then splits the region's edges and the curve
where they cross, and says which side of each piece is inside the region:

- A piece of the region's outline, with the inside on one side, is kept
  once, turned so the inside is on its left.
- A piece of the curve with the inside on both sides is a cut, and is
  kept twice, once each way: the way the curve runs, with the curve's left
  on its left, and back again, with its right on its left.
- Every other piece, outside the region, is left out.

The kept pieces are joined into loops, each round one piece of the region
the curve cuts it into, with that piece on its left. Where the curve ends
inside the region, a loop runs up the curve and back again; those two
pieces cancel. Each piece is a loop round its outside, counter-clockwise,
and a loop round each of its holes, clockwise: a hole belongs to the
smallest outside loop round it, other than the loop on its other side,
where the curve cut the hole out. A piece goes to the left shape where its
loops follow the curve the way it runs, and to the right where they follow
it back. One whose loops do neither or both, such as a piece the curve
doesn't cut off, goes to the side its centre lies on.
"""

from std.math import min
from create.math import Point
from .curve import Curve
from .region import Region
from .shape import Shape
from ._combine import _Flat, _Kept, _Vertex, _add_loop, _overlay, _trace
from ._rings import _Rings, _contains_point
from ._shared import _closest_on_segment, _cross


def _cut[R: Region, C: Curve](region: R, curve: C) -> Tuple[Shape, Shape]:
    """`region` cut along `curve` into the part on its left and the part
    on its right; see the module's docstring."""
    var line = _Flat.of_curve(curve)
    # The way there is the first half of the loop: its points up to the
    # curve's end, each once.
    var along = List[Point]()
    for i in range(
        min(len(line.rings.points) // 2 + 1, len(line.rings.points))
    ):
        var p = line.rings.points[i]
        if len(along) == 0 or along[len(along) - 1] != p:
            along.append(p)
    var overlay = _overlay(_Flat.of(region), line)

    # Which shape each kept piece puts the loop through it in: 1 for the
    # left, -1 for the right, and 0 for a piece of the region's outline.
    var kept = _Kept()
    var sides = List[Int]()
    for g in overlay.groups:
        if g.left_a and not g.right_a:
            _ = kept.add(g.low, g.high, g.source, g.t_low, g.t_high)
            sides.append(0)
        elif g.right_a and not g.left_a:
            _ = kept.add(g.high, g.low, g.source, g.t_high, g.t_low)
            sides.append(0)
        elif g.left_a and g.along_b != 0:
            _ = kept.add_both_ways(g.low, g.high, g.source, g.t_low, g.t_high)
            sides.append(g.along_b)
            sides.append(-g.along_b)

    var both = _trace(overlay.vertices, kept)
    ref traced = both[0]
    ref traced_closed = both[1]
    var loops = List[List[Int]]()
    var closed = List[Bool]()
    var areas = List[Float64]()
    # Which loop each kept piece is in, or -1 for one left out.
    var loop_of = List[Int](length=len(kept.from_ids), fill=-1)
    for i in range(len(traced)):
        var loop = _without_spikes(traced[i], kept)
        if len(loop) == 0 or (len(loop) < 3 and traced_closed[i]):
            continue
        for k in loop:
            loop_of[k] = len(loops)
        areas.append(_signed_area(_corners(loop, overlay.vertices, kept)))
        loops.append(loop^)
        closed.append(traced_closed[i])

    # The outside loop of the piece each loop is round: itself for an
    # outside loop, and for a hole the smallest outside loop round it, but
    # not the one on its other side, round what the curve cut out of it.
    var owners = List[Int](length=len(loops), fill=-1)
    for i in range(len(loops)):
        if areas[i] > 0.0:
            owners[i] = i
            continue
        var beyond = List[Int]()
        for k in loops[i]:
            var twin = kept.twins[k]
            if twin != -1 and loop_of[twin] != -1:
                beyond.append(loop_of[twin])
        var inside = _middle_of(loops[i][0], overlay.vertices, kept)
        var best = -1
        for j in range(len(loops)):
            if areas[j] <= 0.0 or (best != -1 and areas[j] >= areas[best]):
                continue
            if j in beyond:
                continue
            var ring = _Rings(
                [_corners(loops[j], overlay.vertices, kept)], even_odd=False
            )
            if _contains_point(ring, inside):
                best = j
        owners[i] = best

    # Which side each piece goes to: the side of the curve its loops follow,
    # or else the side its centre is on.
    var lefts = List[Bool](length=len(loops), fill=False)
    var rights = List[Bool](length=len(loops), fill=False)
    for i in range(len(loops)):
        var owner = owners[i]
        if owner == -1:
            continue
        for k in loops[i]:
            lefts[owner] = lefts[owner] or sides[k] == 1
            rights[owner] = rights[owner] or sides[k] == -1
    var piece_sides = List[Int](length=len(loops), fill=0)
    for i in range(len(loops)):
        if owners[i] != i:
            continue
        if lefts[i] != rights[i]:
            piece_sides[i] = 1 if lefts[i] else -1
        else:
            var corners = _corners(loops[i], overlay.vertices, kept)
            piece_sides[i] = 1 if _is_left_of(along, _centroid(corners)) else -1

    var left = Shape()
    var right = Shape()
    for i in range(len(loops)):
        if owners[i] == -1:
            continue
        var side = piece_sides[owners[i]]
        if side == 1:
            _add_loop(
                left,
                loops[i],
                closed[i],
                overlay.vertices,
                kept,
                overlay.curves,
            )
        elif side == -1:
            _add_loop(
                right,
                loops[i],
                closed[i],
                overlay.vertices,
                kept,
                overlay.curves,
            )
    return (left^, right^)


def _without_spikes(loop: List[Int], kept: _Kept) -> List[Int]:
    """`loop` with every piece followed straight away by its twin left out
    with the twin, as where the loop runs up the curve to where it ends
    and back again."""
    var result = List[Int]()
    for k in loop:
        if len(result) > 0 and kept.twins[result[len(result) - 1]] == k:
            _ = result.pop()
        else:
            result.append(k)
    # The loop's two ends meet too.
    var first = 0
    while (
        len(result) - first >= 2
        and kept.twins[result[len(result) - 1]] == result[first]
    ):
        _ = result.pop()
        first += 1
    var trimmed = List[Int](capacity=len(result) - first)
    for i in range(first, len(result)):
        trimmed.append(result[i])
    return trimmed^


def _corners(
    loop: List[Int], vertices: List[_Vertex], kept: _Kept
) -> List[Point]:
    """Where each piece of `loop` begins."""
    var corners = List[Point](capacity=len(loop))
    for k in loop:
        corners.append(vertices[kept.from_ids[k]].point)
    return corners^


def _middle_of(k: Int, vertices: List[_Vertex], kept: _Kept) -> Point:
    """The middle of kept piece `k`."""
    return vertices[kept.from_ids[k]].point.lerp(
        vertices[kept.to_ids[k]].point, 0.5
    )


def _signed_area(corners: List[Point]) -> Float64:
    """The area inside `corners`, positive when they run
    counter-clockwise."""
    var twice = 0.0
    for i in range(len(corners)):
        var a = corners[i]
        var b = corners[(i + 1) % len(corners)]
        twice += a.x * b.y - b.x * a.y
    return twice / 2.0


def _centroid(corners: List[Point]) -> Point:
    """The centre of the area inside `corners`, which run
    counter-clockwise round some."""
    var origin = corners[0]
    var x = 0.0
    var y = 0.0
    var twice = 0.0
    for i in range(1, len(corners) - 1):
        var a = corners[i] - origin
        var b = corners[i + 1] - origin
        var w = _cross(a, b)
        x += (a.x + b.x) * w
        y += (a.y + b.y) * w
        twice += w
    if twice == 0.0:
        return origin
    return Point(origin.x + x / (3.0 * twice), origin.y + y / (3.0 * twice))


def _is_left_of(along: List[Point], p: Point) -> Bool:
    """Whether `p` is on the left of the line through `along`, seen from
    the line's point nearest it. `along` has no point twice in a row, and
    a line of one point has `p` on its left."""
    var best = -1
    var best_distance = 0.0
    for i in range(len(along) - 1):
        var d = _closest_on_segment(p, along[i], along[i + 1]).distance_squared(
            p
        )
        if best == -1 or d < best_distance:
            best = i
            best_distance = d
    if best == -1:
        return True
    var a = along[best]
    var b = along[best + 1]
    var q = _closest_on_segment(p, a, b)
    # Nearest the corner between two pieces, the side is the one away
    # from the corner's bisector.
    var direction = b - a
    if q == b and best + 2 < len(along):
        direction = (b - a).normalize() + (along[best + 2] - b).normalize()
    elif q == a and best > 0:
        direction = (a - along[best - 1]).normalize() + (b - a).normalize()
    return _cross(direction, p - q) >= 0.0
