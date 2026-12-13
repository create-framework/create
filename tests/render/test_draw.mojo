"""`canvas.draw(shape)`: the canvas draws every shape and curve itself, and
drawing one paints exactly what the named method for its kind paints. A
program's own `Drawable` made of shapes draws as its parts.

Offscreen 120 x 100 canvases, antialiasing off, compared pixel for pixel.
"""
from std.testing import TestSuite, assert_equal, assert_true

from create import *


def _canvas() raises -> Canvas:
    var canvas = Canvas(120, 100, antialiasing=Antialiasing.OFF)
    canvas.fill(Color(0x40, 0x80, 0xFF))
    canvas.stroke(Color.BLACK, thickness=3)
    return canvas^


def _assert_same(mut a: Canvas, mut b: Canvas, what: String) raises:
    var x = a.snapshot()
    var y = b.snapshot()
    var inked = 0
    for j in range(x.height()):
        for i in range(x.width()):
            var p = x.pixel(i, j)
            if p != y.pixel(i, j):
                assert_equal(p, y.pixel(i, j), what)
            if p != Color.TRANSPARENT:
                inked += 1
    assert_true(inked > 0, what + " drew nothing")


def test_draw_matches_each_named_method() raises -> None:
    var drawn = _canvas()
    var named = _canvas()
    drawn.draw(Rectangle((-30.0, 20.0), 40.0, 30.0, corner_radius=6.0))
    named.rectangle((-30.0, 20.0), 40.0, 30.0, corner_radius=6.0)
    drawn.draw(Circle((30.0, 20.0), 18.0))
    named.circle((30.0, 20.0), 18.0)
    drawn.draw(Triangle((-50.0, -40.0), (-10.0, -40.0), (-30.0, -5.0)))
    named.triangle((-50.0, -40.0), (-10.0, -40.0), (-30.0, -5.0))
    drawn.draw(Sector((20.0, -30.0), 25.0, 0.2, 2.0, corner_radius=4.0))
    named.sector((20.0, -30.0), 25.0, 0.2, 2.0, corner_radius=4.0)
    _assert_same(drawn, named, "regions")


def test_draw_matches_polygons() raises -> None:
    var drawn = _canvas()
    var named = _canvas()
    drawn.draw(
        Polygon(
            Point(-40.0, -30.0),
            Point(40.0, -30.0),
            Point(0.0, 10.0),
            Point(30.0, 40.0),
            Point(-30.0, 40.0),
            corner_radius=3.0,
        )
    )
    named.polygon(
        (-40.0, -30.0),
        (40.0, -30.0),
        (0.0, 10.0),
        (30.0, 40.0),
        (-30.0, 40.0),
        corner_radius=3.0,
    )
    _assert_same(drawn, named, "polygon")


def test_polygon_takes_a_list() raises -> None:
    var listed = _canvas()
    var named = _canvas()
    var vertices = List[Point]()
    for i in range(5):
        vertices.append(Point(Vector.from_angle(TAU * Float64(i) / 5.0, 40.0)))
    listed.polygon(vertices.copy(), corner_radius=3.0)
    named.draw(Polygon(vertices^, corner_radius=3.0))
    _assert_same(listed, named, "polygon list")


def test_draw_matches_lines_and_curves() raises -> None:
    var drawn = _canvas()
    var named = _canvas()
    drawn.draw(Line((-55.0, -45.0), (55.0, -35.0)))
    named.line((-55.0, -45.0), (55.0, -35.0))
    drawn.draw(Bezier((-50.0, 0.0), (-20.0, 40.0), (20.0, -40.0), (50.0, 0.0)))
    named.bezier((-50.0, 0.0), (-20.0, 40.0), (20.0, -40.0), (50.0, 0.0))
    drawn.draw(Arc((0.0, 10.0), 30.0, 0.0, PI))
    named.arc((0.0, 10.0), 30.0, 0.0, PI)
    var points: List[Point] = [
        Point(-50.0, 40.0),
        Point(-10.0, 30.0),
        Point(20.0, 45.0),
        Point(50.0, 35.0),
    ]
    drawn.draw(Spline(points.copy()))
    named.spline(points^)
    _assert_same(drawn, named, "curves")


