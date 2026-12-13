"""Paths: lines that mix straight pieces, arcs and curves. Closed, a path is a
shape, which can have holes: a tab whose top is a curve, a ring with a square
hole, and a star that crosses itself, each lit while the mouse is inside it.
Left open, it is a curve: a road with a bump and a bend, and a marker
travelling along it.

F switches the fill rule, which fills the band inside the star's tips or
leaves it hollow. The circle at the mouse turns green while a shape holds all
of it, and blue while it only overlaps one; the road lights up where the
circle meets it.
"""

from create import *

comptime COLORS = ColorScheme.dark()
comptime BACKGROUND = COLORS.background
comptime TEXT = COLORS.on_surface
comptime HOVERED = COLORS.on_surface
comptime CURSOR = COLORS.on_surface
comptime TAB = Color.CYAN
comptime RING = Color.MAGENTA
comptime STAR = Color.YELLOW
comptime ROAD = Color.ORANGE
comptime HELD = Color.GREEN
comptime OVERLAPPING = Color.BLUE

comptime CURSOR_RADIUS = 18.0
comptime STAR_RADIUS = 150.0
comptime STAR_POINTS = 7
comptime MARKER_SPEED = 160.0
"""How fast the marker travels along the road, in units a second."""


def tab(position: Point) -> Shape:
    """A rectangle whose top bulges up into a curve: one outline of three
    straight edges and a Bézier, closed back to its start."""
    return (
        Path(position + Vector(-120, -110))
        .line_to(position + Vector(120, -110))
        .line_to(position + Vector(120, 20))
        .bezier_to(
            position + Vector(120, 170),
            position + Vector(-120, 170),
            position + Vector(-120, 20),
        )
        .close()
    )


def ring(position: Point) -> Shape:
    """A circle with a square added inside it. Under either rule the square
    is a hole, since it runs the other way round."""
    var hole = Path(position + Vector(-55, 55)).lines_to(
        [
            position + Vector(55, 55),
            position + Vector(55, -55),
            position + Vector(-55, -55),
        ]
    )
    return Shape(Circle(position, 150)).add(hole)


def star(position: Point) -> Shape:
    """A star drawn as one outline, joining every third of seven points, so
    its edges cross. The outline winds once round its tips, twice round the
    band inside them and three times round its middle. The even-odd rule
    fills only what it winds round an odd number of times, so the band is
    hollow; the nonzero rule fills all of it."""
    var start = position + Vector.from_angle(TAU / 4, STAR_RADIUS)
    var points = List[Point]()
    for i in range(1, STAR_POINTS):
        var angle = TAU / 4 + TAU * Float64(3 * i) / Float64(STAR_POINTS)
        points.append(position + Vector.from_angle(angle, STAR_RADIUS))
    return Path(start).lines_to(points).close()


def road() -> Path:
    """An open path: a straight, a half-circle bump over the top, another
    straight and an S-bend. Left open, it is stroked with caps at its ends
    and never filled."""
    return (
        Path((-560, -270))
        .line_to((-300, -270))
        .arc_to((-240, -270), -PI)
        .line_to((40, -270))
        .bezier_to((160, -170), (300, -370), (560, -270))
    )


@fieldwise_init
struct App(Program):
    var fill_rule: FillRule
    """How every shape is filled; F switches it."""

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> App:
        return App(FillRule.EVEN_ODD)

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        if context.keyboard.just_pressed(Key.F):
            if self.fill_rule == FillRule.EVEN_ODD:
                self.fill_rule = FillRule.NONZERO
            else:
                self.fill_rule = FillRule.EVEN_ODD

        # Each shape takes the rule chosen with F, whatever it was built with.
        var shapes: List[Shape] = [
            tab(Point(-400, 50)).with(fill_rule=self.fill_rule),
            ring(Point(0, 50)).with(fill_rule=self.fill_rule),
            star(Point(400, 50)).with(fill_rule=self.fill_rule),
        ]
        var colors: List[Color] = [TAB, RING, STAR]
        var mouse = context.mouse.position
        var cursor = Circle(mouse, CURSOR_RADIUS)

        canvas.background(BACKGROUND)

        # A shape is filled by its rule, and stroked along every outline, a
        # hole's included.
        var held = False
        var overlapping = False
        for i in range(len(shapes)):
            ref shape = shapes[i]
            var fill = colors[i].with(alpha=110)
            if shape.contains(mouse):
                fill = HOVERED.with(alpha=150)
            with canvas.style(fill=fill, stroke=colors[i], stroke_thickness=4):
                canvas.draw(shape)

            if shape.contains(cursor):
                held = True
            elif shape.overlaps(cursor):
                overlapping = True

        # The open road is only stroked, however the fill is set, with a
        # round cap at each end and a marker moving along it at a steady
        # speed.
        var path = road()
        var road_color = HOVERED if path.intersects(cursor) else ROAD
        with canvas.style(
            stroke=road_color, stroke_thickness=8, stroke_cap=StrokeCap.ROUND
        ):
            canvas.draw(path)
        var travelled = wrap(context.time.elapsed * MARKER_SPEED, path.length())
        with canvas.style(fill=TEXT, stroke_enabled=False):
            canvas.circle(path.at_distance(travelled), 10)

        var cursor_color = CURSOR
        if held:
            cursor_color = HELD
        elif overlapping:
            cursor_color = OVERLAPPING
        with canvas.style(
            fill_enabled=False, stroke=cursor_color, stroke_thickness=3
        ):
            canvas.draw(cursor)

        canvas.text_color(TEXT)
        canvas.font_size(30)
        canvas.text_alignment(Align.TOP)
        canvas.text("Paths", (0, canvas.top() - 38))

        canvas.font_size(18)
        canvas.text(
            String(
                "Hover the shapes and the road; F switches the fill rule (now ",
                self.fill_rule,
                "); the circle turns green inside a shape, blue on its edge",
            ),
            (0, canvas.top() - 78),
        )


def main() raises:
    run[App]("Paths")
