"""The elements `_svg_writer.mojo` writes for a frame's commands: which ones,
and that they draw what the frame does. `Drawing` reads back what it
supports, and its pixels are compared with the frame's own.

A 200 x 120 canvas, at the design size unless a test says otherwise.
"""

from std.os import makedirs
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_true,
)

from create import *
from create.data import XML
from create.drawing._svg_writer import _number

comptime _FOLDER = "/tmp/create_test_svg_writer"
comptime _Scene = def(mut Canvas) thin raises -> None


struct Written[scene: _Scene, transparent: Bool](Program):
    """Draws `scene` and writes the frame."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        Self.scene(canvas)
        canvas.save_svg(_path(), Self.transparent)


struct ReadBack(Program):
    """Draws the file `Written` wrote."""

    var drawing: Drawing

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.drawing = Drawing.load(_path())

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.draw(self.drawing)


def _path() -> String:
    return String(_FOLDER, "/frame.svg")


def _write[
    scene: _Scene, *, transparent: Bool = False
](window_width: Int = 200, window_height: Int = 120) raises -> XML:
    """The document written for `scene`, in a window that may be larger than
    the 200 x 120 design."""
    makedirs(_FOLDER, exist_ok=True)
    _ = run_headless[Written[scene, transparent]](
        200, 120, window_size=(window_width, window_height)
    )
    return XML.load(_path())


def _shapes(document: XML) -> List[XML]:
    """The document's elements, without its definitions and background."""
    var shapes = List[XML]()
    for child in document.children():
        if child.name() != "defs" and not (
            child.name() == "rect" and not child.has_attribute("x")
        ):
            shapes.append(child)
    return shapes^


def _names(elements: List[XML]) -> String:
    var names = String()
    for element in elements:
        if names.byte_length() > 0:
            names += " "
        names += element.name()
    return names^


def _is_flat(image: Image, x: Int, y: Int) -> Bool:
    """Whether the pixels round `(x, y)` are all alike: no edge is near."""
    for dy in range(-1, 2):
        for dx in range(-1, 2):
            if _differ(image.pixel(x + dx, y + dy), image.pixel(x, y)) > 2:
                return False
    return True


def _differ(a: Color, b: Color) -> Int:
    return max(
        abs(Int(a.red) - Int(b.red)),
        max(abs(Int(a.green) - Int(b.green)), abs(Int(a.blue) - Int(b.blue))),
    )


def _assert_reads_back[scene: _Scene](most: Int = 2) raises:
    """Assert that the file written for `scene` draws as the frame does, each
    pixel away from an edge within `most` levels, and that it holds no
    image."""
    makedirs(_FOLDER, exist_ok=True)
    var frame = run_headless[Written[scene, False]](200, 120)
    var file = open(_path(), "r").read()
    assert_false("<image" in file, file)
    var read = run_headless[ReadBack](200, 120)
    for y in range(1, 119):
        for x in range(1, 199):
            var a = frame.pixel(x, y)
            var b = read.pixel(x, y)
            if (
                _differ(a, b) > most
                and _is_flat(frame, x, y)
                and _is_flat(read, x, y)
            ):
                raise Error(
                    "at ", x, ", ", y, ": ", a, " became ", b, "\n", file
                )


# Numbers


def test_a_number_is_rounded_without_trailing_zeros() raises -> None:
    assert_equal(_number(0.0), "0")
    assert_equal(_number(12.0), "12")
    assert_equal(_number(-0.5), "-0.5")
    assert_equal(_number(1.0 / 3.0), "0.333")
    assert_equal(_number(2.0 / 3.0), "0.667")
    assert_equal(_number(0.05), "0.05")
    assert_equal(_number(1.9996), "2")
    assert_equal(_number(-0.0001), "0", "no -0")
    assert_equal(_number(0.00012345678, 8), "0.00012346")


# The document


def _circle_in_the_middle(mut canvas: Canvas) raises:
    canvas.background(Color(10, 20, 30))
    canvas.disable_stroke()
    canvas.fill(Color(255, 0, 0, 51))
    canvas.circle((0, 0), 25)


def test_the_document_is_the_design_size_with_y_down() raises -> None:
    var document = _write[_circle_in_the_middle]()
    assert_equal(document.string("width"), "200")
    assert_equal(document.string("height"), "120")
    assert_equal(document.string("viewBox"), "0 0 200 120")
    var children = document.children()
    assert_equal(_names(children), "rect circle")
    assert_equal(children[0].string("fill"), "#0a141e")
    ref circle = children[1]
    assert_equal(circle.string("cx"), "100")
    assert_equal(circle.string("cy"), "60")
    assert_equal(circle.string("r"), "25")
    assert_equal(circle.string("fill"), "#ff0000")
    assert_equal(circle.string("fill-opacity"), "0.2")


def test_the_window_size_changes_nothing() raises -> None:
    var small = String(_write[_solid_shapes]())
    var large = String(_write[_solid_shapes](437, 311))
    assert_equal(small, large)


def test_a_transparent_document_has_no_background() raises -> None:
    var document = _write[_circle_in_the_middle, transparent=True]()
    assert_equal(_names(document.children()), "circle")


def _covered_by_a_background(mut canvas: Canvas) raises:
    canvas.rectangle((0, 0), 40, 40)
    canvas.background(Color.WHITE)
    canvas.disable_fill()
    canvas.disable_stroke()
    canvas.rectangle((0, 0), 40, 40)  # shows nothing


def test_what_shows_nothing_is_left_out() raises -> None:
    var document = _write[_covered_by_a_background]()
    assert_equal(_names(document.children()), "rect")
    assert_equal(document.children()[0].string("fill"), "#ffffff")


