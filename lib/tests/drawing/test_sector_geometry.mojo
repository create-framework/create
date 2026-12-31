from std.math import sqrt
from create.math.vector import Vector
from create.math.transform import Transform
from create.math import PI, TAU
from std.testing import TestSuite, assert_equal, assert_true

from create.geometry import Line, Sector
from create.math.point import Point
from create.color.color import Color
from create.drawing.style import Style
from create.drawing._pieces import Pieces
from create.drawing._lower import shape_shadow_mask
from create.drawing._pixel_box import PixelBox
from create.drawing._surface import MemorySurface
from create.drawing._command import SectorPayload, sector_command
from create.drawing._raster import fill_quad
from create.drawing._sector import (
    sector_quads,
)
from create.drawing._transform import stroke_thickness_px, pixel_scale
from create.drawing.style import _ResolvedStyle
from create.drawing.stroke_join import StrokeJoin

comptime _SIZE = 64
comptime _INK = Color(255, 255, 255, 128)


comptime _NEAR = PixelBox(-500, -500, 500, 500)
"""A surface that holds every shape here whole."""


def _sectors() -> List[Sector]:
    """Below, at and above a half turn, clockwise, and a full turn."""
    return [
        Sector((0.0, 0.0), 24.0, 0.3, 1.1),
        Sector((0.0, 0.0), 24.0, -0.5, PI),
        Sector((0.0, 0.0), 24.0, 0.2, 1.3 * PI),
        Sector((0.0, 0.0), 24.0, 2.0, -1.8 * PI),
        Sector((0.0, 0.0), 24.0, 0.0, TAU),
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
    s: Sector,
    m: Transform,
    style: _ResolvedStyle = _ResolvedStyle(),
    grow: Float64 = 0.0,
) -> Pieces:
    var c = sector_command(
        m,
        style,
        s.position.x,
        s.position.y,
        s.radius,
        s.start_angle,
        s.sweep_angle,
    )
    c.payload[SectorPayload].grow = grow
    return sector_quads(c, c.transform, 1.0)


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


def _signed_distance(s: Sector, p: Point) -> Float64:
    """How far `p` lies inside the sector's edge; negative outside."""
    if not s.contains(p):
        return -p.distance(s.closest_point(p))
    var d = s.radius - p.distance(s.position)
    if abs(s.sweep_angle) < TAU:
        for radius in s._radii():
            d = min(d, p.distance(radius.closest_point(p)))
    return d


