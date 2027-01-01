"""Every kind of render call composites once, so a translucent one is as
translucent everywhere — fill and stroke included — and opacity reaches
images like everything else. Tint reaches the same calls and composites the
same way.

Each scene draws one shape in red at opacity 0.5 over black with a 6-pixel
stroke where it has one: every inked pixel must come out half red (127),
never 191 (two layers) or more. The tinted scenes draw it white under a
half-transparent red tint instead, which must come out the same and with no
green. Run through both backends; the GPU half skips with no GPU device.
"""

from std.testing import TestSuite, assert_equal, assert_true

from create import *
from create.app.headless import run_headless
from create.drawing.render_backend import RenderBackend

comptime _KINDS = 54
comptime _SHARP_BEND = 46
comptime _CROSSING = 47
"""The first of three strokes that cross themselves: plain, dashed, and
plain under a clip."""
comptime _OVERLAPPING: List[Int] = [
    _SHARP_BEND,
    _CROSSING,
    _CROSSING + 1,
    _CROSSING + 2,
]
"""The kinds whose stroke pieces overlap, or would without the fold being
removed."""


def _name(kind: Int) -> String:
    var names: List[String] = [
        "rectangle",
        "rounded rectangle",
        "rotated rectangle",
        "rotated rounded rectangle",
        "stretched rounded rectangle",
        "gradient rectangle",
        "circle",
        "ellipse",
        "triangle",
        "stroke-only triangle",
        "needle triangle",
        "rounded triangle",
        "thickly stroked rounded triangle",
        "sheared triangle",
        "sector",
        "rounded wide sector",
        "polygon",
        "rounded star",
        "rounded pentagram",
        "round-capped line",
        "square-capped line",
        "round-capped bezier",
        "round-capped arc",
        "square-capped open spline",
        "round dot",
        "centred rectangle",
        "outside rounded rectangle",
        "centred circle",
        "outside ellipse",
        "outside sector",
        "centred polygon",
        "outside rounded star",
        "outside rotated rectangle",
        "centred triangle",
        "outside rounded triangle",
        "ellipse shape",
        "stroke-only ellipse shape",
        "outside turned ellipse shape",
        "capsule",
        "stroke-only capsule",
        "centred capsule",
        "bevelled outside rectangle",
        "round-joined outside triangle",
        "bevelled centred star",
        "wide sector, mitred inside its notch",
        "round-joined dashed rectangle",
        "sharply bent bezier",
        "self-crossing bezier",
        "dashed self-crossing bezier",
        "clipped self-crossing bezier",
        "text",
        "image",
        "rectangle stroked thicker than its rounding",
        "turned rectangle stroked thicker than its rounding",
    ]
    return names[kind]


