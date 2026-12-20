"""Drawings: vector art loaded from an SVG file, drawn at any size.

Move the mouse over an island to name it and outline it, and turn the
scroll wheel to draw the map larger or smaller: it stays sharp at every
size.
"""

from create import *

comptime ISLANDS = ["north", "east", "south"]
comptime OUTLINE = Color.RED
comptime OUTLINE_THICKNESS = 6.0
comptime LABEL_OFFSET = Vector(0, 24)

comptime START_WIDTH = 600.0
comptime SMALLEST = 150.0
comptime LARGEST = 3000.0
comptime GROWTH_PER_NOTCH = 1.1


struct Drawings(Program):
    var map: Drawing
    var width: Float64
    var placed: Drawing
    """The map at `width`, scaled when the width changes rather than every
    frame, so its shapes are where it is drawn."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.map = Drawing.load("islands.svg")
        self.width = START_WIDTH
        self.placed = self.map.scale(
            self.width / self.map.width(), about=(0, 0)
        )

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        # Each notch of the wheel grows the map, or shrinks it, by a tenth.
        if app.input.mouse_wheel.y != 0:
            self.width *= GROWTH_PER_NOTCH**app.input.mouse_wheel.y
            self.width = clamp(self.width, SMALLEST, LARGEST)
            self.placed = self.map.scale(
                self.width / self.map.width(), about=(0, 0)
            )

        canvas.draw(self.placed)

        # Outline the island under the mouse, and name it.
        var mouse = app.input.mouse_position
        for name in materialize[ISLANDS]():
            var island = self.placed[name]
            if not island.contains(mouse):
                continue
            with canvas.style(
                fill_enabled=False,
                stroke=OUTLINE,
                stroke_thickness=OUTLINE_THICKNESS,
            ):
                for shape in island.shapes():
                    canvas.draw(shape)
            canvas.text(name, mouse + LABEL_OFFSET)


def main() raises:
    run[Drawings]()
