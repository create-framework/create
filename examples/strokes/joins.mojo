"""The Joins page: one column each for `MITER`, `ROUND` and `BEVEL`, on a
wedge and a star with the stroke centred on their edges, the wedge's
mitre turning into a bevel once its tip is sharper than about 29°, and on
an L stroked inside its edge beside a square's spread shadow, which show
the join only where it turns them. A thin guide marks the true geometry."""

from create import *
from look import FILL, GUIDE, STROKE, column, row, title

comptime SIZE = 90.0
"""How big each shape is."""
comptime SPACING = 90.0
"""How far either side of its column each shape in a pair stands."""
comptime ARM = 54.0
"""How wide each arm of the L is."""
comptime THICKNESS = 16.0
"""How thick every stroke is: thick enough to show its corners."""

comptime NARROWEST = radians(15)
comptime WIDEST = radians(80)
"""The wedge's tip angle swings between these."""
comptime SWING_SPEED = 0.8
"""How fast the wedge narrows and widens, in radians of its swing a
second."""

comptime SHADOW = Color(0, 0, 0, 200)
comptime SPREAD = 10.0
comptime SHADOW_OFFSET = Vector(14, -14)


def join_name(join: StrokeJoin) -> String:
    if join == StrokeJoin.ROUND:
        return "ROUND"
    if join == StrokeJoin.BEVEL:
        return "BEVEL"
    return "MITER"


def draw_joins(mut canvas: Canvas, elapsed: Float64) raises:
    var joins: List[StrokeJoin] = [
        StrokeJoin.MITER,
        StrokeJoin.ROUND,
        StrokeJoin.BEVEL,
    ]
    var half = SIZE / 2
    var swing = (sin(elapsed * SWING_SPEED) + 1) / 2
    var tip = lerp(NARROWEST, WIDEST, swing)

    for i in range(3):
        var x = column(i)
        title(canvas, i, "StrokeJoin." + join_name(joins[i]))

        # A wedge whose tip narrows and widens beside a star, the stroke
        # centred on their edges.
        var y = row(0)
        var spread = SIZE * tan(tip / 2)
        var wedge = Triangle(
            (x - SPACING - spread, y - half),
            (x - SPACING + spread, y - half),
            (x - SPACING, y + half),
        )
        var star = Polygon.star((x + SPACING, y), half + 5, 26, 5)
        with canvas.style(
            fill=FILL,
            stroke=STROKE,
            stroke_thickness=THICKNESS,
            stroke_alignment=StrokeAlign.CENTER,
            stroke_join=joins[i],
        ):
            canvas.draw(wedge)
            canvas.draw(star)
        with canvas.style(stroke=GUIDE, stroke_thickness=1, fill_enabled=False):
            canvas.draw(wedge)
            canvas.draw(star)

        # An L stroked inside its edge, so its outer corners stay sharp and
        # only its notch turns, and a square whose spread shadow grows its
        # corners as the join turns them.
        y = row(1)
        var corner = Point(x - SPACING - half, y - half)
        var l_shape = Polygon(
            corner,
            corner + Vector(SIZE, 0),
            corner + Vector(SIZE, ARM),
            corner + Vector(ARM, ARM),
            corner + Vector(ARM, SIZE),
            corner + Vector(0, SIZE),
        )
        var square = Rectangle((x + SPACING, y), SIZE * 0.7, SIZE * 0.7)
        with canvas.style(
            fill=FILL,
            stroke=STROKE,
            stroke_thickness=THICKNESS,
            stroke_join=joins[i],
        ):
            canvas.draw(l_shape)
        with canvas.style(
            fill=FILL,
            stroke_enabled=False,
            stroke_join=joins[i],
            shadow=SHADOW,
            shadow_offset=SHADOW_OFFSET,
            shadow_blur=0,
            shadow_spread=SPREAD,
        ):
            canvas.draw(square)
        with canvas.style(stroke=GUIDE, stroke_thickness=1, fill_enabled=False):
            canvas.draw(l_shape)