@fieldwise_init
struct _Badge(Drawable):
    """A program's own type: a rounded plate with a disc on it."""

    var plate: Rectangle
    var disc: Circle

    def draw_to(self, mut canvas: Canvas):
        canvas.draw(self.plate)
        canvas.draw(self.disc)


def test_a_compound_drawable_draws_its_parts() raises -> None:
    var badge = _Badge(
        Rectangle((0.0, 0.0), 80.0, 50.0, corner_radius=10.0),
        Circle((20.0, 0.0), 12.0),
    )
    var drawn = _canvas()
    drawn.draw(badge)
    var parts = _canvas()
    parts.draw(badge.plate)
    parts.draw(badge.disc)
    _assert_same(drawn, parts, "badge")


def _draw_all[G: Geometry](mut canvas: Canvas, shapes: List[G]):
    for shape in shapes:
        canvas.draw(shape)


def test_a_generic_helper_draws_any_geometry() raises -> None:
    var circles: List[Circle] = [
        Circle((-30.0, 0.0), 10.0),
        Circle((0.0, 0.0), 10.0),
        Circle((30.0, 0.0), 10.0),
    ]
    var drawn = _canvas()
    _draw_all(drawn, circles)
    var named = _canvas()
    for c in circles:
        named.circle(c.position, c.radius)
    _assert_same(drawn, named, "helper")


def test_draw_uses_the_current_style() raises -> None:
    var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
    canvas.disable_stroke()
    with canvas.style(fill=Color.RED):
        canvas.draw(Rectangle((0.0, 0.0), 40.0, 40.0))
    canvas.fill(Color.GREEN)
    canvas.draw(Circle((35.0, 35.0), 8.0))
    assert_equal(canvas.color_at((0.0, 0.0)), Color.RED)
    assert_equal(canvas.color_at((35.0, 35.0)), Color.GREEN)


def test_draw_in_a_style_applies_it_for_that_call_alone() raises -> None:
    var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
    canvas.disable_stroke()
    canvas.fill(Color.GREEN)
    canvas.draw(
        Rectangle((-25.0, 0.0), 40.0, 40.0), style=Style(fill=Color.RED)
    )
    canvas.draw(Rectangle((25.0, 0.0), 40.0, 40.0))
    assert_equal(canvas.color_at((-25.0, 0.0)), Color.RED)
    assert_equal(canvas.color_at((25.0, 0.0)), Color.GREEN)


def test_draw_in_a_style_keeps_the_parts_it_leaves_unset() raises -> None:
    var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
    canvas.fill(Color.GREEN)
    canvas.disable_stroke()
    # names only the stroke: the fill stays green
    canvas.draw(
        Rectangle((0.0, 0.0), 60.0, 60.0),
        style=Style(stroke=Color.BLUE, stroke_thickness=6),
    )
    assert_equal(canvas.color_at((0.0, 0.0)), Color.GREEN)
    assert_equal(canvas.color_at((29.0, 0.0)), Color.BLUE)


@fieldwise_init
struct _Target(Drawable):
    """A program's own type whose parts take styles of their own: a ring in
    the style around it, and a blue bull's-eye."""

    var ring: Circle
    var centre: Circle

    def draw_to(self, mut canvas: Canvas):
        canvas.draw(self.ring)
        canvas.draw(self.centre, style=Style(fill=Color.BLUE))


