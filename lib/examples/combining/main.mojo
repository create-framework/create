"""Combining shapes: one shape, built up from circles at the mouse and cut
down by them.

Left click merges a circle into the shape, and Shift and left click xors one
with it, cutting out the part they share. Right click subtracts a circle;
the part it would take is filled in magenta under the mouse, and each cut's
size is measured by clipping the shape to the circle. The scroll wheel makes
the circle larger or smaller, and C clears the shape.
"""

from create import *

comptime FILL = Color.CYAN
comptime OUTLINE = Color.BLUE
comptime BRUSH = Color.MAGENTA

comptime BRUSH_RADIUS = 60.0
comptime SMALLEST_BRUSH = 10.0
comptime LARGEST_BRUSH = 300.0
comptime GROWTH_PER_NOTCH = 1.1
comptime OUTLINE_THICKNESS = 3.0


struct Combining(Program):
    var shape: Shape
    var area: Float64
    """The shape's area, worked out when it changes rather than every
    frame."""
    var last_cut: Float64
    """How much the last cut took away, in square units."""
    var radius: Float64
    """The brush's radius, which the scroll wheel changes."""

    def __init__(out self, mut app: App, mut canvas: Canvas):
        self.shape = Shape()
        self.area = 0
        self.last_cut = 0
        self.radius = BRUSH_RADIUS

    def update(mut self, mut app: App, mut canvas: Canvas):
        # Each notch of the wheel grows the brush, or shrinks it, by a tenth.
        self.radius *= GROWTH_PER_NOTCH**app.input.mouse_wheel.y
        self.radius = min(max(self.radius, SMALLEST_BRUSH), LARGEST_BRUSH)
        var brush = Circle(app.input.mouse_position, self.radius)

        # Combine only on a click, and keep the result: combining costs
        # far more than drawing. So does measuring the area.
        var changed = True
        if app.input.just_pressed(Mouse.LEFT):
            if app.input.is_pressed(Key.SHIFT):
                self.shape = self.shape.xor(brush)
            else:
                self.shape = self.shape.merge(brush)
        elif app.input.just_pressed(Mouse.RIGHT):
            self.last_cut = self.shape.clip(brush).area()
            self.shape = self.shape.subtract(brush)
        elif app.input.just_pressed(Key.C):
            self.shape = Shape()
            self.last_cut = 0
        else:
            changed = False
        if changed:
            self.area = self.shape.area()

        with canvas.style(
            fill=FILL, stroke=OUTLINE, stroke_thickness=OUTLINE_THICKNESS
        ):
            canvas.draw(self.shape)

        # What a right click here would take: the brush, drawn only inside
        # the shape.
        with canvas.clip(self.shape):
            with canvas.style(fill=BRUSH, stroke_enabled=False):
                canvas.draw(brush)
        with canvas.style(fill_enabled=False, stroke=BRUSH, stroke_thickness=2):
            canvas.draw(brush)

        canvas.text(
            (
                "Left click merges a circle, Shift and left click xors one,"
                " right click subtracts one. Scroll to resize, C"
                " clears."
            ),
            (0, canvas.top() - 40),
        )
        canvas.text(
            String(
                "Area: ",
                Int(self.area),
                " square units. Last cut: ",
                Int(self.last_cut),
            ),
            (0, canvas.top() - 80),
        )


def main() raises:
    run[Combining]()
