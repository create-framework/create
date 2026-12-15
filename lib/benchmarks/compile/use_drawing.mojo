"""Compile benchmark: the `drawing` package, used as programs use it.

It draws on an offscreen `Canvas`, so `app` stays out of the numbers: every
shape and curve through `canvas.draw` and the shape calls, with styles,
gradients, shadows, dashes, text, clips and guards. See
lib/scripts/benchmark_compile.py. Calls only need to compile, so the drawing
makes no sense.
"""

from std.sys import argv

from create import *


def exercise() raises:
    var canvas = Canvas(320, 240, pixel_scale=2, antialiasing=Antialiasing.HIGH)
    var origin = Point(0, 0)
    var image = Image.solid(8, 8, Color.WHITE)
    var points: List[Point] = [(0, 0), (20, 20), (40, 0), (60, 20)]
    canvas.background(Color.LIGHT_GRAY)
    canvas.set_color_scheme(ColorScheme.from_seed(Color.ORANGE))

    # The style calls, one by one.
    canvas.fill(Color.RED)
    canvas.stroke(Color.BLACK, 3)
    canvas.stroke_alignment(StrokeAlign.INSIDE)
    canvas.stroke_cap(StrokeCap.ROUND)
    canvas.stroke_join(StrokeJoin.BEVEL)
    canvas.stroke_dash(StrokeDash(12, 6))
    canvas.corner_radius(4)
    canvas.opacity(0.8)
    canvas.blend_mode(BlendMode.MULTIPLY)
    canvas.tint(Color.YELLOW)
    canvas.shadow(Color.BLACK, offset=Vector(2, -2), blur=6, spread=1)
    canvas.font_size(24)
    canvas.font_weight(FontWeight.BOLD)
    canvas.enable_italic()
    canvas.text_color(ColorRole.PRIMARY)
    canvas.text_alignment(Align.TOP_LEFT)

    # Every shape and curve, by its own call.
    canvas.rectangle(origin, 40, 20)
    canvas.circle(origin, 10)
    canvas.ellipse(origin, 30, 10)
    canvas.capsule((0, 0), (40, 0), 6)
    canvas.triangle((0, 0), (20, 0), (10, 15))
    canvas.sector(origin, 20, 0, PI / 2)
    canvas.polygon(points.copy())
    canvas.line((0, 0), (50, 50))
    canvas.point(origin)
    canvas.bezier((0, 0), (10, 30), (30, 30), (40, 0))
    canvas.spline(points.copy())
    canvas.arc(origin, 25, 0, PI)
    canvas.disable_shadow()
    canvas.disable_italic()

    # Every shape, curve and drawable through `canvas.draw`, with and
    # without a `Style`.
    var gradient = Gradient.linear(
        Color.BLUE, Color.PURPLE, direction=Vector.RIGHT
    )
    var stops: List[GradientStop] = [
        (0, Color.BLUE),
        (0.7, Color.PURPLE),
        (1, Color.ORANGE),
    ]
    var radial = Gradient.radial(stops, center=(10, 10))
    var style = Style(
        fill=gradient,
        stroke=Color.WHITE,
        stroke_thickness=2,
        stroke_dash=StrokeDash.DASHED,
        shadow=Color.BLACK,
        shadow_blur=8,
        shadow_inset=True,
        corner_radius=6,
    )
    var bold = Style(
        font_size=32, font_weight=FontWeight.BLACK, text_color=Color.RED
    )
    var layered = bold.over(style)
    canvas.draw(Rectangle((0, 0), 40, 20, rotation=0.3), style=style)
    canvas.draw(Circle((0, 0), 10), style=layered)
    canvas.draw(Ellipse((0, 0), 30, 10))
    canvas.draw(Capsule((0, 0), (40, 0), 6))
    canvas.draw(Triangle((0, 0), (20, 0), (10, 15)), style=style)
    canvas.draw(Sector((0, 0), 20, 0, PI / 2))
    canvas.draw(Polygon.star((0, 0), 30, 12, 5), style=Style(fill=radial))
    canvas.draw(
        Path((0, 0)).line_to((40, 0)).bezier_to((50, 10), (50, 40), (40, 50))
    )
    canvas.draw(
        Path((0, 0))
        .line_to((40, 0))
        .bezier_to((50, 10), (50, 40), (40, 50))
        .close()
    )
    canvas.draw(
        Line((0, 0), (40, 40)), style=Style(stroke_cap=StrokeCap.SQUARE)
    )
    canvas.draw(Arc((0, 0), 20, 0, PI))
    canvas.draw(Bezier((0, 0), (10, 30), (30, 30), (40, 0)))
    canvas.draw(Spline(points.copy(), closed=True))
    canvas.draw(Text("Score: 10", (0, 50), width=200), style=bold)
    canvas.draw(Picture(image, (20, 20), rotation=0.5))
    canvas.draw(Picture(image, (20, 20), 16, 16))

    # Text, images and measuring.
    canvas.text("Hello", origin)
    canvas.text("A longer paragraph that wraps", origin, 120)
    canvas.image(image, origin)
    canvas.image(image, origin, 32, 16)
    print(canvas.text_width("Hello"), canvas.text_height("Hello", width=120))

    # Guards: style, transform, clip and overlay blocks, and a camera.
    var camera = Camera((10, 0), zoom=2)
    camera.set_zoom(1.5)
    canvas.set_camera(camera)
    with canvas.style(fill=Color.GREEN, stroke_enabled=False, opacity=0.5):
        canvas.circle(origin, 5)
    with canvas.style(style):
        canvas.rectangle(origin, 10, 10)
    with canvas.transform():
        canvas.translate(Vector(10, 10))
        canvas.rotate(PI / 4)
        canvas.scale(2)
        canvas.scale(1, 2)
        canvas.circle(origin, 5)
    with canvas.transform(Transform(rotation=0.5)):
        canvas.circle(origin, 5)
    with canvas.clip(Circle(origin, 50)):
        canvas.rectangle(origin, 100, 100)
    with canvas.clip(Rectangle(origin, 20, 20), invert=True):
        canvas.rectangle(origin, 100, 100)
    with canvas.overlay():
        canvas.text("HUD", (0, canvas.top() - 20))
    print(
        camera.to_world(origin), camera.to_screen(origin), camera.zoom(), camera
    )

    # Reading back: the canvas's settings, edges and pixels.
    canvas.set_antialiasing(Antialiasing.LOW)
    canvas.set_letterbox_color(Color.BLACK)
    canvas.disable_autoclear()
    print(canvas.width(), canvas.height(), canvas.left(), canvas.right())
    print(canvas.top(), canvas.bottom(), canvas.bounds(), canvas.pixel_scale())
    print(
        canvas.to_local(origin), canvas.to_screen(origin), canvas.antialiasing()
    )
    print(
        canvas.is_autoclear_enabled(),
        canvas.letterbox_color(),
        canvas.is_recording(),
    )
    print(canvas.color_at(origin), canvas.snapshot().width())
    print(canvas.snapshot(Rectangle(origin, 20, 20), pixel_scale=2).height())
    canvas.clear()
    print(
        Autoscale.FIT,
        RenderBackend.GPU,
        FileNaming.NUMBERED,
        OptionalFill(Color.RED),
    )
    if len(argv()) > 99:  # never true: no file is written
        canvas.save_image("frame.png", pixel_scale=2, transparent=True)
        canvas.save_screenshot("screen.png", naming=FileNaming.NUMBERED)
        canvas.start_recording("clip.gif", seconds=3, fps=20, dither=True)
        canvas.stop_recording()
        canvas.cancel_recording()


def main() raises:
    exercise()
