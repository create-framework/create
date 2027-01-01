from std.math import cos, inf, min, nan, sin, sqrt
from create.math.vector import Vector
from create.math.transform import Transform
from create.math import PI, TAU
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create.geometry import Line, Polygon
from create.math.point import Point
from create.color.color import Color
from create.drawing.style import Style
from create.drawing._pieces import Pieces
from create.drawing._lower import shape_shadow_mask
from create.drawing._pixel_box import PixelBox
from create.drawing._surface import MemorySurface
from create.drawing._command import PolygonPayload, polygon_command
from create.drawing._polygon import (
    polygon_quads,
)
from create.drawing._dash import dashed_stroke
from create.drawing.stroke_dash import StrokeDash
from create.drawing._raster import fill_quad
from create.drawing._transform import stroke_thickness_px, pixel_scale
from create.drawing.style import _ResolvedStyle
from create.drawing.stroke_join import StrokeJoin

comptime _SIZE = 64
comptime _INK = Color(255, 255, 255, 128)


comptime _NEAR = PixelBox(-500, -500, 500, 500)
"""A surface that holds every shape here whole."""


def _l_shape() -> Polygon:
    return Polygon(
        (-20.0, -20.0),
        (20.0, -20.0),
        (20.0, -4.0),
        (-4.0, -4.0),
        (-4.0, 20.0),
        (-20.0, 20.0),
    )


def _pentagram() -> Polygon:
    """Five self-crossing vertices: the centre is wound twice."""
    var points = List[Point]()
    var p = Polygon.regular((0.0, 0.0), 26.0, 5)
    for i in range(5):
        points.append(p.vertices[(2 * i) % 5])
    return Polygon(points^)


def _polygons() -> List[Polygon]:
    """Convex, clockwise, concave, a star, and a self-crossing one."""
    return [
        Polygon.regular((0.0, 0.0), 24.0, 6),
        Polygon((-18.0, 12.0), (18.0, 12.0), (18.0, -12.0), (-18.0, -12.0)),
        _l_shape(),
        Polygon.star((0.0, 0.0), 26.0, 11.0, 5),
        _pentagram(),
    ]


def _device(m: Transform) -> Transform:
    """`m` moved to the middle of the test surface."""
    return (
        Transform(
            translation=Vector(Float64(_SIZE) / 2.0, Float64(_SIZE) / 2.0)
        )
        @ m
    )


def _quads(
    p: Polygon,
    m: Transform,
    style: _ResolvedStyle = _ResolvedStyle(),
    grow: Float64 = 0.0,
) -> Pieces:
    var c = polygon_command(m, style, p.vertices.copy())
    c.payload[PolygonPayload].grow = grow
    return polygon_quads(c, c.transform, 1.0)


def _paint(mut surface: MemorySurface, corners: List[Point]):
    for i in range(0, len(corners), 4):
        var qx = Array[Float64, 4](fill=0.0)
        var qy = Array[Float64, 4](fill=0.0)
        for k in range(4):
            qx[k] = corners[i + k].x
            qy[k] = corners[i + k].y
        fill_quad(surface.surface(), qx, qy, _INK)


def _painted(q: Pieces) -> MemorySurface:
    """Every quad painted translucent once: a pixel two quads share comes
    out brighter than one only one of them covers."""
    var surface = MemorySurface(_SIZE, _SIZE)
    _paint(surface, q.fill_quads)
    _paint(surface, q.stroke_quads)
    return surface^


def _once() -> Color:
    var surface = MemorySurface(1, 1)
    var corners: List[Point] = [
        (0.0, 0.0),
        (1.0, 0.0),
        (1.0, 1.0),
        (0.0, 1.0),
    ]
    _paint(surface, corners)
    return surface.pixel(0, 0)


def _distance(lines: List[Line], p: Point) -> Float64:
    var d = Float64.max
    for l in lines:
        d = min(d, p.distance(l.closest_point(p)))
    return d


def _area(corners: List[Point]) -> Float64:
    var total = 0.0
    for i in range(0, len(corners), 4):
        for k in range(4):
            var a = corners[i + k]
            var b = corners[i + (k + 1) % 4]
            total += a.x * b.y - b.x * a.y
    return total / 2.0


def _convex(corners: List[Point], i: Int) -> Bool:
    """Whether the quad at `i` turns one way only, repeated corners aside."""
    var positive = False
    var negative = False
    for k in range(4):
        var a = corners[i + k]
        var b = corners[i + (k + 1) % 4]
        var c = corners[i + (k + 2) % 4]
        var cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
        if cross > 1e-9:
            positive = True
        elif cross < -1e-9:
            negative = True
    return not (positive and negative)


