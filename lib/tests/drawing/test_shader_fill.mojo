# Shader fills through the real Canvas and the CPU replay: a shader paints
# each region kind over its own box, turns with the shape, keeps the settings
# it was drawn with, and leaves the stroke and the shadow their colours.
from std.os import remove
from std.testing import TestSuite, assert_equal, assert_true

from create import *
from create.app.headless import run_headless


@fieldwise_init
struct Flat(Shader):
    """One colour everywhere."""

    var fill: Color32

    def color(self, pixel: Pixel) -> Color32:
        return self.fill


@fieldwise_init
struct Across(Shader):
    """`local` as red and green, and blue where the fill has a source."""

    def color(self, pixel: Pixel) -> Color32:
        return Color32(
            UInt8(pixel.local.x * 255.0 + 0.5),
            UInt8(pixel.local.y * 255.0 + 0.5),
            pixel.color.alpha,
        )


@fieldwise_init
struct Where(Shader):
    """Red right of `x`, blue left of it, by `position`."""

    var x: Float32

    def color(self, pixel: Pixel) -> Color32:
        return Color32.RED if pixel.position.x > self.x else Color32.BLUE


comptime SHADER_RECT = 0
comptime COLOR_RECT = 1
comptime ACROSS = 2
comptime TURNED = 3
comptime TWO_SETTINGS = 4
comptime HALF_OPACITY = 5
comptime STROKED = 6
comptime SHADOWED = 7
comptime CIRCLE = 8
comptime TRIANGLE = 9
comptime POLYGON = 10
comptime BACKGROUND = 11
comptime STYLE_KEYWORD = 12
comptime COLOR_REPLACES = 13
comptime MOVED = 14
comptime TRANSLUCENT_BACKGROUND = 15


struct Scene[n: Int](Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Flat(Color32.RED))
        comptime if Self.n == SHADER_RECT:
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == COLOR_RECT:
            canvas.fill(Color.RED)
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == ACROSS:
            canvas.fill(Across())
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == TURNED:
            # A quarter turn counter-clockwise takes the shape's own x axis
            # up the screen.
            canvas.fill(Across())
            with canvas.transform(Transform(rotation=PI / 2.0)):
                canvas.rectangle((0, 0), 80, 80)
        elif Self.n == TWO_SETTINGS:
            canvas.rectangle((-25, 0), 40, 40)
            canvas.fill(Flat(Color32.BLUE))
            canvas.rectangle((25, 0), 40, 40)
        elif Self.n == HALF_OPACITY:
            canvas.opacity(0.5)
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == STROKED:
            canvas.stroke(Color.GREEN, thickness=4)
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == SHADOWED:
            canvas.shadow(Color.GREEN, offset=Vector(10, -10), blur=0)
            canvas.rectangle((0, 0), 60, 60)
        elif Self.n == CIRCLE:
            canvas.circle((0, 0), 40)
        elif Self.n == TRIANGLE:
            canvas.triangle((-40, 40), (40, 40), (0, -40))
        elif Self.n == POLYGON:
            canvas.polygon((-40, -40), (40, -40), (40, 40), (-40, 40))
        elif Self.n == BACKGROUND:
            canvas.background(Across())
        elif Self.n == STYLE_KEYWORD:
            canvas.fill(Color.BLUE)
            with canvas.style(fill=Flat(Color32.GREEN)):
                canvas.rectangle((-25, 0), 40, 40)
            canvas.rectangle((25, 0), 40, 40)
        elif Self.n == COLOR_REPLACES:
            canvas.fill(Color.BLUE)
            canvas.rectangle((0, 0), 80, 80)
        elif Self.n == MOVED:
            # `position` is in the coordinates the shape is drawn in: moved
            # right by 30, its own x of 0 lies at the screen's x of 30.
            canvas.fill(Where(0))
            canvas.translate(Vector(30, 0))
            canvas.rectangle((0, 0), 40, 40)
        elif Self.n == TRANSLUCENT_BACKGROUND:
            canvas.background(Flat(Color32.RED.with(alpha=128)))


def _render[n: Int]() raises -> Image:
    return run_headless[Scene[n]](width=100, height=100)


def _near(got: Color, want: Color, tolerance: Int = 1) raises:
    var ok = (
        abs(Int(got.red) - Int(want.red)) <= tolerance
        and abs(Int(got.green) - Int(want.green)) <= tolerance
        and abs(Int(got.blue) - Int(want.blue)) <= tolerance
        and abs(Int(got.alpha) - Int(want.alpha)) <= tolerance
    )
    assert_true(ok, String("got ", got, ", want about ", want))


def test_a_shader_of_one_colour_fills_as_the_colour_does() raises -> None:
    var shaded = _render[SHADER_RECT]()
    var plain = _render[COLOR_RECT]()
    for y in range(100):
        for x in range(100):
            _near(shaded.pixel(x, y), plain.pixel(x, y))