def _draw(mut canvas: Canvas, kind: Int) raises:
    if kind == 0:
        canvas.rectangle((0, 0), 40, 40)
    elif kind == 1:
        canvas.rectangle((0, 0), 40, 40, corner_radius=8)
    elif kind == 2:
        with canvas.transform(Transform(rotation=0.4)):
            canvas.rectangle((0, 0), 40, 40)
    elif kind == 3:
        with canvas.transform(Transform(rotation=0.4)):
            canvas.rectangle((0, 0), 40, 40, corner_radius=8)
    elif kind == 4:
        with canvas.transform(Transform(scale_x=2.0, scale_y=1.0)):
            canvas.rectangle((0, 0), 30, 40, corner_radius=8)
    elif kind == 5:
        canvas.fill(Gradient.linear(Color.RED, Color.RED))
        canvas.rectangle((0, 0), 40, 40)
    elif kind == 6:
        canvas.circle((0, 0), 20)
    elif kind == 7:
        with canvas.transform(Transform(scale_x=2.0, scale_y=1.0)):
            canvas.circle((0, 0), 20)
    elif kind == 8:
        canvas.triangle((-20, -20), (20, -20), (0, 20))
    elif kind == 9:
        canvas.disable_fill()
        canvas.stroke(Color.RED, 10)
        canvas.triangle((-30, -25), (30, -25), (0, 25))
    elif kind == 10:
        # Corners far past the miter limit: bevelled.
        canvas.triangle((-40, -6), (40, -6), (40, 6))
    elif kind == 11:
        canvas.triangle((-25, -20), (25, -20), (0, 25), corner_radius=6)
    elif kind == 12:
        canvas.stroke(Color.RED, 10)
        canvas.triangle((-30, -25), (30, -25), (0, 25), corner_radius=3)
    elif kind == 13:
        var shear = Transform()
        shear._xy = 0.6
        with canvas.transform(shear):
            canvas.triangle((-20, -20), (20, -20), (0, 20))
    elif kind == 14:
        canvas.sector((0, 0), 30, 0.0, 2.0)
    elif kind == 15:
        canvas.sector((0, 0), 30, 0.5, 4.5, corner_radius=6)
    elif kind == 16:
        canvas.polygon((-20, -20), (20, -20), (20, 20), (-20, 20))
    elif kind == 17:
        canvas.draw(Polygon.star((0, 0), 30, 13, 5, corner_radius=4))
    elif kind == 18:
        var tips = Polygon.regular((0, 0), 30, 5).vertices.copy()
        canvas.polygon(
            tips[0], tips[2], tips[4], tips[1], tips[3], corner_radius=3
        )
    elif kind == 19:
        canvas.stroke(Color.RED, 14)
        canvas.stroke_cap(StrokeCap.ROUND)
        with canvas.transform(Transform(rotation=0.3)):
            canvas.line((-50, 0), (50, 0))
    elif kind == 20:
        canvas.stroke(Color.RED, 14)
        canvas.stroke_cap(StrokeCap.SQUARE)
        with canvas.transform(Transform(rotation=0.3)):
            canvas.line((-50, 0), (50, 0))
    elif kind == 21:
        canvas.stroke(Color.RED, 14)
        canvas.stroke_cap(StrokeCap.ROUND)
        canvas.bezier((-60, -20), (-20, 40), (20, -40), (60, 20))
    elif kind == 22:
        canvas.stroke(Color.RED, 14)
        canvas.stroke_cap(StrokeCap.ROUND)
        canvas.arc((0, 0), 30, 0.5, 4.0)
    elif kind == 23:
        canvas.stroke(Color.RED, 14)
        canvas.stroke_cap(StrokeCap.SQUARE)
        canvas.spline([(-60, -20), (-20, 25), (20, -25), (60, 20)])
    elif kind == 24:
        canvas.stroke(Color.RED, 20)
        canvas.stroke_cap(StrokeCap.ROUND)
        canvas.line((0, 0), (0, 0))
    elif kind == 25:
        canvas.stroke_alignment(StrokeAlign.CENTER)
        canvas.rectangle((0, 0), 40, 40)
    elif kind == 26:
        canvas.stroke_alignment(StrokeAlign.OUTSIDE)
        canvas.rectangle((0, 0), 40, 40, corner_radius=8)
    elif kind == 27:
        canvas.stroke_alignment(StrokeAlign.CENTER)
        canvas.circle((0, 0), 20)
    elif kind == 28:
        canvas.stroke_alignment(StrokeAlign.OUTSIDE)
        with canvas.transform(Transform(scale_x=2.0, scale_y=1.0)):
            canvas.circle((0, 0), 20)
    elif kind == 29:
        canvas.stroke_alignment(StrokeAlign.OUTSIDE)
        canvas.sector((0, 0), 30, 0.0, 2.0)
    elif kind == 30:
        canvas.stroke_alignment(StrokeAlign.CENTER)
        canvas.polygon((-20, -20), (20, -20), (20, 20), (-20, 20))
    elif kind == 31:
        canvas.stroke_alignment(StrokeAlign.OUTSIDE)
        canvas.draw(Polygon.star((0, 0), 30, 13, 5, corner_radius=4))
    elif kind == 32:
        canvas.stroke_alignment(StrokeAlign.OUTSIDE)
        with canvas.transform(Transform(rotation=0.4)):
            canvas.rectangle((0, 0), 40, 40, corner_radius=8)
    elif kind == 33:
        canvas.stroke_alignment(StrokeAlign.CENTER)
        canvas.triangle((-30, -25), (30, -25), (0, 30))
    elif kind == 34:
        canvas.stroke_alignment(StrokeAlign.OUTSIDE)
        canvas.triangle((-30, -25), (30, -25), (0, 30), corner_radius=6)
    elif kind == 35:
        canvas.ellipse((0, 0), 70, 36)
    elif kind == 36:
        canvas.disable_fill()
        canvas.stroke(Color.RED, 10)
        canvas.ellipse((0, 0), 80, 40)
    elif kind == 37:
        canvas.stroke_alignment(StrokeAlign.OUTSIDE)
        with canvas.transform(Transform(rotation=0.5)):
            canvas.ellipse((0, 0), 70, 36)
    elif kind == 38:
        canvas.capsule((-35, -10), (35, 10), 16)
    elif kind == 39:
        canvas.disable_fill()
        canvas.stroke(Color.RED, 10)
        canvas.capsule((-35, -10), (35, 10), 16)
    elif kind == 40:
        canvas.stroke_alignment(StrokeAlign.CENTER)
        canvas.capsule((0, -20), (0, 20), 14)
    elif kind == 41:
        canvas.stroke_join(StrokeJoin.BEVEL)
        canvas.stroke_alignment(StrokeAlign.OUTSIDE)
        canvas.rectangle((0, 0), 40, 40)
    elif kind == 42:
        canvas.stroke_join(StrokeJoin.ROUND)
        canvas.stroke_alignment(StrokeAlign.OUTSIDE)
        canvas.triangle((-30, -25), (30, -25), (0, 30))
    elif kind == 43:
        canvas.stroke_join(StrokeJoin.BEVEL)
        canvas.stroke_alignment(StrokeAlign.CENTER)
        canvas.draw(Polygon.star((0, 0), 30, 13, 5))
    elif kind == 44:
        canvas.sector((0, 0), 30, 0.0, 4.5)
    elif kind == 45:
        canvas.stroke_join(StrokeJoin.ROUND)
        canvas.stroke_alignment(StrokeAlign.CENTER)
        canvas.stroke_dash(StrokeDash(25, 10))
        canvas.rectangle((0, 0), 40, 40)
    elif kind == _SHARP_BEND:
        # Both controls on the tip, so the curve turns there more tightly
        # than half the stroke, which would fold the stroke over itself.
        canvas.stroke(Color.RED, 20)
        canvas.bezier((-70, -40), (70, 0), (70, 0), (-70, 40))
    elif kind >= _CROSSING and kind < _CROSSING + 3:
        # A figure 8, crossing itself in the middle and in a tight loop at
        # its right end.
        canvas.stroke(Color.RED, 12)
        if kind == _CROSSING + 1:
            canvas.stroke_dash(StrokeDash(20, 6))
        var curve = Bezier((-80, -40), (80, 60), (80, -60), (-80, 40))
        if kind == _CROSSING + 2:
            with canvas.clip(Rectangle((40, 0), 100, 100)):
                canvas.draw(curve)
        else:
            canvas.draw(curve)
    elif kind == 50:
        canvas.font_size(40)
        canvas.text("WM", (0, 0))
    elif kind == 52:
        canvas.stroke(Color.RED, 14)
        canvas.rectangle((0, 0), 60, 50, corner_radius=5)
    elif kind == 53:
        canvas.stroke(Color.RED, 14)
        with canvas.transform(Transform(rotation=0.4)):
            canvas.rectangle((0, 0), 60, 50, corner_radius=5)
    else:
        canvas.image(Image.solid(30, 30, Color(255, 0, 0)), (0, 0))


