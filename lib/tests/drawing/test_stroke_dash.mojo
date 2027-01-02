"""`stroke_dash` breaks a stroke into dashes along its middle: the value
itself, how it reaches a command, the pattern walk, and where the dashes
land on each kind.

Scenes are drawn on offscreen canvases with antialiasing off, so a sample at
a pixel centre is exactly the stroke, the fill, or nothing.
"""

from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_true,
)

from create import *
from create.drawing._command import (
    RenderCommand,
    circle_command,
    line_command,
    polygon_command,
)
from create.drawing._curve import StrokePieces
from create.drawing._dash import (
    _Corner,
    dash_path,
    dashed_stroke,
    dashes_within,
)
from create.drawing._lower import shape_pieces
from create.drawing._pieces import fill_pieces
from create.drawing._pixel_box import PixelBox
from create.drawing._surface import MemorySurface
from create.drawing.style import _ResolvedStyle
from create.math.transform import Transform


def _canvas() raises -> Canvas:
    var canvas = Canvas(240, 120, antialiasing=Antialiasing.OFF)
    canvas.fill(Color.RED)
    canvas.stroke(Color.WHITE, 4)
    return canvas^


# The value.


def test_the_presets_and_patterns_print_as_written() raises -> None:
    assert_equal(String(StrokeDash.SOLID), "StrokeDash.SOLID")
    assert_equal(String(StrokeDash.DASHED), "StrokeDash.DASHED")
    assert_equal(String(StrokeDash.DOTTED), "StrokeDash.DOTTED")
    assert_equal(String(StrokeDash(12, 6)), "StrokeDash(12.0, 6.0)")
    assert_equal(
        String(StrokeDash(12, 4, 2, 4, offset=3)),
        "StrokeDash(12.0, 4.0, 2.0, 4.0, offset=3.0)",
    )
    assert_equal(
        String(StrokeDash.DASHED.with(offset=2)),
        "StrokeDash.DASHED.with(offset=2.0)",
    )


def test_equal_patterns_compare_equal() raises -> None:
    assert_equal(StrokeDash(12, 6), StrokeDash(12, 6))
    assert_true(StrokeDash(12, 6) != StrokeDash(12, 6, offset=1))
    assert_true(StrokeDash(12, 6) != StrokeDash(12, 6, 12, 6))
    assert_true(StrokeDash.DASHED != StrokeDash.DOTTED)
    assert_equal(StrokeDash.SOLID, StrokeDash.SOLID)


def test_with_offset_returns_a_new_value() raises -> None:
    var dash = StrokeDash(12, 6)
    var moved = dash.with(offset=5)
    assert_equal(dash.offset(), 0.0)
    assert_equal(moved.offset(), 5.0)
    assert_equal(moved.with().offset(), 5.0)


def test_a_pattern_holds_four_pairs() raises -> None:
    assert_equal(StrokeDash(1, 1, 1, 1, 1, 1, 1, 1)._len(), 8)


def test_a_pattern_of_no_length_is_solid() raises -> None:
    assert_true(StrokeDash.SOLID._is_solid())
    assert_true(StrokeDash(0, 0)._is_solid())
    assert_true(StrokeDash(-3, -3)._is_solid())
    assert_false(StrokeDash(0, 8)._is_solid())
    assert_false(StrokeDash.DASHED._is_solid())


def test_a_preset_resolves_against_the_thickness() raises -> None:
    var dashed = StrokeDash.DASHED.with(offset=1)._resolved(4)
    assert_equal(dashed._length(0), 12)
    assert_equal(dashed._length(1), 8)
    assert_equal(dashed.offset(), 1)
    var dotted = StrokeDash.DOTTED._resolved(4)
    assert_equal(dotted._length(0), 0)
    assert_equal(dotted._length(1), 8)
    assert_equal(StrokeDash(5, 5)._resolved(4), StrokeDash(5, 5))


def test_a_resolved_preset_fits_and_exact_lengths_do_not() raises -> None:
    assert_true(StrokeDash.DASHED._resolved(4)._fit)
    assert_true(StrokeDash.DOTTED._resolved(4)._fit)
    assert_false(StrokeDash(12, 8)._resolved(4)._fit)
    assert_true(StrokeDash.DASHED._resolved(4) != StrokeDash(12, 8))


# Style and canvas.


def test_the_style_starts_solid_and_takes_a_dash() raises -> None:
    assert_equal(_ResolvedStyle().stroke_dash, StrokeDash.SOLID)
    var style = Style(stroke_dash=StrokeDash.DASHED)
    assert_equal(
        style._resolved(ColorScheme.light()).stroke_dash, StrokeDash.DASHED
    )
    assert_true("stroke_dash=StrokeDash.DASHED" in String(style))


def test_naming_a_dash_does_not_switch_the_stroke_on() raises -> None:
    var style = Style(stroke_enabled=False, stroke_dash=StrokeDash.DASHED)
    assert_false(style._resolved(ColorScheme.light()).stroke_enabled)


def test_a_command_records_a_preset_as_lengths() raises -> None:
    var paint = _ResolvedStyle(
        stroke_thickness=3, stroke_dash=StrokeDash.DASHED
    )._paint()
    assert_equal(paint.stroke_dash, StrokeDash.DASHED._resolved(3))
    assert_equal(paint.stroke_dash._length(0), 9)
    assert_equal(paint.stroke_dash._length(1), 6)
    assert_equal(paint.stroke_cap, StrokeCap.FLAT)


