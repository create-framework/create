"""`Picture`: an image stretched to fill its rect, on its own and in a `UI`,
turned with its rect, styled, and faded when disabled."""
from std.testing import TestSuite, assert_equal, assert_true

from create import *

comptime _IMAGE = "../fixtures/test_2x2.png"


def _canvas() raises -> Canvas:
    return Canvas(120, 100, antialiasing=Antialiasing.OFF)


def _assert_same(mut a: Canvas, mut b: Canvas, what: String) raises:
    var x = a.snapshot()
    var y = b.snapshot()
    var inked = 0
    for j in range(x.height()):
        for i in range(x.width()):
            var p = x.pixel(i, j)
            assert_equal(p, y.pixel(i, j), what)
            if p.alpha > 0:
                inked += 1
    assert_true(inked > 0, what + " drew nothing")


def test_a_picture_draws_what_canvas_image_draws() raises -> None:
    var image = Image.load(_IMAGE)
    var app = App()
    var drawn = _canvas()
    var named = _canvas()
    var picture = Picture(image, Rectangle((10, -10), 40, 30))
    picture.update(app, drawn)
    drawn.draw(picture)
    named.image(image, (10, -10), 40, 30)
    _assert_same(drawn, named, "picture")


def test_its_style_tints_and_fades_it() raises -> None:
    var image = Image.load(_IMAGE)
    var app = App()
    var drawn = _canvas()
    var named = _canvas()
    var tinted = Style(tint=Color.RED, opacity=0.5)
    var picture = Picture(image, Rectangle((0, 0), 50, 50), style=tinted)
    picture.update(app, drawn)
    drawn.draw(picture)
    with named.style(tinted):
        named.image(image, (0, 0), 50, 50)
    _assert_same(drawn, named, "tinted picture")


def test_a_turned_rect_puts_each_pixel_where_the_turn_takes_it() raises -> None:
    # The 2 x 2 image stretched to 40 x 20: upright, its top left pixel's
    # middle is at (-10, 5). A quarter turn counter-clockwise takes that to
    # (-5, -10), and its top right pixel's, at (10, 5), to (-5, 10).
    var image = Image.load(_IMAGE)
    var app = App()
    var canvas = Canvas(80, 80, antialiasing=Antialiasing.OFF)
    var picture = Picture(image, Rectangle((0, 0), 40, 20, rotation=PI / 2))
    picture.update(app, canvas)
    canvas.draw(picture)
    assert_equal(canvas.color_at((-5, -10)), image.pixel(0, 0))
    assert_equal(canvas.color_at((-5, 10)), image.pixel(1, 0))
    assert_equal(canvas.color_at((5, -10)), image.pixel(0, 1))
    assert_equal(canvas.color_at((-15, 0)), Color.TRANSPARENT)  # past it


def test_with_no_rect_a_ui_gives_it_its_images_size() raises -> None:
    var ui = UI()
    var picture = ui.add(Picture(Image.solid(30, 20, Color.RED)))
    var app = App()
    var canvas = _canvas()
    ui.update(app, canvas)
    assert_equal(ui[picture].rect.width, 30.0)
    assert_equal(ui[picture].rect.height, 20.0)


def test_set_style_styles_every_picture() raises -> None:
    var ui = UI()
    _ = ui.add(
        Picture(Image.solid(4, 4, Color.WHITE), Rectangle((0, 0), 40, 40))
    )
    ui.set_style(picture=Style(tint=Color.RED))
    var app = App()
    var canvas = _canvas()
    ui.update(app, canvas)
    canvas.draw(ui)
    assert_equal(canvas.color_at((0, 0)), Color.RED)


def test_a_picture_in_a_disabled_part_of_the_tree_is_faded() raises -> None:
    # The picture is in a row in a disabled column: the fade reaches it
    # through both.
    var red = Image.solid(4, 4, Color.RED)
    var ui = UI()
    var column = ui.add(Column(Rectangle((-30, 0), 50, 50)))
    var row = ui.add(Row(Rectangle((0, 0), 50, 50)), column)
    _ = ui.add(Picture(red, Rectangle((0, 0), 20, 20)), row)
    _ = ui.add(Picture(red, Rectangle((30, 0), 20, 20)))
    ui.disable(column)
    var app = App()
    var canvas = _canvas()
    ui.update(app, canvas)
    canvas.draw(ui)
    var faded = canvas.color_at((-30, 0))
    assert_true(faded.alpha > 0 and faded.alpha < 255)  # drawn, but see-through
    assert_equal(canvas.color_at((30, 0)), Color.RED)


def test_a_picture_in_a_ui_ignores_the_canvas_style() raises -> None:
    var ui = UI()
    _ = ui.add(Picture(Image.solid(4, 4, Color.RED), Rectangle((0, 0), 40, 40)))
    var app = App()
    var canvas = _canvas()
    canvas.tint(Color.BLUE)
    canvas.opacity(0.5)
    ui.update(app, canvas)
    canvas.draw(ui)
    assert_equal(canvas.color_at((0, 0)), Color.RED)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
