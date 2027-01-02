"""The offscreen canvas: a `Canvas(width, height)` a program builds, draws
into, and reads back, outside any run loop.

A 100 x 60 canvas: screen x in -50..50, y in -30..30, y up.
"""

from std.reflection import call_location
from std.sys import size_of
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create import *
from create._native import DIFFERENT_VERSION, Slot, address, entry
from create.app.headless import run_headless
from create.drawing.canvas import _NewCanvas
from create.drawing.render_backend import RenderBackend

comptime _IMAGE = "/tmp/mojo_create_test_offscreen_image.png"
comptime _SHOT = "/tmp/mojo_create_test_offscreen_shot.png"


def _canvas(pixel_scale: Float64 = 1.0) raises -> Canvas:
    return Canvas(
        100, 60, pixel_scale=pixel_scale, antialiasing=Antialiasing.OFF
    )


def _square(mut canvas: Canvas, position: Point, color: Color):
    with canvas.style(fill=color, stroke_enabled=False):
        canvas.rectangle(position, 20, 20)


def test_a_new_offscreen_canvas_is_transparent() raises -> None:
    var canvas = _canvas()
    assert_equal(canvas.width(), 100)
    assert_equal(canvas.height(), 60)
    assert_equal(canvas.color_at((0, 0)), Color.TRANSPARENT)


def test_bounds_is_the_screen_as_a_rectangle() raises -> None:
    var canvas = _canvas()
    var bounds = canvas.bounds()
    assert_equal(bounds, Rectangle((0, 0), 100, 60))
    assert_equal(bounds.left(), canvas.left())
    assert_equal(bounds.top(), canvas.top())
    assert_equal(canvas.color_at((-49, 29)), Color.TRANSPARENT)