def _assert_tiles(
    s: Polygon,
    m: Transform,
    style: _ResolvedStyle = _ResolvedStyle(),
    grow: Float64 = 0.0,
) raises:
    """Quads convex, painted at most once, and covering the polygon grown
    by `grow`: each pixel centre more than a pixel from an edge is painted
    exactly when it lies no further than `grow` outside the polygon, and
    painted in the fill exactly when it lies the stroke's width further in
    and more than half of it from the seams.
    """
    var device = _device(m)
    var q = _quads(s, device, style, grow)
    for corners in [q.fill_quads.copy(), q.stroke_quads.copy()]:
        for i in range(0, len(corners), 4):
            assert_true(_convex(corners, i))
    var surface = _painted(q)
    var fill = MemorySurface(_SIZE, _SIZE)
    _paint(fill, q.fill_quads)
    var once = _once()
    var back = device.inverse()
    var pixel_units = 1.0 / sqrt(abs(m._xx * m._yy - m._xy * m._yx))
    var near = 1.5 * pixel_units
    var pieces = s._pieces()
    var t = 0.0
    if (
        style._paint()._stroke_visible()
        and len(q.fill_quads) > 0
        and len(q.stroke_quads) > 0
    ):
        t = Float64(
            stroke_thickness_px(style._paint(), device, 1.0)
        ) / pixel_scale(device, 1.0)
    for y in range(_SIZE):
        for x in range(_SIZE):
            var color = surface.pixel(x, y)
            assert_true(color.alpha == 0 or color == once)
            var p = Point(back._apply_xy(Float64(x) + 0.5, Float64(y) + 0.5))
            var d = _distance(pieces.rim, p)
            if not s.contains(p):
                d = -d
            if abs(d + grow) > near:
                assert_equal(color.alpha != 0, d >= -grow)
            var seam = _distance(pieces.seams, p)
            if (
                t > 0.0
                and abs(d + grow - t) > near
                and abs(seam - t / 2.0) > near
            ):
                assert_equal(
                    fill.pixel(x, y).alpha != 0,
                    d >= t - grow and seam > t / 2.0,
                )


def _stroked(thickness: Float64) -> _ResolvedStyle:
    """A filled polygon stroked `thickness` thick, its corners round, so
    every offset is the distance from the rim that `_assert_tiles` checks."""
    return _ResolvedStyle(
        fill=Color.RED, stroke_thickness=thickness, stroke_join=StrokeJoin.ROUND
    )


def test_polygon_command_records_its_vertices() raises -> None:
    var p = _l_shape()
    var c = polygon_command(Transform(), _ResolvedStyle(), p.vertices.copy())
    assert_true(c.payload.isa[PolygonPayload]())
    ref polygon = c.payload[PolygonPayload]
    assert_equal(len(polygon.vertices), 6)
    assert_equal(polygon.vertices[3], Point(-4.0, -4.0))
    assert_equal(polygon.grow, 0.0)
    assert_false(Bool(polygon.gradient_box))


def test_fill_only_tiles_the_polygon() raises -> None:
    var style = _ResolvedStyle(fill=Color.RED, stroke_enabled=False)
    for p in _polygons():
        var q = _quads(p, Transform(), style)
        assert_equal(len(q.stroke_quads), 0)
        _assert_tiles(p, Transform(), style)


def test_fill_and_stroke_tile_the_polygon_once() raises -> None:
    for p in _polygons():
        _assert_tiles(p, Transform(), _stroked(3))
        _assert_tiles(p, Transform(), _stroked(6))


def test_quads_cover_the_area_exactly() raises -> None:
    # Fill and stroke together cover a simple polygon's area, no more.
    for p in [_polygons()[0].copy(), _polygons()[1].copy(), _l_shape()]:
        var q = _quads(p, Transform(), _stroked(3))
        assert_true(
            abs(_area(q.fill_quads) + _area(q.stroke_quads) - p.area()) < 1e-6
        )


def test_the_pentagram_fills_its_centre() raises -> None:
    # Nonzero: the doubly wound pentagon counts, once.
    var p = _pentagram()
    var q = _quads(
        p, Transform(), _ResolvedStyle(fill=Color.RED, stroke_enabled=False)
    )
    var star = Polygon.star((0.0, 0.0), 26.0, 26.0 * 0.381966, 5)
    assert_true(abs(_area(q.fill_quads) - star.area()) < 1e-3)


def test_the_l_shape_leaves_its_notch_empty() raises -> None:
    var q = _quads(_l_shape(), Transform(), _stroked(2))
    for corners in [q.fill_quads.copy(), q.stroke_quads.copy()]:
        for c in corners:
            assert_true(not (c.x > -4.0 + 1e-9 and c.y > -4.0 + 1e-9))


def test_square_stroke_is_as_thick_as_asked() raises -> None:
    # A 40-wide square with a 5-unit stroke: a 30-wide fill.
    var p = Polygon((-20.0, -20.0), (20.0, -20.0), (20.0, 20.0), (-20.0, 20.0))
    var q = _quads(p, Transform(), _stroked(5))
    assert_true(abs(_area(q.fill_quads) - 900.0) < 1e-6)
    assert_true(abs(_area(q.stroke_quads) - 700.0) < 1e-6)


