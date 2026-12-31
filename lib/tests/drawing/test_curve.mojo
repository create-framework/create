from std.testing import (
    TestSuite,
    assert_equal,
    assert_true,
    assert_almost_equal,
)

from create.geometry.bezier import Bezier
from create.math.matrix import identity
from create.math import PI
from create.math.point import Point
from create.math.vector import Vector
from create.math.random import Random
from create.math.transform import Transform
from create.color.color import Color
from create.drawing.style import Style
from create.drawing._lower import shape_shadow_mask
from create.drawing._pixel_box import PixelBox
from create.drawing._surface import MemorySurface
from create.image._blur import blur_reach
from create.drawing._command import bezier_chain_command, bezier_command
from create.drawing._curve import (
    StrokePieces,
    bezier_device_points,
    stroke_pieces,
    stroke_quads,
    stroke_segment,
)
from create.drawing._join import join_corner
from create.drawing.stroke_cap import StrokeCap
from create.drawing.stroke_join import StrokeJoin
from create.drawing._raster import fill_all, fill_convex, fill_quad
from create.drawing.style import _ResolvedStyle


comptime _NEAR = PixelBox(-500, -500, 500, 500)
"""A surface that holds every shape here whole."""


def _assert_point_near(p: Point, q: Point, tol: Float64 = 1e-9) raises:
    assert_almost_equal(p.x, q.x, atol=tol)
    assert_almost_equal(p.y, q.y, atol=tol)