def test_local_spans_the_shapes_box() raises -> None:
    var m = _render[ACROSS]()
    # The 80 x 80 box runs from pixel 10 to 89; local is up from the bottom.
    _near(m.pixel(10, 89), Color(2, 2, 0, 255))
    _near(m.pixel(89, 10), Color(253, 253, 0, 255))
    _near(m.pixel(10, 10), Color(2, 253, 0, 255))
    _near(m.pixel(89, 89), Color(253, 2, 0, 255))


def test_local_is_as_precise_far_from_the_origin() raises -> None:
    # A Float32 near this one only counts in steps of 1.
    comptime far = 10000000.0
    var near = Canvas(100, 100, pixel_scale=1.0)
    var away = Canvas(100, 100, pixel_scale=1.0)
    away.camera = Camera((far, far))
    near.fill(Across())
    away.fill(Across())
    near.circle((0, 0), 40)
    away.circle((far, far), 40)
    var a = near.snapshot()
    var b = away.snapshot()
    for y in range(100):
        for x in range(100):
            _near(b.pixel(x, y), a.pixel(x, y))


def test_local_turns_with_the_shape() raises -> None:
    var m = _render[TURNED]()
    # The shape's own right is the screen's up.
    _near(m.pixel(50, 10), Color(253, 128, 0, 255), tolerance=2)
    _near(m.pixel(50, 89), Color(2, 128, 0, 255), tolerance=2)


def test_position_is_in_the_shapes_own_coordinates() raises -> None:
    var m = _render[MOVED]()
    # The shape's own x of 0 is the screen's 30, which is pixel 80.
    _near(m.pixel(85, 50), Color.RED, tolerance=0)
    _near(m.pixel(75, 50), Color.BLUE, tolerance=0)


def test_each_shape_keeps_the_shader_it_was_drawn_with() raises -> None:
    var m = _render[TWO_SETTINGS]()
    _near(m.pixel(25, 50), Color.RED, tolerance=0)
    _near(m.pixel(75, 50), Color.BLUE, tolerance=0)


def test_opacity_scales_the_shader() raises -> None:
    _near(_render[HALF_OPACITY]().pixel(50, 50), Color(128, 0, 0))


def test_the_stroke_keeps_its_colour() raises -> None:
    var m = _render[STROKED]()
    _near(m.pixel(11, 50), Color.GREEN, tolerance=0)
    _near(m.pixel(50, 50), Color.RED, tolerance=0)


def test_the_shadow_keeps_its_colour() raises -> None:
    var m = _render[SHADOWED]()
    _near(m.pixel(85, 85), Color.GREEN, tolerance=0)
    _near(m.pixel(50, 50), Color.RED, tolerance=0)


def test_every_region_kind_takes_a_shader() raises -> None:
    _near(_render[CIRCLE]().pixel(50, 50), Color.RED, tolerance=0)
    _near(_render[TRIANGLE]().pixel(50, 40), Color.RED, tolerance=0)
    _near(_render[POLYGON]().pixel(50, 50), Color.RED, tolerance=0)


def test_a_background_spans_the_screen() raises -> None:
    var m = _render[BACKGROUND]()
    _near(m.pixel(0, 99), Color(1, 1, 0, 255))
    _near(m.pixel(99, 0), Color(254, 254, 0, 255))


def test_a_translucent_background_blends() raises -> None:
    _near(_render[TRANSLUCENT_BACKGROUND]().pixel(50, 50), Color(128, 0, 0))


def test_the_style_keyword_takes_a_shader_for_its_block() raises -> None:
    var m = _render[STYLE_KEYWORD]()
    _near(m.pixel(25, 50), Color.GREEN, tolerance=0)
    _near(m.pixel(75, 50), Color.BLUE, tolerance=0)


def test_a_colour_replaces_the_shader() raises -> None:
    _near(_render[COLOR_REPLACES]().pixel(50, 50), Color.BLUE, tolerance=0)


comptime _SAVED = "/tmp/mojo_create_test_shader_fill.png"


struct Saved(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_stroke()
        canvas.fill(Flat(Color32.GREEN))
        canvas.rectangle((0, 0), 40, 40)
        canvas.save_image(_SAVED)


def test_a_saved_image_holds_the_shader() raises -> None:
    _ = run_headless[Saved](width=100, height=100)
    var saved = Image.load(_SAVED)
    remove(_SAVED)
    _near(saved.pixel(50, 50), Color.GREEN, tolerance=0)


def test_an_offscreen_canvas_holds_the_shader() raises -> None:
    var canvas = Canvas(40, 40, pixel_scale=1.0)
    canvas.disable_stroke()
    canvas.fill(Flat(Color32.BLUE))
    canvas.rectangle((0, 0), 20, 20)
    var picture = canvas.snapshot()
    _near(picture.pixel(20, 20), Color.BLUE, tolerance=0)
    _near(picture.pixel(2, 2), Color.TRANSPARENT, tolerance=0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