def test_transformed_polygons_tile_once() raises -> None:
    for p in _polygons():
        _assert_tiles(
            p, Transform(rotation=0.7) @ Transform(scale=1.2), _stroked(3)
        )
        _assert_tiles(p, Transform(scale_x=1.3, scale_y=0.6), _stroked(3))


def test_stroke_wider_than_the_polygon_covers_it() raises -> None:
    # The stroke leaves no fill, whether the fill is visible or not.
    var p = Polygon.regular((0.0, 0.0), 10.0, 6)
    var style = _stroked(12)
    for fill in [True, False]:
        style.fill_enabled = fill
        var q = _quads(p, Transform(), style)
        assert_equal(len(q.fill_quads), 0)
        assert_true(len(q.stroke_quads) > 0)
        _assert_tiles(p, Transform(), style)


def test_grown_square_is_rounded() raises -> None:
    # w² + 4wd + πd², less what the discs' 12 segments cut off the corners.
    var p = Polygon((-10.0, -10.0), (10.0, -10.0), (10.0, 10.0), (-10.0, 10.0))
    var q = _quads(
        p,
        Transform(),
        _ResolvedStyle(
            fill=Color.RED, stroke_enabled=False, stroke_join=StrokeJoin.ROUND
        ),
        4.0,
    )
    var expected = 400.0 + 4.0 * 20.0 * 4.0 + PI * 16.0
    var area = _area(q.fill_quads)
    assert_true(area < expected)
    assert_true(area > expected - 3.0)


def test_a_grown_square_takes_its_join() raises -> None:
    # 20 wide grown by 4: 28 wide when mitred, less a 4-by-4 corner's half
    # at each of the four when bevelled.
    var p = Polygon((-10.0, -10.0), (10.0, -10.0), (10.0, 10.0), (-10.0, 10.0))
    for join, expected in [
        (StrokeJoin.MITER, 28.0 * 28.0),
        (StrokeJoin.BEVEL, 28.0 * 28.0 - 4.0 * 8.0),
    ]:
        var q = _quads(
            p,
            Transform(),
            _ResolvedStyle(
                fill=Color.RED, stroke_enabled=False, stroke_join=join
            ),
            4.0,
        )
        assert_true(abs(_area(q.fill_quads) - expected) < 1e-6)


def test_every_join_tiles_once() raises -> None:
    # Inset, the joins turn the inner edge at the concave corners: a
    # star's inner points, the L's notch. Grown or shrunk, they turn the
    # convex corners or the concave ones.
    for join in [StrokeJoin.MITER, StrokeJoin.BEVEL, StrokeJoin.ROUND]:
        var style = _ResolvedStyle(
            fill=Color.RED, stroke_thickness=4, stroke_join=join
        )
        for p in _polygons():
            for grow in [0.0, 3.0, -2.0]:
                var q = _quads(p, _device(Transform()), style, grow)
                assert_true(len(q.stroke_quads) > 0)
                for corners in [q.fill_quads.copy(), q.stroke_quads.copy()]:
                    for i in range(0, len(corners), 4):
                        assert_true(_convex(corners, i))
                var surface = _painted(q)
                var once = _once()
                for y in range(_SIZE):
                    for x in range(_SIZE):
                        var color = surface.pixel(x, y)
                        assert_true(color.alpha == 0 or color == once)


def test_a_mitred_inset_star_fills_less_than_a_round_one() raises -> None:
    # At a star's inner points the inner edge is mitred into the fill, so
    # the fill is smaller, and the stroke larger, by the same amount.
    var star = Polygon.star((0.0, 0.0), 26.0, 11.0, 5)
    var round = _quads(star, Transform(), _stroked(4))
    var style = _stroked(4)
    style.stroke_join = StrokeJoin.MITER
    var mitred = _quads(star, Transform(), style)
    var less = _area(round.fill_quads) - _area(mitred.fill_quads)
    var more = _area(mitred.stroke_quads) - _area(round.stroke_quads)
    assert_true(less > 1.0)
    assert_true(abs(less - more) < 1e-6)


def test_grown_polygons_tile_their_minkowski_sum() raises -> None:
    for p in _polygons():
        _assert_tiles(p, Transform(), _stroked(3), 4.0)
        _assert_tiles(
            p, Transform(rotation=0.7) @ Transform(scale=1.1), _stroked(3), 3.0
        )


def test_a_simple_polygon_whose_inset_folds_tiles_once() raises -> None:
    # The short edges' insets run backwards, so the outline moved in folds
    # over itself.
    var notched = Polygon(
        (-20.0, -20.0),
        (20.0, -20.0),
        (20.0, 20.0),
        (1.0, 20.0),
        (0.0, 18.0),
        (-1.0, 20.0),
        (-20.0, 20.0),
    )
    for grow in [0.0, 3.0, -3.0]:
        _assert_tiles(notched, Transform(), _stroked(6), grow)