def _assert_joined(pieces: StrokePieces) raises -> Int:
    """Check that each quad's far edge meets the next one's near edge:
    exactly, or in one point on the inside of the turn with a join piece
    from that point round from the one quad's outer corner to the other's,
    or, at a turn past the mitre limit, square on each quad's own edges
    with a piece from the joint round from one outer corner to the other.
    How many joints have a piece."""
    ref q = pieces.quads
    var joins = 0
    for i in range(len(q) // 4 - 1):
        var left = q[4 * i + 1] == q[4 * (i + 1)]
        var right = q[4 * i + 2] == q[4 * (i + 1) + 3]
        if left and right:
            continue
        if not (left or right):
            # A plain joint: both quads end on the joint, and the piece
            # starts there.
            var joint = q[4 * i + 1] + (q[4 * i + 2] - q[4 * i + 1]) / 2.0
            var next = q[4 * (i + 1)]
            _assert_point_near(joint, next + (q[4 * (i + 1) + 3] - next) / 2.0)
            var plain = False
            for piece in pieces.polygons:
                if piece[0] != joint:
                    continue
                var last = piece[len(piece) - 1]
                plain = plain or (
                    piece[1] == q[4 * i + 1] and last == q[4 * (i + 1)]
                )
                plain = plain or (
                    piece[1] == q[4 * i + 2] and last == q[4 * (i + 1) + 3]
                )
            assert_true(plain)
            joins += 1
            continue
        var inner = q[4 * i + 1] if left else q[4 * i + 2]
        var start = q[4 * i + 2] if left else q[4 * i + 1]
        var end = q[4 * (i + 1) + 3] if left else q[4 * (i + 1)]
        var found = False
        for piece in pieces.polygons:
            if (
                piece[0] == inner
                and piece[1] == start
                and piece[len(piece) - 1] == end
            ):
                found = True
        assert_true(found)
        joins += 1
    return joins


def _s_curve() -> Bezier:
    return Bezier((0.0, 0.0), (100.0, 100.0), (0.0, 100.0), (100.0, 0.0))


def test_device_points_follow_the_transform() raises -> None:
    var b = _s_curve()
    var c = bezier_command(
        Transform(scale_x=2.0, scale_y=2.0), _ResolvedStyle(), b
    )
    var points = bezier_device_points(c, c.transform)
    _assert_point_near(points[0], Point(0.0, 0.0))
    _assert_point_near(points[len(points) - 1], Point(200.0, 0.0))


def test_device_points_refine_with_zoom() raises -> None:
    # The same curve drawn larger is flattened into more segments.
    var c = bezier_command(Transform(), _ResolvedStyle(), _s_curve())
    var near = bezier_device_points(c, c.transform)
    var far = bezier_device_points(c, Transform(scale_x=8.0, scale_y=8.0))
    assert_true(len(far) > len(near))


def _two_curve_chain() -> List[Point]:
    # An S-curve and a second curve leaving its end smoothly.
    return [
        (0.0, 0.0),
        (100.0, 100.0),
        (0.0, 100.0),
        (100.0, 0.0),
        (200.0, -100.0),
        (250.0, 50.0),
        (300.0, 0.0),
    ]


def test_chain_flattens_to_one_polyline() raises -> None:
    var chain = _two_curve_chain()
    var c = bezier_chain_command(Transform(), _ResolvedStyle(), chain.copy())
    var points = bezier_device_points(c, c.transform)
    var first = Bezier(chain[0], chain[1], chain[2], chain[3]).to_points(
        tolerance=0.25
    )
    var second = Bezier(chain[3], chain[4], chain[5], chain[6]).to_points(
        tolerance=0.25
    )
    # The joint appears once.
    assert_equal(len(points), len(first) + len(second) - 1)
    _assert_point_near(points[0], chain[0])
    _assert_point_near(points[len(first) - 1], chain[3])
    _assert_point_near(points[len(points) - 1], chain[6])
    for i in range(1, len(points)):
        assert_true(points[i] != points[i - 1])


def test_chain_stroke_shares_edges_across_the_joint() raises -> None:
    var c = bezier_chain_command(
        Transform(), _ResolvedStyle(), _two_curve_chain()
    )
    _ = _assert_joined(
        stroke_pieces(
            bezier_device_points(c, c.transform),
            6.0,
            StrokeCap.FLAT,
            StrokeJoin.MITER,
        )
    )


def test_closed_polyline_strokes_as_a_ring() raises -> None:
    var points: List[Point] = [
        (0.0, 0.0),
        (10.0, 0.0),
        (10.0, 10.0),
        (0.0, 10.0),
        (0.0, 0.0),
    ]
    var corners = stroke_quads(points, 2.0)
    # Four sides, the last closing back to the start.
    assert_equal(len(corners), 16)
    for q in range(4):
        var next = (q + 1) % 4
        assert_equal(corners[4 * q + 1], corners[4 * next])
        assert_equal(corners[4 * q + 2], corners[4 * next + 3])
    # The start is mitred like any corner, not flat.
    _assert_point_near(corners[0], Point(1.0, 1.0))
    _assert_point_near(corners[3], Point(-1.0, -1.0))


def test_there_and_back_is_not_a_ring() raises -> None:
    var points: List[Point] = [(0.0, 0.0), (10.0, 0.0), (0.0, 0.0)]
    assert_equal(len(stroke_quads(points, 2.0)), 8)


def test_straight_polyline_gives_a_straight_band() raises -> None:
    var points: List[Point] = [(0.0, 0.0), (10.0, 0.0), (20.0, 0.0)]
    var corners = stroke_quads(points, 4.0)
    assert_equal(len(corners), 8)
    # Left edge at +2, right at -2: exactly a line's band.
    _assert_point_near(corners[0], Point(0.0, 2.0))
    _assert_point_near(corners[1], Point(10.0, 2.0))
    _assert_point_near(corners[2], Point(10.0, -2.0))
    _assert_point_near(corners[3], Point(0.0, -2.0))
    _assert_point_near(corners[5], Point(20.0, 2.0))
    _assert_point_near(corners[6], Point(20.0, -2.0))


def test_neighbouring_quads_share_their_joining_edge() raises -> None:
    var c = bezier_command(Transform(), _ResolvedStyle(), _s_curve())
    var pieces = stroke_pieces(
        bezier_device_points(c, c.transform),
        6.0,
        StrokeCap.FLAT,
        StrokeJoin.MITER,
    )
    assert_true(len(pieces.quads) // 4 > 2)
    # The curve's cusp is the one joint sharper than the mitre limit.
    assert_equal(_assert_joined(pieces), 1)


def test_miter_keeps_both_edges_at_half_width() raises -> None:
    # A right-angle corner: the mitred corner is sqrt(2) half-widths out.
    var points: List[Point] = [(0.0, 0.0), (10.0, 0.0), (10.0, 10.0)]
    var corners = stroke_quads(points, 2.0)
    _assert_point_near(corners[1], Point(9.0, 1.0))
    _assert_point_near(corners[2], Point(11.0, -1.0))


def test_a_turn_past_the_mitre_limit_ends_both_quads_square() raises -> None:
    # The inner edges would cross far beyond the limit, so neither quad
    # reaches for that crossing: each covers its own segment whole.
    var points: List[Point] = [(0.0, 0.0), (10.0, 0.0), (0.0, 0.1)]
    var corners = stroke_quads(points, 2.0)
    _assert_point_near(corners[1], Point(10.0, 1.0))
    _assert_point_near(corners[2], Point(10.0, -1.0))
    var back = Vector(-10.0, 0.1) / Vector(-10.0, 0.1).magnitude()
    var normal = Vector(-back.y, back.x)
    _assert_point_near(corners[4], Point(10.0, 0.0) + normal)
    _assert_point_near(corners[7], Point(10.0, 0.0) - normal)


def test_repeated_points_are_skipped() raises -> None:
    var points: List[Point] = [(0.0, 0.0), (0.0, 0.0), (10.0, 0.0)]
    assert_equal(len(stroke_quads(points, 2.0)), 4)


def test_zero_length_gives_no_quads() raises -> None:
    var b = Bezier((5.0, 5.0), (5.0, 5.0), (5.0, 5.0), (5.0, 5.0))
    var c = bezier_command(Transform(), _ResolvedStyle(), b)
    assert_equal(
        len(stroke_quads(bezier_device_points(c, c.transform), 3.0)), 0
    )


def test_zero_width_gives_no_quads() raises -> None:
    var points: List[Point] = [(0.0, 0.0), (10.0, 0.0)]
    assert_equal(len(stroke_quads(points, 0.0)), 0)


def _stroked(thickness: Float64) -> _ResolvedStyle:
    var s = _ResolvedStyle()
    s.stroke_thickness = thickness
    return s^


def _mass(pixels: List[UInt8]) -> Int:
    var total = 0
    for p in pixels:
        total += Int(p)
    return total


def test_an_unblurred_mask_is_the_stroke_itself() raises -> None:
    # Moved in from the edges, so the whole stroke lands on the surface.
    var c = bezier_command(
        Transform(translation=Vector(10.0, 10.0)), _stroked(5), _s_curve()
    )
    var placed = shape_shadow_mask(c, c.transform, 1.0, 0, _NEAR)
    assert_equal(placed.mask.pad, 0)
    # The same pieces filled straight onto a device-sized surface: the quads,
    # and the joins, such as the bevel at the curve's cusp.
    var device = MemorySurface(120, 120)
    var s = device.surface()
    var pieces = stroke_pieces(
        bezier_device_points(c, c.transform),
        5.0,
        c.paint.stroke_cap,
        c.paint.stroke_join,
    )
    for polygon in pieces.polygons:
        fill_convex(s, polygon, Color.WHITE)
    var corners = pieces^.take_quads()
    for q in range(0, len(corners), 4):
        var qx: Array[Float64, 4] = [
            corners[q].x,
            corners[q + 1].x,
            corners[q + 2].x,
            corners[q + 3].x,
        ]
        var qy: Array[Float64, 4] = [
            corners[q].y,
            corners[q + 1].y,
            corners[q + 2].y,
            corners[q + 3].y,
        ]
        fill_quad(s, qx, qy, Color.WHITE)
    var inked = 0
    for y in range(120):
        for x in range(120):
            var mx = x - placed.x
            var my = y - placed.y
            var covered = UInt8(0)
            if (
                mx >= 0
                and my >= 0
                and mx < placed.mask.width
                and my < placed.mask.height
            ):
                covered = placed.mask.pixels[my * placed.mask.width + mx]
            assert_equal(covered, device.pixel(x, y).alpha)
            if covered > 0:
                inked += 1
    assert_equal(_mass(placed.mask.pixels), inked * 255)


def test_a_blurred_mask_grows_by_the_reach_and_keeps_its_mass() raises -> None:
    var c = bezier_command(Transform(), _stroked(5), _s_curve())
    var hard = shape_shadow_mask(c, c.transform, 1.0, 0, _NEAR)
    var soft = shape_shadow_mask(c, c.transform, 1.0, 8, _NEAR)
    var pad = blur_reach(4.0)
    assert_equal(soft.mask.pad, pad)
    assert_equal(soft.x, hard.x - pad)
    assert_equal(soft.y, hard.y - pad)
    assert_equal(soft.mask.width, hard.mask.width + 2 * pad)
    var before = Float64(_mass(hard.mask.pixels))
    var after = Float64(_mass(soft.mask.pixels))
    assert_true(abs(after - before) / before < 0.02)


def test_an_invisible_stroke_gives_an_empty_mask() raises -> None:
    var s = _stroked(5)
    s.stroke_enabled = False
    var c = bezier_command(Transform(), s, _s_curve())
    var placed = shape_shadow_mask(c, c.transform, 1.0, 8, _NEAR)
    assert_equal(placed.mask.width, 0)
    assert_equal(len(placed.mask.pixels), 0)


def _stroke_line(
    mut mem: MemorySurface,
    x0: Float64,
    y0: Float64,
    x1: Float64,
    y1: Float64,
    c: Color,
    thickness: Int,
):
    """A line as both replays draw one: `stroke_segment`'s quad, filled by
    `fill_quad`."""
    var quad = stroke_segment(Point(x0, y0), Point(x1, y1), Float64(thickness))
    if not quad:
        return
    ref q = quad.value()
    var qx: Array[Float64, 4] = [q[0].x, q[1].x, q[2].x, q[3].x]
    var qy: Array[Float64, 4] = [q[0].y, q[1].y, q[2].y, q[3].y]
    fill_quad(mem.surface(), qx, qy, c)


def _filled(width: Int, height: Int, c: Color) raises -> MemorySurface:
    var mem = MemorySurface(width, height)
    fill_all(mem.surface(), c)
    return mem^


def test_two_points_give_a_line_band() raises -> None:
    # One quad, the segment pushed out by half the width along its normal
    # (-dy, dx): left edge first, then the right, in order around the quad.
    var corners = stroke_quads([Point(1.0, 2.0), Point(4.0, 6.0)], 10.0)
    assert_equal(len(corners), 4)
    # d = (3, 4), length 5: the unit normal (-0.8, 0.6) times half of 10.
    var n = Vector(-4.0, 3.0)
    _assert_point_near(corners[0], Point(1.0, 2.0) + n)
    _assert_point_near(corners[1], Point(4.0, 6.0) + n)
    _assert_point_near(corners[2], Point(4.0, 6.0) - n)
    _assert_point_near(corners[3], Point(1.0, 2.0) - n)


def test_a_segment_is_the_two_point_strip_exactly() raises -> None:
    # Lines take `stroke_segment`, curves `stroke_quads`: the same corners to
    # the bit, so a line meets a curve's band as one stroke would.
    var a = Point(1.3, -2.7)
    var b = Point(40.1, 9.9)
    var corners = stroke_quads([a, b], 3.0)
    var quad = stroke_segment(a, b, 3.0)
    assert_true(Bool(quad))
    for i in range(4):
        assert_equal(quad.value()[i], corners[i])


def test_a_segment_of_no_length_or_width_has_no_quad() raises -> None:
    assert_true(not stroke_segment(Point(2, 2), Point(2, 2), 3.0))
    assert_true(not stroke_segment(Point(0, 0), Point(5, 0), 0.0))


def test_two_point_stroke_ends_flush_with_the_segment() raises -> None:
    # Flat ends: covered columns are those whose centre lies in [1, 6).
    var mem = MemorySurface(8, 8)
    _stroke_line(mem, 1.0, 1.5, 6.0, 1.5, Color.WHITE, 1)
    assert_equal(mem.pixel(1, 1), Color.WHITE)
    assert_equal(mem.pixel(5, 1), Color.WHITE)
    assert_equal(mem.pixel(0, 1).alpha, 0)
    assert_equal(mem.pixel(6, 1).alpha, 0)
    assert_equal(mem.pixel(3, 0).alpha, 0)
    assert_equal(mem.pixel(3, 2).alpha, 0)


def test_two_point_stroke_thickens_with_stroke_thickness() raises -> None:
    var mem = MemorySurface(8, 8)
    _stroke_line(mem, 1.0, 4.5, 6.0, 4.5, Color.WHITE, 3)
    # The band spans y in [3, 6], so rows 3..5.
    assert_equal(mem.pixel(3, 2).alpha, 0)
    assert_equal(mem.pixel(3, 3), Color.WHITE)
    assert_equal(mem.pixel(3, 4), Color.WHITE)
    assert_equal(mem.pixel(3, 5), Color.WHITE)
    assert_equal(mem.pixel(3, 6).alpha, 0)


def test_two_point_stroke_measures_thickness_across_the_segment() raises -> (
    None
):
    # At 45 degrees a 4-wide band crosses a row over 4 * sqrt(2) ~ 5.66
    # pixels, centred on the segment: row 10's centre line meets it at
    # x = 10.5, so columns 8..12. An axis-aligned extent would give 4.
    var mem = MemorySurface(20, 20)
    _stroke_line(mem, 2.0, 2.0, 18.0, 18.0, Color.WHITE, 4)
    assert_equal(mem.pixel(7, 10).alpha, 0)
    for x in range(8, 13):
        assert_equal(mem.pixel(x, 10), Color.WHITE)
    assert_equal(mem.pixel(13, 10).alpha, 0)


def test_two_point_stroke_paints_nothing_for_a_zero_length_segment() raises -> (
    None
):
    var mem = MemorySurface(8, 8)
    _stroke_line(mem, 3.5, 3.5, 3.5, 3.5, Color.WHITE, 3)
    for y in range(8):
        for x in range(8):
            assert_equal(mem.pixel(x, y).alpha, 0)


def test_two_point_stroke_clips_outside_the_surface() raises -> None:
    var mem = MemorySurface(4, 4)
    _stroke_line(mem, -5.0, 2.5, 9.0, 2.5, Color.WHITE, 1)
    for x in range(4):
        assert_equal(mem.pixel(x, 2), Color.WHITE)
    assert_equal(mem.pixel(0, 0).alpha, 0)


def test_two_point_stroke_composites_each_covered_pixel_exactly_once() raises -> (
    None
):
    # A thick alpha line must match one `over` per pixel, not several stacked
    # up from overlapping stamps (which would read darker here).
    var src = Color(255, 255, 255, 128)
    var dst = Color(0, 0, 0, 255)
    var mem = _filled(8, 8, dst)
    _stroke_line(mem, 1.0, 4.5, 6.0, 4.5, src, 3)
    assert_equal(mem.pixel(3, 4), src.over(dst))

    var vmem = _filled(8, 8, dst)
    _stroke_line(vmem, 4.5, 1.0, 4.5, 6.0, src, 3)
    assert_equal(vmem.pixel(4, 3), src.over(dst))


def test_square_caps_push_the_ends_out_by_half_the_width() raises -> None:
    var pieces = stroke_pieces(
        [Point(10, 10), Point(30, 10)], 6.0, StrokeCap.SQUARE, StrokeJoin.MITER
    )
    assert_equal(len(pieces.polygons), 0)
    assert_equal(len(pieces.quads), 4)
    _assert_point_near(pieces.quads[0], Point(7, 13))
    _assert_point_near(pieces.quads[1], Point(33, 13))
    _assert_point_near(pieces.quads[2], Point(33, 7))
    _assert_point_near(pieces.quads[3], Point(7, 7))


def test_a_square_capped_segment_is_the_strip_exactly() raises -> None:
    var a = Point(1.3, -2.7)
    var b = Point(40.1, 9.9)
    var pieces = stroke_pieces([a, b], 3.0, StrokeCap.SQUARE, StrokeJoin.MITER)
    var quad = stroke_segment(a, b, 3.0, StrokeCap.SQUARE)
    assert_true(Bool(quad))
    for i in range(4):
        assert_equal(quad.value()[i], pieces.quads[i])


def test_a_round_capped_segment_has_no_single_quad() raises -> None:
    assert_true(
        not stroke_segment(Point(0, 0), Point(5, 0), 3.0, StrokeCap.ROUND)
    )


def test_round_caps_start_and_end_on_the_end_quads_corners() raises -> None:
    # Exactly, so the shared edge is walked identically and paints once.
    var pieces = stroke_pieces(
        [Point(10, 10), Point(20, 14), Point(30, 10)],
        6.0,
        StrokeCap.ROUND,
        StrokeJoin.MITER,
    )
    assert_equal(len(pieces.polygons), 2)
    var q = len(pieces.quads) - 4
    ref start = pieces.polygons[0]
    ref end = pieces.polygons[1]
    assert_equal(start[0], pieces.quads[0])
    assert_equal(start[len(start) - 1], pieces.quads[3])
    assert_equal(end[0], pieces.quads[q + 2])
    assert_equal(end[len(end) - 1], pieces.quads[q + 1])


def test_round_caps_bulge_away_from_the_band() raises -> None:
    var pieces = stroke_pieces(
        [Point(10, 10), Point(30, 10)], 6.0, StrokeCap.ROUND, StrokeJoin.MITER
    )
    var least = 1e9
    for p in pieces.polygons[0]:
        assert_true(p.x <= 10.0 + 1e-9)
        least = min(least, p.x)
    assert_almost_equal(least, 7.0, atol=1e-9)
    var most = -1e9
    for p in pieces.polygons[1]:
        assert_true(p.x >= 30.0 - 1e-9)
        most = max(most, p.x)
    assert_almost_equal(most, 33.0, atol=1e-9)


def test_a_closed_ring_has_no_caps() raises -> None:
    for cap in [StrokeCap.ROUND, StrokeCap.SQUARE]:
        var pieces = stroke_pieces(
            [Point(0, 0), Point(20, 0), Point(10, 15), Point(0, 0)],
            4.0,
            cap,
            StrokeJoin.MITER,
        )
        assert_equal(len(pieces.polygons), 0)
        assert_equal(len(pieces.quads), 12)


def test_a_round_dot_is_a_whole_disc() raises -> None:
    var pieces = stroke_pieces(
        [Point(5, 5), Point(5, 5)], 8.0, StrokeCap.ROUND, StrokeJoin.MITER
    )
    assert_equal(len(pieces.quads), 0)
    assert_equal(len(pieces.polygons), 1)
    assert_true(len(pieces.polygons[0]) >= 8)
    for p in pieces.polygons[0]:
        assert_almost_equal((p - Point(5, 5)).magnitude(), 4.0, atol=1e-9)


def test_a_square_dot_lines_up_with_the_axis() raises -> None:
    var upright = stroke_pieces(
        [Point(5, 5)], 8.0, StrokeCap.SQUARE, StrokeJoin.MITER
    )
    assert_equal(len(upright.quads), 4)
    for p in upright.quads:
        assert_almost_equal(abs(p.x - 5.0), 4.0, atol=1e-9)
        assert_almost_equal(abs(p.y - 5.0), 4.0, atol=1e-9)
    # Under a turned transform the square turns with the local axes.
    var turned = stroke_pieces(
        [Point(0, 0)], 2.0, StrokeCap.SQUARE, StrokeJoin.MITER, Vector(3, 3)
    )
    for p in turned.quads:
        var on_axis = abs(p.x) < 1e-9 or abs(p.y) < 1e-9
        assert_true(on_axis)
        assert_almost_equal(
            Vector(p).magnitude(), 1.4142135623730951, atol=1e-9
        )


def test_a_butt_dot_is_nothing() raises -> None:
    var pieces = stroke_pieces(
        [Point(5, 5)], 8.0, StrokeCap.FLAT, StrokeJoin.MITER
    )
    assert_equal(len(pieces.quads), 0)
    assert_equal(len(pieces.polygons), 0)


def _corner(join: StrokeJoin) -> StrokePieces:
    """A right-angle turn to the left at (10, 0), 4 wide."""
    return stroke_pieces(
        [Point(0, 0), Point(10, 0), Point(10, 10)], 4.0, StrokeCap.FLAT, join
    )


def test_a_mitred_corner_is_a_point_both_quads_share() raises -> None:
    var pieces = _corner(StrokeJoin.MITER)
    assert_equal(len(pieces.polygons), 0)
    assert_equal(_assert_joined(pieces), 0)
    _assert_point_near(pieces.quads[2], Point(12, -2))


def test_a_bevelled_corner_cuts_straight_across() raises -> None:
    var pieces = _corner(StrokeJoin.BEVEL)
    assert_equal(_assert_joined(pieces), 1)
    ref bevel = pieces.polygons[0]
    assert_equal(len(bevel), 3)
    # From the inside of the turn, then the two outer corners.
    _assert_point_near(bevel[0], Point(8, 2))
    _assert_point_near(bevel[1], Point(10, -2))
    _assert_point_near(bevel[2], Point(12, 0))


def test_a_round_corner_is_an_arc_about_the_turn() raises -> None:
    var pieces = _corner(StrokeJoin.ROUND)
    assert_equal(_assert_joined(pieces), 1)
    ref arc = pieces.polygons[0]
    assert_true(len(arc) > 3)
    for i in range(1, len(arc)):
        assert_almost_equal((arc[i] - Point(10, 0)).magnitude(), 2.0)
        # Round the outside of the turn, below and to the right.
        assert_true(arc[i].x >= 10.0 - 1e-9 and arc[i].y <= 1e-9)


def test_a_sharp_mitre_is_bevelled() raises -> None:
    # About 11°, far sharper than the limit's 29°.
    var pieces = stroke_pieces(
        [Point(0, 0), Point(50, 0), Point(0, 10)],
        2.0,
        StrokeCap.FLAT,
        StrokeJoin.MITER,
    )
    assert_equal(_assert_joined(pieces), 1)
    assert_equal(len(pieces.polygons[0]), 3)


def test_a_curve_s_slight_turns_take_no_join() raises -> None:
    # A flattened curve turns a little at every point; a join there would
    # not show, so it is mitred and adds no pieces.
    var c = bezier_command(Transform(), _ResolvedStyle(), _s_curve())
    var points = bezier_device_points(c, c.transform)
    var mitred = stroke_pieces(points, 6.0, StrokeCap.FLAT, StrokeJoin.MITER)
    for join in [StrokeJoin.ROUND, StrokeJoin.BEVEL]:
        var pieces = stroke_pieces(points, 6.0, StrokeCap.FLAT, join)
        # Only the cusp, which the mitre bevels too.
        assert_equal(len(pieces.polygons), len(mitred.polygons))


def test_a_ring_joins_its_closing_corner() raises -> None:
    var pieces = stroke_pieces(
        [Point(0, 0), Point(10, 0), Point(10, 10), Point(0, 10), Point(0, 0)],
        2.0,
        StrokeCap.ROUND,
        StrokeJoin.BEVEL,
    )
    # Four corners, each a bevel, and no caps.
    assert_equal(len(pieces.polygons), 4)
    for bevel in pieces.polygons:
        assert_equal(len(bevel), 3)


def _is_convex(corners: List[Point]) -> Bool:
    """Whether `corners`, in order, turn the same way at every corner."""
    var sign = 0.0
    for i in range(len(corners)):
        var a = corners[i]
        var b = corners[(i + 1) % len(corners)]
        var c = corners[(i + 2) % len(corners)]
        var turn = (b - a).x * (c - b).y - (b - a).y * (c - b).x
        if abs(turn) < 1e-9:
            continue
        if sign == 0.0:
            sign = turn
        elif turn * sign < 0.0:
            return False
    return True


def _quad(pieces: StrokePieces, i: Int) -> List[Point]:
    """The quad of `pieces` whose first corner is `pieces.quads[i]`."""
    ref q = pieces.quads
    return [q[i], q[i + 1], q[i + 2], q[i + 3]]


def _covers(corners: List[Point], p: Point) -> Bool:
    """Whether the convex piece `corners` covers `p`, edges included."""
    var sign = 0.0
    for i in range(len(corners)):
        var a = corners[i]
        var b = corners[(i + 1) % len(corners)]
        var turn = (b - a).x * (p - a).y - (b - a).y * (p - a).x
        if abs(turn) < 1e-9:
            continue
        if sign == 0.0:
            sign = turn
        elif turn * sign < 0.0:
            return False
    return True


def _distance_to(points: List[Point], p: Point) -> Float64:
    """How far `p` is from the polyline `points`."""
    var nearest = Float64.max
    for i in range(len(points) - 1):
        var a = points[i]
        var along = points[i + 1] - a
        var t = (p - a).dot(along) / along.magnitude_squared()
        var foot = a + along * max(0.0, min(1.0, t))
        nearest = min(nearest, (p - foot).magnitude())
    return nearest


def test_no_piece_crosses_itself_where_the_path_folds() raises -> None:
    # Short segments turning sharply fold the band's inside; every quad
    # and join piece still has to be convex for the replays to fill it.
    var random = Random(7)
    for _ in range(300):
        var points = List[Point]()
        for _ in range(random.int(3, 7)):
            points.append(Point(random.float(0, 40), random.float(0, 40)))
        var width = random.float(4, 34)
        for join in [StrokeJoin.MITER, StrokeJoin.ROUND, StrokeJoin.BEVEL]:
            var pieces = stroke_pieces(
                points, width, StrokeCap.FLAT, join, open=True
            )
            for i in range(0, len(pieces.quads), 4):
                assert_true(_is_convex(_quad(pieces, i)))
            for piece in pieces.polygons:
                assert_true(_is_convex(piece))


def test_a_round_stroke_covers_its_distance_from_a_spike() raises -> None:
    # A spike sharper than the mitre limit, and a fold near it. With round
    # joins and caps, the stroke is every point within half the width of
    # the path, and nothing further.
    var points: List[Point] = [
        (-0.29, 21.23),
        (23.24, -27.79),
        (-11.60, 15.66),
        (18.78, 14.06),
        (-2.73, 13.35),
        (-27.94, -21.30),
    ]
    var half = 4.18
    var pieces = stroke_pieces(
        points, 2.0 * half, StrokeCap.ROUND, StrokeJoin.ROUND
    )
    for y in range(-35, 30):
        for x in range(-35, 30):
            var p = Point(Float64(x) + 0.5, Float64(y) + 0.5)
            var distance = _distance_to(points, p)
            if abs(distance - half) < 0.1:
                continue
            var covered = False
            for i in range(0, len(pieces.quads), 4):
                covered = covered or _covers(_quad(pieces, i), p)
            for piece in pieces.polygons:
                covered = covered or _covers(piece, p)
            assert_equal(covered, distance < half, String(p))


def test_a_round_join_of_whole_segments_takes_that_many_steps() raises -> None:
    # A quarter turn is 3 of a 12-segment circle's steps. Off by a rounding
    # error either way, as two strokers working a corner apart may find it,
    # it is still 3, so they turn it through the same points.
    for error in [-1e-13, 0.0, 1e-13]:
        var before = Vector.from_angle(0.3, 1.0)
        var after = Vector.from_angle(0.3 + PI / 2.0 + error, 1.0)
        var along = Vector(before.y, -before.x)
        var arc = join_corner(
            Point(0, 0), before, after, along, 2.0, StrokeJoin.ROUND, 0.0, 12
        )
        assert_equal(len(arc), 4)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