def test_styles_nest_through_a_drawable() raises -> None:
    var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
    canvas.disable_stroke()
    canvas.fill(Color.GREEN)
    var target = _Target(Circle((0.0, 0.0), 40.0), Circle((0.0, 0.0), 10.0))
    canvas.draw(target, style=Style(fill=Color.RED))
    canvas.draw(Circle((40.0, 40.0), 5.0))
    assert_equal(canvas.color_at((0.0, 0.0)), Color.BLUE)
    assert_equal(canvas.color_at((25.0, 0.0)), Color.RED)
    assert_equal(canvas.color_at((40.0, 40.0)), Color.GREEN)


def _text_canvas() raises -> Canvas:
    var canvas = Canvas(120, 100, antialiasing=Antialiasing.OFF)
    canvas.text_color(Color.BLACK)
    canvas.font_size(14)
    return canvas^


def test_text_draws_what_canvas_text_draws() raises -> None:
    var drawn = _text_canvas()
    var named = _text_canvas()
    drawn.draw(Text("Hello", (0.0, 20.0)))
    named.text("Hello", (0.0, 20.0))
    drawn.text_alignment(Align.TOP_LEFT)
    named.text_alignment(Align.TOP_LEFT)
    drawn.draw(Text("one two three four", (-55.0, 0.0), width=60))
    named.text("one two three four", (-55.0, 0.0), 60.0)
    _assert_same(drawn, named, "text")


def test_text_takes_a_style_of_its_own() raises -> None:
    var drawn = _text_canvas()
    var named = _text_canvas()
    drawn.draw(Text("Red", (0.0, 0.0)), style=Style(text_color=Color.RED))
    with named.style(text_color=Color.RED):
        named.text("Red", (0.0, 0.0))
    _assert_same(drawn, named, "styled text")


def test_text_moves_as_a_value() raises -> None:
    var text = Text("Hi", (1.0, 2.0))
    assert_equal(text.move_by(Vector(10, 0)).position, Point(11.0, 2.0))
    assert_equal(text.move_to((5.0, 5.0)).position, Point(5.0, 5.0))
    assert_equal(text.position, Point(1.0, 2.0))
    assert_equal(text, Text("Hi", (1.0, 2.0)))
    assert_true(text != Text("Hi", (1.0, 2.0), width=40))


def test_text_prints_as_source() raises -> None:
    assert_equal(
        String(Text("Hi", (1.0, 2.0))),
        'Text(value="Hi", position=Point(1.0, 2.0))',
    )
    assert_equal(
        String(Text('say "hi"\n', (0.0, 0.0), width=50)),
        'Text(value="say \\"hi\\"\\n", position=Point(0.0, 0.0), width=50.0)',
    )


def _ink_inside(mut canvas: Canvas, bounds: Rectangle, what: String) raises:
    """Every pixel the text inked lies within `bounds`, give or take a pixel,
    and the ink reaches near each of its four sides."""
    var image = canvas.snapshot()
    var grown = bounds.inset(-1.0)
    var reach_left = False
    var reach_right = False
    var reach_top = False
    var reach_bottom = False
    for j in range(image.height()):
        for i in range(image.width()):
            if image.pixel(i, j).alpha == 0:
                continue
            var p = Point(Float64(i) - 59.5, 49.5 - Float64(j))
            assert_true(grown.contains(p), what + ": ink outside " + String(p))
            reach_left = reach_left or p.x < bounds.left() + 3
            reach_right = reach_right or p.x > bounds.right() - 3
            # The box runs from the font's ascent to its descent, which
            # leave room above capitals for accents.
            reach_top = reach_top or p.y > bounds.top() - bounds.height * 0.4
            reach_bottom = reach_bottom or (
                p.y < bounds.bottom() + bounds.height * 0.4
            )
    assert_true(reach_left and reach_right, what + ": ink misses a side")
    assert_true(reach_top and reach_bottom, what + ": ink misses top or bottom")