def _at_a_nan(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.circle((FloatLiteral.nan, 0), 10)
    canvas.line((0, 0), (FloatLiteral.infinity, 0))
    canvas.triangle((0, 0), (FloatLiteral.nan, 0), (5, 5))


def test_a_shape_with_no_place_is_left_out() raises -> None:
    assert_equal(_names(_write[_at_a_nan]().children()), "rect")


struct RegionPastTheScreen(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.WHITE)
        canvas.circle((90, 0), 30)
        canvas.save_svg(Rectangle((100, 0), 60, 50), _path())


def test_a_region_past_the_screen_is_cut_at_its_edge() raises -> None:
    makedirs(_FOLDER, exist_ok=True)
    _ = run_headless[RegionPastTheScreen](200, 120)
    var document = XML.load(_path())
    assert_equal(document.string("viewBox"), "0 0 60 50")
    var group = document.child("g")
    assert_equal(group.string("clip-path"), "url(#clip1)")
    assert_equal(_names(group.children()), "rect circle")
    assert_equal(group.child("circle").string("cx"), "20")
    var screen = document.child("defs").child("clipPath").child("rect")
    assert_equal(screen.string("x"), "-170")
    assert_equal(screen.string("width"), "200")


# Shapes


def _solid_shapes(mut canvas: Canvas) raises:
    """One of each shape, and one of each curve."""
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(Color.BLUE)
    canvas.rectangle((-80, 40), 30, 20)
    canvas.rectangle((-40, 40), 30, 20, corner_radius=6)
    canvas.circle((0, 40), 10)
    canvas.ellipse((35, 40), 30, 16, rotation=0.4)
    canvas.draw(Capsule((60, 35), (80, 45), 6))
    canvas.triangle((-90, 5), (-60, 5), (-75, 25))
    canvas.triangle((-50, 5), (-20, 5), (-35, 25), corner_radius=4)
    canvas.polygon((-10, 5), (15, 8), (5, 25))
    canvas.polygon((25, 5), (55, 8), (45, 25), corner_radius=4)
    canvas.sector((75, 5), 18, 0.3, 2.0)
    canvas.draw(Sector((-75, -30), 18, 0.3, -4.0, corner_radius=3))
    canvas.draw(Shape(Circle((-35, -25), 15)).add(Circle((-35, -25), 7)))
    canvas.stroke(Color.RED, thickness=4)
    canvas.line((0, -40), (30, -10))
    canvas.bezier((40, -40), (50, 10), (70, -60), (85, -10))


def test_every_shape_draws_as_the_frame_does() raises -> None:
    _assert_reads_back[_solid_shapes]()
    assert_equal(
        _names(_shapes(XML.load(_path()))),
        (
            "rect rect circle path path path path path path path path path"
            " line path"
        ),
    )


def test_a_curve_stays_a_curve() raises -> None:
    var shapes = _shapes(_write[_solid_shapes]())
    # An ellipse is eight Béziers at most, however large it is drawn.
    var ellipse = shapes[3].string("d")
    assert_true(ellipse.count("C") > 0 and ellipse.count("C") <= 8, ellipse)
    assert_equal(ellipse.count("L"), 0)
    assert_equal(shapes[11].string("fill-rule"), "evenodd")


def _mapped_shapes(mut canvas: Canvas) raises:
    """Stroked shapes moved, scaled, and turned."""
    canvas.background(Color.WHITE)
    canvas.fill(Color.YELLOW)
    canvas.stroke(Color.RED, thickness=6)
    with canvas.transform(Transform(translation=Vector(-60, 0), scale=1.5)):
        canvas.rectangle((0, 0), 30, 20)
    with canvas.transform(Transform(rotation=0.5)):
        canvas.rectangle((0, 0), 40, 30, corner_radius=8)


def test_a_transform_moves_shapes_and_their_strokes() raises -> None:
    _assert_reads_back[_mapped_shapes]()
    var shapes = _shapes(XML.load(_path()))
    assert_false(shapes[0].has_attribute("transform"), "only moved and scaled")
    assert_equal(shapes[0].string("stroke-width"), "9")
    assert_true(shapes[1].has_attribute("transform"))


def _stretched_shapes(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.stroke(Color.RED, thickness=6)
    with canvas.transform(
        Transform(translation=Vector(60, 0), scale_x=2.0, scale_y=0.8)
    ):
        canvas.circle((0, 0), 15)
        canvas.line((0, 0), (10, 10))


def test_only_a_shapes_stroke_stretches_with_it() raises -> None:
    var shapes = _shapes(_write[_stretched_shapes]())
    assert_equal(shapes[0].string("transform"), "matrix(2 0 0 -0.8 160 60)")
    # A line is as thick whichever way it runs.
    assert_false(shapes[1].has_attribute("transform"))
    assert_equal(shapes[1].string("x2"), "180")
    assert_equal(shapes[1].string("y2"), "52")
    # 6 units under an area scale of 1.6.
    assert_equal(shapes[1].string("stroke-width"), "7.589")


def _turned_and_scaled_strokes(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_fill()
    canvas.stroke(Color.RED, thickness=4)
    with canvas.transform(Transform(rotation=0.5) @ Transform(scale=4.0)):
        canvas.line((-10, 0), (10, 0))
        canvas.bezier((-10, -8), (-4, -2), (4, -14), (10, -8))
        canvas.stroke_dash(StrokeDash(12, 6))
        canvas.line((-10, 5), (10, 5))
        canvas.stroke_alignment(StrokeAlign.CENTER)
        canvas.rectangle((14, 0), 5, 8)


def test_a_turned_strokes_thickness_is_the_frames() raises -> None:
    _assert_reads_back[_turned_and_scaled_strokes]()
    var shapes = _shapes(XML.load(_path()))
    assert_equal(_names(shapes), "line path path path")
    for shape in shapes:
        assert_equal(shape.string("stroke-width"), "16")
    assert_equal(shapes[2].string("stroke-dasharray"), "48 24")


# Strokes


def _box_strokes(mut canvas: Canvas) raises:
    """Rectangles and circles at each alignment, opaque and translucent."""
    canvas.background(Color.WHITE)
    canvas.fill(Color.YELLOW)
    var x = -75.0
    for alignment in [
        StrokeAlign.INSIDE,
        StrokeAlign.CENTER,
        StrokeAlign.OUTSIDE,
    ]:
        canvas.stroke_alignment(alignment)
        canvas.stroke(Color.RED, thickness=6)
        canvas.rectangle((x, 35), 30, 24)
        canvas.stroke(Color(255, 0, 0, 128), thickness=6)
        canvas.rectangle((x + 40, 35), 24, 24, corner_radius=8)
        canvas.circle((x, -20), 16)
        x += 75.0
    canvas.stroke_alignment(StrokeAlign.INSIDE)
    canvas.stroke(Color.BLUE, thickness=20)
    canvas.rectangle((-35, -20), 24, 12)  # all stroke
    canvas.stroke_alignment(StrokeAlign.CENTER)
    canvas.stroke_join(StrokeJoin.ROUND)
    canvas.stroke(Color.BLUE, thickness=8)
    canvas.rectangle((40, -25), 20, 20)


def test_a_boxs_stroke_lies_where_the_frames_does() raises -> None:
    _assert_reads_back[_box_strokes]()


def _shape_strokes(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.fill(Color.YELLOW)
    canvas.stroke(Color.RED, thickness=6)
    canvas.triangle((-90, 0), (-40, 0), (-65, 45))
    canvas.stroke_alignment(StrokeAlign.OUTSIDE)
    canvas.ellipse((0, 20), 40, 30)
    canvas.fill(Color(255, 255, 0, 128))
    canvas.ellipse((60, 20), 40, 30)
    canvas.stroke_alignment(StrokeAlign.CENTER)
    canvas.sector((-60, -40), 25, 0.2, 2.5)
    canvas.stroke(Color(255, 0, 0, 128), thickness=6)
    canvas.sector((0, -40), 25, 0.2, 2.5)
    canvas.stroke_alignment(StrokeAlign.INSIDE)
    canvas.sector((60, -40), 25, 0.2, 2.5)


def test_a_shapes_stroke_is_cut_to_its_side() raises -> None:
    var document = _write[_shape_strokes]()
    var shapes = _shapes(document)
    assert_equal(
        _names(shapes), "path path path path path path path path path path"
    )

    # Inside: twice as thick, clipped to the shape.
    assert_equal(shapes[0].string("stroke-width"), "12")
    assert_equal(shapes[0].string("clip-path"), "url(#clip1)")
    # Outside under an opaque fill: the fill hides the inner half.
    assert_equal(shapes[1].string("fill"), "none")
    assert_equal(shapes[1].string("stroke-width"), "12")
    assert_false(shapes[1].has_attribute("mask"))
    assert_equal(shapes[2].string("fill"), "#ffff00")
    # Outside beside a translucent fill: masked.
    assert_equal(shapes[3].string("fill-opacity"), "0.502")
    assert_equal(shapes[4].string("mask"), "url(#mask2)")
    # Centred: a path's own stroke, over the fill while it is opaque.
    assert_equal(shapes[5].string("stroke-width"), "6")
    assert_equal(shapes[5].string("fill"), "#ffff00")
    # Translucent: the fill stops where the stroke starts.
    assert_equal(shapes[6].string("mask"), "url(#mask3)")
    assert_equal(shapes[7].string("fill"), "none")
    assert_equal(shapes[8].string("mask"), "url(#mask4)")
    assert_equal(shapes[9].string("clip-path"), "url(#clip5)")


def _hairlines(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_fill()
    canvas.stroke(Color.BLACK, thickness=2)
    with canvas.transform(Transform(scale=0.05)):
        canvas.line((-1600, 0), (-800, 0))
        canvas.rectangle((0, 0), 800, 800)
        canvas.triangle((800, -400), (1600, -400), (1200, 400))
    canvas.stroke(Color.BLACK, thickness=0.1)
    canvas.line((-80, 50), (80, 50))


def test_a_thin_stroke_is_a_unit_thick() raises -> None:
    var shapes = _shapes(_write[_hairlines]())
    assert_equal(_names(shapes), "line rect path line")
    assert_equal(shapes[0].string("stroke-width"), "1")
    assert_equal(shapes[1].string("stroke-width"), "1")
    # Inside its edge: twice as thick, and clipped to it.
    assert_equal(shapes[2].string("stroke-width"), "2")
    assert_equal(shapes[3].string("stroke-width"), "1")


def _rounded_without_limit(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(Color.RED)
    canvas.rectangle((-50, 0), 80, 20, corner_radius=FloatLiteral.infinity)
    canvas.triangle(
        (10, -40), (90, -40), (50, 40), corner_radius=FloatLiteral.infinity
    )


def test_an_infinite_corner_radius_is_clamped() raises -> None:
    _assert_reads_back[_rounded_without_limit]()
    var shapes = _shapes(XML.load(_path()))
    assert_equal(_names(shapes), "rect path")
    assert_equal(shapes[0].string("rx"), "10")


def _clipped_without_limit(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(Color.RED)
    with canvas.clip(
        Rectangle((0, 0), 80, 20, corner_radius=FloatLiteral.infinity)
    ):
        canvas.circle((0, 0), 50)


def test_a_clip_with_an_infinite_corner_radius_keeps_its_inside() raises -> (
    None
):
    var document = _write[_clipped_without_limit]()
    assert_equal(_names(_shapes(document)), "g")
    var clip = document.child("defs").child("clipPath")
    assert_equal(clip.child("rect").string("rx"), "10")


def _caps_and_joins(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_fill()
    canvas.stroke(Color.BLUE, thickness=10)
    canvas.stroke_cap(StrokeCap.ROUND)
    canvas.line((-80, 30), (-30, 40))
    canvas.stroke_cap(StrokeCap.SQUARE)
    canvas.line((0, 30), (60, 40))
    canvas.stroke_alignment(StrokeAlign.CENTER)
    canvas.stroke_cap(StrokeCap.FLAT)
    canvas.stroke_join(StrokeJoin.ROUND)
    canvas.triangle((-90, -50), (-40, -50), (-65, -10))
    canvas.stroke_join(StrokeJoin.BEVEL)
    canvas.triangle((-20, -50), (30, -50), (5, -10))
    canvas.stroke_join(StrokeJoin.MITER)
    canvas.polygon((50, -50), (90, -45), (52, -40), (60, -10))


def test_caps_and_joins_are_the_frames() raises -> None:
    _assert_reads_back[_caps_and_joins]()
    var shapes = _shapes(XML.load(_path()))
    assert_equal(shapes[0].string("stroke-linecap"), "round")
    assert_equal(shapes[1].string("stroke-linecap"), "square")
    assert_equal(shapes[2].string("stroke-linejoin"), "round")
    assert_equal(shapes[3].string("stroke-linejoin"), "bevel")
    assert_false(shapes[4].has_attribute("stroke-linejoin"))


def _dashes(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_fill()
    canvas.stroke(Color.BLUE, thickness=6)
    canvas.stroke_dash(StrokeDash.DASHED)
    canvas.line((-90, 50), (90, 50))
    canvas.rectangle((-60, 10), 50, 40)
    canvas.circle((0, 10), 22)
    canvas.stroke_alignment(StrokeAlign.CENTER)
    canvas.triangle((40, -10), (85, -10), (62, 32))
    canvas.stroke_dash(StrokeDash.DOTTED)
    canvas.bezier((-90, -30), (-60, 0), (-40, -80), (-10, -30))
    canvas.stroke_dash(StrokeDash(20, 8, offset=5))
    canvas.ellipse((45, -38), 70, 30)
    with canvas.transform(
        Transform(translation=Vector(-50, -48), scale_x=2, scale_y=0.5)
    ):
        canvas.draw(Capsule((-10, 0), (10, 0), 8))


def test_dashes_fall_where_the_frames_do() raises -> None:
    _assert_reads_back[_dashes]()


def _dashed_beside_a_fill(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.fill(Color.YELLOW)
    canvas.stroke(Color.BLUE, thickness=10)
    canvas.stroke_dash(StrokeDash.DASHED)
    canvas.rectangle((0, 0), 100, 60)


def test_a_gap_shows_what_is_behind_the_shape() raises -> None:
    _assert_reads_back[_dashed_beside_a_fill]()
    var shapes = _shapes(XML.load(_path()))
    assert_equal(_names(shapes), "rect path")
    assert_equal(shapes[0].string("width"), "80")


def _overlapping_dashes(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_fill()
    canvas.stroke_alignment(StrokeAlign.CENTER)
    canvas.stroke(Color(255, 0, 0, 128), thickness=8)
    canvas.stroke_dash(StrokeDash(12, 6))
    canvas.draw(Shape(Circle((0, 0), 40)).add(Circle((0, 0), 36)))


def test_overlapping_dashes_are_faded_together() raises -> None:
    var shapes = _shapes(_write[_overlapping_dashes]())
    assert_equal(_names(shapes), "g")
    assert_equal(shapes[0].string("opacity"), "0.502")
    var rings = shapes[0].children()
    assert_equal(_names(rings), "path path")
    for ring in rings:
        assert_false(ring.has_attribute("stroke-opacity"))


# Gradients


def _gradients(mut canvas: Canvas) raises:
    canvas.background(
        Gradient.linear(Color.WHITE, Color.BLUE, direction=Vector.RIGHT)
    )
    canvas.disable_stroke()
    canvas.fill(Gradient.linear(Color.RED, Color.GREEN, Color.YELLOW))
    canvas.rectangle((-60, 25), 60, 50)
    canvas.fill(
        Gradient.linear(
            [(0.2, Color.RED), (0.5, Color.WHITE), (0.5, Color.BLACK)],
            direction=Vector(1, 1),
        )
    )
    canvas.ellipse((10, 25), 60, 40)
    canvas.fill(Gradient.radial(Color.WHITE, Color.BLACK))
    canvas.circle((70, 25), 22)
    canvas.fill(Gradient.radial(Color.YELLOW, Color.RED, center=(0.3, 0.4)))
    canvas.rectangle((-55, -35), 70, 30)
    canvas.stroke(Color.BLACK, thickness=4)
    canvas.fill(Gradient.linear(Color.RED, Color.BLUE, direction=Vector.RIGHT))
    with canvas.transform(
        Transform(translation=Vector(40, -30), rotation=0.5, scale=1.5)
    ):
        canvas.rectangle((0, 0), 30, 20)


def test_a_gradient_runs_as_the_frames_does() raises -> None:
    _assert_reads_back[_gradients](most=5)


def _fades(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(
        Gradient.linear(
            Color.RED, Color.TRANSPARENT, Color.BLUE, direction=Vector.RIGHT
        )
    )
    canvas.rectangle((0, 25), 160, 40)
    canvas.fill(
        Gradient.linear(
            Color(255, 0, 0, 40), Color.BLUE, direction=Vector.RIGHT
        )
    )
    canvas.rectangle((0, -25), 160, 40)


def test_a_fade_blends_premultiplied() raises -> None:
    _assert_reads_back[_fades](most=6)


def _one_gradient_twice(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(Gradient.linear(Color.RED, Color.BLUE, direction=Vector(0, 0)))
    canvas.circle((0, 0), 10)
    canvas.fill(Gradient.linear(Color.RED, Color.BLUE))
    canvas.circle((0, 0), 10)
    canvas.circle((0, 0), 10)


def test_equal_definitions_are_written_once() raises -> None:
    var document = _write[_one_gradient_twice]()
    var shapes = _shapes(document)
    assert_equal(shapes[0].string("fill"), "#ff0000", "nothing to run along")
    assert_equal(shapes[1].string("fill"), "url(#gradient1)")
    assert_equal(shapes[2].string("fill"), "url(#gradient1)")
    assert_equal(len(document.child("defs").children()), 1)


# Text


def _text(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    with canvas.style(text_color=Color.BLACK, font_size=60):
        canvas.text("Ågj", (-40, 10))
    with canvas.style(text_color=Color.RED, font_size=40, italic=True):
        with canvas.transform(
            Transform(translation=Vector(50, 0), rotation=PI / 2)
        ):
            canvas.text("Hi", (0, 0))


def test_text_is_its_letters_outlines() raises -> None:
    _assert_reads_back[_text]()
    var shapes = _shapes(XML.load(_path()))
    assert_equal(_names(shapes), "path path", "one for each string")
    assert_equal(shapes[1].string("fill"), "#ff0000")


def _wrapped(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(Color.BLACK)
    with canvas.style(text_color=Color.BLACK, font_size=40):
        canvas.text("MM MM", (0, 0), width=100)
        canvas.text("", (0, 0))
        canvas.text(" ", (0, 0))


def test_wrapped_text_keeps_its_lines() raises -> None:
    _assert_reads_back[_wrapped]()
    assert_equal(_names(_shapes(XML.load(_path()))), "path")


def _wrapped_without_limit(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    with canvas.style(text_color=Color.BLACK, font_size=40):
        canvas.text("MM MM", (0, 0), width=FloatLiteral.infinity)


def test_text_with_an_infinite_width_is_one_line() raises -> None:
    _assert_reads_back[_wrapped_without_limit]()
    assert_equal(_names(_shapes(XML.load(_path()))), "path")


def _bitmap_font() raises -> Font:
    """A font holding one letter, `A`, a solid 16-pixel square with no
    outline."""
    var bdf = String(
        "STARTFONT 2.1\n",
        "FONT -a-a-medium-r-normal--16-160-72-72-c-160-iso10646-1\n",
        "SIZE 16 72 72 8\n",
        "FONTBOUNDINGBOX 16 16 0 0\n",
        "STARTPROPERTIES 4\n",
        "FONT_ASCENT 16\n",
        "FONT_DESCENT 0\n",
        'CHARSET_REGISTRY "ISO10646"\n',
        'CHARSET_ENCODING "1"\n',
        "ENDPROPERTIES\n",
        "CHARS 1\n",
        "STARTCHAR A\n",
        "ENCODING 65\n",
        "SWIDTH 1000 0\n",
        "DWIDTH 16 0\n",
        "BBX 16 16 0 0\n",
        "BITMAP\n",
    )
    for _ in range(16):
        bdf += "FF" * 16 + "\n"
    bdf += "ENDCHAR\nENDFONT\n"
    var path = String(_FOLDER, "/bitmap.bdf")
    with open(path, "w") as file:
        file.write(bdf)
    return Font.load(path)


def _bitmap_text(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(Color.RED)
    canvas.circle((-60, 0), 10)
    with canvas.style(
        text_color=Color.BLACK, font_size=16, font=_bitmap_font()
    ):
        canvas.text("AA", (0, 0))
    canvas.circle((60, 0), 10)


def test_text_in_a_bitmap_font_is_embedded_at_its_size() raises -> None:
    var shapes = _shapes(_write[_bitmap_text]())
    assert_equal(_names(shapes), "circle image circle")
    assert_equal(shapes[1].float("width"), 32)
    assert_equal(shapes[1].float("height"), 16)
    # Where the frame has it.
    var frame = run_headless[Written[_bitmap_text, False]](200, 120)
    var x = shapes[1].int("x")
    var y = shapes[1].int("y")
    assert_equal(frame.pixel(x, y), Color.BLACK)
    assert_equal(frame.pixel(x + 31, y + 15), Color.BLACK)
    assert_equal(frame.pixel(x - 1, y), Color.WHITE)
    assert_equal(frame.pixel(x + 32, y), Color.WHITE)


def _multiplied_bitmap_text(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(Color.RED)
    canvas.circle((0, 0), 30)
    with canvas.style(
        text_color=Color.GREEN,
        font_size=16,
        font=_bitmap_font(),
        blend_mode=BlendMode.MULTIPLY,
    ):
        canvas.text("A", (0, 0))


def test_blended_text_in_a_bitmap_font_flattens_what_is_under_it() raises -> (
    None
):
    var document = _write[_multiplied_bitmap_text]()
    assert_equal(_names(document.children()), "image")


# Images


def _checks() -> Image:
    """Two pixels by two: red, green, blue, and white."""
    var pixels = PixelBuffer(2, 2)
    pixels.set_pixel(0, 0, Color.RED)
    pixels.set_pixel(1, 0, Color.GREEN)
    pixels.set_pixel(0, 1, Color.BLUE)
    pixels.set_pixel(1, 1, Color.WHITE)
    return Image(pixels^)


def _images(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    var image = _checks()
    canvas.image(image, (0, 0))
    canvas.image(image, (50, 0), width=20, height=10)
    with canvas.style(opacity=0.5):
        canvas.image(image, (-50, 0), width=1, height=1)
    with canvas.style(tint=Color(255, 0, 0)):
        canvas.image(image, (0, 40))


def test_an_image_is_embedded_once() raises -> None:
    var document = _write[_images]()
    var definitions = document.child("defs").children()
    assert_equal(_names(definitions), "image image", "untinted and tinted")
    assert_equal(definitions[0].int("width"), 2)
    var shapes = _shapes(document)
    assert_equal(_names(shapes), "use use use use")
    for i in range(3):
        assert_equal(shapes[i].string("xlink:href"), "#image1")
    assert_equal(shapes[3].string("xlink:href"), "#image2")
    assert_equal(shapes[0].string("transform"), "matrix(1 0 0 1 99 59)")
    assert_equal(shapes[1].string("transform"), "matrix(10 0 0 5 140 55)")
    assert_equal(shapes[2].string("opacity"), "0.498")


def _scaled_images(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    var image = _checks()
    canvas.image(image, (50, 0), width=20, height=10)
    canvas.image_scaling(ImageScaling.SHARP)
    canvas.image(image, (0, 0))
    canvas.image(image, (50, 0), width=20, height=10)
    canvas.image(image, (-50, 0), width=1, height=1)


def test_only_an_enlarged_sharp_image_is_drawn_as_squares() raises -> None:
    var shapes = _shapes(_write[_scaled_images]())
    for i in range(4):
        assert_equal(shapes[i].has_attribute("image-rendering"), i == 2)


def _scaled_fills(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(Pattern(_checks(), width=8))
    canvas.rectangle((-50, 0), 40, 40)
    canvas.image_scaling(ImageScaling.SHARP)
    canvas.rectangle((50, 0), 40, 40)


def test_a_sharp_pattern_is_drawn_as_squares() raises -> None:
    var document = _write[_scaled_fills]()
    var sharp = 0
    var patterns = 0
    for definition in document.child("defs").children():
        if definition.name() == "pattern":
            patterns += 1
            if definition.child("use").has_attribute("image-rendering"):
                sharp += 1
    assert_equal(patterns, 2)
    assert_equal(sharp, 1)


def _an_empty_image(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.shadow(Color.BLACK)
    canvas.image(Image(PixelBuffer(0, 0)), (0, 0), width=10, height=10)


def test_an_empty_image_is_left_out() raises -> None:
    assert_equal(_names(_write[_an_empty_image]().children()), "rect")


def _image_fills(mut canvas: Canvas) raises:
    var image = _checks()
    canvas.background(Pattern(image, width=8))
    canvas.disable_stroke()
    canvas.fill(Pattern(image, width=20, height=10))
    canvas.circle((0, 0), 20)
    canvas.circle((50, 0), 20)
    canvas.fill(image)
    canvas.rectangle((-50, 0), 40, 20)


def test_an_image_fill_is_a_pattern() raises -> None:
    var document = _write[_image_fills]()
    var definitions = document.child("defs").children()
    assert_equal(_names(definitions), "image pattern pattern pattern")
    var tiles = definitions[2]
    assert_equal(tiles.string("width"), "2")
    assert_equal(tiles.string("patternTransform"), "matrix(10 0 0 5 100 60)")
    assert_equal(tiles.child("use").string("xlink:href"), "#image1")
    # Covering a box twice as wide as high, it reaches past its top.
    assert_equal(
        definitions[3].string("patternTransform"), "matrix(20 0 0 20 30 40)"
    )
    var shapes = _shapes(document)
    assert_equal(shapes[0].string("fill"), "url(#pattern3)")
    assert_equal(shapes[1].string("fill"), "url(#pattern3)")


# Shadows


def _hard_shadows(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(Color.RED)
    canvas.shadow(Color.BLACK, offset=Vector(5, -5), blur=0)
    canvas.rectangle((-70, 35), 30, 20)
    canvas.triangle((-30, 25), (0, 25), (-15, 50))
    canvas.shadow(Color.BLUE, offset=Vector(6, -6), blur=0, spread=4)
    canvas.stroke(Color.GREEN, thickness=4)
    canvas.stroke_alignment(StrokeAlign.OUTSIDE)
    canvas.rectangle((40, 35), 30, 20)
    canvas.stroke_join(StrokeJoin.ROUND)
    canvas.ellipse((-60, -30), 40, 20)
    # The stroke's own silhouette, with no fill to stand under it.
    canvas.disable_fill()
    canvas.stroke_alignment(StrokeAlign.CENTER)
    canvas.ellipse((0, -30), 40, 20)
    canvas.line((50, -20), (80, -40))


def test_a_hard_shadow_is_the_frames() raises -> None:
    _assert_reads_back[_hard_shadows]()


def _soft_shadows(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(Color.RED)
    canvas.shadow(Color(0, 0, 0, 128), offset=Vector(5, -5), blur=8)
    canvas.rectangle((-50, 20), 30, 20)
    with canvas.transform(Transform(translation=Vector(0, 0), scale=2)):
        canvas.circle((0, 0), 10)
    with canvas.style(text_color=Color.BLUE, font_size=20):
        canvas.text("Hi", (50, 0))
    canvas.image(_checks(), (50, 40))
    # Create stretches this blur with the shape.
    with canvas.transform(Transform(scale_x=2, scale_y=1)):
        canvas.rectangle((0, -40), 20, 10)


def test_a_shadows_blur_is_half_its_deviation() raises -> None:
    var document = _write[_soft_shadows]()
    var shapes = _shapes(document)
    assert_equal(_names(shapes), "g rect g circle g path g use image")
    assert_equal(shapes[0].string("opacity"), "0.502")
    assert_equal(shapes[0].string("filter"), "url(#blur1)")
    var shadow = shapes[0].child("rect")
    assert_equal(shadow.string("fill"), "#000000")
    assert_equal(shadow.float("x"), 40)
    assert_equal(shadow.float("y"), 35)
    assert_equal(shapes[2].string("filter"), "url(#blur2)")
    assert_equal(shapes[2].child("circle").float("cy"), 70)
    assert_equal(shapes[4].string("filter"), "url(#blur1)")
    assert_equal(shapes[6].string("filter"), "url(#blur1)")
    var blurs = document.child("defs").children("filter")
    assert_equal(len(blurs), 2)
    assert_equal(blurs[0].child("feGaussianBlur").string("stdDeviation"), "4")
    assert_equal(blurs[1].child("feGaussianBlur").string("stdDeviation"), "8")
    # An image's silhouette is one of its own, in the shadow's colour.
    assert_equal(len(document.child("defs").children("image")), 2)


def _turned_lines_shadow(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.stroke(Color.RED, thickness=4)
    canvas.shadow(Color.BLACK, offset=Vector(0, 0), blur=2)
    with canvas.transform(Transform(rotation=0.5) @ Transform(scale=4.0)):
        canvas.line((-10, 0), (10, 0))


def test_a_turned_lines_blurred_shadow_is_scaled() raises -> None:
    var document = _write[_turned_lines_shadow]()
    var shapes = _shapes(document)
    assert_equal(_names(shapes), "g line")
    assert_equal(shapes[0].child("line").string("stroke-width"), "16")
    assert_equal(shapes[1].string("stroke-width"), "16")
    # The frame's are as thick: 7 pixels from the line's middle is inside
    # it, and 10 is past it, in its shadow's blur.
    var frame = run_headless[Written[_turned_lines_shadow, False]](200, 120)
    assert_equal(frame.pixel(97, 54), Color.RED)
    var shadow = frame.pixel(95, 51)
    assert_true(shadow.red < 220, String(shadow))
    assert_equal(shadow.red, shadow.green)


def _dashed_shadow_past_the_middle(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_fill()
    canvas.stroke(Color.RED, thickness=4)
    canvas.stroke_alignment(StrokeAlign.CENTER)
    canvas.stroke_dash(StrokeDash(6, 12))
    canvas.shadow(Color.BLUE, blur=0, spread=8)
    canvas.circle((0, 0), 10)


def test_a_dashed_shadow_over_the_middle_is_embedded() raises -> None:
    var shapes = _shapes(_write[_dashed_shadow_past_the_middle]())
    assert_equal(_names(shapes), "image")


def _blurred_text(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.shadow(Color.BLACK, blur=6)
    with canvas.style(text_color=Color.BLUE, font_size=30):
        with canvas.transform(Transform(rotation=0.4)):
            canvas.text("Ab", (-50, 0))
        with canvas.transform(
            Transform(rotation=0.4) @ Transform(scale_x=2.0, scale_y=0.5)
        ):
            canvas.text("Ab", (20, 0))


def test_a_stretched_texts_blurred_shadow_is_embedded() raises -> None:
    assert_equal(_names(_shapes(_write[_blurred_text]())), "g path image")


# Blend modes


def _faded_out(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(Color.GREEN)
    canvas.circle((-20, 0), 20)
    with canvas.style(blend_mode=BlendMode.ADD):
        canvas.fill(Color(0, 0, 0, 0))
        canvas.circle((0, 0), 20)
        canvas.fill(Color.RED)
        with canvas.transform(Transform(scale=0.0)):
            canvas.circle((0, 0), 20)


def test_what_adds_nothing_flattens_nothing() raises -> None:
    assert_equal(_names(_shapes(_write[_faded_out]())), "circle")


def _blended(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(Color.YELLOW)
    with canvas.style(blend_mode=BlendMode.MULTIPLY):
        canvas.circle((0, 0), 20)
        with canvas.clip(Rectangle((0, 0), 30, 30)):
            canvas.circle((0, 0), 20)
            canvas.circle((0, 0), 20)
        with canvas.style(shadow=Color.BLACK):
            canvas.circle((0, 0), 20)
    with canvas.style(blend_mode=BlendMode.SCREEN):
        canvas.circle((0, 0), 20)


def test_multiply_and_screen_stay_vectors() raises -> None:
    var shapes = _shapes(_write[_blended]())
    assert_equal(_names(shapes), "circle g g g circle circle")
    assert_equal(shapes[0].string("style"), "mix-blend-mode:multiply")
    # A clipped one is blended by its group, one group for each.
    assert_equal(shapes[1].string("style"), "mix-blend-mode:multiply")
    assert_equal(shapes[1].string("clip-path"), "url(#clip1)")
    assert_false(shapes[1].child("circle").has_attribute("style"))
    assert_equal(shapes[2].string("style"), "mix-blend-mode:multiply")
    # A shadow is blended, and then its shape.
    assert_equal(shapes[3].string("style"), "mix-blend-mode:multiply")
    assert_equal(shapes[4].string("style"), "mix-blend-mode:multiply")
    assert_equal(shapes[5].string("style"), "mix-blend-mode:screen")


# Clips


def _clips(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(Color.RED)
    with canvas.clip(Rectangle((0, 0), 100, 60)):
        canvas.circle((-50, 0), 20)
        with canvas.clip(Circle((50, 0), 30)):
            canvas.circle((50, 0), 20)
        canvas.circle((0, 0), 10)
    canvas.circle((80, 0), 10)
    with canvas.clip(Rectangle((0, 0), 100, 60)):
        canvas.background(Color.BLUE)


def test_each_level_of_a_clip_is_a_group() raises -> None:
    var document = _write[_clips]()
    var shapes = _shapes(document)
    assert_equal(_names(shapes), "g circle g")
    assert_equal(shapes[0].string("clip-path"), "url(#clip1)")
    var inside = shapes[0].children()
    assert_equal(_names(inside), "circle g circle")
    assert_equal(inside[1].string("clip-path"), "url(#clip2)")
    assert_equal(_names(inside[1].children()), "circle")
    # The same clip again is a new group, but no new definition.
    assert_equal(shapes[2].string("clip-path"), "url(#clip1)")
    assert_equal(_names(shapes[2].children()), "rect")
    var clips = document.child("defs").children()
    assert_equal(len(clips), 2)
    assert_equal(clips[0].child("rect").float("x"), 50)
    assert_equal(clips[1].child("circle").float("cx"), 150)


def _inverted_clips(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(Color.RED)
    with canvas.clip(Rectangle((0, 0), 20, 20), invert=True):
        canvas.circle((0, 0), 30)
    var star: List[Point] = [
        Point(0, 50),
        Point(-30, -40),
        Point(48, 16),
        Point(-48, 16),
        Point(30, -40),
    ]
    with canvas.clip(Polygon(star^), invert=True):
        canvas.circle((0, 0), 30)
    # A clip with no inside keeps nothing, and inverted, everything.
    with canvas.transform(Transform(scale=0)):
        with canvas.clip(Circle((0, 0), 10)):
            with canvas.transform():
                canvas.background(Color.BLUE)
        with canvas.clip(Circle((0, 0), 10), invert=True):
            canvas.background(Color.GREEN)


def test_an_inverted_clip_keeps_the_outside() raises -> None:
    var document = _write[_inverted_clips]()
    var definitions = document.child("defs").children()
    assert_equal(_names(definitions), "clipPath mask")
    var path = definitions[0].child("path")
    assert_equal(path.string("clip-rule"), "evenodd")
    assert_equal(
        path.string("d"),
        "M0 0 H200 V120 H0 Z M90 50 L90 70 L110 70 L110 50 Z",
    )
    # A star's edges run through its inside, so no path has its outside.
    assert_equal(_names(definitions[1].children()), "rect path")
    var shapes = _shapes(document)
    assert_equal(_names(shapes), "g g")
    assert_equal(shapes[1].string("mask"), "url(#mask2)")
    ref last = document.children()[len(document.children()) - 1]
    assert_equal(last.string("fill"), "#00ff00")


def _stroked_under_a_clip(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.stroke(Color.RED, thickness=4)
    with canvas.clip(Rectangle((0, 0), 100, 60)):
        canvas.triangle((-90, 0), (-40, 0), (-65, 45))
        canvas.shadow(Color.BLACK, blur=4, inset=True)
        canvas.fill(Color.RED)
        canvas.circle((0, 0), 20)


def test_a_clip_and_an_elements_own_are_both_kept() raises -> None:
    var shapes = _shapes(_write[_stroked_under_a_clip]())
    assert_equal(_names(shapes), "g")
    assert_equal(shapes[0].string("clip-path"), "url(#clip1)")
    assert_equal(_names(shapes[0].children()), "path image")
    assert_equal(shapes[0].children()[0].string("clip-path"), "url(#clip2)")


# What is embedded


def _shader_between_circles(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(Color.RED)
    canvas.circle((-20, 0), 20)
    canvas.shadow(Color.BLACK, offset=Vector(0, 0), blur=4, inset=True)
    canvas.circle((0, 0), 20)
    canvas.circle((10, 0), 10)
    canvas.disable_shadow()
    canvas.circle((20, 0), 20)


def test_an_image_keeps_its_place_in_the_order() raises -> None:
    var shapes = _shapes(_write[_shader_between_circles]())
    assert_equal(_names(shapes), "circle image circle")
    # Two commands in a row share it, and it is only as large as they are.
    ref image = shapes[1]
    assert_equal(image.float("x"), 80)
    assert_equal(image.float("y"), 40)
    assert_equal(image.float("width"), 40)
    assert_equal(image.float("height"), 40)
    assert_true(
        image.string("xlink:href").startswith("data:image/png;base64,iVBOR")
    )


def _filtered(mut canvas: Canvas) raises:
    canvas.background(Color.WHITE)
    canvas.disable_stroke()
    canvas.fill(Color(80, 0, 0))
    canvas.circle((-20, 0), 20)
    with canvas.style(blend_mode=BlendMode.ADD):
        canvas.circle((0, 0), 20)
    canvas.circle((20, 0), 20)


def test_what_reads_the_frame_flattens_what_is_under_it() raises -> None:
    var document = _write[_filtered]()
    assert_equal(_names(document.children()), "image circle")
    ref image = document.children()[0]
    assert_equal(image.float("width"), 200, "the background is in it")


def test_a_transparent_document_leaves_it_out_of_an_image_too() raises -> None:
    var document = _write[_filtered, transparent=True]()
    assert_equal(_names(document.children()), "image circle")
    assert_equal(document.children()[0].float("width"), 60)


def _seams(mut canvas: Canvas) raises:
    """A star drawn as one outline, whose edges run through its inside."""
    canvas.background(Color.WHITE)
    canvas.stroke(Color.RED, thickness=4)
    var star: List[Point] = [
        Point(0, 50),
        Point(-30, -40),
        Point(48, 16),
        Point(-48, 16),
        Point(30, -40),
    ]
    canvas.draw(Polygon(star^))


def test_an_inside_stroke_with_seams_is_embedded() raises -> None:
    assert_equal(_names(_shapes(_write[_seams]())), "image")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
