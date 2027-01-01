# `canvas.filter`: a shader over everything drawn so far, through the real
# Canvas and the CPU replay. A filter reads the canvas as it was just before
# it, across the tiles the replay draws in, and what is drawn after it lands
# on top.
from std.testing import TestSuite, assert_equal, assert_true

from create import *
from create.app.headless import run_headless


@fieldwise_init
struct Same(Shader):
    """Gives each pixel back unchanged."""

    def color(self, pixel: Pixel) -> Color32:
        return pixel.color


@fieldwise_init
struct Invert(Shader):
    def color(self, pixel: Pixel) -> Color32:
        var c = pixel.color
        return Color32(255 - c.red, 255 - c.green, 255 - c.blue, c.alpha)


@fieldwise_init
struct Shift(Shader):
    """Reads the canvas `offset` away from each pixel."""

    var offset: Vector32

    def color(self, pixel: Pixel) -> Color32:
        return pixel.sample(pixel.position + self.offset)


@fieldwise_init
struct Flat(Shader):
    var fill: Color32

    def color(self, pixel: Pixel) -> Color32:
        return self.fill


@fieldwise_init
struct Across(Shader):
    def color(self, pixel: Pixel) -> Color32:
        return Color32(
            UInt8(pixel.local.x * 255.0 + 0.5),
            UInt8(pixel.local.y * 255.0 + 0.5),
            0,
        )


@fieldwise_init
struct Where(Shader):
    """Red right of `x`, blue left of it, by `position`."""

    var x: Float32

    def color(self, pixel: Pixel) -> Color32:
        return Color32.RED if pixel.position.x > self.x else Color32.BLUE


def _scene(mut canvas: Canvas):
    """Something with edges and colours to filter."""
    canvas.background(Color(20, 40, 60))
    canvas.fill(Color.ORANGE)
    canvas.stroke(Color.WHITE, thickness=2)
    canvas.circle((-10, 5), 25)
    canvas.fill(Gradient.linear(Color.RED, Color.BLUE))
    canvas.rectangle((20, -10), 40, 30)


def _offscreen() raises -> Canvas:
    return Canvas(100, 80, pixel_scale=1.0)


def _assert_same(a: Image, b: Image) raises:
    assert_equal(a.width(), b.width())
    assert_equal(a.height(), b.height())
    for y in range(a.height()):
        for x in range(a.width()):
            assert_equal(a.pixel(x, y), b.pixel(x, y))


def test_a_filter_giving_each_pixel_back_changes_nothing() raises -> None:
    var plain = _offscreen()
    _scene(plain)
    var filtered = _offscreen()
    _scene(filtered)
    filtered.filter(Same())
    _assert_same(filtered.snapshot(), plain.snapshot())


def test_it_changes_nothing_at_any_scale_or_in_a_clip() raises -> None:
    # A `position` that is rounded must not pick the pixel beside this one.
    for scale in [1.0, 1.25, 2.0]:
        var plain = Canvas(100, 80, pixel_scale=scale)
        _scene(plain)
        var filtered = Canvas(100, 80, pixel_scale=scale)
        _scene(filtered)
        filtered.filter(Same())
        with filtered.clip(Circle((5, 0), 30)):
            filtered.filter(Same())
        _assert_same(
            filtered.snapshot(pixel_scale=scale),
            plain.snapshot(pixel_scale=scale),
        )


def test_a_filter_reads_the_pixel_it_replaces() raises -> None:
    var plain = _offscreen()
    _scene(plain)
    var filtered = _offscreen()
    _scene(filtered)
    filtered.filter(Invert())
    _assert_same(filtered.snapshot(), plain.snapshot().invert())


def test_two_filters_apply_in_order() raises -> None:
    var plain = _offscreen()
    _scene(plain)
    var filtered = _offscreen()
    _scene(filtered)
    filtered.filter(Invert())
    filtered.filter(Invert())
    _assert_same(filtered.snapshot(), plain.snapshot())


def test_what_is_drawn_after_a_filter_lands_on_top() raises -> None:
    var canvas = _offscreen()
    canvas.background(Color.BLACK)
    canvas.filter(Flat(Color32.BLUE))
    canvas.disable_stroke()
    canvas.fill(Color.RED)
    canvas.rectangle((0, 0), 20, 20)
    var m = canvas.snapshot()
    assert_equal(m.pixel(50, 40), Color.RED)
    assert_equal(m.pixel(5, 5), Color.BLUE)


def test_local_spans_the_canvas() raises -> None:
    var canvas = _offscreen()
    canvas.filter(Across())
    var m = canvas.snapshot()
    assert_equal(m.pixel(0, 79), Color(1, 2, 0))
    assert_equal(m.pixel(99, 0), Color(254, 253, 0))


def test_position_is_the_canvas_without_the_camera() raises -> None:
    var canvas = _offscreen()
    canvas.camera = Camera((30, 0), zoom=2.0)
    canvas.filter(Where(0))
    var m = canvas.snapshot()
    assert_equal(m.pixel(55, 40), Color.RED)
    assert_equal(m.pixel(45, 40), Color.BLUE)


def test_a_filter_inside_a_clip_keeps_to_it() raises -> None:
    var canvas = _offscreen()
    canvas.background(Color.BLACK)
    with canvas.clip(Rectangle((0, 0), 20, 20)):
        canvas.filter(Flat(Color32.GREEN))
    var m = canvas.snapshot()
    assert_equal(m.pixel(50, 40), Color.GREEN)
    assert_equal(m.pixel(5, 5), Color.BLACK)


comptime _WIDE = 1280
comptime _TALL = 720


@fieldwise_init
struct Stripes(Program):
    """Rows of colour a frame large enough to draw in tiles, its every row
    different, shifted up a row by a filter if `shifted`."""

    var shifted: Bool

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.shifted = False

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        for row in range(_TALL):
            canvas.fill(Color(UInt8(row % 256), UInt8(row // 256 * 60), 90))
            canvas.rectangle(
                (0, Float64(_TALL) / 2 - Float64(row) - 0.5), _WIDE, 1
            )


struct Shifted(Program):
    var stripes: Stripes

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.stripes = Stripes(app, canvas)

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        self.stripes.update(app, canvas)
        # Each pixel takes the colour of the one below it.
        canvas.filter(Shift(Vector32(0, -1)))


def test_a_filter_reads_across_the_tiles() raises -> None:
    var plain = run_headless[Stripes](
        width=_WIDE, height=_TALL, antialiasing=Antialiasing.OFF
    )
    var shifted = run_headless[Shifted](
        width=_WIDE, height=_TALL, antialiasing=Antialiasing.OFF
    )
    for y in range(_TALL - 1):
        for x in [0, 640, _WIDE - 1]:
            assert_equal(shifted.pixel(x, y), plain.pixel(x, y + 1))
    # Past the bottom edge, the edge's own row.
    assert_equal(shifted.pixel(0, _TALL - 1), plain.pixel(0, _TALL - 1))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
