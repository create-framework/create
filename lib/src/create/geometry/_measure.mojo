"""The area and centre of a region of several loops, which may cross each
other and lie on each other.

A sweep goes over the region and stops wherever an edge begins or ends.
Between two stops the edges only run side by side, or cross, so cutting there
at each crossing too leaves slices with straight sides, in which the edges
keep one order. Going through a slice's edges in that order, the fill rule
says which gaps between them are inside, and each run of inside is a
trapezoid.

Edges lying on each other have a gap of no width between them, so it matters
neither how many there are nor, where rounding has left them slightly apart,
which of them comes first: a wrong order costs only the width of the gap. So
the points are read as they are, with no grid to snap them to, and a region
much thinner than it is long keeps its area.
"""

from std.math import isfinite, max, min, nan
from create.math import Point, Vector
from ._rings import _COORDINATE_ROUNDING, _Rings, _inside
from ._shared import _swapped


struct _Measure(ImplicitlyCopyable, Movable):
    """How much a region encloses, and where that is centred."""

    var area: Float64
    var moment: Vector
    """The sum over the area of how far each part of it is from `origin`."""
    var origin: Point
    var rounding: Float64
    """The most area that rounding the points could make of none."""

    def __init__(out self, origin: Point):
        self.area = 0.0
        self.moment = Vector(0.0, 0.0)
        self.origin = origin
        self.rounding = 0.0

    def center(self) -> Optional[Point]:
        """The centroid, or none for a region with no area: none beyond what
        rounding could make of points in a line."""
        if self.area <= self.rounding:
            return None
        return self.origin + self.moment * (1.0 / self.area)


struct _Strand(ImplicitlyCopyable, Movable):
    """An edge as the sweep reads it, y being the way it goes: from `low` up
    to `high`, and its x at the start and at the end of the slice between two
    stops."""

    var low: Point
    var high: Point
    var winding: Int
    """1 where the region's edge runs up, and -1 where it runs down."""
    var start: Float64
    var end: Float64

    def __init__(out self, start: Point, end: Point):
        """The edge from `start` to `end`, which differ in y."""
        var up = start.y < end.y
        self.low = start if up else end
        self.high = end if up else start
        self.winding = 1 if up else -1
        self.start = self.low.x
        self.end = self.low.x

    def x_at(self, y: Float64) -> Float64:
        """Its x at `y`, exactly at its ends."""
        if y >= self.high.y:
            return self.high.x
        var t = (y - self.low.y) / (self.high.y - self.low.y)
        return self.low.x + (self.high.x - self.low.x) * t

    def x_along(self, t: Float64) -> Float64:
        """Its x a fraction `t` of the way through the slice."""
        return self.start + (self.end - self.start) * t


def _measure(region: _Rings) -> _Measure:
    """The area and centre of what `region` encloses by its rule; not a
    number where one of its points is not finite."""
    if len(region.points) == 0:
        return _Measure(Point(0.0, 0.0))
    var lo = region.points[0]
    var hi = lo
    for p in region.points:
        if not (isfinite(p.x) and isfinite(p.y)):
            var unknown = _Measure(Point(0.0, 0.0))
            unknown.area = nan[DType.float64]()
            return unknown
        lo = Point(min(lo.x, p.x), min(lo.y, p.y))
        hi = Point(max(hi.x, p.x), max(hi.y, p.y))

    # Sweep along the longer side, so a row of outlines is read a few edges at
    # a time whichever way it runs. Points are measured from the corner of the
    # box round them, so their distance from the origin adds no rounding.
    var swap = hi.x - lo.x > hi.y - lo.y
    var strands = List[_Strand](capacity=len(region.points))
    var stops = List[Float64](capacity=2 * len(region.points))
    var length = 0.0
    for i in range(len(region.points)):
        var e = region._edge(i)
        length += e.start.distance(e.end)
        var start = Point(e.start.x - lo.x, e.start.y - lo.y)
        var end = Point(e.end.x - lo.x, e.end.y - lo.y)
        if swap:
            start = _swapped(start)
            end = _swapped(end)
        if start.y == end.y:
            continue
        strands.append(_Strand(start, end))
        stops.append(start.y)
        stops.append(end.y)
    # Edges beginning at one stop are taken up in order across it, which
    # leaves `_sort_along` little to do.
    sort(
        strands,
        lambda (a, b): a.low.y < b.low.y
        or (a.low.y == b.low.y and a.low.x < b.low.x),
    )
    sort(stops)

    var measure = _Measure(lo)
    var active = List[_Strand]()
    var next = 0
    for k in range(1, len(stops)):
        var y = stops[k - 1]
        var y_end = stops[k]
        if y == y_end:
            continue
        var kept = 0
        for i in range(len(active)):
            if active[i].high.y > y:
                active[kept] = active[i]
                active[kept].start = active[i].end
                kept += 1
        while len(active) > kept:
            _ = active.pop()
        while next < len(strands) and strands[next].low.y == y:
            active.append(strands[next])
            next += 1
        for ref strand in active:
            strand.end = strand.x_at(y_end)
        _add_slice(measure, active, region, y, y_end)

    if swap:
        measure.moment = Vector(measure.moment.y, measure.moment.x)
    var largest = max(max(abs(lo.x), abs(lo.y)), max(abs(hi.x), abs(hi.y)))
    measure.rounding = _COORDINATE_ROUNDING * largest * length / 2.0
    return measure