def test_an_inset_whose_edges_vanish_keeps_its_width() raises -> None:
    # Moved in by the stroke, several of the jagged loop's edges run
    # backwards: the inner edge must still keep the stroke's width from every
    # edge of the loop.
    var jagged = Polygon(
        (8.98, 1.64),
        (8.6, 1.57),
        (0.23, 7.9),
        (-3.04, 9.42),
        (-2.9, 7.96),
        (-3.4, 6.03),
        (-7.41, 2.73),
        (-8.25, -2.07),
        (-0.58, -8.23),
        (4.61, -6.05),
    )
    _assert_tiles(jagged, Transform(scale=2.8), _stroked(3.59))


def test_shrunk_polygons_tile_their_erosion() raises -> None:
    for p in _polygons():
        _assert_tiles(p, Transform(), _stroked(3), -3.0)


def test_a_grown_stroke_only_polygon_is_a_ring() raises -> None:
    var style = _stroked(6)
    style.fill_enabled = False
    for p in _polygons():
        _assert_tiles(p, Transform(), style, 3.0)


def test_a_square_shadow_ring_has_its_area() raises -> None:
    # A 40-wide square, 4-unit stroke, spread 2: the ring runs from 2
    # outside the edge to 6 inside, round only at its outer corners.
    var p = Polygon((-20.0, -20.0), (20.0, -20.0), (20.0, 20.0), (-20.0, 20.0))
    var style = _stroked(8)
    style.fill_enabled = False
    var q = _quads(p, Transform(), style, 2.0)
    var outside = 40.0 * 40.0 + 4.0 * 40.0 * 2.0 + PI * 4.0
    var expected = outside - 28.0 * 28.0
    var area = _area(q.stroke_quads)
    assert_true(area < expected)
    assert_true(area > expected - 1.0)


def test_a_stroke_only_polygon_masks_only_its_ring() raises -> None:
    var style = _ResolvedStyle(stroke=Color.RED, stroke_thickness=4)
    var p = Polygon((-20.0, -20.0), (20.0, -20.0), (20.0, 20.0), (-20.0, 20.0))
    var c = polygon_command(Transform(), style, p.vertices.copy())
    var placed = shape_shadow_mask(c, c.transform, 1.0, 0, _NEAR)
    # The device pixels whose lower-left corners are (0, 0) and (-19, 0).
    var row = (0 - placed.y) * placed.mask.width
    assert_equal(placed.mask.pixels[row - placed.x], 0)
    assert_equal(placed.mask.pixels[row - 19 - placed.x], 255)


def test_degenerate_polygons_give_no_quads() raises -> None:
    for p in [
        Polygon((0.0, 0.0), (10.0, 0.0)),
        Polygon((0.0, 0.0), (10.0, 0.0), (20.0, 0.0)),
        Polygon(List[Point]()),
    ]:
        var q = _quads(p, Transform(), _stroked(2))
        assert_equal(len(q.fill_quads), 0)
        assert_equal(len(q.stroke_quads), 0)


def _ring(
    style: _ResolvedStyle, *, even_odd: Bool, hole_reversed: Bool = False
) -> Pieces:
    """A 40-wide square with a 20-wide square inside it, recorded as one
    command of two loops, the inner one wound the same way or reversed."""
    var outer: List[Point] = [
        (-20.0, -20.0),
        (20.0, -20.0),
        (20.0, 20.0),
        (-20.0, 20.0),
    ]
    var inner: List[Point] = [
        (-10.0, -10.0),
        (10.0, -10.0),
        (10.0, 10.0),
        (-10.0, 10.0),
    ]
    if hole_reversed:
        inner.reverse()
    var vertices = outer^
    vertices.extend(inner^)
    var c = polygon_command(Transform(), style, vertices^)
    c.payload[PolygonPayload].loop_ends = [4, 8]
    c.payload[PolygonPayload].even_odd = even_odd
    return polygon_quads(c, c.transform, 1.0)


def _mitred(thickness: Float64) -> _ResolvedStyle:
    return _ResolvedStyle(
        fill=Color.RED, stroke_thickness=thickness, stroke_join=StrokeJoin.MITER
    )


def test_a_ring_thinner_than_its_stroke_is_all_stroke() raises -> None:
    # 10 wide and stroked 7 inside: the hole moved out by 7 goes round the
    # outer loop moved in by 7 without crossing it, and the ring is stroke
    # throughout, none of it fill.
    var q = _ring(_mitred(7), even_odd=True)
    assert_true(abs(_area(q.stroke_quads) - 1200.0) < 1e-6)
    assert_equal(len(q.fill_quads), 0)


