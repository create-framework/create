"""Pictures: a `Picture` in each `Scaling`, side by side, in boxes that slowly
change shape from wide to tall and back.

The image is a small landscape with a round sun, drawn on an offscreen
canvas. `Scaling.FIT` shows all of it at its own proportions, `COVER` fills
the box and cuts off the rest, `STRETCH` fills the box and squashes the sun
into an oval, and `OFF` keeps the image at its own size.

Click a tab to choose the pictures' `alignment`: where the image goes in the
room a box leaves, and which part of it `COVER` keeps.
"""

from create import *

comptime COLORS = ColorScheme.dark()
comptime BACKGROUND = COLORS.background
comptime TEXT = COLORS.on_background
comptime OUTLINE = Style(
    fill_enabled=False, stroke=COLORS.outline, stroke_thickness=1
)
"""The box each picture is placed in, drawn so the room left shows."""

comptime IMAGE_WIDTH = 160
comptime IMAGE_HEIGHT = 90
comptime LONG_SIDE = 220.0
"""A box's width when it is widest, and its height when it is tallest."""
comptime SHORT_SIDE = 90.0
comptime SWING_SPEED = 0.8
"""How fast the boxes change shape, in radians per second."""


struct Pictures(Program):
    var pictures: List[Picture]
    var tabs: Tabs

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        # The landscape: sky, a sun, a hill, and a frame round its edge, so
        # a cut edge shows.
        var painting = Canvas(IMAGE_WIDTH, IMAGE_HEIGHT)
        painting.background(Color.BLUE)
        painting.disable_stroke()
        painting.fill(Color.YELLOW)
        painting.draw(Circle((35, 15), 18))
        painting.fill(Color.GREEN)
        painting.draw(Ellipse((-30, -45), 160, 70))
        painting.disable_fill()
        painting.stroke(Color.RED, 4)
        painting.draw(Rectangle((0, 0), IMAGE_WIDTH, IMAGE_HEIGHT))
        var landscape = painting.snapshot()

        self.pictures = List[Picture]()
        for scaling in [
            Scaling.FIT,
            Scaling.COVER,
            Scaling.STRETCH,
            Scaling.OFF,
        ]:
            self.pictures.append(Picture(landscape, scaling=scaling))

        self.tabs = Tabs(
            ["Top left", "Centre", "Bottom right"],
            Rectangle((0, canvas.top() - 50), 420, 40),
            selected=1,
        )

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(BACKGROUND)

        self.tabs.update(app, canvas)
        canvas.draw(self.tabs)
        var alignments = [Align.TOP_LEFT, Align.CENTER, Align.BOTTOM_RIGHT]
        var alignment = alignments[self.tabs.selected]

        # The boxes swing from wide to tall and back, all together.
        var t = 0.5 + 0.5 * sin(app.time.elapsed * SWING_SPEED)
        var width = lerp(LONG_SIDE, SHORT_SIDE, t)
        var height = lerp(SHORT_SIDE, LONG_SIDE, t)

        # Each picture in a column of its own, its name beneath it.
        var column_width = canvas.width() / Float64(len(self.pictures))
        for i in range(len(self.pictures)):
            var x = canvas.left() + column_width * (Float64(i) + 0.5)
            var box = Rectangle((x, 0), width, height)
            self.pictures[i].rect = box
            self.pictures[i].alignment = alignment
            self.pictures[i].update(app, canvas)
            canvas.draw(self.pictures[i])
            canvas.draw(box, style=OUTLINE)
            with canvas.style(text_color=TEXT, text_alignment=Align.CENTER):
                canvas.text(
                    String(self.pictures[i].scaling),
                    (x, -LONG_SIDE / 2 - 40),
                )


def main() raises:
    run[Pictures](width=960, height=560)
