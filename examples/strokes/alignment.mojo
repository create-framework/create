"""The Alignment page: one column each for `INSIDE`, `CENTER` and
`OUTSIDE`, on a rectangle, a rounded triangle and a star, and on a row of
squares that touch, whose translucent strokes overlap once they leave the
squares. A thin guide marks each shape's true edge."""

from create import *
from look import FILL, GUIDE, STROKE, column, row, title

comptime SIZE = 90.0
"""How big each shape is."""
comptime SPACING = 120.0
"""How far apart the shapes stand."""
comptime THICKNESS = 12.0
comptime TILE = 70.0
"""How big each of the touching squares is."""
comptime TILES = 3


def alignment_name(alignment: StrokeAlign) -> String:
    if alignment == StrokeAlign.CENTER:
        return "CENTER"
    if alignment == StrokeAlign.OUTSIDE:
        return "OUTSIDE"
    return "INSIDE"


def draw_alignment(mut canvas: Canvas) raises:
    var alignments: List[StrokeAlign] = [
        StrokeAlign.INSIDE,
        StrokeAlign.CENTER,
        StrokeAlign.OUTSIDE,
    ]
    var half = SIZE / 2
    var y = row(0)
    for i in range(3):
        var x = column(i)
        title(canvas, i, "StrokeAlign." + alignment_name(alignments[i]))

        var rectangle = Rectangle((x - SPACING, y), SIZE, SIZE)
        var triangle = Triangle(
            (x - half, y - half),
            (x + half, y - half),
            (x, y + half),
            corner_radius=10,
        )
        var star = Polygon.star((x + SPACING, y), half + 5, 22, 5)
        with canvas.style(
            fill=FILL,
            stroke=STROKE,
            stroke_thickness=THICKNESS,
            stroke_alignment=alignments[i],
        ):
            canvas.draw(rectangle)
            canvas.draw(triangle)
            canvas.draw(star)
        with canvas.style(stroke=GUIDE, stroke_thickness=1, fill_enabled=False):
            canvas.draw(rectangle)
            canvas.draw(triangle)
            canvas.draw(star)

        # Squares side by side, each edge on the next one's.
        var tiles = List[Rectangle]()
        for k in range(TILES):
            var offset = (Float64(k) - Float64(TILES - 1) / 2) * TILE
            tiles.append(Rectangle((x + offset, row(1)), TILE, TILE))
        with canvas.style(
            fill=FILL,
            stroke=STROKE,
            stroke_thickness=THICKNESS,
            stroke_alignment=alignments[i],
        ):
            for tile in tiles:
                canvas.draw(tile)
        with canvas.style(stroke=GUIDE, stroke_thickness=1, fill_enabled=False):
            for tile in tiles:
                canvas.draw(tile)
