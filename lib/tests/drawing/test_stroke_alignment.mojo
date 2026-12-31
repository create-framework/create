"""`stroke_alignment` moves a region's stroke inside its edge, centred on it
or around it, and the fill meets the stroke's inner edge.

Each scene is a 40-unit shape at the origin of a 100-unit offscreen canvas,
its edge crossing the +x axis at x = 20, filled red and stroked white 6
thick with antialiasing off, so every sample at a pixel centre is exact.
"""

from std.testing import TestSuite, assert_equal, assert_true

from create import *

comptime _RECT = 0
comptime _ROUNDED_RECT = 1
comptime _CIRCLE = 2
comptime _SECTOR = 3
comptime _POLYGON = 4
comptime _TRIANGLE = 5
comptime _ROUNDED_TRIANGLE = 6
comptime _KINDS = 7


def _shape_canvas(kind: Int, alignment: StrokeAlign) raises -> Canvas:
    var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
    canvas.fill(Color.RED)
    canvas.stroke(Color.WHITE, 6)
    canvas.stroke_alignment(alignment)
    if kind == _RECT:
        canvas.rectangle((0, 0), 40, 40)
    elif kind == _ROUNDED_RECT:
        canvas.rectangle((0, 0), 40, 40, corner_radius=8)
    elif kind == _CIRCLE:
        canvas.circle((0, 0), 20)
    elif kind == _SECTOR:
        canvas.sector((0, 0), 20, -0.5, 1.0)
    elif kind == _POLYGON:
        canvas.polygon((-20, -20), (20, -20), (20, 20), (-20, 20))
    elif kind == _TRIANGLE:
        canvas.triangle((20, -20), (20, 20), (-20, 0))
    else:
        canvas.triangle((20, -20), (20, 20), (-20, 0), corner_radius=8)
    return canvas^


def _name(kind: Int) -> String:
    var names: List[String] = [
        "rectangle",
        "rounded rectangle",
        "circle",
        "sector",
        "polygon",
        "triangle",
        "rounded triangle",
    ]
    return names[kind]


def _check_band(
    kind: Int, alignment: StrokeAlign, inner: Float64, outer: Float64
) raises:
    """The stroke runs from `inner` to `outer` along +x, fill inside it and
    nothing outside."""
    var canvas = _shape_canvas(kind, alignment)
    var name = _name(kind) + " " + String(alignment)
    assert_equal(canvas.color_at((inner - 0.5, 0)), Color.RED, name + ": fill")
    assert_equal(
        canvas.color_at((inner + 0.5, 0)), Color.WHITE, name + ": stroke in"
    )
    assert_equal(
        canvas.color_at((outer - 0.5, 0)), Color.WHITE, name + ": stroke out"
    )
    assert_equal(
        canvas.color_at((outer + 0.5, 0)),
        Color.TRANSPARENT,
        name + ": outside",
    )


def test_inside_keeps_the_stroke_within_the_edge() raises -> None:
    for kind in range(_KINDS):
        _check_band(kind, StrokeAlign.INSIDE, 14, 20)


def test_center_straddles_the_edge() raises -> None:
    for kind in range(_KINDS):
        _check_band(kind, StrokeAlign.CENTER, 17, 23)


def test_outside_leaves_the_whole_shape_to_the_fill() raises -> None:
    for kind in range(_KINDS):
        _check_band(kind, StrokeAlign.OUTSIDE, 20, 26)


def test_a_sharp_rectangle_keeps_its_corner_outside() raises -> None:
    var canvas = _shape_canvas(_RECT, StrokeAlign.OUTSIDE)
    assert_equal(canvas.color_at((25.5, 25.5)), Color.WHITE)


