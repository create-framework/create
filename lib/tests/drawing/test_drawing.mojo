from std.math import sqrt
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)
from create import *
from create.app.headless import run_headless

comptime FIXTURES = "../fixtures/drawing/"


def _svg(body: String, view_box: String = "0 0 100 100") raises -> Drawing:
    return Drawing.parse(
        String(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="',
            view_box,
            '">',
            body,
            "</svg>",
        )
    )


def _near(a: Float64, b: Float64, tolerance: Float64 = 1e-6) raises:
    assert_almost_equal(a, b, atol=tolerance)


def _assert_box(
    r: Rectangle, left: Float64, bottom: Float64, right: Float64, top: Float64
) raises:
    _near(r.left(), left)
    _near(r.bottom(), bottom)
    _near(r.right(), right)
    _near(r.top(), top)


def test_the_view_box_is_centred_and_flipped() raises -> None:
    var d = _svg('<rect x="10" y="20" width="10" height="5"/>', "10 20 100 50")
    _near(d.width(), 100)
    _near(d.height(), 50)
    _assert_box(d.bounds(), -50, -25, 50, 25)
    # The rectangle at the view box's top left lands at the frame's.
    _assert_box(d.shapes()[0].bounds(), -50, 20, -40, 25)


def test_a_size_without_a_view_box() raises -> None:
    var d = Drawing.parse(
        '<svg width="1in" height="48pt"><rect width="96" height="64"/></svg>'
    )
    _near(d.width(), 96)
    _near(d.height(), 64)
    _assert_box(d.shapes()[0].bounds(), -48, -32, 48, 32)


def test_no_size_frames_what_it_holds() raises -> None:
    var d = Drawing.parse(
        '<svg><rect x="10" y="10" width="20" height="40"/></svg>'
    )
    _near(d.width(), 20)
    _near(d.height(), 40)
    _assert_box(d.shapes()[0].bounds(), -10, -20, 10, 20)


def test_a_move_alone_doesnt_widen_the_frame() raises -> None:
    var d = Drawing.parse(
        '<svg><rect x="500" y="500" width="10" height="20"/>'
        '<path d="M500 500"/><path d="M0 0 M600 600"/></svg>'
    )
    _near(d.width(), 10)
    _near(d.height(), 20)
    assert_equal(len(d.shapes()), 1)


def test_a_nested_svgs_view_box_fits_its_size() raises -> None:
    var d = _svg(
        '<svg x="10" y="10" width="24" height="24" viewBox="0 0 512 512">'
        '<rect width="512" height="512"/></svg>'
    )
    _assert_box(d.shapes()[0].bounds(), -40, 16, -16, 40)
    # A view box of another shape is fitted inside, centred, unless
    # `preserveAspectRatio` says otherwise.
    var wide = '<rect width="100" height="50"/></svg>'
    var fitted = _svg(
        String('<svg width="20" height="20" viewBox="0 0 100 50">', wide)
    )
    _assert_box(fitted.shapes()[0].bounds(), -50, 35, -30, 45)
    var stretched = _svg(
        String(
            '<svg width="20" height="20" viewBox="0 0 100 50"',
            ' preserveAspectRatio="none">',
            wide,
        )
    )
    _assert_box(stretched.shapes()[0].bounds(), -50, 30, -30, 50)
    var covered = _svg(
        String(
            '<svg width="20" height="20" viewBox="0 0 100 50"',
            ' preserveAspectRatio="xMinYMin slice">',
            wide,
        )
    )
    _assert_box(covered.shapes()[0].bounds(), -50, 30, -10, 50)
    # Percentages inside it measure its view box.
    var inner = _svg(
        '<svg width="20" height="20" viewBox="0 0 10 10">'
        '<rect width="50%" height="100%"/></svg>'
    )
    _assert_box(inner.shapes()[0].bounds(), -50, 30, -40, 50)
    var empty = _svg(
        '<svg width="0" height="20"><rect width="5" height="5"/></svg>'
    )
    assert_equal(len(empty.shapes()), 0)