def _assert_tiles(
    s: Sector,
    m: Transform,
    style: _ResolvedStyle = _ResolvedStyle(),
    grow: Float64 = 0.0,
) raises:
    """Quads convex, painted at most once, and covering the sector grown by
    `grow`: each pixel centre more than a pixel from an edge is painted
    exactly when it lies no further than `grow` outside the sector, and
    painted in the fill exactly when it lies the stroke's width further in.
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
            var d = _signed_distance(s, p)
            if abs(d + grow) > near:
                assert_equal(color.alpha != 0, d >= -grow)
            if t > 0.0 and abs(d + grow - t) > near:
                assert_equal(fill.pixel(x, y).alpha != 0, d >= t - grow)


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


def _stroked(thickness: Float64) -> _ResolvedStyle:
    """A filled sector stroked `thickness` thick, its corners round, so
    every offset is the distance from its edge that `_assert_tiles`
    checks."""
    return _ResolvedStyle(
        fill=Color.RED, stroke_thickness=thickness, stroke_join=StrokeJoin.ROUND
    )


def test_sector_command_records_its_geometry() raises -> None:
    var c = sector_command(
        Transform(), _ResolvedStyle(), 1.0, 2.0, 3.0, 0.5, -1.0
    )
    assert_true(c.payload.isa[SectorPayload]())
    ref sector = c.payload[SectorPayload]
    assert_equal(sector.center, Point(1.0, 2.0))
    assert_equal(sector.r, 3.0)
    assert_equal(sector.start_angle, 0.5)
    assert_equal(sector.sweep_angle, -1.0)
    assert_equal(sector.grow, 0.0)


def test_fill_only_tiles_the_sector() raises -> None:
    var style = _ResolvedStyle(fill=Color.RED, stroke_enabled=False)
    for s in _sectors():
        var q = _quads(s, Transform(), style)
        assert_equal(len(q.stroke_quads), 0)
        _assert_tiles(s, Transform(), style)


def test_fill_and_stroke_tile_the_sector_once() raises -> None:
    for s in _sectors():
        _assert_tiles(s, Transform(), _stroked(3))
        _assert_tiles(s, Transform(), _stroked(9))


def test_stroke_is_as_thick_as_asked() raises -> None:
    # A quarter sector with a 5-unit stroke: the fill starts 5 in from
    # both straight edges and stops 5 short of the arc.
    var s = Sector((0.0, 0.0), 24.0, 0.0, PI / 2.0)
    var q = _quads(s, Transform(), _stroked(5))
    var lo = Float64.max
    var hi = 0.0
    for p in q.fill_quads:
        lo = min(lo, min(p.x, p.y))
        hi = max(hi, p.distance(Point(0.0, 0.0)))
    assert_true(abs(lo - 5.0) < 1e-9)
    assert_true(abs(hi - 19.0) < 1e-9)


def test_transformed_sectors_tile_once() raises -> None:
    for s in _sectors():
        _assert_tiles(
            s, Transform(rotation=0.7) @ Transform(scale=1.2), _stroked(3)
        )
        _assert_tiles(s, Transform(scale_x=1.3, scale_y=0.6), _stroked(3))


def test_non_uniform_scale_gives_an_elliptical_sector() raises -> None:
    var s = Sector((0.0, 0.0), 24.0, 0.0, TAU)
    var q = _quads(s, Transform(scale_x=1.5, scale_y=0.5), _stroked(2))
    var wide = 0.0
    var tall = 0.0
    for p in q.stroke_quads:
        wide = max(wide, abs(p.x))
        tall = max(tall, abs(p.y))
    # The arc's corners lie on it, but need not fall on its very top.
    assert_true(abs(wide - 36.0) < 1e-9)
    assert_true(tall <= 12.0 + 1e-9 and tall > 11.75, String(tall))


def test_stroke_wider_than_the_radius_covers_it() raises -> None:
    # The stroke leaves no fill, whether the fill is visible or not.
    var s = Sector((0.0, 0.0), 10.0, 0.0, 2.0)
    var style = _stroked(10)
    for fill in [True, False]:
        style.fill_enabled = fill
        var q = _quads(s, Transform(), style)
        assert_equal(len(q.fill_quads), 0)
        assert_true(len(q.stroke_quads) > 0)
        _assert_tiles(s, Transform(), style)


def test_grown_sectors_tile_their_minkowski_sum() raises -> None:
    # Round the tip and the arc's ends into the missing wedge, with the
    # stroke an inset band of the grown shape.
    for s in _sectors():
        _assert_tiles(s, Transform(), _stroked(3), 4.0)
        _assert_tiles(
            s, Transform(rotation=0.7) @ Transform(scale=1.1), _stroked(3), 3.0
        )


def test_shrunk_sectors_tile_their_erosion() raises -> None:
    for s in _sectors():
        _assert_tiles(s, Transform(), _stroked(3), -4.0)


def test_an_stroke_only_sector_masks_only_its_ring() raises -> None:
    var style = _ResolvedStyle(stroke=Color.RED, stroke_thickness=4)
    var c = sector_command(Transform(), style, 0.0, 0.0, 20.0, 0.0, TAU)
    var placed = shape_shadow_mask(c, c.transform, 1.0, 0, _NEAR)
    # The device pixels whose lower-left corners are (0, 0) and (-19, 0).
    var row = (0 - placed.y) * placed.mask.width
    assert_equal(placed.mask.pixels[row - placed.x], 0)
    assert_equal(placed.mask.pixels[row - 19 - placed.x], 255)


def test_a_grown_stroke_only_sector_is_a_ring() raises -> None:
    # A shadow's ring: the stroke band of the grown sector, fill switched
    # off, still tiles once with the hole in the right place.
    var style = _stroked(10)
    style.fill_enabled = False
    for s in _sectors():
        _assert_tiles(s, Transform(), style, 3.0)


def test_a_mitred_grown_sector_keeps_its_points() raises -> None:
    # A quarter turn grown by 4: its tip's mitre lies 4√2 out along the
    # bisector, past the round tip's 4, and each arc end's corner is
    # square. The pieces still cover every pixel at most once.
    var s = Sector((-8.0, -8.0), 20.0, 0.0, PI / 2.0)
    for join in [StrokeJoin.MITER, StrokeJoin.BEVEL, StrokeJoin.ROUND]:
        var style = _ResolvedStyle(
            fill=Color.RED, stroke_thickness=3, stroke_join=join
        )
        var q = _quads(s, _device(Transform()), style, 4.0)
        var surface = _painted(q)
        var once = _once()
        for y in range(_SIZE):
            for x in range(_SIZE):
                var color = surface.pixel(x, y)
                assert_true(color.alpha == 0 or color == once)
        # The pixel centred on (-11.5, -11.5), 3.5√2 ≈ 4.9 from the tip:
        # inside the mitre, outside the round tip and the bevel.
        assert_equal(surface.pixel(20, 20).alpha != 0, join == StrokeJoin.MITER)


def test_shrunk_to_nothing_gives_no_quads() raises -> None:
    var q = _quads(Sector((0.0, 0.0), 10.0, 0.0, 1.0), Transform(), grow=-10.0)
    assert_equal(len(q.fill_quads), 0)
    assert_equal(len(q.stroke_quads), 0)


def test_degenerate_sectors_give_no_quads() raises -> None:
    for s in [
        Sector((0.0, 0.0), 0.0, 0.0, 1.0),
        Sector((0.0, 0.0), 10.0, 1.0, 0.0),
    ]:
        var q = _quads(s, Transform(), _stroked(2))
        assert_equal(len(q.fill_quads), 0)
        assert_equal(len(q.stroke_quads), 0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