def test_a_rounded_rectangle_rounds_its_outside_stroke() raises -> None:
    # The corner's centre is (12, 12) and the stroke's outer radius 8 + 6.
    var canvas = _shape_canvas(_ROUNDED_RECT, StrokeAlign.OUTSIDE)
    assert_equal(canvas.color_at((25.5, 25.5)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((21.5, 21.5)), Color.WHITE)


def test_an_outside_stroke_turns_its_corners_by_the_join() raises -> None:
    # The square's corner is (20, 20) and the stroke 6 thick outside it:
    # mitred to (26, 26), round about the corner, or cut along x + y = 46.
    for kind in [_RECT, _POLYGON]:
        for join in [StrokeJoin.MITER, StrokeJoin.ROUND, StrokeJoin.BEVEL]:
            var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
            canvas.fill(Color.RED)
            canvas.stroke(Color.WHITE, 6)
            canvas.stroke_alignment(StrokeAlign.OUTSIDE)
            canvas.stroke_join(join)
            if kind == _RECT:
                canvas.rectangle((0, 0), 40, 40)
            else:
                canvas.polygon((-20, -20), (20, -20), (20, 20), (-20, 20))
            var name = _name(kind) + " " + String(join)
            assert_equal(
                canvas.color_at((25.5, 25.5)) == Color.WHITE,
                join == StrokeJoin.MITER,
                name + ": the mitre's point",
            )
            assert_equal(
                canvas.color_at((23.5, 23.5)) == Color.WHITE,
                join != StrokeJoin.BEVEL,
                name + ": beyond the bevel",
            )
            assert_equal(
                canvas.color_at((22.5, 22.5)), Color.WHITE, name + ": stroke"
            )
            assert_equal(
                canvas.color_at((19.5, 19.5)), Color.RED, name + ": fill"
            )


def _assert_reaches(mut canvas: Canvas, shape: Triangle, reach: Float64) raises:
    """`canvas` is painted wherever `shape` is within `reach`, and nowhere
    else, give or take the pixels its edge crosses."""
    var picture = canvas.snapshot()
    for row in range(100):
        for col in range(160):
            var p = Point(Float64(col) - 79.5, 49.5 - Float64(row))
            var away = shape.closest_point(p).distance(p)
            var painted = picture.pixel(col, row).alpha > 0
            if away > reach + 1.0:
                assert_true(not painted, String("painted at ", p))
            elif away < reach - 1.0:
                assert_true(painted, String("bare at ", p))


def test_a_round_join_never_reaches_past_the_stroke() raises -> None:
    # Obtuse triangles, whose sharp corners' mitres would reach far past the
    # stroke, and whose short edges are shorter than their corners' arcs.
    # Moved so that no edge runs through a pixel's centre: a dash is cut to
    # its band there, and rounding could leave such a pixel to neither.
    var off = Vector(0.03, 0.03)
    var shapes: List[Triangle] = [
        Triangle((-30, -4), (30, -4), (0, 6)).move_by(off),
        Triangle((30, -4), (-30, -4), (-24, 6)).move_by(off),
        Triangle((-30, -10), (30, -10), (0, 15), corner_radius=100).move_by(
            off
        ),
    ]
    for shape in shapes:
        for part in range(3):
            var canvas = Canvas(160, 100, antialiasing=Antialiasing.OFF)
            canvas.fill(Color.RED)
            canvas.stroke_join(StrokeJoin.ROUND)
            if part == 0:
                canvas.stroke(Color.WHITE, 16)
                canvas.stroke_alignment(StrokeAlign.OUTSIDE)
            elif part == 1:
                # Dashes so long that the first goes all the way round.
                canvas.stroke(Color.WHITE, 16)
                canvas.stroke_alignment(StrokeAlign.OUTSIDE)
                canvas.stroke_dash(StrokeDash(1000, 1))
            else:
                canvas.disable_stroke()
                canvas.shadow(
                    color=Color.GREEN,
                    offset=Vector(0, 0),
                    blur=0,
                    spread=16,
                )
            canvas.draw(shape)
            _assert_reaches(canvas, shape, 16.0)


def test_an_inside_stroke_shows_its_join_at_concave_corners() raises -> None:
    # An L whose notch corner is (0, 0), stroked 6 inside: the fill's
    # corner there is mitred to (-6, -6), or rounded about the notch.
    for join in [StrokeJoin.MITER, StrokeJoin.ROUND]:
        var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
        canvas.fill(Color.RED)
        canvas.stroke(Color.WHITE, 6)
        canvas.stroke_join(join)
        canvas.polygon(
            (-30, -30), (30, -30), (30, 0), (0, 0), (0, 30), (-30, 30)
        )
        assert_equal(
            canvas.color_at((-5.5, -5.5)) == Color.WHITE,
            join == StrokeJoin.MITER,
            String(join),
        )
        assert_equal(canvas.color_at((-3.5, -3.5)), Color.WHITE)
        assert_equal(canvas.color_at((-7.5, -7.5)), Color.RED)


def test_a_stroke_too_wide_for_the_fill_covers_every_kind() raises -> None:
    # 30 thick inside a 40-unit shape: no fill is left, so the middle is
    # stroke on every kind, whether the shape is a rectangle, a circle, or
    # tiled into pieces.
    for kind in range(_KINDS):
        var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
        canvas.fill(Color.RED)
        canvas.stroke(Color.WHITE, 30)
        if kind == _RECT:
            canvas.rectangle((0, 0), 40, 40)
        elif kind == _ROUNDED_RECT:
            canvas.rectangle((0, 0), 40, 40, corner_radius=8)
        elif kind == _CIRCLE:
            canvas.circle((0, 0), 20)
        elif kind == _SECTOR:
            canvas.sector((-10, 0), 30, -0.5, 1.0)
        elif kind == _POLYGON:
            canvas.polygon((-20, -20), (20, -20), (20, 20), (-20, 20))
        elif kind == _TRIANGLE:
            canvas.triangle((20, -20), (20, 20), (-20, 0))
        else:
            canvas.triangle((20, -20), (20, 20), (-20, 0), corner_radius=8)
        assert_equal(canvas.color_at((6.5, 0.5)), Color.WHITE, _name(kind))


def test_alignment_leaves_a_stroke_off_shape_alone() raises -> None:
    var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
    canvas.fill(Color.RED)
    canvas.disable_stroke()
    canvas.stroke_alignment(StrokeAlign.OUTSIDE)
    canvas.rectangle((0, 0), 40, 40)
    assert_equal(canvas.color_at((19.5, 0)), Color.RED)
    assert_equal(canvas.color_at((20.5, 0)), Color.TRANSPARENT)


def _flat_shape(
    alignment: StrokeAlign, join: StrokeJoin = StrokeJoin.MITER
) raises -> Canvas:
    # A shape out along the x axis and back, with no area: 40 long, its
    # stroke 6 thick.
    var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
    canvas.fill(Color.RED)
    canvas.stroke(Color.WHITE, 6)
    canvas.stroke_alignment(alignment)
    canvas.stroke_join(join)
    canvas.draw(Shape(Path((-20, 0)).line_to((20, 0))))
    return canvas^


def test_a_flat_shape_has_no_inside_to_stroke() raises -> None:
    var canvas = _flat_shape(StrokeAlign.INSIDE)
    assert_equal(canvas.color_at((0.5, 0.5)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((0.5, -0.5)), Color.TRANSPARENT)


def test_a_flat_shape_strokes_along_its_outline() raises -> None:
    # Centred, the band runs 3 either side of the outline; outside, 6.
    var center = _flat_shape(StrokeAlign.CENTER)
    assert_equal(center.color_at((0.5, 2.5)), Color.WHITE)
    assert_equal(center.color_at((0.5, -2.5)), Color.WHITE)
    assert_equal(center.color_at((0.5, 3.5)), Color.TRANSPARENT)
    var outside = _flat_shape(StrokeAlign.OUTSIDE)
    assert_equal(outside.color_at((0.5, 5.5)), Color.WHITE)
    assert_equal(outside.color_at((0.5, -5.5)), Color.WHITE)
    assert_equal(outside.color_at((0.5, 6.5)), Color.TRANSPARENT)


def test_a_flat_shape_s_ends_take_the_join() raises -> None:
    # Centred, 6 thick: a round join turns a half disc of radius 3 round
    # each end; a mitre is too long at a turn straight back, so it is
    # bevelled, which is no turn at all.
    var round = _flat_shape(StrokeAlign.CENTER, StrokeJoin.ROUND)
    assert_equal(round.color_at((21.5, 1.5)), Color.WHITE)
    assert_equal(round.color_at((22.5, 2.5)), Color.TRANSPARENT)
    var mitred = _flat_shape(StrokeAlign.CENTER, StrokeJoin.MITER)
    assert_equal(mitred.color_at((19.5, 0.5)), Color.WHITE)
    assert_equal(mitred.color_at((20.5, 0.5)), Color.TRANSPARENT)


comptime _THIN_KINDS = 8


def _thin(mut canvas: Canvas, kind: Int) raises:
    """A shape 4 high along the x axis, its middle at the origin."""
    if kind == 0:
        canvas.rectangle((0, 0), 60, 4)
    elif kind == 1:
        canvas.rectangle((0, 0), 60, 4, corner_radius=1)
    elif kind == 2:
        canvas.draw(Rectangle((0, 0), 60, 4, rotation=0.0001))
    elif kind == 3:
        canvas.circle((0, 0), 2)
    elif kind == 4:
        canvas.capsule((-30, 0), (30, 0), 2)
    elif kind == 5:
        canvas.triangle((-30, -2), (30, -2), (0, 2))
    elif kind == 6:
        canvas.polygon((-30, -2), (30, -2), (30, 2), (-30, 2))
    else:
        canvas.sector((-40, 0), 80, -0.03, 0.06)


def test_a_stroke_wider_than_the_shape_stays_inside_it() raises -> None:
    for kind in range(_THIN_KINDS):
        var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
        canvas.fill(Color.RED)
        canvas.stroke(Color.WHITE, 20)
        _thin(canvas, kind)
        var name = "thin shape " + String(kind)
        assert_equal(canvas.color_at((0.5, 0.5)), Color.WHITE, name)
        assert_equal(canvas.color_at((0.5, 3.5)), Color.TRANSPARENT, name)
        assert_equal(canvas.color_at((0.5, 8.5)), Color.TRANSPARENT, name)


def _gradient_at(
    kind: Int, alignment: StrokeAlign, position: Point
) raises -> Color:
    var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
    canvas.fill(Gradient.linear(Color.RED, Color.BLUE, direction=Vector.RIGHT))
    canvas.stroke(Color.WHITE, 6)
    canvas.stroke_alignment(alignment)
    if kind == _RECT:
        canvas.rectangle((0, 0), 40, 40)
    elif kind == _CIRCLE:
        canvas.circle((0, 0), 20)
    else:
        canvas.triangle((20, -20), (20, 20), (-20, 0))
    return canvas.color_at(position)


def test_a_gradient_stays_where_the_shape_is() raises -> None:
    # Each probe is in the fill under both alignments: the triangle's
    # slanted edges come within 6.93 of the leftmost, past its 6 stroke.
    for kind in [_RECT, _CIRCLE, _TRIANGLE]:
        for i in range(3):
            var x = -4.5 + 7.0 * Float64(i)
            assert_equal(
                _gradient_at(kind, StrokeAlign.OUTSIDE, Point(x, 0)),
                _gradient_at(kind, StrokeAlign.INSIDE, Point(x, 0)),
            )


def _ring_shadow(alignment: StrokeAlign) raises -> Canvas:
    # A stroke-only rectangle with x from -50 to -10, its hard shadow 50
    # to the right: from 0 to 40, before alignment.
    var canvas = Canvas(200, 100, antialiasing=Antialiasing.OFF)
    canvas.disable_fill()
    canvas.stroke(Color.WHITE, 6)
    canvas.stroke_alignment(alignment)
    canvas.shadow(color=Color.GREEN, offset=Vector(50, 0), blur=0)
    canvas.rectangle((-30, 0), 40, 40)
    return canvas^


def test_an_outside_stroke_casts_its_ring_further_out() raises -> None:
    var inside = _ring_shadow(StrokeAlign.INSIDE)
    assert_equal(inside.color_at((39.5, 0)), Color.GREEN)
    assert_equal(inside.color_at((40.5, 0)), Color.TRANSPARENT)
    var outside = _ring_shadow(StrokeAlign.OUTSIDE)
    assert_equal(outside.color_at((45.5, 0)), Color.GREEN)
    assert_equal(outside.color_at((46.5, 0)), Color.TRANSPARENT)
    assert_equal(outside.color_at((39.5, 0)), Color.TRANSPARENT)


def _thin_scene(
    kind: Int, mapping: Transform, thickness: Float64, level: Antialiasing
) raises -> Image:
    """A shape or a line on a 100-unit canvas under `mapping`, stroked white
    `thickness` thick."""
    var canvas = Canvas(100, 100, antialiasing=level)
    canvas.disable_fill()
    canvas.stroke(Color.WHITE, thickness)
    with canvas.transform(mapping):
        if kind == 0:
            canvas.rectangle((0, 0), 20, 30)
        elif kind == 1:
            canvas.rectangle((0, 0), 20, 30, corner_radius=6)
        elif kind == 2:
            canvas.circle((0, 0), 10)
        elif kind == 3:
            canvas.polygon((-10, -15), (10, -15), (10, 15), (-10, 15))
        else:
            canvas.line((-10, -15), (10, 15))
    return canvas.snapshot()


def test_a_stroke_under_a_pixel_is_drawn_a_pixel_thick() raises -> None:
    # Every mapping scales areas by 4, so a pixel is half a unit of stroke.
    var mappings: List[Transform] = [
        Transform(scale=2),
        Transform(rotation=0.5, scale=2),
        Transform(scale_x=4, scale_y=1),
    ]
    for level in [Antialiasing.OFF, Antialiasing.MEDIUM]:
        for i in range(len(mappings)):
            for kind in range(5):
                var name = String("kind ", kind, ", mapping ", i, ", ", level)
                var thin = _thin_scene(kind, mappings[i], 0.05, level)
                var pixel = _thin_scene(kind, mappings[i], 0.5, level)
                var inked = 0
                for y in range(100):
                    for x in range(100):
                        assert_equal(thin.pixel(x, y), pixel.pixel(x, y), name)
                        inked += 1 if thin.pixel(x, y).alpha > 0 else 0
                assert_true(inked >= 30, name)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