def test_each_shape() raises -> None:
    var d = Drawing.load(FIXTURES + "shapes.svg")
    var shapes = d.shapes()
    assert_equal(len(shapes), 8)
    _near(d.width(), 120)
    _near(d.height(), 80)
    # The rounded rectangle: 20 by 10, less its four rounded corners.
    _near(shapes[1].area(), 200 - (4 - PI) * 9, 0.05)
    _near(shapes[2].area(), PI * 25, 0.05)
    _near(shapes[3].area(), PI * 50, 0.05)
    # The view box's centre is (40, 20): the circle at (40, 5) is 15 up.
    _near(shapes[2].center().x, 0, 1e-6)
    _near(shapes[2].center().y, 15, 1e-6)
    _near(shapes[6].area(), 150, 1e-6)


def test_open_shapes_are_stroked_open() raises -> None:
    var d = _svg(
        '<line x1="0" y1="0" x2="10" y2="0" stroke="red"/>'
        '<path d="M0 0 L10 0 L10 10 Z" stroke="red"/>'
    )
    assert_equal(len(d._parts[][0].open), 1)
    assert_equal(len(d._parts[][0].closed), 0)
    assert_equal(len(d._parts[][1].open), 0)
    var mixed = _svg('<path d="M0 0 H10 V10 Z M20 0 H30" stroke="red"/>')
    assert_equal(len(mixed._parts[][0].open), 1)
    assert_equal(len(mixed._parts[][0].closed), 1)


def test_a_groups_transform_is_baked_in() raises -> None:
    var d = _svg(
        (
            '<g transform="translate(10 0) scale(2)">'
            '<rect width="10" height="10" stroke="red" stroke-width="3"/></g>'
        ),
        "0 0 100 100",
    )
    _assert_box(d.shapes()[0].bounds(), -40, 30, -20, 50)
    _near(d._parts[][0].thickness, 6)


def test_properties_inherit_and_style_wins() raises -> None:
    var d = _svg(
        '<g fill="red" stroke="blue"><rect width="1" height="1"/><rect'
        ' width="1" height="1" fill="lime" style="fill: #00f;'
        ' stroke:none"/><rect width="1" height="1" fill="inherit"/></g>'
    )
    ref parts = d._parts[]
    assert_equal(parts[0].fill.value(), Color(255, 0, 0))
    assert_equal(parts[0].stroke.value(), Color(0, 0, 255))
    assert_equal(parts[1].fill.value(), Color(0, 0, 255))
    assert_false(parts[1].stroke)
    assert_equal(parts[2].fill.value(), Color(255, 0, 0))


def test_keywords_and_unreadable_values() raises -> None:
    var d = _svg(
        '<g fill="red" opacity="inherit"><rect width="1" height="1"'
        ' fill="hsl(120, 100%, 50%)"/><rect width="1" height="1"'
        ' fill="lab(50% 40 59)"/><rect width="1" height="1"'
        ' fill="initial"/><rect width="1" height="1" fill="unset"'
        ' style="opacity: initial; fill-opacity: lots"/></g>'
    )
    ref parts = d._parts[]
    # A colour it reads; one it can't, left out, so the group's stands.
    assert_equal(parts[0].fill.value(), Color(0, 255, 0))
    assert_equal(parts[1].fill.value(), Color(255, 0, 0))
    # `initial` is the default; `unset` inherits.
    assert_equal(parts[2].fill.value(), Color.BLACK)
    assert_equal(parts[3].fill.value(), Color(255, 0, 0))
    # The keywords and the opacity it can't read leave the opacity whole.
    assert_equal(parts[3].fill.value().alpha, 255)
    # A stop's colour that inherits is read as its default, black.
    var stop = _svg(
        '<defs><linearGradient id="g"><stop stop-color="inherit"/>'
        '</linearGradient></defs><rect width="1" height="1" fill="url(#g)"/>'
    )
    assert_equal(
        stop._parts[][0].fill_gradient.value().stops[0][1], Color.BLACK
    )


def test_defaults() raises -> None:
    var d = _svg('<rect width="1" height="1"/>')
    ref part = d._parts[][0]
    assert_equal(part.fill.value(), Color.BLACK)
    assert_false(part.stroke)
    _near(part.thickness, 1)
    assert_equal(part.shape.fill_rule(), FillRule.NONZERO)
    var even = _svg('<path fill-rule="evenodd" d="M0 0 H1 V1 Z"/>')
    assert_equal(even.shapes()[0].fill_rule(), FillRule.EVEN_ODD)