def test_a_pentagram_strokes_its_rim_and_its_seams() raises -> None:
    # Its rim is a simple star and its seams the inner pentagon's sides:
    # the rim's offsets are outlines, the seams banded.
    for grow in [0.0, 2.0, -2.0]:
        _assert_tiles(_pentagram(), Transform(), _stroked(3), grow)


def test_a_polygon_of_two_loops_reads_each_loop() raises -> None:
    var c = polygon_command(
        Transform(),
        _ResolvedStyle(),
        [
            (0.0, 0.0),
            (1.0, 0.0),
            (0.0, 1.0),
            (5.0, 5.0),
            (6.0, 5.0),
            (5.0, 6.0),
        ],
    )
    assert_equal(len(c.payload[PolygonPayload].loops()), 1)
    c.payload[PolygonPayload].loop_ends = [3, 6]
    var loops = c.payload[PolygonPayload].loops()
    assert_equal(len(loops), 2)
    assert_true(loops[1][0] == Point(5.0, 5.0))
    assert_equal(len(loops[1]), 3)


def test_even_odd_leaves_a_hole_wound_either_way() raises -> None:
    var fill_only = _ResolvedStyle(fill=Color.RED, stroke_enabled=False)
    for reversed in [False, True]:
        var q = _ring(fill_only, even_odd=True, hole_reversed=reversed)
        assert_true(abs(_area(q.fill_quads) - 1200.0) < 1e-6)


def test_nonzero_fills_a_hole_wound_the_same_way() raises -> None:
    var fill_only = _ResolvedStyle(fill=Color.RED, stroke_enabled=False)
    var same = _ring(fill_only, even_odd=False)
    assert_true(abs(_area(same.fill_quads) - 1600.0) < 1e-6)
    var reversed = _ring(fill_only, even_odd=False, hole_reversed=True)
    assert_true(abs(_area(reversed.fill_quads) - 1200.0) < 1e-6)


def test_both_loops_of_a_ring_are_stroked() raises -> None:
    # 3 thick: inside the outer square, 1600 - 34²; round the hole, 26² - 400.
    var q = _ring(_mitred(3), even_odd=True)
    assert_true(abs(_area(q.stroke_quads) - 720.0) < 1e-6)
    assert_true(abs(_area(q.fill_quads) - 480.0) < 1e-6)


def test_a_filled_over_hole_is_stroked_as_a_seam() raises -> None:
    # Nonzero, wound alike: the inner square runs through the inside, so its
    # stroke is centred on it, 1.5 either side, its outer corners round: a
    # little less than 23² - 17², and more than that less the corners'
    # 9 - 2.25π.
    var q = _ring(_mitred(3), even_odd=False)
    var total = _area(q.fill_quads) + _area(q.stroke_quads)
    assert_true(abs(total - 1600.0) < 1e-6)
    var seam = _area(q.stroke_quads) - 444.0
    assert_true(seam < 240.0 and seam > 237.0)


def test_a_dashed_ring_dashes_both_loops() raises -> None:
    var outer: List[Point] = [
        (-20.0, -20.0),
        (20.0, -20.0),
        (20.0, 20.0),
        (-20.0, 20.0),
    ]
    var vertices = outer^
    for p in [(-10.0, -10.0), (10.0, -10.0), (10.0, 10.0), (-10.0, 10.0)]:
        vertices.append(Point(p[0], p[1]))
    var style = _ResolvedStyle(stroke_thickness=2, stroke_dash=StrokeDash(4, 4))
    var c = polygon_command(Transform(), style, vertices^)
    c.payload[PolygonPayload].loop_ends = [4, 8]
    c.payload[PolygonPayload].even_odd = True
    var pieces = dashed_stroke(c, c.transform, 1.0)
    # The middle of the stroke runs 1 inside the outer square and 1 outside
    # the hole: dashes lie along both, and none in the hole.
    var near_outer = False
    var near_inner = False
    for p in pieces.quads:
        var reach = max(abs(p.x), abs(p.y))
        assert_true(reach > 10.0 - 1e-9)
        if reach > 17.0:
            near_outer = True
        elif reach < 13.0:
            near_inner = True
    assert_true(near_outer)
    assert_true(near_inner)


def _arrow() -> Polygon:
    return Polygon(
        (-20.0, -3.2),
        (4.0, -3.2),
        (4.0, -10.0),
        (20.0, 0.0),
        (4.0, 10.0),
        (4.0, 3.2),
        (-20.0, 3.2),
    )


def _loops_quads(
    loops: List[List[Point]],
    style: _ResolvedStyle,
    *,
    even_odd: Bool = True,
    grow: Float64 = 0.0,
) -> Pieces:
    var vertices = List[Point]()
    var ends = List[Int]()
    for loop in loops:
        vertices.extend(loop.copy())
        ends.append(len(vertices))
    var c = polygon_command(_device(Transform()), style, vertices^)
    ref polygon = c.payload[PolygonPayload]
    polygon.loop_ends = ends^
    polygon.even_odd = even_odd
    polygon.grow = grow
    return polygon_quads(c, c.transform, 1.0)


