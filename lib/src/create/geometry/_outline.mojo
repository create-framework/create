"""Internal: an outline of straight lines and curves, as `Path` and `Shape`
keep one: its start and its pieces, each starting where the last ends, and
how each kind of piece is made."""

from create.math import Point, Transform
from .arc import Arc
from .bezier import Bezier


struct _Segment(Copyable, Equatable, ImplicitlyCopyable, Movable):
    """One piece of an outline, as the cubic Bézier it is: a straight one
    has its controls at its thirds, so it traces the line at an even speed,
    and `straight` says so, so it flattens to its end alone and prints as
    `line_to`."""

    var curve: Bezier
    var straight: Bool

    def __init__(out self, curve: Bezier, straight: Bool):
        self.curve = curve
        self.straight = straight

    def __eq__(self, other: _Segment) -> Bool:
        return self.curve == other.curve and self.straight == other.straight

    def __ne__(self, other: _Segment) -> Bool:
        return not (self == other)


def _line(start: Point, end: Point) -> _Segment:
    """The straight piece from `start` to `end`."""
    return _Segment(
        Bezier(
            start, start.lerp(end, 1.0 / 3.0), start.lerp(end, 2.0 / 3.0), end
        ),
        True,
    )


def _quadratic(start: Point, control: Point, end: Point) -> _Segment:
    """The quadratic Bézier from `start` to `end`, pulled towards `control`,
    as the cubic that traces the same curve."""
    return _Segment(
        Bezier(
            start,
            start + (control - start) * (2.0 / 3.0),
            end + (control - end) * (2.0 / 3.0),
            end,
        ),
        False,
    )


def _arc(start: Point, center: Point, sweep_angle: Float64) -> List[_Segment]:
    """The arc from `start` round the circle about `center` through it, by
    `sweep_angle` radians, as the Béziers `Arc.to_beziers` makes: none for a
    `start` at `center` or a sweep of 0."""
    var arc = Arc(
        center, start.distance(center), (start - center).angle(), sweep_angle
    )
    var pieces = List[_Segment]()
    var first = start
    for curve in arc.to_beziers():
        # Each starts exactly where the last ended, which `cos` and `sin`
        # would miss by a rounding error.
        pieces.append(
            _Segment(
                Bezier(first, curve.control1, curve.control2, curve.end), False
            )
        )
        first = curve.end
    return pieces^


struct _Outline(Copyable, Equatable, Movable):
    """An outline: its first point and the pieces after it, each starting
    where the last ends. A `Shape` closes it with a straight edge from the
    last piece's end back to `start`; a `Path` leaves it open."""

    var start: Point
    var segments: List[_Segment]

    def __init__(out self, start: Point):
        self.start = start
        self.segments = List[_Segment]()

    def __eq__(self, other: _Outline) -> Bool:
        return self.start == other.start and self.segments == other.segments

    def __ne__(self, other: _Outline) -> Bool:
        return not (self == other)

    def end(self) -> Point:
        """Where the next piece starts."""
        if len(self.segments) == 0:
            return self.start
        return self.segments[len(self.segments) - 1].curve.end

    def to_beziers(self) -> List[Bezier]:
        """Its pieces' curves, in order."""
        var curves = List[Bezier](capacity=len(self.segments))
        for segment in self.segments:
            curves.append(segment.curve)
        return curves^

    def mapped(self, t: Transform) -> Self:
        """Every point mapped by `t`, which keeps straight lines straight."""
        var outline = self.copy()
        outline.start = t.apply(outline.start)
        for ref segment in outline.segments:
            ref c = segment.curve
            c = Bezier(
                t.apply(c.start),
                t.apply(c.control1),
                t.apply(c.control2),
                t.apply(c.end),
            )
        return outline^

    def write_pieces[W: Writer](self, mut writer: W):
        """Its pieces as the calls that add them: `.line_to(…)` for a
        straight one and `.bezier_to(…)` for a curve."""
        for segment in self.segments:
            if segment.straight:
                writer.write(".line_to(", segment.curve.end, ")")
            else:
                writer.write(
                    ".bezier_to(",
                    segment.curve.control1,
                    ", ",
                    segment.curve.control2,
                    ", ",
                    segment.curve.end,
                    ")",
                )