def test_opacities_fold_into_alpha() raises -> None:
    var d = _svg(
        '<g opacity="0.5"><rect width="1" height="1" fill="red"'
        ' fill-opacity="50%" stroke="#0000ff80"/></g>'
    )
    ref part = d._parts[][0]
    assert_equal(part.fill.value().alpha, 64)
    assert_equal(part.stroke.value().alpha, 64)


def test_current_colour() raises -> None:
    var d = _svg(
        '<g color="green"><rect width="1" height="1" fill="currentColor"/></g>'
    )
    assert_equal(d._parts[][0].fill.value(), Color(0, 128, 0))


def test_hidden_and_defined_things_are_left_out() raises -> None:
    var d = _svg(
        '<defs><rect width="1" height="1"/></defs>'
        '<g display="none"><rect width="1" height="1"/></g>'
        '<rect width="1" height="1" style="display:none"/>'
        '<rect width="1" height="1" visibility="hidden"/>'
        '<text x="0" y="0">Hi</text>'
        '<rect width="0" height="1"/>'
        '<circle r="0"/>'
        '<rect id="shown" width="1" height="1"/>'
    )
    assert_equal(len(d.shapes()), 1)
    assert_equal(d._parts[][0].ids[0], "shown")


def test_parts_by_id() raises -> None:
    var d = Drawing.load(FIXTURES + "shapes.svg")
    assert_equal(len(d["things"].shapes()), 7)
    assert_equal(len(d["wave"].shapes()), 1)
    assert_equal(len(d["plate"].shapes()), 1)
    _near(d["wave"].width(), 120)
    with assert_raises(
        contains="Drawing.__getitem__: no element has the id 'x'"
    ):
        _ = d["x"]


def test_a_trimmed_part_is_framed_by_its_shapes() raises -> None:
    var d = _svg(
        '<g id="pair"><rect x="10" y="20" width="10" height="5"/>'
        '<rect x="30" y="20" width="20" height="15" stroke="red"/>'
        '<rect width="100" height="100" fill="none"/></g>'
    )
    var part = d["pair"]
    _assert_box(part.bounds(), -50, -50, 50, 50)
    var own = part.trimmed()
    _assert_box(own.bounds(), -40, 15, 0, 30)
    _near(own.width(), 40)
    _near(own.height(), 15)
    # The shapes haven't moved, and the part it came from is as it was.
    _assert_box(own.shapes()[0].bounds(), -40, 25, -30, 30)
    _assert_box(part.bounds(), -50, -50, 50, 50)


def test_a_trimmed_drawing_that_paints_nothing_keeps_its_frame() raises -> None:
    var d = _svg('<rect x="10" width="10" height="5" fill="none"/>')
    _assert_box(d.trimmed().bounds(), -50, -50, 50, 50)
    _assert_box(_svg("").trimmed().bounds(), -50, -50, 50, 50)


def test_ids_are_listed_once_in_order() raises -> None:
    var d = _svg(
        '<g id="map"><rect id="b" width="1" height="1"/>'
        '<g id="a"><rect width="1" height="1"/>'
        '<rect width="2" height="2"/></g><g id="empty"/></g>'
    )
    assert_equal(d.ids(), ["map", "b", "a"])
    assert_equal(d["a"].ids(), ["map", "a"])
    assert_true(d.has_id("a"))
    assert_false(d.has_id("empty"))
    for id in d.ids():
        assert_true(len(d[id].shapes()) > 0)


def test_a_placed_part_is_centred_on_its_shapes() raises -> None:
    var d = _svg('<rect id="r" x="10" y="20" width="10" height="5"/>')
    var canvas = Canvas(40, 40, antialiasing=Antialiasing.OFF)
    canvas.draw(d["r"].trimmed(), (0, 0), width=20)
    var image = canvas.snapshot()
    assert_equal(_at(image, Point(-9, 4)), Color.BLACK)
    assert_equal(_at(image, Point(9, -4)), Color.BLACK)
    assert_equal(_at(image, Point(0, 7)), Color.TRANSPARENT)