def test_bounds_cover_the_drawn_text_under_each_alignment() raises -> None:
    var alignments = [Align.TOP_LEFT, Align.CENTER, Align.BOTTOM_RIGHT]
    for align in alignments:
        var canvas = Canvas(120, 100, antialiasing=Antialiasing.OFF)
        canvas.background(Color.TRANSPARENT)
        canvas.text_color(Color.BLACK)
        canvas.font_size(16)
        canvas.text_alignment(align)
        var text = Text("Hilly", (5.0, -5.0))
        canvas.draw(text)
        _ink_inside(canvas, canvas.bounds(text), String(align))


def test_bounds_follow_the_alignment() raises -> None:
    var canvas = _text_canvas()
    var text = Text("Hello", (10.0, 20.0))
    canvas.text_alignment(Align.TOP_LEFT)
    var corner = canvas.bounds(text)
    assert_equal(corner.left(), 10.0)
    assert_equal(corner.top(), 20.0)
    assert_equal(corner.width, canvas.text_width("Hello"))
    assert_equal(corner.height, canvas.text_height("Hello"))
    canvas.text_alignment(Align.CENTER)
    assert_equal(canvas.bounds(text).position, Point(10.0, 20.0))


def test_bounds_wrap_and_take_a_style() raises -> None:
    var canvas = _text_canvas()
    var text = Text("one two three four", (0.0, 0.0), width=60)
    var wrapped = canvas.bounds(text)
    assert_equal(wrapped.width, canvas.text_width(text.value, width=60))
    assert_equal(wrapped.height, canvas.text_height(text.value, width=60))
    var bigger = canvas.bounds(text, style=Style(font_size=28))
    assert_true(bigger.height > wrapped.height)
    assert_equal(canvas.bounds(text), wrapped)  # the style is as it was


comptime _IMAGE = "../fixtures/test_2x2.png"


def test_picture_draws_what_canvas_image_draws() raises -> None:
    var image = Image.load(_IMAGE)
    var drawn = _canvas()
    var named = _canvas()
    drawn.draw(Picture(image, (-30.0, 20.0)))
    named.image(image, (-30.0, 20.0))
    drawn.draw(Picture(image, (10.0, -10.0), 40, 30))
    named.image(image, (10.0, -10.0), 40, 30)
    _assert_same(drawn, named, "picture")


def test_picture_takes_a_style_of_its_own() raises -> None:
    var image = Image.load(_IMAGE)
    var drawn = _canvas()
    var named = _canvas()
    var tinted = Style(tint=Color.RED, opacity=0.5)
    drawn.draw(Picture(image, (0.0, 0.0), 50.0, 50.0), style=tinted)
    with named.style(tinted):
        named.image(image, (0.0, 0.0), 50.0, 50.0)
    _assert_same(drawn, named, "tinted picture")


def test_picture_is_placed_as_a_value() raises -> None:
    var picture = Picture(Image.load(_IMAGE), (5.0, 5.0), 40, 20)
    assert_equal(picture.bounds(), Rectangle((5.0, 5.0), 40.0, 20.0))
    assert_equal(Picture(picture.image, (0.0, 0.0)).bounds().width, 2.0)
    assert_equal(picture.move_by(Vector(10, 0)).position, Point(15.0, 5.0))
    assert_equal(picture.move_to((0.0, 0.0)).position, Point(0.0, 0.0))
    assert_equal(picture.position, Point(5.0, 5.0))


def test_a_turned_picture_puts_each_pixel_where_the_turn_takes_it() raises -> (
    None
):
    # The 2 x 2 image stretched to 40 x 20: upright, its top left pixel's
    # middle is at (-10, 5). A quarter turn counter-clockwise takes that to
    # (-5, -10), and its top right pixel's, at (10, 5), to (-5, 10).
    var image = Image.load(_IMAGE)
    var canvas = Canvas(80, 80, antialiasing=Antialiasing.OFF)
    canvas.draw(Picture(image, (0.0, 0.0), 40, 20, rotation=PI / 2))
    assert_equal(canvas.color_at((-5.0, -10.0)), image.pixel(0, 0))
    assert_equal(canvas.color_at((-5.0, 10.0)), image.pixel(1, 0))
    assert_equal(canvas.color_at((5.0, -10.0)), image.pixel(0, 1))
    assert_equal(canvas.color_at((-15.0, 0.0)), Color.TRANSPARENT)  # past it


