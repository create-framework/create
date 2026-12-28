"""Internal: a chain of Béziers, each starting where the last ends, as a
curve: a point and a direction at `t`, its length, a point at a distance,
its bounds, its flattening, its nearest point, and its centre. `Spline` and
`Path` are each such a chain, and share these.

Each function but `_chain_length`, `_chain_flatten`, and `_chain_center`
needs at least one curve: the caller decides what a chain of none is.
"""

from std.math import max, min
from create.math import Point, Vector
from .bezier import Bezier
from .rectangle import Rectangle


def _locate(segments: Int, t: Float64) -> Tuple[Int, Float64]:
    """Which of `segments` equal shares of 0..1 the clamped `t` falls in, and
    how far through that share: the stretch and its own `t`."""
    var scaled = max(0.0, min(1.0, t)) * Float64(segments)
    var i = min(Int(scaled), segments - 1)
    return (i, scaled - Float64(i))


def _chain_at(curves: List[Bezier], t: Float64) -> Point:
    """The point at `t`, clamped to 0..1, each curve taking an equal share
    of it."""
    var located = _locate(len(curves), t)
    return curves[located[0]].at(located[1])


def _chain_tangent(curves: List[Bezier], t: Float64) -> Vector:
    """The derivative with respect to `t` at `t`, clamped to 0..1. A joint
    belongs to the curve that starts there."""
    var located = _locate(len(curves), t)
    # Each curve runs its own 0..1 in 1/n of the chain's `t`.
    return curves[located[0]].tangent(located[1]) * Float64(len(curves))


def _chain_length(curves: List[Bezier]) -> Float64:
    """Each curve's `Bezier.length`, summed."""
    var total = 0.0
    for c in curves:
        total += c.length()
    return total


def _chain_at_distance(curves: List[Bezier], distance: Float64) -> Point:
    """The point `distance` along the chain from its start, clamped to its
    ends."""
    if distance <= 0.0:
        return curves[0].start
    var remaining = distance
    for c in curves:
        var length = c.length()
        if remaining <= length:
            return c.at_distance(remaining)
        remaining -= length
    return curves[len(curves) - 1].end


def _chain_bounds(curves: List[Bezier]) -> Rectangle:
    """The tightest axis-aligned rectangle around every curve."""
    var box = curves[0].bounds()
    var lo = Point(
        box.position.x - box.width / 2.0, box.position.y - box.height / 2.0
    )
    var hi = Point(
        box.position.x + box.width / 2.0, box.position.y + box.height / 2.0
    )
    for i in range(1, len(curves)):
        box = curves[i].bounds()
        lo = Point(
            min(lo.x, box.position.x - box.width / 2.0),
            min(lo.y, box.position.y - box.height / 2.0),
        )
        hi = Point(
            max(hi.x, box.position.x + box.width / 2.0),
            max(hi.y, box.position.y + box.height / 2.0),
        )
    return Rectangle(
        Point((lo.x + hi.x) / 2.0, (lo.y + hi.y) / 2.0),
        hi.x - lo.x,
        hi.y - lo.y,
    )


def _chain_flatten(curves: List[Bezier], tolerance: Float64) -> List[Point]:
    """Each curve's `Bezier.to_points`, joined without repeating the point
    where one curve meets the next; no points for no curves."""
    var points = List[Point]()
    for c in curves:
        var part = c.to_points(tolerance=tolerance)
        var first = 0 if len(points) == 0 else 1
        for i in range(first, len(part)):
            points.append(part[i])
    return points^


def _chain_closest_point(curves: List[Bezier], p: Point) -> Point:
    """The nearest of each curve's `Bezier.closest_point`."""
    var best = curves[0].closest_point(p)
    var best_distance = best.distance_squared(p)
    for i in range(1, len(curves)):
        var q = curves[i].closest_point(p)
        var d = q.distance_squared(p)
        if d < best_distance:
            best = q
            best_distance = d
    return best


def _chain_center(curves: List[Bezier]) -> Optional[Point]:
    """The centroid of the chain as a thin wire, each curve weighed by its
    length, as `Bezier.center` describes; `None` for a chain of no length,
    whose caller decides its centre."""
    var total = 0.0
    var weighed = Vector.ZERO
    for c in curves:
        var piece = c._integral[moment=True](1.0)
        total += piece[0]
        weighed = weighed + piece[1]
    if total > 0.0:
        return Point(weighed * (1.0 / total))
    return None