def test_dotted_is_round_whatever_the_cap() raises -> None:
    var paint = _ResolvedStyle(
        stroke_dash=StrokeDash.DOTTED, stroke_cap=StrokeCap.SQUARE
    )._paint()
    assert_equal(paint.stroke_cap, StrokeCap.ROUND)


def test_a_style_block_scopes_the_dash() raises -> None:
    var canvas = _canvas()
    with canvas.style(stroke_dash=StrokeDash(20, 20)):
        canvas.line((-100, 0), (100, 0))
    canvas.line((-100, 30), (100, 30))
    assert_equal(canvas.color_at((-70, 0)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((-70, 30)), Color.WHITE)


# The pattern walk.


def test_a_line_is_cut_into_its_dashes() raises -> None:
    var pieces = dash_path(
        [Point(0, 0), Point(100, 0)],
        False,
        [10.0, 10.0],
        0.0,
        2.0,
        StrokeCap.FLAT,
        StrokeJoin.MITER,
        Vector(1, 0),
    )
    # Five dashes, a quad each: [0, 10], [20, 30], ... [80, 90].
    assert_equal(len(pieces.quads), 20)
    assert_equal(pieces.quads[0].x, 0.0)
    assert_equal(pieces.quads[1].x, 10.0)
    assert_equal(pieces.quads[16].x, 80.0)


def test_the_offset_starts_inside_the_pattern() raises -> None:
    var pieces = dash_path(
        [Point(0, 0), Point(100, 0)],
        False,
        [10.0, 10.0],
        5.0,
        2.0,
        StrokeCap.FLAT,
        StrokeJoin.MITER,
        Vector(1, 0),
    )
    # [0, 5], [15, 25], ... [95, 100].
    assert_equal(len(pieces.quads), 24)
    assert_equal(pieces.quads[1].x, 5.0)
    assert_equal(pieces.quads[4].x, 15.0)


def test_a_negative_offset_wraps() raises -> None:
    var forward = dash_path(
        [Point(0, 0), Point(100, 0)],
        False,
        [10.0, 10.0],
        15.0,
        2.0,
        StrokeCap.FLAT,
        StrokeJoin.MITER,
        Vector(1, 0),
    )
    var back = dash_path(
        [Point(0, 0), Point(100, 0)],
        False,
        [10.0, 10.0],
        -5.0,
        2.0,
        StrokeCap.FLAT,
        StrokeJoin.MITER,
        Vector(1, 0),
    )
    assert_equal(len(forward.quads), len(back.quads))
    for i in range(len(back.quads)):
        assert_equal(forward.quads[i], back.quads[i])


def test_a_dash_round_a_corner_is_one_mitred_strip() raises -> None:
    var pieces = dash_path(
        [Point(0, 0), Point(10, 0), Point(10, 10)],
        False,
        [15.0, 100.0],
        0.0,
        2.0,
        StrokeCap.FLAT,
        StrokeJoin.MITER,
        Vector(1, 0),
    )
    # Two quads sharing the mitred corner (11, -1)-(9, 1).
    assert_equal(len(pieces.quads), 8)
    assert_equal(pieces.quads[1], pieces.quads[4])
    assert_equal(pieces.quads[2], pieces.quads[7])


def test_dots_are_dashes_of_no_length() raises -> None:
    var round = dash_path(
        [Point(0, 0), Point(40, 0)],
        False,
        [0.0, 10.0],
        0.0,
        4.0,
        StrokeCap.ROUND,
        StrokeJoin.MITER,
        Vector(1, 0),
    )
    # At 0, 10, 20, 30, and 40.
    assert_equal(len(round.polygons), 5)
    var flat = dash_path(
        [Point(0, 0), Point(40, 0)],
        False,
        [0.0, 10.0],
        0.0,
        4.0,
        StrokeCap.FLAT,
        StrokeJoin.MITER,
        Vector(1, 0),
    )
    assert_equal(len(flat.quads) + len(flat.polygons), 0)


def test_a_dash_turns_its_corners_by_the_join() raises -> None:
    # One dash 150 long round a 40-wide square: it turns three corners.
    var square: List[Point] = [
        Point(0, 0),
        Point(40, 0),
        Point(40, 40),
        Point(0, 40),
    ]
    for join, pieces in [
        (StrokeJoin.MITER, 0),
        (StrokeJoin.ROUND, 3),
        (StrokeJoin.BEVEL, 3),
    ]:
        var dashed = dash_path(
            square,
            True,
            [150.0, 10.0],
            0.0,
            4.0,
            StrokeCap.FLAT,
            join,
            Vector(1, 0),
        )
        assert_equal(len(dashed.quads), 16)
        assert_equal(len(dashed.polygons), pieces)


def test_a_dashed_region_s_middle_takes_the_join() raises -> None:
    # Dashed outside a square with round joins, the dashes' outer edge
    # is rounded about the square's corner (20, 20), as a solid one is.
    var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
    canvas.fill(Color.RED)
    canvas.stroke(Color.WHITE, 6)
    canvas.stroke_alignment(StrokeAlign.OUTSIDE)
    canvas.stroke_join(StrokeJoin.ROUND)
    canvas.stroke_dash(StrokeDash(1000, 1))
    canvas.polygon((-20, -20), (20, -20), (20, 20), (-20, 20))
    assert_equal(canvas.color_at((25.5, 25.5)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((23.5, 23.5)), Color.WHITE)
    assert_equal(canvas.color_at((22.5, 0.5)), Color.WHITE)


def test_a_square_dot_turns_with_the_shape() raises -> None:
    var pieces = dash_path(
        [Point(0, 0), Point(0, 40)],
        False,
        [0.0, 100.0],
        0.0,
        4.0,
        StrokeCap.SQUARE,
        StrokeJoin.MITER,
        Vector(1, 0),
    )
    assert_equal(len(pieces.quads), 4)
    # Lined up with the path, which runs up y: its first corner is behind
    # and to the right of the dot.
    assert_equal(pieces.quads[0], Point(2, -2))


def test_a_pattern_too_fine_to_see_is_solid() raises -> None:
    var pieces = dash_path(
        [Point(0, 0), Point(100, 0)],
        False,
        [0.25, 0.25],
        0.0,
        2.0,
        StrokeCap.FLAT,
        StrokeJoin.MITER,
        Vector(1, 0),
    )
    assert_equal(len(pieces.quads), 4)


def test_a_closed_shape_runs_back_to_its_start() raises -> None:
    var pieces = dash_path(
        [Point(0, 0), Point(0, -10), Point(10, -10), Point(10, 0)],
        True,
        [5.0, 5.0],
        0.0,
        2.0,
        StrokeCap.FLAT,
        StrokeJoin.MITER,
        Vector(1, 0),
    )
    # A dash on each half of each of the four sides.
    assert_equal(len(pieces.quads), 16)


def test_a_fitted_line_ends_on_a_dash() raises -> None:
    var pieces = dash_path(
        [Point(0, 0), Point(105, 0)],
        False,
        [10.0, 10.0],
        0.0,
        2.0,
        StrokeCap.FLAT,
        StrokeJoin.MITER,
        Vector(1, 0),
        fit=True,
    )
    # Six dashes 10 long, the gaps stretched to 9: [0, 10], [19, 29], ...
    # [95, 105].
    assert_equal(len(pieces.quads), 24)
    assert_equal(pieces.quads[4].x, 19.0)
    assert_equal(pieces.quads[21].x, 105.0)


def test_fitted_dots_land_on_both_ends() raises -> None:
    var pieces = dash_path(
        [Point(0, 0), Point(100, 0)],
        False,
        [0.0, 12.0],
        0.0,
        4.0,
        StrokeCap.ROUND,
        StrokeJoin.MITER,
        Vector(1, 0),
        fit=True,
    )
    # Nine dots 12.5 apart, from 0 to 100.
    assert_equal(len(pieces.polygons), 9)


def test_fitted_dots_go_evenly_round_a_closed_shape() raises -> None:
    var pieces = dash_path(
        [Point(0, 0), Point(0, -10), Point(10, -10), Point(10, 0)],
        True,
        [0.0, 9.0],
        0.0,
        4.0,
        StrokeCap.ROUND,
        StrokeJoin.MITER,
        Vector(1, 0),
        fit=True,
    )
    # Round the 40 long square, four dots 10 apart, and none doubled where
    # the path comes back to its start.
    assert_equal(len(pieces.polygons), 4)


def test_a_fitted_closed_shape_centres_a_dash_on_its_start() raises -> None:
    var pieces = dash_path(
        [Point(0, 0), Point(0, -10), Point(10, -10), Point(10, 0)],
        True,
        [6.0, 6.0],
        0.0,
        2.0,
        StrokeCap.ROUND,
        StrokeJoin.MITER,
        Vector(1, 0),
        fit=True,
    )
    # Three dashes round the 40 long square, the first from (3, 0) round
    # the start corner to (0, -3) as one dash: two round ends each.
    assert_equal(len(pieces.polygons), 6)
    assert_equal(len(pieces.quads), 16)


def test_a_dash_across_the_seam_is_one_dash() raises -> None:
    var pieces = dash_path(
        [Point(0, 0), Point(0, -10), Point(10, -10), Point(10, 0)],
        True,
        [10.0, 10.0],
        -5.0,
        2.0,
        StrokeCap.ROUND,
        StrokeJoin.MITER,
        Vector(1, 0),
    )
    # Exact lengths, started 5 back: a dash from (5, 0) round the start to
    # (0, -5), and one from (10, -5) round to (5, -10).
    assert_equal(len(pieces.polygons), 4)


def test_a_shape_too_short_for_two_fitted_dashes_is_solid() raises -> None:
    var pieces = dash_path(
        [Point(0, 0), Point(15, 0)],
        False,
        [10.0, 10.0],
        0.0,
        2.0,
        StrokeCap.ROUND,
        StrokeJoin.MITER,
        Vector(1, 0),
        fit=True,
    )
    assert_equal(len(pieces.polygons), 2)
    assert_equal(len(pieces.quads), 4)


# Where the dashes land.


def test_a_dashed_line_leaves_gaps() raises -> None:
    var canvas = _canvas()
    canvas.stroke_dash(StrokeDash(20, 20))
    canvas.line((-100, 0), (100, 0))
    assert_equal(canvas.color_at((-90, 0)), Color.WHITE)
    assert_equal(canvas.color_at((-70, 0)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((-50, 0)), Color.WHITE)


def test_a_dashed_open_path_runs_its_pattern_on_round_its_corner() raises -> (
    None
):
    var canvas = _canvas()
    canvas.disable_fill()
    canvas.stroke_dash(StrokeDash(20, 20))
    # 50 along the bottom, then up: the dash from 40 to 60 turns the corner.
    canvas.draw(Path((-50, -40)).line_to((0, -40)).line_to((0, 40)))
    assert_equal(canvas.color_at((-40, -40)), Color.WHITE)
    assert_equal(canvas.color_at((-20, -40)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((-5, -40)), Color.WHITE)
    assert_equal(canvas.color_at((0, -35)), Color.WHITE)
    assert_equal(canvas.color_at((0, -20)), Color.TRANSPARENT)
    # No closing edge to dash: the diagonal back to the start is empty.
    assert_equal(canvas.color_at((-25, 0)), Color.TRANSPARENT)


def test_the_presets_scale_with_the_thickness() raises -> None:
    var canvas = _canvas()
    canvas.stroke_dash(StrokeDash.DASHED)
    # Thickness 4: 12 on, 8 off from x = -100.
    canvas.line((-100, 0), (100, 0))
    canvas.stroke(thickness=8)
    # Thickness 8: 24 on, 16 off.
    canvas.line((-100, 30), (100, 30))
    assert_equal(canvas.color_at((-86, 0)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((-86, 30)), Color.WHITE)
    assert_equal(canvas.color_at((-70, 30)), Color.TRANSPARENT)


def test_dotted_draws_round_dots_under_a_butt_cap() raises -> None:
    var canvas = _canvas()
    canvas.stroke(thickness=6)
    canvas.stroke_dash(StrokeDash.DOTTED)
    # Dots 6 wide every 12 units from x = -100.
    canvas.line((-100, 0), (100, 0))
    assert_equal(canvas.color_at((-88, 0)), Color.WHITE)
    assert_equal(canvas.color_at((-94, 0)), Color.TRANSPARENT)
    # Round: a dot's corner is empty.
    assert_equal(canvas.color_at((-85.5, 2.5)), Color.TRANSPARENT)


def test_lengths_scale_with_the_transform() raises -> None:
    var canvas = _canvas()
    canvas.stroke_dash(StrokeDash(10, 10))
    with canvas.transform(Transform(scale=2)):
        canvas.line((-50, 0), (50, 0))
    assert_equal(canvas.color_at((-90, 0)), Color.WHITE)
    assert_equal(canvas.color_at((-70, 0)), Color.TRANSPARENT)


def test_a_rectangle_starts_at_its_top_left_running_down() raises -> None:
    var canvas = _canvas()
    canvas.stroke_dash(StrokeDash(10, 10))
    # 80 square, stroke 4 inside: its middle runs down x = -38 from y = 38.
    canvas.rectangle((0, 0), 80, 80)
    assert_equal(canvas.color_at((-38, 33)), Color.WHITE)
    assert_equal(canvas.color_at((-38, 23)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((-38, 13)), Color.WHITE)
    # The fill stops at the stroke's inner edge, gaps or not.
    assert_equal(canvas.color_at((-35, 23)), Color.RED)


def test_outside_puts_the_fill_under_the_gaps() raises -> None:
    var canvas = _canvas()
    canvas.stroke_dash(StrokeDash(10, 10))
    canvas.stroke_alignment(StrokeAlign.OUTSIDE)
    canvas.rectangle((0, 0), 80, 80)
    # The middle runs down x = -42 from y = 42.
    assert_equal(canvas.color_at((-42, 37)), Color.WHITE)
    assert_equal(canvas.color_at((-42, 27)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((-38, 27)), Color.RED)


def test_a_circle_starts_on_the_right_running_counter_clockwise() raises -> (
    None
):
    var canvas = _canvas()
    canvas.stroke_dash(StrokeDash(10, 100))
    # Radius 40, stroke 4 inside: the middle is the circle of radius 38.
    canvas.circle((0, 0), 40)
    assert_equal(canvas.color_at((38, 4)), Color.WHITE)
    assert_equal(canvas.color_at((38, -4)), Color.TRANSPARENT)


def test_a_triangle_starts_at_its_first_corner() raises -> None:
    var canvas = _canvas()
    canvas.disable_fill()
    canvas.stroke_dash(StrokeDash(10, 1000))
    canvas.triangle((-50, -40), (50, -40), (0, 40))
    # Along the bottom from the left corner, 4 thick inside it.
    assert_equal(canvas.color_at((-40, -38)), Color.WHITE)
    assert_equal(canvas.color_at((20, -38)), Color.TRANSPARENT)


def test_a_sector_starts_at_its_tip() raises -> None:
    var canvas = _canvas()
    canvas.disable_fill()
    canvas.stroke_dash(StrokeDash(15, 1000))
    canvas.sector((0, -50), 100, 0.0, 1.0)
    # Out along the start radius (the +x axis), 4 thick inside it.
    assert_equal(canvas.color_at((10, -48)), Color.WHITE)
    assert_equal(canvas.color_at((60, -48)), Color.TRANSPARENT)


def test_a_polygon_starts_at_its_first_vertex() raises -> None:
    var canvas = _canvas()
    canvas.disable_fill()
    canvas.stroke_dash(StrokeDash(20, 1000))
    canvas.polygon((40, 40), (-40, 40), (-40, -40), (40, -40))
    # Leftwards along the top from (40, 40), 4 thick inside it.
    assert_equal(canvas.color_at((30, 38)), Color.WHITE)
    assert_equal(canvas.color_at((-20, 38)), Color.TRANSPARENT)


def _overlapping_squares(fill_rule: FillRule) -> Shape:
    """Two 50-unit squares overlapping between x = -10 and x = 10."""
    return Shape(Rectangle((-15, 0), 50, 50), fill_rule=fill_rule).add(
        Rectangle((15, 0), 50, 50)
    )


def test_a_shape_s_dashes_follow_the_inside_where_its_loops_cross() raises -> (
    None
):
    # Under even-odd the overlap is outside: each square's edge across it
    # is dashed on the far side, inside the other square.
    var canvas = _canvas()
    canvas.disable_fill()
    canvas.stroke_dash(StrokeDash(1000, 1))
    canvas.draw(_overlapping_squares(FillRule.EVEN_ODD))
    assert_equal(canvas.color_at((8.5, 0.5)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((11.5, 0.5)), Color.WHITE)
    assert_equal(canvas.color_at((-8.5, 0.5)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((-11.5, 0.5)), Color.WHITE)
    assert_equal(canvas.color_at((-38.5, 0.5)), Color.WHITE)


def test_a_shape_s_dashes_run_along_the_middle_of_a_seam() raises -> None:
    # Under nonzero the overlap is inside, so each square's edge across it
    # is a seam, stroked centred on it; the bottom edge both squares share
    # is stroked once, inside.
    var canvas = _canvas()
    canvas.disable_fill()
    canvas.stroke_dash(StrokeDash(1000, 1))
    canvas.draw(_overlapping_squares(FillRule.NONZERO))
    assert_equal(canvas.color_at((11.5, 0.5)), Color.WHITE)
    assert_equal(canvas.color_at((8.5, 0.5)), Color.WHITE)
    assert_equal(canvas.color_at((0.5, -23.5)), Color.WHITE)
    assert_equal(canvas.color_at((0.5, -25.5)), Color.TRANSPARENT)


def _dashed_flat(alignment: StrokeAlign) raises -> Canvas:
    # A shape out along the x axis and back, with no area, its stroke 4
    # thick: outside, the band runs 4 either side of it.
    var canvas = _canvas()
    canvas.stroke_alignment(alignment)
    canvas.stroke_dash(StrokeDash(10, 10))
    canvas.draw(Shape(Path((-100, 0)).line_to((100, 0))))
    return canvas^


def _row_marks(mut canvas: Canvas, y: Float64) raises -> Tuple[Bool, Bool]:
    """Whether the row at `y` holds stroke, and whether it holds a gap,
    along the flat shape."""
    var stroke = False
    var gap = False
    for i in range(200):
        if canvas.color_at((Float64(i) - 99.5, y)) == Color.WHITE:
            stroke = True
        else:
            gap = True
    return (stroke, gap)


def test_a_flat_shape_is_dashed_along_its_outline() raises -> None:
    var outside = _dashed_flat(StrokeAlign.OUTSIDE)
    var marks = _row_marks(outside, 2.5)
    assert_true(marks[0], "dashes")
    assert_true(marks[1], "gaps")
    # Past its end, the band stops square, and so do the dashes.
    assert_equal(outside.color_at((101.5, 2.5)), Color.TRANSPARENT)


def test_a_flat_polygon_is_dashed_however_it_is_turned() raises -> None:
    # Rounding moves the middle point off the line between the others at most
    # turns, which leaves the loop an area of next to nothing.
    for step in range(63):
        var m = Transform(rotation=Float64(step) * 0.1)
        var a = m.apply(Point(-50, 0))
        var b = m.apply(Point(50, 0))
        var outlines: List[List[Point]] = [
            [a, b],
            [a, m.apply(Point(-20, 0)), b],
        ]
        for points in outlines:
            var canvas = _canvas()
            canvas.stroke_alignment(StrokeAlign.OUTSIDE)
            canvas.stroke_dash(StrokeDash(10, 10))
            canvas.polygon(points.copy())
            for side in [-2.0, 2.0]:
                var stroke = 0
                for i in range(100):
                    var p = m.apply(Point(Float64(i) - 49.5, side))
                    if canvas.color_at(p) == Color.WHITE:
                        stroke += 1
                # Half of it is dashes, and the other half gaps.
                assert_true(45 <= stroke <= 55, String(step, ": ", stroke))


def _marks_along(
    mut canvas: Canvas, start: Point, end: Point, side: Float64
) raises -> Int:
    """How many of 100 points from `start` to `end`, moved `side` to the left
    of the way there, are stroke."""
    var along = end - start
    var left = Vector(-along.y, along.x) * (side / along.magnitude())
    var marks = 0
    for i in range(100):
        var p = start + along * ((Float64(i) + 0.5) / 100) + left
        if canvas.color_at(p) == Color.WHITE:
            marks += 1
    return marks


def test_a_centred_flat_polygon_is_dashed_once() raises -> None:
    # Dashed there and back, the dashes one way would fill the other's gaps.
    var canvas = _canvas()
    canvas.stroke_alignment(StrokeAlign.CENTER)
    canvas.stroke_dash(StrokeDash(10, 10))
    canvas.polygon((-50, 0), (50, 0))
    assert_equal(_marks_along(canvas, Point(-50, 0), Point(50, 0), 0.5), 50)


def test_a_spike_is_dashed_as_it_is_stroked() raises -> None:
    # A square with a line out of its right side and back.
    for step in range(63):
        var m = Transform(rotation=Float64(step) * 0.1)
        var base = m.apply(Point(0, 0))
        var tip = m.apply(Point(50, 0))
        var points: List[Point] = [
            m.apply(Point(-40, -20)),
            m.apply(Point(0, -20)),
            base,
            tip,
            base,
            m.apply(Point(0, 20)),
            m.apply(Point(-40, 20)),
        ]
        for alignment in [
            StrokeAlign.INSIDE,
            StrokeAlign.CENTER,
            StrokeAlign.OUTSIDE,
        ]:
            var canvas = _canvas()
            canvas.stroke_alignment(alignment)
            canvas.stroke_dash(StrokeDash(5, 5))
            canvas.polygon(points.copy())
            for side in [-1.0, 1.0]:
                # Past the stroke along the square's own side.
                var start = base + (tip - base) * 0.1
                var marks = _marks_along(canvas, start, tip, side)
                var message = String(alignment, " ", step, ": ", marks)
                if alignment == StrokeAlign.INSIDE:
                    assert_equal(marks, 0, message)
                else:
                    assert_true(35 <= marks <= 65, message)


def test_a_line_into_a_hole_is_dashed() raises -> None:
    # A square with a square hole, and a line from the middle of the hole's
    # right side into it and back.
    var loops = Shape(Rectangle((0, 0), 110, 110), fill_rule=FillRule.EVEN_ODD)
    var hole = Polygon(
        (40, -40),
        (40, 0),
        (-20, 0),
        (40, 0),
        (40, 40),
        (-40, 40),
        (-40, -40),
    )
    for alignment in [StrokeAlign.CENTER, StrokeAlign.OUTSIDE]:
        var canvas = _canvas()
        canvas.stroke_alignment(alignment)
        canvas.stroke_dash(StrokeDash(5, 5))
        canvas.draw(loops.copy().add(hole))
        for side in [-1.0, 1.0]:
            var marks = _marks_along(canvas, Point(34, 0), Point(-20, 0), side)
            assert_true(35 <= marks <= 65, String(alignment, ": ", marks))


def test_a_flat_shape_has_no_inside_to_dash() raises -> None:
    var inside = _dashed_flat(StrokeAlign.INSIDE)
    assert_false(_row_marks(inside, 0.5)[0])
    assert_false(_row_marks(inside, 1.5)[0])


def test_dashes_wider_than_the_shape_stay_inside_it() raises -> None:
    # Each shape is 4 high along the x axis, its stroke 20 thick: the
    # solid stroke covers it whole, and each dash is cut to it.
    for kind in range(7):
        var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
        canvas.fill(Color.RED)
        canvas.stroke(Color.WHITE, 20)
        canvas.stroke_dash(StrokeDash(10, 2))
        if kind == 0:
            canvas.rectangle((0, 0), 60, 4)
        elif kind == 1:
            canvas.rectangle((0, 0), 60, 0)
        elif kind == 2:
            canvas.circle((0, 0), 2)
        elif kind == 3:
            canvas.capsule((-30, 0), (30, 0), 2)
        elif kind == 4:
            canvas.triangle((-30, -2), (30, -2), (0, 2))
        elif kind == 5:
            canvas.polygon((-30, -2), (30, -2), (30, 2), (-30, 2))
        else:
            canvas.sector((-40, 0), 80, -0.03, 0.06)
        var name = "thin shape " + String(kind)
        if kind != 1:
            assert_equal(canvas.color_at((0.5, 0.5)), Color.WHITE, name)
        assert_equal(canvas.color_at((0.5, 3.5)), Color.TRANSPARENT, name)
        assert_equal(canvas.color_at((0.5, 8.5)), Color.TRANSPARENT, name)


def _notched(alignment: StrokeAlign, dashed: Bool) raises -> Canvas:
    # A square with a narrow V cut down from its top edge, stroked 20
    # thick: the dashes' middle line folds across the notch, and a dash
    # there turns sharply back. Moved off the pixel grid, so no pixel
    # centre lies on an edge both strokes share.
    var canvas = Canvas(200, 200, antialiasing=Antialiasing.OFF)
    canvas.translate(Vector(0.0137, 0.0291))
    canvas.disable_fill()
    canvas.stroke(Color.WHITE, 20)
    canvas.stroke_alignment(alignment)
    if dashed:
        canvas.stroke_dash(StrokeDash(30, 2))
    canvas.polygon(
        (-40, -40),
        (40, -40),
        (40, 40),
        (0.5, 40),
        (0, 5),
        (-0.5, 40),
        (-40, 40),
    )
    return canvas^


def test_dashes_stay_in_the_stroke_across_a_notch() raises -> None:
    for alignment in [
        StrokeAlign.INSIDE,
        StrokeAlign.CENTER,
        StrokeAlign.OUTSIDE,
    ]:
        var solid_canvas = _notched(alignment, False)
        var dashed_canvas = _notched(alignment, True)
        var solid = solid_canvas.snapshot()
        var dashed = dashed_canvas.snapshot()
        for y in range(200):
            for x in range(200):
                if (
                    dashed.pixel(x, y) == Color.WHITE
                    and solid.pixel(x, y) != Color.WHITE
                ):
                    raise Error(
                        String(alignment)
                        + ": a dash outside the stroke at column "
                        + String(x)
                        + ", row "
                        + String(y)
                    )


def _waisted(
    join: StrokeJoin, cap: StrokeCap, dashed: Bool, dash: Float64 = 28.96
) raises -> Canvas:
    # A shape pinched in at two dents, stroked 16 thick inside. At each dent
    # the dashes' middle line is bevelled or rounded, and a dash along that
    # join, or a cap beside it, reaches past the dent, though its corners
    # lie on the shape's edges either side.
    var canvas = Canvas(140, 140, antialiasing=Antialiasing.OFF)
    canvas.translate(Vector(0.0137, 0.0291))
    canvas.disable_fill()
    canvas.stroke(Color.WHITE, 16)
    canvas.stroke_join(join)
    canvas.stroke_cap(cap)
    if dashed:
        canvas.stroke_dash(StrokeDash(dash, 38.0 - dash))
    canvas.polygon(
        (8.23, -1.39),
        (15.61, 9.94),
        (-6.26, 27.88),
        (-27.46, 27.22),
        (-8.71, -1.2),
        (-28.77, -34.3),
        (-4.82, -43.7),
        (13.89, -17.8),
    )
    return canvas^


def test_dashes_stay_in_the_stroke_round_a_dent() raises -> None:
    for join in [StrokeJoin.BEVEL, StrokeJoin.ROUND, StrokeJoin.MITER]:
        for cap in [StrokeCap.FLAT, StrokeCap.SQUARE, StrokeCap.ROUND]:
            # Dashes of many lengths, so some end beside each dent.
            for step in range(12):
                var dash = 4.0 + 2.0 * Float64(step)
                var solid_canvas = _waisted(join, cap, False)
                var dashed_canvas = _waisted(join, cap, True, dash)
                var solid = solid_canvas.snapshot()
                var dashed = dashed_canvas.snapshot()
                for y in range(140):
                    for x in range(140):
                        if (
                            dashed.pixel(x, y) == Color.WHITE
                            and solid.pixel(x, y) != Color.WHITE
                        ):
                            raise Error(
                                String(join)
                                + ", "
                                + String(cap)
                                + ", dashes "
                                + String(dash)
                                + ": a dash outside the stroke at column "
                                + String(x)
                                + ", row "
                                + String(y)
                            )


def test_a_dash_round_a_dent_is_the_band_s_own_wedge() raises -> None:
    # Stroked inside, the band round each of a star's dents is a wedge
    # from the dent, and a dash there is that wedge: wholly in the band, so
    # nothing is cut, and no dent is left for the dashes to be checked at.
    for join in [StrokeJoin.ROUND, StrokeJoin.BEVEL]:
        var style = _ResolvedStyle()
        style.stroke_thickness = 6
        style.stroke_join = join
        var solid = polygon_command(
            Transform(),
            style,
            Polygon.star((0, 0), 40, 18, 7).vertices.copy(),
        )
        style.stroke_dash = StrokeDash(12, 6)
        var c = polygon_command(
            Transform(),
            style,
            Polygon.star((0, 0), 40, 18, 7).vertices.copy(),
        )
        var tangled = False
        var parted = List[_Corner]()
        var dashes = dashed_stroke(c, Transform(), 1.0, tangled, parted)
        assert_equal(len(parted), 0, String(join))
        var band = shape_pieces(solid, Transform(), 1.0)
        var kept = dashes_within(
            dashes,
            band.stroke_quads,
            band.stroke_polygons,
            notched=tangled,
            parted=parted,
        )
        assert_equal(len(kept.quads), len(dashes.quads), String(join))
        assert_equal(len(kept.polygons), len(dashes.polygons), String(join))


def _filled(pieces: StrokePieces) -> MemorySurface:
    """`pieces` filled on a 60 x 40 surface."""
    var out = MemorySurface(60, 40)
    fill_pieces(out.surface(), pieces.quads, pieces.polygons, Color.WHITE)
    return out^


def test_only_the_dashes_that_can_be_seen_are_cut() raises -> None:
    # Dashes are left out by where they lie, and every pixel of the box they
    # are cut for is drawn as with all of them, whatever the join and the cap.
    # The corners a dash may reach past don't depend on the box.
    var box = PixelBox(0, 0, 60, 40)
    for join in [StrokeJoin.MITER, StrokeJoin.ROUND, StrokeJoin.BEVEL]:
        for cap in [StrokeCap.FLAT, StrokeCap.ROUND, StrokeCap.SQUARE]:
            var style = _ResolvedStyle()
            style.stroke_thickness = 6
            style.stroke_join = join
            style.stroke_cap = cap
            style.stroke_dash = StrokeDash(9, 11)
            var star = Polygon.star((50, 45), 400, 38, 9).vertices.copy()
            var commands: List[RenderCommand] = [
                line_command(Transform(), style, -9000, -4043, 9000, 4057),
                circle_command(Transform(), style, 900, 20, 880),
                polygon_command(Transform(), style, star^),
            ]
            for i in range(len(commands)):
                var label = String("command ", i, ", ", join, ", ", cap)
                ref c = commands[i]
                var tangled = False
                var parted = List[_Corner]()
                var whole = dashed_stroke(c, Transform(), 1.0, tangled, parted)
                var near_tangled = False
                var near_parted = List[_Corner]()
                var near = dashed_stroke(
                    c, Transform(), 1.0, near_tangled, near_parted, within=box
                )
                assert_equal(near_tangled, tangled, label)
                assert_equal(len(near_parted), len(parted), label)
                assert_true(
                    2 * (len(near.quads) + len(near.polygons))
                    < len(whole.quads) + len(whole.polygons),
                    label,
                )
                var want = _filled(whole)
                var got = _filled(near)
                var painted = 0
                for y in range(40):
                    for x in range(60):
                        assert_equal(got.pixel(x, y), want.pixel(x, y), label)
                        if want.pixel(x, y) != Color.TRANSPARENT:
                            painted += 1
                assert_true(painted > 0, label)


def _capped(
    var corners: List[Point], join: StrokeJoin, dash: Optional[Float64]
) raises -> Canvas:
    # A shape stroked 16 thick inside with square caps, dashed nearly
    # without gaps if `dash` is given.
    var canvas = Canvas(140, 140, antialiasing=Antialiasing.OFF)
    canvas.translate(Vector(0.0137, 0.0291))
    canvas.disable_fill()
    canvas.stroke(Color.WHITE, 16)
    canvas.stroke_alignment(StrokeAlign.INSIDE)
    canvas.stroke_join(join)
    canvas.stroke_cap(StrokeCap.SQUARE)
    if dash:
        canvas.stroke_dash(StrokeDash(dash.value(), 0.0005))
    canvas.draw(Polygon(corners^))
    return canvas^


def _assert_capped_dashes_in_the_stroke(
    corners: List[Point], join: StrokeJoin, dash: Float64
) raises:
    var solid_canvas = _capped(corners.copy(), join, None)
    var dashed_canvas = _capped(corners.copy(), join, dash)
    var solid = solid_canvas.snapshot()
    var dashed = dashed_canvas.snapshot()
    for y in range(140):
        for x in range(140):
            if (
                dashed.pixel(x, y) == Color.WHITE
                and solid.pixel(x, y) != Color.WHITE
            ):
                raise Error(
                    "a dash outside the stroke at column "
                    + String(x)
                    + ", row "
                    + String(y)
                )


def test_a_cap_beside_a_dent_stays_in_the_stroke() raises -> None:
    # One dash ends just short of a dent, where its cap reaches past it
    # over less area than a dash's rounding error allows along all its
    # edge.
    _assert_capped_dashes_in_the_stroke(
        [
            Point(32.46295153541582, -5.345817137915218),
            Point(15.31898880375305, 20.69367570640035),
            Point(-10.27969174045115, 40.75696191962495),
            Point(-12.460657700780821, 2.8967098455275635),
            Point(-28.61325050504203, -8.187560429815967),
            Point(1.7695906088111366, -42.4160005639777),
            Point(5.446856493587689, -6.510760018138991),
        ],
        StrokeJoin.ROUND,
        13.660870345123671,
    )


def test_a_cap_beside_a_mitred_dent_stays_in_the_stroke() raises -> None:
    # The dent at (16.2, 17.8) turns so little that its round join is
    # drawn as a mitre. A cap reaching past it crosses the hole in the
    # middle of the thick stroke, its corners on the band either side.
    _assert_capped_dashes_in_the_stroke(
        [
            Point(37.261621400330654, -2.0253146435509652),
            Point(16.189156774923465, 17.761259170711615),
            Point(-1.0912844260357184, 41.84214218101022),
            Point(-24.47964853694399, 32.983565754463505),
            Point(-14.151195407950093, 8.440987398326541),
            Point(-10.992483669726978, -4.412990050080022),
            Point(-14.709920368384589, -27.286720940022207),
            Point(2.151864244836268, -24.27744062880349),
            Point(10.953506061571586, -9.625222062430591),
        ],
        StrokeJoin.ROUND,
        17.851689848969144,
    )


def test_a_cap_across_a_bevel_stays_in_the_stroke() raises -> None:
    # A dash's piece reaches past the bevel at the dent (8.3, -4.9) from
    # well away from it: the dent itself lies outside the piece's bounds.
    _assert_capped_dashes_in_the_stroke(
        [
            Point(36.069844929934725, -7.591338791078987),
            Point(14.920813433835908, 15.429604097179544),
            Point(2.737114680138478, 39.33064691885453),
            Point(-17.442911112505158, 22.28320479819247),
            Point(-26.383481689801243, 9.601572157426201),
            Point(-42.75561917842393, -12.41754266656928),
            Point(-21.12873393154252, -23.47993031984996),
            Point(-0.26131633154774236, -12.109479689706241),
            Point(8.307833614771068, -4.911375047207088),
        ],
        StrokeJoin.BEVEL,
        3.723040105503274,
    )


def test_a_dashed_region_casts_a_dashed_ring() raises -> None:
    var canvas = _canvas()
    canvas.disable_fill()
    canvas.stroke_dash(StrokeDash(10, 10))
    canvas.shadow(Color.BLUE, offset=Vector(0, -20), blur=0)
    canvas.line((-100, 30), (100, 30))
    assert_equal(canvas.color_at((-95, 10)), Color.BLUE)
    assert_equal(canvas.color_at((-85, 10)), Color.TRANSPARENT)


def test_a_filled_dashed_shape_casts_its_silhouette() raises -> None:
    var canvas = _canvas()
    canvas.stroke_dash(StrokeDash(10, 10))
    canvas.shadow(Color.BLUE, offset=Vector(100, 0), blur=0)
    canvas.rectangle((-60, 0), 80, 80)
    # Under a gap of the stroke, offset by the shadow's 100.
    assert_equal(canvas.color_at((2, 23)), Color.BLUE)


def test_a_blurred_shadow_of_a_dashed_circle_renders() raises -> None:
    var canvas = _canvas()
    canvas.disable_fill()
    canvas.stroke_dash(StrokeDash.DOTTED)
    canvas.shadow(Color.BLACK, offset=Vector(0, 0), blur=6)
    canvas.circle((0, 0), 40)
    # The blur reaches a little past the ring.
    assert_true(canvas.color_at((44, 0)).alpha > 0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