def test_a_flat_drawing_draws_unless_its_flat_side_is_sized() raises -> None:
    var d = _svg('<path id="l" d="M10 10H30" stroke="red" stroke-width="4"/>')[
        "l"
    ].trimmed()
    _near(d.height(), 0)
    var canvas = Canvas(40, 40, antialiasing=Antialiasing.OFF)
    canvas.draw(d, (0, 0), height=10)
    assert_equal(_at(canvas.snapshot(), Point(0, 0)), Color.TRANSPARENT)
    canvas.draw(d, (0, 0), width=10)
    assert_equal(_at(canvas.snapshot(), Point(0, 0)), Color.RED)


def test_a_placed_drawing_takes_a_style_for_the_call() raises -> None:
    var d = _svg('<rect width="100" height="100" fill="white"/>')
    var canvas = Canvas(40, 40, antialiasing=Antialiasing.OFF)
    canvas.draw(d, (0, 0), width=20, style=Style(tint=Color.RED))
    assert_equal(_at(canvas.snapshot(), Point(0, 0)), Color.RED)
    canvas.draw(d, (0, 0), width=20)
    assert_equal(_at(canvas.snapshot(), Point(0, 0)), Color.WHITE)


def test_contains() raises -> None:
    var d = _svg('<rect x="0" y="0" width="10" height="10"/>')
    assert_true(d.contains(Point(-45, 45)))
    assert_false(d.contains(Point(0, 0)))


def test_moving_and_scaling() raises -> None:
    var d = _svg('<rect x="0" y="0" width="10" height="10" stroke="red"/>')
    var moved = d.move_to(Point(100, 0))
    _near(moved.center().x, 100)
    _assert_box(moved.shapes()[0].bounds(), 50, 40, 60, 50)
    var scaled = d.scale(2, about=Point(0, 0))
    _near(scaled.width(), 200)
    _assert_box(scaled.shapes()[0].bounds(), -100, 80, -80, 100)
    _near(scaled._parts[][0].thickness, 2)
    var turned = d.rotate(PI, about=Point(0, 0))
    _assert_box(turned.shapes()[0].bounds(), 40, -50, 50, -40)


def test_bad_files_raise() raises -> None:
    with assert_raises(contains="Drawing.load: "):
        _ = Drawing.load(FIXTURES + "missing.svg")
    with assert_raises(contains="not <svg>"):
        _ = Drawing.parse("<html/>")
    with assert_raises(contains="bad path data"):
        _ = _svg('<path d="M0 0 L"/>')
    with assert_raises(contains="Drawing.parse: "):
        _ = Drawing.parse("<svg")


def test_caps_and_joins() raises -> None:
    var d = _svg(
        '<g stroke="red"><line x2="1" stroke-linecap="round"'
        ' stroke-linejoin="bevel"/><line x2="1" stroke-linecap="square"'
        ' stroke-linejoin="round"/><line x2="1" stroke-linejoin="miter-clip"/>'
        "</g>"
    )
    ref parts = d._parts[]
    assert_equal(parts[0].style.stroke_cap().value(), StrokeCap.ROUND)
    assert_equal(parts[0].style.stroke_join().value(), StrokeJoin.BEVEL)
    assert_equal(parts[1].style.stroke_cap().value(), StrokeCap.SQUARE)
    assert_equal(parts[1].style.stroke_join().value(), StrokeJoin.ROUND)
    assert_equal(parts[2].style.stroke_cap().value(), StrokeCap.FLAT)
    assert_equal(parts[2].style.stroke_join().value(), StrokeJoin.MITER)


def test_dashes() raises -> None:
    var d = _svg(
        '<g stroke="red"><line x2="1" stroke-dasharray="4 2"'
        ' stroke-dashoffset="1"/><line x2="1" stroke-dasharray="1,2,3"/>'
        '<line x2="1" stroke-dasharray="none"/>'
        '<line x2="1" stroke-dasharray="0 0"/>'
        '<line x2="1" stroke-dasharray="2 -1"/>'
        '<g transform="scale(3)"><line x2="1" stroke-dasharray="4 2"'
        ' stroke-dashoffset="1"/></g></g>'
    )
    ref parts = d._parts[]
    assert_equal(
        parts[0].style.stroke_dash().value(), StrokeDash(4, 2, offset=1)
    )
    assert_equal(
        parts[1].style.stroke_dash().value(), StrokeDash(1, 2, 3, 1, 2, 3)
    )
    assert_equal(parts[2].style.stroke_dash().value(), StrokeDash.SOLID)
    assert_equal(parts[3].style.stroke_dash().value(), StrokeDash.SOLID)
    assert_equal(parts[4].style.stroke_dash().value(), StrokeDash.SOLID)
    assert_equal(
        parts[5].style.stroke_dash().value(), StrokeDash(12, 6, offset=3)
    )
    var scaled = d.scale(2, about=Point(0, 0))
    assert_equal(
        scaled._parts[][0].style.stroke_dash().value(),
        StrokeDash(8, 4, offset=2),
    )