def test_a_turned_pictures_bounds_turn_with_it() raises -> None:
    var picture = Picture(Image.load(_IMAGE), (5.0, 5.0), 40, 20, rotation=1.0)
    assert_equal(
        picture.bounds(), Rectangle((5.0, 5.0), 40.0, 20.0, rotation=1.0)
    )
    assert_equal(picture.move_by(Vector(10, 0)).rotation, 1.0)


def _ring() -> Shape:
    """A disc of radius 40 with a hole of radius 20, both wound alike."""
    return Shape(Circle((0, 0), 40)).add(Circle((0, 0), 20))


def _plain(fill: Color) raises -> Canvas:
    var canvas = Canvas(120, 100, antialiasing=Antialiasing.OFF)
    canvas.fill(fill)
    canvas.disable_stroke()
    return canvas^


def test_a_shape_leaves_its_hole_empty() raises -> None:
    var canvas = _plain(Color.RED)
    canvas.draw(_ring())
    assert_equal(canvas.color_at((0, 0)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((15, 0)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((30, 0)), Color.RED)
    assert_equal(canvas.color_at((0, -30)), Color.RED)
    assert_equal(canvas.color_at((45, 0)), Color.TRANSPARENT)


def test_nonzero_fills_a_hole_wound_alike() raises -> None:
    var canvas = _plain(Color.RED)
    canvas.draw(_ring().with(fill_rule=FillRule.NONZERO))
    assert_equal(canvas.color_at((0, 0)), Color.RED)
    assert_equal(canvas.color_at((30, 0)), Color.RED)


def test_a_shape_strokes_every_outline() raises -> None:
    var canvas = Canvas(120, 100, antialiasing=Antialiasing.OFF)
    canvas.disable_fill()
    canvas.stroke(Color.BLACK, thickness=4)
    canvas.draw(_ring())
    assert_equal(canvas.color_at((39, 0)), Color.BLACK)
    assert_equal(canvas.color_at((21, 0)), Color.BLACK)
    assert_equal(canvas.color_at((30, 0)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((0, 0)), Color.TRANSPARENT)


def test_a_shape_fills_its_curves() raises -> None:
    # A tab: a square whose top bulges up to y = 30.
    var tab = (
        Path((-20, -20))
        .line_to((20, -20))
        .line_to((20, 0))
        .bezier_to((20, 40), (-20, 40), (-20, 0))
        .close()
    )
    var canvas = _plain(Color.RED)
    canvas.draw(tab)
    assert_equal(canvas.color_at((0, -10)), Color.RED)
    assert_equal(canvas.color_at((0, 25)), Color.RED)
    assert_equal(canvas.color_at((0, 35)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((18, 25)), Color.TRANSPARENT)


def _corner() -> Path:
    """An L: up the left side, then along the top."""
    return Path((-30, -30)).line_to((-30, 30)).line_to((30, 30))


def test_an_open_path_is_stroked_without_a_closing_edge() raises -> None:
    var canvas = Canvas(120, 100, antialiasing=Antialiasing.OFF)
    canvas.fill(Color.RED)
    canvas.stroke(Color.BLACK, thickness=4)
    canvas.draw(_corner())
    assert_equal(canvas.color_at((-30, 0)), Color.BLACK)
    assert_equal(canvas.color_at((0, 30)), Color.BLACK)
    # On the edge a closed outline would have, and inside it: neither
    # stroked nor filled.
    assert_equal(canvas.color_at((0, 0)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((-20, 10)), Color.TRANSPARENT)


def test_an_open_path_has_the_stroke_s_cap_at_both_ends() raises -> None:
    var butt = Canvas(120, 100, antialiasing=Antialiasing.OFF)
    butt.stroke(Color.BLACK, thickness=6)
    butt.stroke_cap(StrokeCap.BUTT)
    butt.draw(_corner())
    assert_equal(butt.color_at((31.5, 30)), Color.TRANSPARENT)
    assert_equal(butt.color_at((-30, -31.5)), Color.TRANSPARENT)
    var square = Canvas(120, 100, antialiasing=Antialiasing.OFF)
    square.stroke(Color.BLACK, thickness=6)
    square.stroke_cap(StrokeCap.SQUARE)
    square.draw(_corner())
    assert_equal(square.color_at((31.5, 30)), Color.BLACK)
    assert_equal(square.color_at((-30, -31.5)), Color.BLACK)


def test_an_open_path_ending_at_its_start_keeps_its_caps() raises -> None:
    # A triangle's outline, left open at (-30, -30).
    var triangle = (
        Path((-30, -30)).line_to((30, -30)).line_to((0, 30)).line_to((-30, -30))
    )
    var canvas = Canvas(120, 100, antialiasing=Antialiasing.OFF)
    canvas.stroke(Color.BLACK, thickness=6)
    canvas.stroke_cap(StrokeCap.BUTT)
    canvas.draw(triangle)
    # Closed, the corner at the start would be mitred out past it; open,
    # its butt ends stop there.
    assert_equal(canvas.color_at((-33.5, -31)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((-20, -30)), Color.BLACK)


def test_a_path_of_one_point_is_drawn_as_a_dot() raises -> None:
    var canvas = Canvas(120, 100, antialiasing=Antialiasing.OFF)
    canvas.stroke(Color.BLACK, thickness=20)
    canvas.stroke_cap(StrokeCap.ROUND)
    canvas.draw(Path((10, 10)))
    assert_equal(canvas.color_at((10, 10)), Color.BLACK)
    assert_equal(canvas.color_at((16, 10)), Color.BLACK)
    assert_equal(canvas.color_at((22, 10)), Color.TRANSPARENT)


def test_a_path_from_an_arc_of_negative_radius_draws_nothing() raises -> None:
    var canvas = Canvas(120, 100, antialiasing=Antialiasing.OFF)
    canvas.stroke(Color.BLACK, thickness=4)
    canvas.draw(Path(Arc((0, 0), -40, 0, PI)))
    assert_equal(canvas.color_at((0, -40)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((40, 0)), Color.TRANSPARENT)


def test_a_clip_to_a_shape_keeps_nothing_in_its_hole() raises -> None:
    var canvas = _plain(Color.RED)
    with canvas.clip(_ring()):
        canvas.rectangle((0, 0), 120, 100)
    assert_equal(canvas.color_at((0, 0)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((30, 0)), Color.RED)
    assert_equal(canvas.color_at((50, 40)), Color.TRANSPARENT)
    var inverted = _plain(Color.RED)
    with inverted.clip(_ring(), invert=True):
        inverted.rectangle((0, 0), 120, 100)
    assert_equal(inverted.color_at((0, 0)), Color.RED)
    assert_equal(inverted.color_at((30, 0)), Color.TRANSPARENT)
    assert_equal(inverted.color_at((50, 40)), Color.RED)


def test_a_shape_casts_its_shadow_into_its_hole() raises -> None:
    var canvas = _plain(Color.RED)
    with canvas.style(
        shadow=Color.BLACK, shadow_offset=Vector(8, 0), shadow_blur=0
    ):
        canvas.draw(_ring())
    # The shadow is the ring moved right by 8: it shows in the hole's left
    # half, and the hole's middle stays empty.
    assert_equal(canvas.color_at((-14, 0)), Color.BLACK)
    assert_equal(canvas.color_at((0, 0)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((30, 0)), Color.RED)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
