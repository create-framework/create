"""Paths: an open line built from straight lines, an arc and curves, drawn as
a curve is, with caps at its two ends and never filled. A dot travels along it
at a steady speed, and the nearest point on it follows the mouse.

C switches the caps, J the joins at its corners and D dashes it. X closes it
into a shape, which is filled. The path lights up where the circle at the
mouse meets it.
"""

from create import *

comptime COLORS = ColorScheme.dark()
comptime BACKGROUND = COLORS.background
comptime TEXT = COLORS.on_surface
comptime GUIDE = COLORS.outline
comptime PATH = Color.CYAN
comptime TOUCHED = Color.YELLOW
comptime CLOSED = Color.CYAN.with(alpha=60)
comptime DOT = Color.GREEN
comptime NEAREST = Color.MAGENTA

comptime THICKNESS = 22.0
comptime CURSOR_RADIUS = 18.0
comptime SPEED = 200.0
"""How fast the dot travels along the path, in units a second."""


def road() -> Path:
    """Two straight lines meeting in a sharp corner, half a circle over the
    top, then a quadratic and a cubic Bézier curve, one after the other."""
    return (
        Path((-520, -150))
        .line_to((-380, 120))
        .line_to((-260, -150))
        .arc_to((-140, -150), -PI)  # half a turn, clockwise, about this point
        .quadratic_to((80, 200), (180, -50))
        .bezier_to((260, -250), (420, 250), (520, 0))
    )


def cap_name(cap: StrokeCap) -> String:
    if cap == StrokeCap.BUTT:
        return "butt"
    if cap == StrokeCap.ROUND:
        return "round"
    return "square"


def join_name(join: StrokeJoin) -> String:
    if join == StrokeJoin.MITER:
        return "miter"
    if join == StrokeJoin.ROUND:
        return "round"
    return "bevel"


@fieldwise_init
struct Paths(Program):
    var path: Path
    var cap: StrokeCap
    var join: StrokeJoin
    var dashed: Bool
    var closed: Bool

    var travelled: Float64
    """How far along the path the dot is."""

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> Paths:
        return Paths(
            path=road(),
            cap=StrokeCap.ROUND,
            join=StrokeJoin.MITER,
            dashed=False,
            closed=False,
            travelled=0,
        )

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        if context.input.keyboard.just_pressed(Key.C):
            if self.cap == StrokeCap.BUTT:
                self.cap = StrokeCap.ROUND
            elif self.cap == StrokeCap.ROUND:
                self.cap = StrokeCap.SQUARE
            else:
                self.cap = StrokeCap.BUTT
        if context.input.keyboard.just_pressed(Key.J):
            if self.join == StrokeJoin.MITER:
                self.join = StrokeJoin.ROUND
            elif self.join == StrokeJoin.ROUND:
                self.join = StrokeJoin.BEVEL
            else:
                self.join = StrokeJoin.MITER
        if context.input.keyboard.just_pressed(Key.D):
            self.dashed = not self.dashed
        if context.input.keyboard.just_pressed(Key.X):
            self.closed = not self.closed

        # `at_distance` moves the dot the same distance every second, however
        # long each piece of the path is.
        self.travelled = wrap(
            self.travelled + SPEED * context.time.delta, self.path.length()
        )
        var dot = self.path.at_distance(self.travelled)

        var mouse = context.input.mouse.position
        var cursor = Circle(mouse, CURSOR_RADIUS)
        var nearest = self.path.closest_point(mouse)

        canvas.background(BACKGROUND)

        # Closed, the same pieces are a shape's outline: the line back to the
        # start is added, and the inside is filled.
        if self.closed:
            with canvas.style(fill=CLOSED, stroke_enabled=False):
                canvas.draw(self.path.close())

        # Open, the path is only stroked, however the fill is set.
        var color = TOUCHED if self.path.intersects(cursor) else PATH
        var dash = StrokeDash.DASHED if self.dashed else StrokeDash.SOLID
        with canvas.style(
            stroke=color,
            stroke_thickness=THICKNESS,
            stroke_cap=self.cap,
            stroke_join=self.join,
            stroke_dash=dash,
        ):
            canvas.draw(self.path)

        with canvas.style(stroke=GUIDE, stroke_thickness=2):
            canvas.line(mouse, nearest)
            canvas.draw(cursor)

        with canvas.style(stroke_enabled=False):
            canvas.fill(NEAREST)
            canvas.circle(nearest, 7)
            canvas.fill(DOT)
            canvas.circle(dot, 9)

        canvas.text_color(TEXT)
        canvas.font_size(30)
        canvas.text_alignment(Align.TOP)
        canvas.text("Paths", (0, canvas.top() - 38))

        canvas.font_size(18)
        canvas.text(
            String(
                "C caps (",
                cap_name(self.cap),
                "), J joins (",
                join_name(self.join),
                "), D dashes, X closes it into a shape",
            ),
            (0, canvas.top() - 78),
        )


def main() raises:
    run[Paths]()