def test_a_stylesheet_styles_by_class() raises -> None:
    # As Illustrator writes it.
    var d = _svg(
        '<style type="text/css"><![CDATA[ .st0{fill:#E05D5D;}'
        " .st1{fill:none;stroke:#24324A;stroke-width:3;} ]]></style>"
        '<rect class="st0" width="1" height="1"/>'
        '<path class="st1" d="M0 0 L1 1"/>'
    )
    ref parts = d._parts[]
    assert_equal(parts[0].fill.value(), Color(0xE0, 0x5D, 0x5D))
    assert_false(parts[1].fill)
    assert_equal(parts[1].stroke.value(), Color(0x24, 0x32, 0x4A))
    _near(parts[1].thickness, 3)


def test_the_cascade() raises -> None:
    var d = _svg(
        "<style>rect { fill: red } .a { fill: lime } #x { fill: blue }"
        " .b { fill: yellow } .c { fill: aqua !important }"
        " .inherits { stroke: red }</style>"
        # A class beats an element's name; an id beats a class.
        '<rect class="a" width="1" height="1"/>'
        '<rect id="x" class="a" width="1" height="1"/>'
        # Later wins between equals; several classes.
        '<rect class="a b" width="1" height="1"/>'
        # The sheet beats an attribute; the style attribute beats the sheet.
        '<rect class="a" fill="black" width="1" height="1"/>'
        '<rect class="a" style="fill: black" width="1" height="1"/>'
        # !important beats the style attribute.
        '<rect class="c" style="fill: black" width="1" height="1"/>'
        # A group's rule is inherited by what it holds.
        '<g class="inherits"><rect width="1" height="1"/></g>'
    )
    ref parts = d._parts[]
    assert_equal(parts[0].fill.value(), Color(0, 255, 0))
    assert_equal(parts[1].fill.value(), Color(0, 0, 255))
    assert_equal(parts[2].fill.value(), Color(255, 255, 0))
    assert_equal(parts[3].fill.value(), Color(0, 255, 0))
    assert_equal(parts[4].fill.value(), Color(0, 0, 0))
    assert_equal(parts[5].fill.value(), Color(0, 255, 255))
    assert_equal(parts[6].stroke.value(), Color(255, 0, 0))
    assert_equal(parts[6].fill.value(), Color(255, 0, 0))


def test_a_large_sheet_keeps_specificity_first() raises -> None:
    # Over a thousand rules: the more specific rule wins, though a less
    # specific one comes far later.
    var sheet = String("<style>rect.hl { fill: lime }")
    for i in range(1500):
        sheet += String(" .r", i, " { fill: red }")
    sheet += "</style>"
    var d = _svg(String(sheet, '<rect class="r1200 hl" width="1" height="1"/>'))
    assert_equal(d._parts[][0].fill.value(), Color(0, 255, 0))


def test_a_stylesheet_styles_gradient_stops() raises -> None:
    var d = _svg(
        "<style>.s0 { stop-color: #00ff00 }</style>"
        '<linearGradient id="g"><stop class="s0" offset="0"/>'
        '<stop offset="1" stop-color="blue"/></linearGradient>'
        '<rect width="1" height="1" fill="url(#g)"/>'
    )
    var stops = d._parts[][0].fill_gradient.value().stops.copy()
    assert_equal(stops[0][1], Color(0, 255, 0))


struct Scene[width: Int](Program):
    var drawing: Drawing

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        # A red square over the top-left quarter of a 40 by 40 view box.
        self.drawing = Drawing.parse(
            '<svg viewBox="0 0 40 40"><rect width="20" height="20"'
            ' fill="red"/></svg>'
        )

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        comptime if Self.width == 0:
            canvas.draw(self.drawing)
        else:
            canvas.draw(self.drawing, (0, 0), width=Self.width)


