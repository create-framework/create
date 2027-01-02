"""`Picture`: an image sized in its rect by its `Scaling` and placed by its
alignment, on its own and in a `UI`, turned with its rect, styled, and faded
when disabled."""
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


def test_a_stretched_picture_draws_what_canvas_image_draws() raises -> None:
    var image = Image.load(_IMAGE)
    var app = App()
    var drawn = _canvas()
    var named = _canvas()
    var picture = Picture(
        image, Rectangle((10, -10), 40, 30), scaling=Scaling.STRETCH
    )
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
    var picture = Picture(
        image,
        Rectangle((0, 0), 40, 20, rotation=PI / 2),
        scaling=Scaling.STRETCH,
        style=Style(image_scaling=ImageScaling.SHARP),
    )
    picture.update(app, canvas)
    canvas.draw(picture)
    assert_equal(canvas.color_at((-5, -10)), image.pixel(0, 0))
    assert_equal(canvas.color_at((-5, 10)), image.pixel(1, 0))
    assert_equal(canvas.color_at((5, -10)), image.pixel(0, 1))
    assert_equal(canvas.color_at((-15, 0)), Color.TRANSPARENT)  # past it


def _drawn(var picture: Picture) raises -> Canvas:
    var app = App()
    var canvas = _canvas()
    picture.update(app, canvas)
    canvas.draw(picture)
    return canvas^


def test_a_picture_is_fitted_and_centred_unless_told_otherwise() raises -> None:
    # A 20 x 10 image in a 40 x 40 rect: scaled to 40 x 20, from y -10 to 10.
    var red = Image.solid(20, 10, Color.RED)
    var canvas = _drawn(Picture(red, Rectangle((0, 0), 40, 40)))
    assert_equal(canvas.color_at((-15, 5)), Color.RED)
    assert_equal(canvas.color_at((15, -5)), Color.RED)
    assert_equal(canvas.color_at((0, 15)), Color.TRANSPARENT)  # room above
    assert_equal(canvas.color_at((0, -15)), Color.TRANSPARENT)  # and below


def test_alignment_places_a_fitted_image_in_the_room_left() raises -> None:
    # Fitted to 40 x 20 and placed at the top: from y 0 to 20.
    var red = Image.solid(20, 10, Color.RED)
    var canvas = _drawn(
        Picture(red, Rectangle((0, 0), 40, 40), alignment=Align.TOP)
    )
    assert_equal(canvas.color_at((0, 15)), Color.RED)
    assert_equal(canvas.color_at((0, -5)), Color.TRANSPARENT)


def test_cover_fills_the_rect_and_cuts_off_the_rest() raises -> None:
    # The 2 x 2 image covering a 40 x 20 rect is 40 x 40. Placed at the
    # top, its top row, from y -10 to 10, fills the rect, and its bottom
    # row is cut off below it.
    var image = Image.load(_IMAGE)
    var canvas = _drawn(
        Picture(
            image,
            Rectangle((0, 0), 40, 20),
            scaling=Scaling.COVER,
            alignment=Align.TOP,
            style=Style(image_scaling=ImageScaling.SHARP),
        )
    )
    assert_equal(canvas.color_at((-10, -5)), image.pixel(0, 0))
    assert_equal(canvas.color_at((10, -5)), image.pixel(1, 0))
    assert_equal(canvas.color_at((0, -15)), Color.TRANSPARENT)  # cut off


def test_off_draws_the_image_at_its_own_size() raises -> None:
    # 20 x 10 in the bottom left corner of a 40 x 40 rect: x -20 to 0,
    # y -20 to -10.
    var red = Image.solid(20, 10, Color.RED)
    var canvas = _drawn(
        Picture(
            red,
            Rectangle((0, 0), 40, 40),
            scaling=Scaling.OFF,
            alignment=Align.BOTTOM_LEFT,
        )
    )
    assert_equal(canvas.color_at((-10, -15)), Color.RED)
    assert_equal(canvas.color_at((10, -15)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((-10, 0)), Color.TRANSPARENT)


def test_off_cuts_off_an_image_larger_than_the_rect() raises -> None:
    var red = Image.solid(60, 60, Color.RED)
    var canvas = _drawn(
        Picture(red, Rectangle((0, 0), 40, 40), scaling=Scaling.OFF)
    )
    assert_equal(canvas.color_at((15, 15)), Color.RED)
    assert_equal(canvas.color_at((25, 0)), Color.TRANSPARENT)  # cut off


def test_a_picture_stretched_across_a_column_keeps_its_shape() raises -> None:
    # The column stretches the picture's rect to its 100 wide, but the
    # 20 x 10 image is fitted into it, so it stays 20 x 10, centred.
    var ui = UI()
    var column = ui.add(Column(Rectangle((0, 0), 100, 10)))
    var picture = ui.add(Picture(Image.solid(20, 10, Color.RED)), column)
    var app = App()
    var canvas = _canvas()
    ui.update(app, canvas)
    canvas.draw(ui)
    assert_equal(ui[picture].rect.width, 100.0)
    assert_equal(canvas.color_at((5, 0)), Color.RED)
    assert_equal(canvas.color_at((30, 0)), Color.TRANSPARENT)


def test_scaling_prints_as_written() raises -> None:
    assert_equal(String(Scaling.FIT), "Scaling.FIT")
    assert_equal(String(Scaling.COVER), "Scaling.COVER")
    assert_equal(String(Scaling.STRETCH), "Scaling.STRETCH")
    assert_equal(String(Scaling.OFF), "Scaling.OFF")
    assert_equal(String(Scaling(9)), "Scaling(9)")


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