struct HalfRed[kind: Int, tinted: Bool = False](Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        comptime if Self.tinted:
            canvas.fill(Color.WHITE)
            canvas.stroke(Color.WHITE, 6)
            canvas.text_color(Color.WHITE)
            canvas.tint(Color(255, 0, 0, 128))
        else:
            canvas.fill(Color.RED)
            canvas.stroke(Color.RED, 6)
            canvas.text_color(Color.RED)
            canvas.opacity(0.5)
        _draw(canvas, Self.kind)


def _check(kind: Int, backend: String, m: Image) raises:
    var inked = 0
    var deepest = 0
    var greenest = 0
    for y in range(m.height()):
        for x in range(m.width()):
            var r = Int(m.pixel(x, y).red)
            if r > 0:
                inked += 1
            deepest = max(deepest, r)
            greenest = max(greenest, Int(m.pixel(x, y).green))
    var name = _name(kind) + " on " + backend
    assert_equal(greenest, 0, name + ": not recoloured")
    assert_true(inked > 100, name + ": nothing drawn")
    # Antialiased glyph edges may be lighter; nothing may be deeper.
    assert_true(
        deepest >= 120 and deepest <= 136,
        name + ": deepest red " + String(deepest) + ", expected 127",
    )


def _all(backend: RenderBackend, label: String) raises:
    comptime for kind in range(_KINDS):
        _check(
            kind,
            label,
            run_headless[HalfRed[kind]](width=200, height=100, backend=backend),
        )
        _check(
            kind,
            label + " tinted",
            run_headless[HalfRed[kind, True]](
                width=200, height=100, backend=backend
            ),
        )


def test_every_kind_composites_once_on_the_cpu() raises -> None:
    _all(RenderBackend.CPU, "CPU")


def test_every_kind_composites_once_on_the_gpu() raises -> None:
    try:
        _ = run_headless[HalfRed[0]](
            width=8, height=8, backend=RenderBackend.GPU
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    _all(RenderBackend.GPU, "GPU")


def test_overlapping_strokes_composite_once_without_antialiasing() raises -> (
    None
):
    """The strokes whose pieces overlap, again with antialiasing off, where
    the CPU paints a shape by pixel centres rather than merging coverage
    on a grid of samples, and the GPU doesn't multisample."""
    comptime for i in range(len(_OVERLAPPING)):
        comptime kind = _OVERLAPPING[i]
        _check(
            kind,
            "CPU without antialiasing",
            run_headless[HalfRed[kind]](
                width=200, height=100, antialiasing=Antialiasing.OFF
            ),
        )
    try:
        _ = run_headless[HalfRed[0]](
            width=8, height=8, backend=RenderBackend.GPU
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    comptime for i in range(len(_OVERLAPPING)):
        comptime kind = _OVERLAPPING[i]
        _check(
            kind,
            "GPU without antialiasing",
            run_headless[HalfRed[kind]](
                width=200,
                height=100,
                backend=RenderBackend.GPU,
                antialiasing=Antialiasing.OFF,
            ),
        )


struct WideRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        # Stretched, so the general path; 20 units wide is 40 pixels.
        with canvas.transform(Transform(scale_x=2.0, scale_y=1.0)):
            canvas.rectangle((0, 0), 20, 20, corner_radius=4)


def test_a_transformed_rectangle_covers_its_pixels_by_their_centres() raises -> (
    None
):
    # Screen x -20..20 is pixel columns 80..119: column 120 must stay clear,
    # which sampling pixel corners instead of centres once got wrong.
    var m = run_headless[WideRect](width=200, height=100)
    assert_equal(m.pixel(80, 50), Color.RED)
    assert_equal(m.pixel(119, 50), Color.RED)
    assert_equal(m.pixel(79, 50), Color.BLACK)
    assert_equal(m.pixel(120, 50), Color.BLACK)


struct FadedImageShadow(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.opacity(0.5)
        canvas.shadow(color=Color.GREEN, offset=Vector(40, 0), blur=0)
        canvas.image(Image.solid(20, 20, Color(255, 0, 0)), (0, 0))


def test_opacity_fades_a_image_and_its_shadow_once_each() raises -> None:
    var m = run_headless[FadedImageShadow](width=200, height=100)
    assert_equal(m.pixel(100, 50), Color(127, 0, 0), "the image")
    assert_equal(m.pixel(140, 50), Color(0, 127, 0), "its shadow")


struct TintedImageShadow(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.shadow(color=Color(200, 200, 200), offset=Vector(40, 0), blur=0)
        with canvas.style(tint=Color(255, 128, 0)):
            canvas.image(Image.solid(20, 20, Color(200, 100, 255)), (0, 0))


def test_tint_multiplies_an_image_and_its_shadow() raises -> None:
    var m = run_headless[TintedImageShadow](width=200, height=100)
    assert_equal(m.pixel(100, 50), Color(200, 50, 0), "the image")
    assert_equal(m.pixel(140, 50), Color(200, 100, 0), "its shadow")


def test_a_nan_opacity_draws_nothing() raises -> None:
    var zero: Float64 = 0
    var nan = zero / zero
    var canvas = Canvas(20, 20)
    canvas.background(Color.WHITE)
    canvas.fill(Color.RED)
    var image = Image.solid(20, 20, Color.BLUE)
    with canvas.style():
        canvas.opacity(nan)
        canvas.circle((0, 0), 8)
        canvas.image(image, (0, 0))
    with canvas.style(opacity=nan):
        canvas.circle((0, 0), 8)
    canvas.draw(Circle((0, 0), 8), style=Style(opacity=nan))
    assert_equal(canvas.color_at((0, 0)), Color.WHITE)
    canvas.circle((0, 0), 8)
    assert_equal(canvas.color_at((0, 0)), Color.RED)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