def _at(image: Image, p: Point) -> Color:
    return image.pixel(p, drawn_at=Point(0, 0))


def test_drawn_on_a_canvas() raises -> None:
    var own = run_headless[Scene[0]](100, 100)
    assert_equal(_at(own, Point(-10, 10)), Color.RED)
    assert_equal(_at(own, Point(10, -10)), Color.BLACK)
    assert_equal(_at(own, Point(-30, 30)), Color.BLACK)
    var twice = run_headless[Scene[80]](100, 100)
    assert_equal(_at(twice, Point(-30, 30)), Color.RED)
    assert_equal(_at(twice, Point(10, -10)), Color.BLACK)


comptime _RED_BLUE = (
    '<stop offset="0" stop-color="red"/><stop offset="1" stop-color="blue"/>'
)
comptime GRADIENTS = [
    # 0: across, the default direction
    String(
        '<svg viewBox="0 0 100 100"><linearGradient id="g">',
        _RED_BLUE,
        (
            '</linearGradient><rect width="100" height="100"'
            ' fill="url(#g)"/></svg>'
        ),
    ),
    # 1: down, and inherited through href from a gradient with the stops
    String(
        '<svg viewBox="0 0 100 100"><defs><linearGradient id="a">',
        _RED_BLUE,
        '</linearGradient><linearGradient id="g" href="#a" x2="0" y2="1"/>',
        '</defs><rect width="100" height="100" fill="url(#g)"/></svg>',
    ),
    # 2: ends inside the box, which pad out to its edges
    String(
        '<svg viewBox="0 0 100 100"><linearGradient id="g" x1="25%"',
        ' x2="75%">',
        _RED_BLUE,
        (
            '</linearGradient><rect width="100" height="100"'
            ' fill="url(#g)"/></svg>'
        ),
    ),
    # 3: radial, white at the centre to black at the edges
    String(
        '<svg viewBox="0 0 100 100"><radialGradient id="g"><stop offset="0"',
        ' stop-color="white"/><stop offset="100%" stop-color="black"/>',
        '</radialGradient><rect width="100" height="100" fill="url(#g)"/>',
        "</svg>",
    ),
    # 4: in the user's units, across the whole view box, on the right half
    String(
        '<svg viewBox="0 0 100 100"><linearGradient id="g" x2="100"',
        ' gradientUnits="userSpaceOnUse">',
        _RED_BLUE,
        '</linearGradient><rect x="50" width="50" height="100"',
        ' fill="url(#g)"/></svg>',
    ),
    # 5: a missing gradient, then one with a colour to fall back on
    String(
        '<svg viewBox="0 0 100 100"><rect width="50" height="100"',
        ' fill="url(#none)"/><rect x="50" width="50" height="100"',
        ' fill="url(#none) lime"/></svg>',
    ),
    # 6: a stroke takes the gradient's middle
    String(
        '<svg viewBox="0 0 100 100"><linearGradient id="g">',
        _RED_BLUE,
        '</linearGradient><rect x="10" y="10" width="80" height="80"',
        ' fill="none" stroke="url(#g)" stroke-width="10"/></svg>',
    ),
]


struct GradientScene[n: Int](Program):
    var drawing: Drawing

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.drawing = Drawing.parse(materialize[GRADIENTS]()[Self.n])

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.draw(self.drawing)


def _close(got: Color, want: Color, tolerance: Int = 6) raises:
    var ok = (
        abs(Int(got.red) - Int(want.red)) <= tolerance
        and abs(Int(got.green) - Int(want.green)) <= tolerance
        and abs(Int(got.blue) - Int(want.blue)) <= tolerance
    )
    assert_true(ok, String("got ", got, ", want about ", want))


comptime _PURPLE = Color(128, 0, 128)


def test_a_linear_gradient_across() raises -> None:
    var image = run_headless[GradientScene[0]](100, 100)
    _close(_at(image, Point(-49, 0)), Color.RED)
    _close(_at(image, Point(0, 0)), _PURPLE)
    _close(_at(image, Point(49, 20)), Color.BLUE)