def test_it_reads_what_is_drawn() raises -> None:
    var canvas = _canvas()
    _square(canvas, (0, 0), Color.BLUE)
    assert_equal(canvas.color_at((0, 0)), Color.BLUE)
    assert_equal(canvas.color_at((-45, 25)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((0, 31)), Color.TRANSPARENT, "off the canvas")


def test_it_draws_roles_in_the_light_scheme_by_default() raises -> None:
    var canvas = Canvas(100, 60, antialiasing=Antialiasing.OFF)
    canvas.fill(ColorRole.PRIMARY)
    canvas.rectangle((0, 0), 40, 40)
    assert_equal(canvas.color_at((0, 0)), ColorScheme.light().primary)


def test_it_draws_roles_in_the_scheme_it_is_given() raises -> None:
    var canvas = Canvas(
        100, 60, antialiasing=Antialiasing.OFF, color_scheme=ColorScheme.dark()
    )
    canvas.enable_fill()  # the starting fill, by role
    with canvas.style(stroke_thickness=6):
        canvas.rectangle((0, 0), 40, 40)
    assert_equal(canvas.color_at((0, 0)), ColorScheme.dark().primary)
    assert_equal(canvas.color_at((-18, 0)), ColorScheme.dark().on_surface)


def test_drawing_after_a_read_lands_on_what_is_there() raises -> None:
    var canvas = _canvas()
    _square(canvas, (-20, 0), Color.BLUE)
    assert_equal(canvas.color_at((-20, 0)), Color.BLUE)
    _square(canvas, (20, 0), Color.RED)
    assert_equal(canvas.color_at((-20, 0)), Color.BLUE, "kept from the read")
    assert_equal(canvas.color_at((20, 0)), Color.RED)


def test_a_read_drops_the_commands_it_replayed() raises -> None:
    var canvas = _canvas()
    for i in range(5):
        _square(canvas, (Float64(i * 10 - 20), 0), Color.BLUE)
        _ = canvas.color_at((0, 0))
        assert_equal(len(canvas._state._backend[].buffer.commands), 0)
    assert_equal(len(canvas._state._backend[].buffer.clips), 0)


def test_drawing_after_a_read_inside_a_clip_stays_clipped() raises -> None:
    var canvas = _canvas()
    with canvas.clip(Rectangle(Point(-20, 0), 20, 20)):
        _square(canvas, (-20, 0), Color.BLUE)
        assert_equal(canvas.color_at((-20, 0)), Color.BLUE)
        # The clip covers only the left square, so this one draws nothing.
        _square(canvas, (20, 0), Color.RED)
    assert_equal(canvas.color_at((20, 0)), Color.TRANSPARENT)
    _square(canvas, (20, 0), Color.RED)
    assert_equal(canvas.color_at((20, 0)), Color.RED, "the clip has ended")


def test_scale_sets_the_pixel_density() raises -> None:
    var canvas = _canvas(pixel_scale=2.0)
    assert_equal(canvas.width(), 100, "the size stays in screen units")
    assert_equal(canvas.pixel_scale(), 2.0)
    ref target = canvas._state._backend[].target.value()
    assert_equal(target.width, 200)
    assert_equal(target.height, 120)
    _square(canvas, (0, 0), Color.BLUE)
    assert_equal(canvas.color_at((9, 9)), Color.BLUE)
    assert_equal(canvas.color_at((11, 0)), Color.TRANSPARENT)


def test_it_can_be_kept_and_moved() raises -> None:
    var canvas = _canvas()
    _square(canvas, (0, 0), Color.BLUE)
    var moved = canvas^
    assert_equal(moved.color_at((0, 0)), Color.BLUE)


def test_it_antialiases_by_default() raises -> None:
    var canvas = Canvas(100, 60)
    with canvas.style(fill=Color.BLUE, stroke_enabled=False):
        canvas.circle((0, 0), 20.3)
    var edge = canvas.color_at((20, 0))
    assert_true(
        edge.alpha > 0 and edge.alpha < 255, "a partly covered edge pixel"
    )


def test_a_snapshot_is_the_whole_canvas() raises -> None:
    var canvas = _canvas()
    _square(canvas, (-20, 0), Color.BLUE)
    var shot = canvas.snapshot()
    assert_equal(shot.width(), 100)
    assert_equal(shot.height(), 60)
    # Image coordinates: top-left origin, y down.
    assert_equal(shot.pixel(30, 30), Color.BLUE)
    assert_equal(shot.pixel(70, 30), Color.TRANSPARENT)


def test_a_snapshot_at_its_own_scale_is_its_pixels() raises -> None:
    var canvas = _canvas(pixel_scale=2.0)
    _square(canvas, (-20, 0), Color.BLUE)
    var shot = canvas.snapshot(pixel_scale=canvas.pixel_scale())
    assert_equal(shot.width(), 200)
    assert_equal(shot.height(), 120)
    ref target = canvas._state._backend[].target.value()
    for y in range(shot.height()):
        for x in range(shot.width()):
            assert_equal(shot.pixel(x, y), target.pixel(x, y))


def test_a_snapshot_at_another_scale_resamples() raises -> None:
    var canvas = _canvas(pixel_scale=2.0)
    _square(canvas, (-20, 0), Color.BLUE)
    var shot = canvas.snapshot()
    assert_equal(shot.width(), 100)
    assert_equal(shot.pixel(30, 30), Color.BLUE)
    assert_equal(shot.pixel(70, 30), Color.TRANSPARENT)


def _detailed(pixel_scale: Float64) raises -> Canvas:
    """Antialiased edges and lines finer than a unit, on a transparent
    canvas."""
    var canvas = Canvas(100, 60, pixel_scale=pixel_scale)
    with canvas.style(fill=Color.BLUE, stroke=Color.RED, stroke_thickness=0.5):
        canvas.circle((-20, 3), 30)
        canvas.line((-45, -25), (45, 25))
        canvas.rectangle((48, 0), 7, 40)
    return canvas^


def _assert_near(a: Image, b: Image, within: Int) raises:
    assert_equal(a.width(), b.width())
    assert_equal(a.height(), b.height())
    for y in range(a.height()):
        for x in range(a.width()):
            var p = a.pixel(x, y)
            var q = b.pixel(x, y)
            # A nearly transparent pixel's colour is rounded from few levels.
            var allowed = within if min(p.alpha, q.alpha) > 32 else 255
            assert_true(
                abs(Int(p.red) - Int(q.red)) <= allowed
                and abs(Int(p.green) - Int(q.green)) <= allowed
                and abs(Int(p.blue) - Int(q.blue)) <= allowed
                and abs(Int(p.alpha) - Int(q.alpha)) <= within,
                String("at ", x, ", ", y, ": ", p, " and ", q),
            )


def test_a_smaller_snapshot_averages_as_resize_does() raises -> None:
    for scale in [1.5, 2.0, 3.0]:
        var canvas = _detailed(scale)
        var own = canvas.snapshot(pixel_scale=scale)
        _assert_near(canvas.snapshot(), own.resize(100, 60), 0)
        canvas.image_scaling(ImageScaling.SHARP)
        _assert_near(canvas.snapshot(), own.resize(100, 60), 0)


def test_a_smaller_snapshot_keeps_a_line_finer_than_its_pixels() raises:
    var canvas = Canvas(100, 60, pixel_scale=2, antialiasing=Antialiasing.OFF)
    canvas.background(Color.WHITE)
    with canvas.style(fill=Color.BLACK, stroke_enabled=False):
        # One pixel of the canvas wide: half of one the snapshot has.
        canvas.rectangle((0.25, 0), 0.5, 60)
    var column = canvas.snapshot().pixel(50, 30)
    assert_true(abs(Int(column.red) - 128) <= 1, String(column))


def test_a_larger_snapshot_follows_the_image_scaling() raises -> None:
    for scale in [1.5, 2.0, 3.0]:
        var canvas = _detailed(1.0)
        var own = canvas.snapshot()
        var w = Int(100 * scale)
        var h = Int(60 * scale)
        _assert_near(canvas.snapshot(pixel_scale=scale), own.resize(w, h), 2)
        canvas.image_scaling(ImageScaling.SHARP)
        _assert_near(
            canvas.snapshot(pixel_scale=scale),
            own.resize(w, h, scaling=ImageScaling.SHARP),
            0,
        )


def test_a_resampled_region_is_that_part_of_the_whole() raises -> None:
    var region = Rectangle(Point(10, 5), 40, 20)
    for pair in [(2.0, 1.0), (1.0, 2.0), (1.0, 1.0)]:
        var canvas = _detailed(pair[0])
        var scale = pair[1]
        var whole = canvas.snapshot(pixel_scale=scale)
        _assert_near(
            canvas.snapshot(region, pixel_scale=scale),
            whole.crop(
                Int(40 * scale),
                Int(15 * scale),
                Int(40 * scale),
                Int(20 * scale),
            ),
            0,
        )


def test_save_image_resamples_as_snapshot_does() raises -> None:
    var canvas = _detailed(2.0)
    canvas.save_image(_IMAGE, transparent=True)
    _assert_near(Image.load(_IMAGE), canvas.snapshot(), 0)


def test_a_region_snapshot_is_cropped_upright_and_clear_off_it() raises -> None:
    var canvas = _canvas()
    _square(canvas, (40, 20), Color.BLUE)
    # Centred on the square's top-right corner, half past the canvas edge.
    var shot = canvas.snapshot(Rectangle(Point(50, 30), 20, 20))
    assert_equal(shot.width(), 20)
    assert_equal(shot.pixel(5, 15), Color.BLUE, "bottom-left: the square")
    assert_equal(shot.pixel(15, 5), Color.TRANSPARENT, "off the canvas")


def test_a_snapshot_keeps_drawing_after_it() raises -> None:
    var canvas = _canvas()
    _square(canvas, (-20, 0), Color.BLUE)
    var first = canvas.snapshot()
    _square(canvas, (20, 0), Color.RED)
    var second = canvas.snapshot()
    assert_equal(first.pixel(70, 30), Color.TRANSPARENT)
    assert_equal(second.pixel(30, 30), Color.BLUE)
    assert_equal(second.pixel(70, 30), Color.RED)


def test_save_image_and_save_screenshot_write_at_once() raises -> None:
    var canvas = _canvas(pixel_scale=2.0)
    _square(canvas, (-20, 0), Color.BLUE)
    canvas.save_image(_IMAGE, transparent=True)
    canvas.save_screenshot(_SHOT)
    var image = Image.load(_IMAGE)
    assert_equal(image.width(), 100, "save_image: screen units times scale")
    assert_equal(image.pixel(30, 30), Color.BLUE)
    assert_equal(image.pixel(70, 30), Color.TRANSPARENT, "alpha kept")
    var shot = Image.load(_SHOT)
    assert_equal(shot.width(), 200, "save_screenshot: its own pixels")
    assert_equal(shot.pixel(60, 60), Color.BLUE)
    assert_equal(shot.pixel(140, 60), Color.TRANSPARENT)


def test_autoclear_has_no_effect() raises -> None:
    var canvas = _canvas()
    canvas.enable_autoclear()
    _square(canvas, (0, 0), Color.BLUE)
    assert_equal(canvas.color_at((0, 0)), Color.BLUE)
    assert_equal(canvas.color_at((-45, 25)), Color.TRANSPARENT)


def test_clear_makes_it_transparent_again() raises -> None:
    var canvas = _canvas()
    _square(canvas, (-20, 0), Color.BLUE)
    assert_equal(canvas.color_at((-20, 0)), Color.BLUE)
    _square(canvas, (20, 0), Color.RED)
    canvas.clear()
    assert_equal(
        canvas.color_at((-20, 0)), Color.TRANSPARENT, "baked, then gone"
    )
    assert_equal(canvas.color_at((20, 0)), Color.TRANSPARENT, "never baked")
    _square(canvas, (20, 0), Color.GREEN)
    assert_equal(canvas.color_at((20, 0)), Color.GREEN)
    assert_equal(canvas.color_at((-20, 0)), Color.TRANSPARENT)


def test_clear_inside_a_clip_keeps_the_clip() raises -> None:
    var canvas = _canvas()
    with canvas.clip(Rectangle(Point(-20, 0), 20, 20)):
        _square(canvas, (-20, 0), Color.BLUE)
        canvas.clear()
        _square(canvas, (20, 0), Color.RED)
    assert_equal(canvas.color_at((-20, 0)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((20, 0)), Color.TRANSPARENT, "still clipped")


struct DrawsABadge(Program):
    var badge: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        var badge = Canvas(40, 40, antialiasing=Antialiasing.OFF)
        _square(badge, (0, 0), Color.BLUE)
        self.badge = badge.snapshot()

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.RED)
        canvas.image(self.badge, (30, -10))


def _check_badge(m: Image) raises:
    # 200 x 100 design: (30, -10) is pixel (130, 60).
    assert_equal(m.pixel(130, 60), Color.BLUE)
    assert_equal(m.pixel(145, 60), Color.RED, "the badge's clear corner")


def test_a_snapshot_draws_on_a_frame_canvas() raises -> None:
    _check_badge(run_headless[DrawsABadge](200, 100, frames=2))


def test_a_snapshot_draws_on_the_gpu_too() raises -> None:
    var m: Image
    try:
        m = run_headless[DrawsABadge](
            200, 100, frames=2, backend=RenderBackend.GPU
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    _check_badge(m)


def test_int_variables_size_the_canvas_and_its_calls() raises -> None:
    var width: Int = 100
    var height: Int = 60
    var size: Int = 20
    var canvas = Canvas(width, height)
    assert_equal(canvas.width(), 100.0)
    assert_equal(canvas.height(), 60.0)
    canvas.corner_radius(size)
    canvas.font_size(size)
    canvas.image(Image.solid(1, 1, Color.RED), (0, 0), size, size)
    assert_equal(canvas.color_at((0, 0)), Color.RED)
    assert_equal(canvas.color_at((15, 0)), Color.TRANSPARENT)


def test_a_canvas_from_another_layout_is_refused() raises -> None:
    # The library builds an offscreen canvas, and refuses a program whose
    # `Canvas` has another size rather than write one.
    var antialiasing = Antialiasing.MEDIUM
    var location = Slot(call_location())
    var canvas = Slot(Optional[Canvas]())
    var error = Slot(String())
    var ok = entry[_NewCanvas, "create_canvas_new"]()(
        100,
        50,
        1,
        address(antialiasing),
        location.address(),
        size_of[Canvas]() + 1,
        canvas.address(),
        error.address(),
    )
    assert_false(ok)
    assert_equal(error^.take(), DIFFERENT_VERSION)
    assert_false(Bool(canvas^.take()))
    _ = location^
    _ = antialiasing^


def test_a_canvas_of_a_unit_or_less_keeps_its_size() raises -> None:
    # The last is under half a pixel high, and still has a row of them.
    var sizes: List[Tuple[Float64, Float64]] = [
        (1.0, 1.0),
        (0.5, 0.5),
        (100.0, 0.6),
        (100.0, 0.2),
    ]
    for size in sizes:
        var canvas = Canvas(size[0], size[1], antialiasing=Antialiasing.OFF)
        assert_equal(canvas.width(), size[0])
        assert_equal(canvas.height(), size[1])
        canvas.background(Color.RED)
        assert_equal(canvas.color_at((0, 0)), Color.RED)
    var dense = Canvas(1, 0.5, pixel_scale=8)
    assert_equal(dense.width(), 1.0)
    assert_equal(dense.height(), 0.5)
    assert_equal(dense.pixel_scale(), 8.0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
