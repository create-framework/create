"""Internal: a glyph as the curves its font draws it with, for what draws text
at no particular size, such as an SVG file."""

from create.math import Point


@fieldwise_init
struct _GlyphSegment(ImplicitlyCopyable, Movable):
    """One piece of a glyph's contour: the cubic Bézier from where the piece
    before it ended to `end`. A straight one has its controls at its
    thirds."""

    var control1: Point
    var control2: Point
    var end: Point
    var straight: Bool


struct _GlyphContour(Copyable, Movable):
    """One closed loop of a glyph: where it starts, and its pieces, the last
    of which ends back at `start`."""

    var start: Point
    var segments: List[_GlyphSegment]

    def __init__(out self, start: Point):
        self.start = start
        self.segments = List[_GlyphSegment]()

    def _end(self) -> Point:
        if len(self.segments) == 0:
            return self.start
        return self.segments[len(self.segments) - 1].end

    def _line_to(mut self, end: Point):
        """Add a straight piece, unless it goes nowhere."""
        var start = self._end()
        if start == end:
            return
        self.segments.append(
            _GlyphSegment(
                start.lerp(end, 1.0 / 3.0),
                start.lerp(end, 2.0 / 3.0),
                end,
                straight=True,
            )
        )

    def _quadratic_to(mut self, control: Point, end: Point):
        """Add a quadratic Bézier, as the cubic that traces the same
        curve."""
        var start = self._end()
        self.segments.append(
            _GlyphSegment(
                start + (control - start) * (2.0 / 3.0),
                end + (control - end) * (2.0 / 3.0),
                end,
                straight=False,
            )
        )


struct _GlyphOutline(Copyable, Movable):
    """A glyph's contours and how far it moves the pen, in ems (1 is the font
    size), with the pen at the origin on the baseline and y up. Its inside is
    where the contours wind round a point, by the nonzero rule. A glyph that
    draws nothing, such as a space, has no contours."""

    var contours: List[_GlyphContour]
    var advance: Float64

    def __init__(out self, advance: Float64):
        self.contours = List[_GlyphContour]()
        self.advance = advance


comptime _OFF_CURVE = 0
"""The tag of a quadratic curve's control point, in a tag's low two bits."""
comptime _ON_CURVE = 1
"""The tag of a point the contour goes through."""
comptime _OFF_CURVE_CUBIC = 2
"""The tag of a cubic curve's control point; they come in pairs."""


def _contour(points: List[Point], tags: List[UInt8]) -> _GlyphContour:
    """The closed contour a font writes as `points`, each a point on the
    curve or a control as its tag says. Between two quadratic controls in a
    row lies an unwritten point on the curve, halfway. There must be at least
    one point."""
    var count = len(points)

    def kind(i: Int) {imm} -> Int:
        return Int(tags[i % count]) & 3

    # Start on the curve: at the first point there, or, where every point is
    # a quadratic control, halfway between the last and the first.
    var first = 0
    while first < count and kind(first) != _ON_CURVE:
        first += 1
    var start: Point
    # The points after the start, counted from `first`, wrapping round.
    var remaining: Int
    if first < count:
        start = points[first]
        first += 1
        remaining = count - 1
    else:
        first = 0
        start = points[count - 1].lerp(points[0], 0.5)
        remaining = count

    def point(i: Int) {imm} -> Point:
        """The `i`th point after the start, which follows the last."""
        return points[(first + i) % count] if i < remaining else start

    var contour = _GlyphContour(start)
    var i = 0
    while i < remaining:
        var here = kind(first + i)
        if here == _ON_CURVE:
            contour._line_to(point(i))
            i += 1
        elif here == _OFF_CURVE_CUBIC:
            contour.segments.append(
                _GlyphSegment(
                    point(i), point(i + 1), point(i + 2), straight=False
                )
            )
            i += 3
        else:
            var control = point(i)
            var end = point(i + 1)
            i += 2
            if i <= remaining and kind(first + i - 1) == _OFF_CURVE:
                # The next control starts a curve of its own.
                end = control.lerp(end, 0.5)
                i -= 1
            contour._quadratic_to(control, end)
    contour._line_to(start)
    return contour^