def test_a_linear_gradient_down_through_href() raises -> None:
    var image = run_headless[GradientScene[1]](100, 100)
    _close(_at(image, Point(0, 49)), Color.RED)
    _close(_at(image, Point(0, -49)), Color.BLUE)


def test_a_linear_gradients_ends_pad() raises -> None:
    var image = run_headless[GradientScene[2]](100, 100)
    _close(_at(image, Point(-40, 0)), Color.RED, 2)
    _close(_at(image, Point(-26, 0)), Color.RED, 8)
    _close(_at(image, Point(0, 0)), _PURPLE)
    _close(_at(image, Point(40, 0)), Color.BLUE, 2)


def test_a_radial_gradient() raises -> None:
    var image = run_headless[GradientScene[3]](100, 100)
    _close(_at(image, Point(0, 0)), Color.WHITE)
    _close(_at(image, Point(25, 0)), Color(128, 128, 128))
    _close(_at(image, Point(0, -49)), Color.BLACK)


def test_a_gradient_in_user_units() raises -> None:
    var image = run_headless[GradientScene[4]](100, 100)
    _close(_at(image, Point(1, 0)), _PURPLE)
    _close(_at(image, Point(49, 0)), Color.BLUE)
    _close(_at(image, Point(-25, 0)), Color.BLACK, 0)


def test_a_missing_gradient() raises -> None:
    var image = run_headless[GradientScene[5]](100, 100)
    _close(_at(image, Point(-25, 0)), Color.BLACK, 0)
    _close(_at(image, Point(25, 0)), Color(0, 255, 0), 0)


def test_a_stroke_takes_the_gradients_middle() raises -> None:
    var image = run_headless[GradientScene[6]](100, 100)
    _close(_at(image, Point(-40, 0)), _PURPLE)
    _close(_at(image, Point(40, 0)), _PURPLE)


def test_a_gradient_filled_parts_stroke_scales() raises -> None:
    var d = _svg(
        '<defs><linearGradient id="g"><stop offset="0" stop-color="red"/>'
        '<stop offset="1" stop-color="blue"/></linearGradient></defs>'
        '<rect width="10" height="10" fill="url(#g)" stroke="black"'
        ' stroke-width="4" stroke-dasharray="2 1"/>'
    )
    var scaled = d.scale(3, about=Point(0, 0))
    ref part = scaled._parts[][0]
    _near(part.thickness, 12)
    _near(part.dash[0], 6)
    _near(part.style.stroke_thickness().value(), 12)


def test_a_gradient_turns_with_the_drawing() raises -> None:
    var d = Drawing.parse(materialize[GRADIENTS]()[0])
    var turned = d.rotate(PI / 2, about=Point(0, 0))
    var fill = turned._parts[][0].style.fill()._gradient.value()
    # Across to the right, turned a quarter, runs up.
    assert_almost_equal(fill.direction.x, 0, atol=1e-9)
    assert_almost_equal(fill.direction.y, 1, atol=1e-9)


def test_an_unclosed_quote_in_a_url_is_unreadable() raises -> None:
    # Left out as any paint that can't be read is, so the group's stands.
    for paint in ["url(')", "url( ' )", "url('#a)"]:
        var d = _svg(
            String(
                '<g fill="red"><rect width="1" height="1" fill="',
                paint,
                '"/></g>',
            )
        )
        assert_equal(d._parts[][0].fill.value(), Color(255, 0, 0))


def _nested(levels: Int) -> String:
    """An SVG document whose innermost element, a rectangle, is `levels`
    deep, counting the root."""
    var open = "<g>" * (levels - 2)
    var close = "</g>" * (levels - 2)
    return String(
        '<svg viewBox="0 0 10 10">',
        open,
        '<rect width="10" height="10"/>',
        close,
        "</svg>",
    )


def test_the_deepest_nesting_a_drawing_takes_is_read() raises -> None:
    assert_equal(len(Drawing.parse(_nested(512)).shapes()), 1)


def test_nesting_too_deep_raises() raises -> None:
    for levels in [513, 100_000]:
        with assert_raises(
            contains="Drawing.parse: elements nested deeper than 512 levels"
        ):
            _ = Drawing.parse(_nested(levels))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
