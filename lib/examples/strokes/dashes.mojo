"""The Dashes page: a preset sized by the thickness, round dots, and exact
lengths marching round as their offset grows, each on a rounded rectangle
and a circle, then on an open arc and a line, where a preset puts a dash
at each end."""

from create import *
from look import FILL, GUIDE, STROKE, column, row, title

comptime THICKNESS = 8.0
comptime MARCH_SPEED = 40.0
"""How fast the last pattern marches round, in units a second."""


def draw_dashes(mut canvas: Canvas, elapsed: Float64) raises:
    var dashes: List[StrokeDash] = [
        StrokeDash.DASHED,
        StrokeDash.DOTTED,
        StrokeDash(24, 10, 4, 10).with(offset=elapsed * MARCH_SPEED),
    ]
    var names: List[String] = [
        "StrokeDash.DASHED",
        "StrokeDash.DOTTED",
        "StrokeDash(24, 10, 4, 10)",
    ]
    var y = row(0)
    for i in range(3):
        var x = column(i)
        title(canvas, i, names[i])
        with canvas.style(
            fill=FILL,
            stroke=STROKE,
            stroke_thickness=THICKNESS,
            stroke_dash=dashes[i],
            stroke_cap=StrokeCap.ROUND if i == 2 else StrokeCap.BUTT,
        ):
            canvas.rectangle((x - 55, y), 120, 80, corner_radius=14)
            canvas.circle((x + 75, y), 40)

        # An arc and a line, open, so a fitted pattern ends in a dash.
        var start = Point(x - 110, row(1) - 70)
        var end = Point(x + 110, row(1) - 70)
        var arc_center = Point(x, row(1) - 40)
        with canvas.style(
            stroke=STROKE,
            stroke_thickness=THICKNESS,
            stroke_dash=dashes[i],
            stroke_cap=StrokeCap.ROUND if i == 2 else StrokeCap.BUTT,
        ):
            canvas.arc(arc_center, 110, 0, PI)
            canvas.line(start, end)
        with canvas.style(stroke=GUIDE, stroke_thickness=1):
            canvas.line(start - Vector(0, 12), start + Vector(0, 12))
            canvas.line(end - Vector(0, 12), end + Vector(0, 12))