def _box(
    x0: Float64, y0: Float64, x1: Float64, y1: Float64, turned: Float64 = 0.0
) -> List[Point]:
    """A rectangle's corners, turned about the origin."""
    var m = Transform(rotation=turned)
    return [
        m.apply(Point(x0, y0)),
        m.apply(Point(x1, y0)),
        m.apply(Point(x1, y1)),
        m.apply(Point(x0, y1)),
    ]


def _assert_paints_once(q: Pieces) raises:
    var once = _once()
    var surface = _painted(q)
    for y in range(_SIZE):
        for x in range(_SIZE):
            var color = surface.pixel(x, y)
            assert_true(color.alpha == 0 or color == once)


def test_a_thick_outside_stroke_keeps_an_arrows_barbs() raises -> None:
    # The notches behind the head are narrower than the stroke, so its outer
    # edge folds there; the band round the barbs has to stay.
    for thickness in [4.0, 6.4, 8.0, 11.0]:
        _assert_tiles(
            _arrow(), Transform(), _stroked(thickness), grow=thickness
        )
        _assert_tiles(
            _arrow(), Transform(), _stroked(thickness), grow=thickness / 2.0
        )


def test_a_stroke_wider_than_a_dents_curve_keeps_its_width() raises -> None:
    # Dents of many short edges, curved more tightly than the stroke is thick:
    # nearly every edge there vanishes on the way in or out.
    var points = List[Point]()
    for i in range(60):
        var angle = TAU * Float64(i) / 60.0
        var r = 24.0 * (1.0 - 0.25 * (1.0 + sin(4.0 * angle)))
        points.append(Point(r * cos(angle), r * sin(angle)))
    var dented = Polygon(points^)
    for thickness in [3.0, 6.0, 9.0]:
        for fraction in [0.0, 0.5, 1.0]:
            _assert_tiles(
                dented,
                Transform(),
                _stroked(thickness),
                grow=min(thickness * fraction, 7.0),
            )


def test_a_stroke_that_reaches_a_hole_leaves_no_fill() raises -> None:
    # The outline's own inner edge vanishes, having nowhere left to be, while
    # the hole's still goes round part of the shape.
    var outer = Polygon.regular((0.0, 0.0), 24.0, 32).vertices.copy()
    var hole = Polygon.regular((0.0, 0.0), 4.0, 8).vertices.copy()
    var area = Polygon(outer.copy()).area() - Polygon(hole.copy()).area()
    for even_odd in [True, False]:
        if not even_odd:
            hole.reverse()
        for thickness in [22.0, 25.0, 30.0]:
            var q = _loops_quads(
                [outer.copy(), hole.copy()],
                _stroked(thickness),
                even_odd=even_odd,
            )
            assert_equal(len(q.fill_quads), 0)
            assert_true(abs(_area(q.stroke_quads) - area) < 1e-6)


def test_no_stroke_crosses_where_two_outlines_cancel() raises -> None:
    # A rectangle and a smaller one sharing part of its top edge make a U. Its
    # mouth is open, so it is stroked as the U drawn as one outline is, and so
    # it is once turned, when rounding has moved the edges off each other.
    for turned in [0.0, 0.3, 1.1]:
        var m = Transform(rotation=turned)
        var outline = List[Point]()
        for p in [
            Point(-20, -16),
            Point(20, -16),
            Point(20, 16),
            Point(8, 16),
            Point(8, -4),
            Point(-8, -4),
            Point(-8, 16),
            Point(-20, 16),
        ]:
            outline.append(m.apply(p))
        for grow in [0.0, 1.5, 3.0]:
            var style = _mitred(3)
            var one = _loops_quads([outline.copy()], style, grow=grow)
            var two = _loops_quads(
                [
                    _box(-20, -16, 20, 16, turned),
                    _box(-8, -4, 8, 16, turned),
                ],
                style,
                grow=grow,
            )
            assert_true(
                abs(_area(one.stroke_quads) - _area(two.stroke_quads)) < 1e-6
            )
            assert_true(
                abs(_area(one.fill_quads) - _area(two.fill_quads)) < 1e-6
            )
            _assert_paints_once(two)


def test_outlines_along_each_other_are_stroked_as_one() raises -> None:
    # Two overlapping rectangles share parts of their top and bottom edges:
    # the outline round both has four mitred corners, and what each has inside
    # the other is stroked as seams.
    for turned in [0.0, 0.3]:
        var both = _loops_quads(
            [_box(-20, -8, 4, 8, turned), _box(-4, -8, 20, 8, turned)],
            _mitred(2),
            even_odd=False,
            grow=2.0,
        )
        var total = _area(both.fill_quads) + _area(both.stroke_quads)
        assert_true(abs(total - 44.0 * 20.0) < 1e-6)
        # The seams, at -4 and 4, are 2 wide across the 16 there is inside.
        assert_true(abs(_area(both.fill_quads) - (640.0 - 2 * 32.0)) < 1e-6)
        # The same outline twice is that outline once.
        var twice = _loops_quads(
            [_box(-20, -8, 4, 8, turned), _box(-20, -8, 4, 8, turned)],
            _mitred(2),
            even_odd=False,
            grow=2.0,
        )
        var painted = _area(twice.fill_quads) + _area(twice.stroke_quads)
        assert_true(abs(painted - 28.0 * 20.0) < 1e-6)