def _add_slice(
    mut measure: _Measure,
    mut active: List[_Strand],
    region: _Rings,
    y: Float64,
    y_end: Float64,
):
    """Add to `measure` what `region` encloses from `y` to `y_end`, two stops
    of the sweep, between which the edges `active` run."""
    var height = y_end - y
    var cuts = _crossings(active)
    cuts.append(1.0)
    var t = 0.0
    for t_end in cuts:
        if t_end <= t:
            continue
        # No edges cross from `t` to `t_end`, so they are in order all the way
        # as they are in the middle, where none of them meet.
        _sort_along(active, (t + t_end) / 2.0)
        var winding = 0
        var left = 0
        for i in range(len(active)):
            var was_inside = _inside(region, winding)
            winding += active[i].winding
            var is_inside = _inside(region, winding)
            if is_inside and not was_inside:
                left = i
            elif was_inside and not is_inside:
                _add_trapezoid(
                    measure,
                    active[left],
                    active[i],
                    t,
                    t_end,
                    y + height * t,
                    height * (t_end - t),
                )
        t = t_end


def _add_trapezoid(
    mut measure: _Measure,
    left: _Strand,
    right: _Strand,
    t: Float64,
    t_end: Float64,
    y: Float64,
    height: Float64,
):
    """Add to `measure` the room between `left` and `right` from `t` to
    `t_end` of the slice, which is from `y` to `height` above it."""
    var width = right.x_along(t) - left.x_along(t)
    var width_end = right.x_along(t_end) - left.x_along(t_end)
    var middle = left.x_along(t) + width / 2.0
    var middle_end = left.x_along(t_end) + width_end / 2.0
    var area = height * (width + width_end) / 2.0
    measure.area += area
    # The integrals of the width times the middle, and of the width times y,
    # each of them straight from one end to the other.
    measure.moment += Vector(
        height
        * (
            width * (2.0 * middle + middle_end)
            + width_end * (middle + 2.0 * middle_end)
        )
        / 6.0,
        y * area + height * height * (width + 2.0 * width_end) / 6.0,
    )


def _crossings(mut active: List[_Strand]) -> List[Float64]:
    """How far through the slice edges of `active` cross, as fractions in
    order; it leaves them in order across the slice's end."""
    _sort_along(active, 0.0)
    # Sorting them by where they end swaps just the pairs that cross.
    var crossings = List[Float64]()
    for i in range(1, len(active)):
        var strand = active[i]
        var k = i
        while k > 0 and active[k - 1].end > strand.end:
            var gap = strand.start - active[k - 1].start
            var gap_end = active[k - 1].end - strand.end
            if gap > 0.0:
                crossings.append(gap / (gap + gap_end))
            active[k] = active[k - 1]
            k -= 1
        active[k] = strand
    sort(crossings)
    return crossings^


def _sort_along(mut active: List[_Strand], t: Float64):
    """Put `active` in order across the slice, a fraction `t` of the way
    through it. An insertion sort: they are nearly in order already."""
    for i in range(1, len(active)):
        var strand = active[i]
        var x = strand.x_along(t)
        var k = i
        while k > 0 and active[k - 1].x_along(t) > x:
            active[k] = active[k - 1]
            k -= 1
        active[k] = strand
