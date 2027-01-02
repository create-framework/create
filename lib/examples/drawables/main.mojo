"""A program's own type drawn with `canvas.draw` in a style, like any shape.

`Rocket` is built from shapes, a `Capsule`, a nose, and two fins, and is
`Drawable`: its `draw` draws those parts, and nothing else. It sets no
colour, so each rocket below takes the style given to its `canvas.draw`, as a
`Circle` would: a fill, an outline, or both. To draw it in the current style,
`rocket.draw(canvas)` is enough. It knows nothing of where it is drawn either:
each is drawn around the origin, inside a transform that places it and rocks
it.
"""

from create import *

comptime CAPTION = ColorRole.ON_SURFACE_VARIANT
comptime TITLE = ColorRole.ON_SURFACE
comptime WINDOW = ColorRole.ON_SURFACE

comptime SPACING = 260.0
"""How far apart the rockets stand, in design units."""
comptime BOB = 12.0
"""How far each rocket rises and falls, in design units."""
comptime TILT = 0.15
"""How far each rocket rocks either way, in radians."""


struct Drawables(Program):
    var rocket: Rocket
    var styles: List[Style]

    def __init__(out self, mut app: App, mut canvas: Canvas):
        self.rocket = Rocket()
        self.styles = [
            Style(fill=Color.RED, stroke_enabled=False),
            Style(
                fill_enabled=False,
                stroke=Color.BLUE,
                stroke_thickness=4,
                stroke_alignment=StrokeAlign.CENTER,
            ),
            Style(
                fill=Color.YELLOW,
                stroke=ColorRole.BACKGROUND,
                stroke_thickness=4,
                stroke_alignment=StrokeAlign.CENTER,
            ),
        ]

    def update(mut self, mut app: App, mut canvas: Canvas):
        for i in range(3):
            # Each rocket rocks a little out of step with the last.
            var phase = app.time.elapsed * 2 + Float64(i) * 1.3
            var place = Transform(
                translation=Vector(Float64(i - 1) * SPACING, BOB * sin(phase)),
                rotation=TILT * sin(phase * 0.7),
            )
            with canvas.transform(place):
                canvas.draw(self.rocket, style=self.styles[i])

                # A part in a colour of its own is drawn on its own, after.
                with canvas.style(fill=WINDOW, stroke_enabled=False):
                    canvas.circle((0, 5), 12)

        with canvas.style(
            text_color=TITLE, font_size=30, text_alignment=TextAlign.TOP
        ):
            canvas.text(
                "canvas.draw(rocket, style=...)", (0, canvas.top() - 36)
            )

        with canvas.style(text_color=CAPTION, font_size=18):
            var y = canvas.bottom() + 60
            canvas.text("a fill", (-SPACING, y))
            canvas.text("an outline", (0, y))
            canvas.text("both", (SPACING, y))


struct Rocket(Copyable, Drawable, Movable):
    var body: Capsule
    var nose: Triangle
    var left_fin: Triangle
    var right_fin: Triangle

    def __init__(out self):
        self.body = Capsule((0, -60), (0, 20), 30)
        self.nose = Triangle((-30, 20), (30, 20), (0, 100))
        self.left_fin = Triangle((-30, -45), (-30, -100), (-70, -90))
        self.right_fin = Triangle((30, -45), (30, -100), (70, -90))

    def draw(self, mut canvas: Canvas):
        # Each part is a shape of its own, all in the same style: so an
        # outline goes round every part, even where two overlap. The fins'
        # inner edges line up with the body's sides, so a centred outline
        # draws the edge they share as one line.
        canvas.draw(self.nose)
        canvas.draw(self.left_fin)
        canvas.draw(self.right_fin)
        canvas.draw(self.body)


def main() raises:
    run[Drawables](width=900, height=500)