def test_a_spike_is_stroked_to_its_tip() raises -> None:
    # The line out to (24, 0) and back encloses nothing, and is still drawn:
    # 14 long outside the square's own stroke and 4 wide.
    var p = Polygon(
        (-10.0, -10.0),
        (8.0, -10.0),
        (8.0, 0.0),
        (24.0, 0.0),
        (8.0, 0.0),
        (8.0, 10.0),
        (-10.0, 10.0),
    )
    var style = _mitred(2)
    var q = _quads(p, _device(Transform()), style, 2.0)
    var total = _area(q.fill_quads) + _area(q.stroke_quads)
    assert_true(abs(total - (22.0 * 24.0 + 14.0 * 4.0)) < 1e-6)
    _assert_paints_once(q)


def test_a_spike_into_a_hole_is_stroked_to_its_tip() raises -> None:
    # The square's outline also runs in to the middle of the hole and back.
    # Stroked 4 thick and centred, the square's band is 44² - 36² and the
    # hole's 20² - 12². The line adds 8 by 4 between them, inside the shape,
    # and 6 by 4 in the hole.
    var outer: List[Point] = [
        (-20.0, -20.0),
        (20.0, -20.0),
        (20.0, 0.0),
        (0.0, 0.0),
        (20.0, 0.0),
        (20.0, 20.0),
        (-20.0, 20.0),
    ]
    var hole = _box(-8, -8, 8, 8)
    for even_odd in [True, False]:
        if not even_odd:
            hole.reverse()
        var q = _loops_quads(
            [outer.copy(), hole.copy()],
            _mitred(4),
            even_odd=even_odd,
            grow=2.0,
        )
        assert_true(abs(_area(q.stroke_quads) - 952.0) < 1e-6)
        _assert_paints_once(q)


