"""The Caps page: one column each for `BUTT`, `ROUND` and `SQUARE`, on a
thick line and arc, then on a dashed line, whose every dash takes the cap,
and a line of no length. A thin guide marks the true end points."""

from create import *
from look import GUIDE, STROKE, column, row, title

comptime HALF_LENGTH = 110.0
"""Half of how long each line is."""
comptime THICKNESS = 28.0
"""How thick the line and the arc are: thick enough to show their ends."""
comptime DASH_THICKNESS = 14.0
comptime DASH = StrokeDash(18, 22)


def cap_name(cap: StrokeCap) -> String:
    if cap == StrokeCap.ROUND:
        return "ROUND"
    if cap == StrokeCap.SQUARE:
        return "SQUARE"
    return "BUTT"


def draw_caps(mut canvas: Canvas) raises:
    var caps: List[StrokeCap] = [
        StrokeCap.BUTT,
        StrokeCap.ROUND,
        StrokeCap.SQUARE,
    ]
    for i in range(3):
        var x = column(i)
        title(canvas, i, "StrokeCap." + cap_name(caps[i]))

        # The same line and arc ended three ways. The guide runs between
        # the true end points.
        var y = row(0)
        var start = Point(x - HALF_LENGTH, y + 45)
        var end = Point(x + HALF_LENGTH, y + 45)
        var arc_center = Point(x, y + 75)
        with canvas.style(
            stroke=STROKE, stroke_thickness=THICKNESS, stroke_cap=caps[i]
        ):
            canvas.line(start, end)
            canvas.arc(arc_center, 110, 1.25 * PI, 0.5 * PI)
        with canvas.style(stroke=GUIDE, stroke_thickness=1):
            canvas.line(start, end)
            canvas.arc(arc_center, 110, 1.25 * PI, 0.5 * PI)

        # A dashed line, and a line of no length: a round dot, a square
        # or nothing.
        y = row(1)
        start = Point(x - HALF_LENGTH, y + 20)
        end = Point(x + HALF_LENGTH, y + 20)
        var dot = Point(x, y - 30)
        with canvas.style(
            stroke=STROKE,
            stroke_thickness=DASH_THICKNESS,
            stroke_cap=caps[i],
            stroke_dash=DASH,
        ):
            canvas.line(start, end)
        with canvas.style(
            stroke=STROKE, stroke_thickness=THICKNESS, stroke_cap=caps[i]
        ):
            canvas.line(dot, dot)
        with canvas.style(stroke=GUIDE, stroke_thickness=1):
            canvas.line(start, end)
            canvas.line(dot - Vector(6, 0), dot + Vector(6, 0))
            canvas.line(dot - Vector(0, 6), dot + Vector(0, 6))