def test_a_bevelled_stroke_is_whole_beside_a_short_edge() raises -> None:
    # The edge that ends at the origin meets one shorter than the stroke is
    # thick, whose own strip can't hold all that lies past the origin.
    var p = Polygon(
        (-10.0, -17.32), (0.0, 0.0), (6.0, 0.0), (-20.0, 15.0), (-30.0, -17.32)
    )
    var style = _stroked(10)
    style.stroke_join = StrokeJoin.BEVEL
    var q = _quads(p, _device(Transform()), style, 10.0)
    # The pixel whose middle is (6.5, -8.5), within 10 of that edge.
    assert_true(_painted(q).pixel(_SIZE // 2 + 6, _SIZE // 2 - 9).alpha != 0)
    _assert_paints_once(q)


def test_a_loop_along_itself_is_drawn_the_same_however_turned() raises -> None:
    # Each loop runs back along itself, at a corner or further round, and
    # turning it moves the two edges apart by a rounding error.
    var spiked: List[Point] = [
        (-20.0, -20.0),
        (0.0, -20.0),
        (0.0, -30.0),
        (0.0, 0.0),
        (-20.0, 0.0),
    ]
    var overlapping: List[Point] = [
        (3.2, 9.6),
        (3.2, -16.0),
        (16.0, -3.2),
        (3.2, 3.2),
        (3.2, -9.6),
        (-9.6, 9.6),
    ]
    # A square with a square hole, its outline crossing to the hole and back.
    var bridged: List[Point] = [
        (-16.0, -16.0),
        (16.0, -16.0),
        (16.0, 0.0),
        (6.0, 0.0),
        (6.0, -6.0),
        (-6.0, -6.0),
        (-6.0, 6.0),
        (6.0, 6.0),
        (6.0, 0.0),
        (16.0, 0.0),
        (16.0, 16.0),
        (-16.0, 16.0),
    ]
    for loop in [spiked^, overlapping^, bridged^]:
        var level = _loops_quads([loop.copy()], _mitred(1), grow=1.0)
        for i in range(1, 200):
            var m = Transform(rotation=Float64(i) * 0.0314)
            var turned = List[Point]()
            for p in loop:
                turned.append(m.apply(p))
            var q = _loops_quads([turned^], _mitred(1), grow=1.0)
            var fill = _area(q.fill_quads) - _area(level.fill_quads)
            var stroke = _area(q.stroke_quads) - _area(level.stroke_quads)
            # A seam's ends are many-sided, and don't turn with the loop.
            assert_true(abs(fill) < 0.1)
            assert_true(abs(stroke) < 0.1)


def test_corners_that_touch_are_each_joined() raises -> None:
    # Two squares meeting at the origin: outside, their strokes meet in the
    # two empty quarters, and inside, each keeps a corner of its own.
    var squares: List[List[Point]] = [
        _box(-16, -16, 0, 0),
        _box(0, 0, 16, 16),
    ]
    var inside = _loops_quads(squares, _mitred(2))
    assert_true(abs(_area(inside.fill_quads) - 2 * 144.0) < 1e-6)
    var outside = _loops_quads(squares, _mitred(2), grow=2.0)
    assert_true(abs(_area(outside.fill_quads) - 512.0) < 1e-6)
    # Two squares 20 wide, less the 4 by 4 they share.
    var total = _area(outside.fill_quads) + _area(outside.stroke_quads)
    assert_true(abs(total - (2 * 400.0 - 16.0)) < 1e-6)


def test_a_polygon_through_no_place_draws_nothing() raises -> None:
    for x in [nan[DType.float64](), inf[DType.float64]()]:
        for grow in [0.0, 3.0]:
            var p = Polygon((0.0, 0.0), (x, -x), (10.0, 10.0), (-x, 4.0))
            var q = _quads(p, Transform(), _stroked(3), grow)
            assert_equal(len(q.fill_quads) + len(q.stroke_quads), 0)


def _count(q: Pieces) -> Int:
    return (len(q.fill_quads) + len(q.stroke_quads)) // 4


def _chart(points: Int, across: Bool) -> Polygon:
    """An area chart of a jagged line 56 long, its baseline along x or, if
    `across`, along y."""
    var corners = List[Point]()
    for i in range(points):
        var along = -28.0 + 56.0 * Float64(i) / Float64(points - 1)
        # Neither regular nor level, so that no two corners share a slab.
        var height = 12.0 * sin(Float64(i * i)) + 8.0 * Float64(i % 2)
        corners.append(Point(along, height))
    corners.append(Point(28.0, -24.0))
    corners.append(Point(-28.0, -24.0))
    if across:
        for ref p in corners:
            p = Point(p.y, p.x)
    return Polygon(corners^)


def test_quads_follow_corners_not_every_edge_beside_them() raises -> None:
    # Whichever way the chart lies, each of its corners costs a few quads, and
    # not one for every spike level with it.
    for across in [False, True]:
        var chart = _chart(200, across)
        var plain = _quads(
            chart,
            _device(Transform()),
            _ResolvedStyle(fill=Color.RED, stroke_enabled=False),
        )
        assert_true(_count(plain) < 2 * 202)
        assert_true(abs(_area(plain.fill_quads) - chart.area()) < 1e-6)
        _assert_paints_once(plain)
        var stroked = _quads(chart, _device(Transform()), _stroked(0.2))
        assert_true(_count(stroked) < 12 * 202)
        var total = _area(stroked.fill_quads) + _area(stroked.stroke_quads)
        assert_true(abs(total - chart.area()) < 1e-6)
        _assert_paints_once(stroked)


def test_a_chart_swept_either_way_is_the_same_shape() raises -> None:
    # The upright chart is swept across x and the one on its side across y,
    # under a mitred stroke outside as well, whose winding has to survive the
    # axes being swapped.
    for grow in [0.0, 0.4]:
        var upright = _quads(
            _chart(200, False), _device(Transform()), _mitred(0.4), grow
        )
        var side = _quads(
            _chart(200, True), _device(Transform()), _mitred(0.4), grow
        )
        assert_true(_area(upright.fill_quads) > 100.0)
        assert_true(
            abs(_area(upright.fill_quads) - _area(side.fill_quads)) < 1e-6
        )
        assert_true(
            abs(_area(upright.stroke_quads) - _area(side.stroke_quads)) < 1e-6
        )
        for q in [upright.fill_quads.copy(), upright.stroke_quads.copy()]:
            for i in range(0, len(q), 4):
                assert_true(_convex(q, i))


def test_a_quad_that_ends_in_a_point_overlaps_nothing() raises -> None:
    # A stretch of fill here narrows to a point on the very line of its other
    # side, which has corners along it and runs right through pixel centres.
    var crossed: List[Point] = [
        (-15.0, -5.0),
        (10.0, 15.0),
        (-5.0, -5.0),
        (15.0, 0.0),
        (0.0, -5.0),
    ]
    for join in [StrokeJoin.MITER, StrokeJoin.BEVEL, StrokeJoin.ROUND]:
        for thickness in range(1, 17):
            var style = _stroked(Float64(thickness))
            style.stroke_join = join
            for grow in [0.0, 0.5, 1.0]:
                _assert_paints_once(
                    _loops_quads(
                        [crossed.copy()],
                        style,
                        grow=grow * Float64(thickness),
                    )
                )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
