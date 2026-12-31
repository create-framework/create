from std.math import erf, exp, sqrt
from create.math import PI
from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)

from create.math.transform import Transform
from create.math.point import Point
from create.math.vector import Vector
from create.geometry.bezier import Bezier
from create.color.color import Color
from create.drawing.style import Style
from create.drawing.stroke_join import StrokeJoin
from create.drawing._command import (
    CirclePayload,
    CurvesPayload,
    ImagePayload,
    PolygonPayload,
    RectPayload,
    RenderCommand,
    SectorPayload,
    TextPayload,
    TrianglePayload,
    bezier_chain_command,
    bezier_command,
    circle_command,
    clear_command,
    line_command,
    polygon_command,
    rect_command,
    sector_command,
    image_command,
    text_command,
    triangle_command,
)
from create.drawing._shadow import (
    box_coverage,
    casts_inset_shadow,
    casts_outer_shadow,
    edge_coverage,
    gaussian_cdf,
    shadow_command,
    shadow_transform,
    BlurredSilhouette,
    RoundedRectBlur,
)
from create.drawing._blur import PlacedMask
from create.drawing._inset import inset_uncovered
from create.drawing._lower import shape_shadow_mask
from create.drawing._pixel_box import PixelBox
from create.drawing.stroke_cap import StrokeCap
from create.drawing.style import _ResolvedStyle


comptime _NEAR = PixelBox(-500, -500, 500, 500)
"""A surface that holds every shape here whole."""


def _shadowed() -> _ResolvedStyle:
    var s = _ResolvedStyle(fill=Color.WHITE, shadow_enabled=True)
    s.shadow_offset = Vector(4, -4)
    return s^


def _device() -> Transform:
    """A window base like the canvas builds: scale 2, y flipped."""
    return Transform(translation=Vector(100.0, 100.0)) @ Transform(
        scale_x=2.0, scale_y=-2.0
    )


def _moved(m: Transform, s: Transform) -> Tuple[Float64, Float64]:
    """Where the local origin lands under `s`, relative to under `m`."""
    var a = m._apply_xy(0.0, 0.0)
    var b = s._apply_xy(0.0, 0.0)
    return (b[0] - a[0], b[1] - a[1])


def test_screen_fixed_offset_ignores_rotation() raises -> None:
    var m = _device() @ Transform(rotation=PI / 2.0)
    var c = rect_command(m, _shadowed(), 0.0, 0.0, 10.0, 10.0)
    # A rotated transform has no single pixel scale, so the length comes from
    # the frame's autoscale factor, as stroke thickness does.
    var d = _moved(m, shadow_transform(c, 2.0))
    # Down-right on screen: device rows run downwards.
    assert_almost_equal(d[0], 8.0)
    assert_almost_equal(d[1], 8.0)


def test_follows_transform_offset_turns_with_the_shape() raises -> None:
    var m = _device() @ Transform(rotation=PI / 2.0)
    var s = _shadowed()
    s.shadow_follows_transform = True
    var c = rect_command(m, s, 0.0, 0.0, 10.0, 10.0)
    var d = _moved(m, shadow_transform(c, 2.0))
    # (4, -4) turned a quarter anticlockwise is (4, 4): up-right on screen.
    assert_almost_equal(d[0], 8.0)
    assert_almost_equal(d[1], -8.0)


def test_only_render_calls_that_paint_cast_a_shadow() raises -> None:
    var s = _shadowed()
    assert_true(casts_outer_shadow(rect_command(Transform(), s, 0, 0, 1, 1)))
    assert_false(casts_outer_shadow(clear_command(Color.RED)))
    s.fill_enabled = False
    s.stroke_enabled = False
    assert_false(casts_outer_shadow(rect_command(Transform(), s, 0, 0, 1, 1)))
    var off = _shadowed()
    off.shadow_enabled = False
    assert_false(casts_outer_shadow(rect_command(Transform(), off, 0, 0, 1, 1)))
    var inset = _shadowed()
    inset.shadow_inset = True
    assert_false(
        casts_outer_shadow(rect_command(Transform(), inset, 0, 0, 1, 1))
    )


def test_a_line_or_curve_casts_an_inset_shadow_on_its_stroke() raises -> None:
    var s = _shadowed()
    s.shadow_inset = True
    s.stroke_enabled = True
    s.stroke_thickness = 4
    assert_true(casts_inset_shadow(line_command(Transform(), s, 0, 0, 9, 0)))
    var curve = Bezier((0.0, 0.0), (1.0, 2.0), (3.0, 2.0), (4.0, 0.0))
    assert_true(casts_inset_shadow(bezier_command(Transform(), s, curve)))
    # A flat-capped line of no length paints nothing, so casts nothing.
    s.stroke_cap = StrokeCap.FLAT
    assert_false(casts_inset_shadow(line_command(Transform(), s, 1, 1, 1, 1)))
    s.stroke_enabled = False
    assert_false(casts_inset_shadow(bezier_command(Transform(), s, curve)))


def test_filled_shape_casts_one_filled_layer() raises -> None:
    var s = _shadowed()
    s.shadow_color = Color(0, 0, 0, 100)
    var c = rect_command(Transform(), s, 0.0, 0.0, 10.0, 6.0)
    var sh = shadow_command(c, 1.0)
    assert_true(sh.paint.fill_enabled)
    assert_equal(sh.paint.fill_color, Color(0, 0, 0, 100))
    assert_false(sh.paint.stroke_enabled)
    assert_false(sh.paint.shadow_enabled)
    # A rectangle's stroke is inset, so the silhouette is the rectangle.
    assert_equal(sh.payload[RectPayload].w, 10.0)
    assert_equal(sh.payload[RectPayload].h, 6.0)


def test_stroke_only_shape_casts_its_ring() raises -> None:
    var s = _ResolvedStyle(
        stroke=Color.RED, stroke_thickness=3, shadow_enabled=True
    )
    var c = circle_command(Transform(), s, 0.0, 0.0, 10.0)
    var sh = shadow_command(c, 1.0)
    assert_false(sh.paint.fill_enabled)
    assert_true(sh.paint.stroke_enabled)
    assert_equal(sh.paint.stroke_color, s.shadow_color)
    assert_equal(sh.paint.stroke_thickness, 3)
    assert_equal(sh.payload[CirclePayload].r, 10.0)


def test_bezier_casts_its_stroke_even_when_filled() raises -> None:
    # A curve has no interior: a fill in its style changes nothing, and its
    # silhouette is the stroke, widened by the spread on both sides.
    var s = _shadowed()
    s.stroke_enabled = True
    s.stroke_thickness = 3
    s.shadow_spread = 1.0
    var curve = Bezier((0.0, 0.0), (10.0, 20.0), (20.0, -20.0), (30.0, 0.0))
    var c = bezier_command(Transform(), s, curve)
    assert_true(casts_outer_shadow(c))
    var sh = shadow_command(c, 1.0)
    assert_false(sh.paint.fill_enabled)
    assert_true(sh.paint.stroke_enabled)
    assert_equal(sh.paint.stroke_color, s.shadow_color)
    assert_equal(sh.paint.stroke_thickness, 5)
    ref cast = sh.payload[CurvesPayload].points
    ref controls = c.payload[CurvesPayload].points
    assert_equal(len(cast), len(controls))
    for i in range(len(controls)):
        assert_equal(cast[i], controls[i])
    s.stroke_enabled = False
    assert_false(casts_outer_shadow(bezier_command(Transform(), s, curve)))


def test_a_bezier_chain_casts_every_curve() raises -> None:
    var s = _shadowed()
    s.stroke_enabled = True
    var chain: List[Point] = [
        (0.0, 0.0),
        (10.0, 20.0),
        (20.0, 20.0),
        (30.0, 0.0),
        (40.0, -20.0),
        (50.0, -20.0),
        (0.0, 0.0),
    ]
    var c = bezier_chain_command(Transform(), s, chain.copy())
    assert_true(casts_outer_shadow(c))
    var sh = shadow_command(c, 1.0)
    ref cast = sh.payload[CurvesPayload].points
    assert_equal(len(cast), len(chain))
    for i in range(len(chain)):
        assert_equal(cast[i], chain[i])


def test_spread_grows_each_kind() raises -> None:
    var s = _shadowed()
    s.stroke_enabled = False
    s.shadow_spread = 2.0
    var r = shadow_command(rect_command(Transform(), s, 0, 0, 10, 6), 1.0)
    assert_equal(r.payload[RectPayload].w, 14.0)
    assert_equal(r.payload[RectPayload].h, 10.0)
    # Mitred, the default: a sharp corner stays sharp.
    assert_equal(r.payload[RectPayload].corner_radius, 0.0)
    var c = shadow_command(circle_command(Transform(), s, 0, 0, 5), 1.0)
    assert_equal(c.payload[CirclePayload].r, 7.0)
    var l = shadow_command(line_command(Transform(), s, 0, 0, 5, 0), 1.0)
    assert_equal(l.paint.stroke_thickness, 5)


def test_spread_turns_corners_by_the_stroke_join() raises -> None:
    var s = _shadowed()
    s.stroke_enabled = False
    s.shadow_spread = 2.0
    s.stroke_join = StrokeJoin.ROUND
    var r = shadow_command(rect_command(Transform(), s, 0, 0, 10, 6), 1.0)
    assert_equal(r.payload[RectPayload].w, 14.0)
    assert_equal(r.payload[RectPayload].corner_radius, 2.0)
    var t = shadow_command(
        triangle_command(Transform(), s, 0, 0, 10, 0, 0, 10), 1.0
    )
    assert_equal(t.payload[TrianglePayload].corner_radius, 2.0)
    # No rectangle or triangle has a bevelled corner: each becomes the
    # polygon through its corners, grown when tiled.
    s.stroke_join = StrokeJoin.BEVEL
    var b = shadow_command(rect_command(Transform(), s, 0, 0, 10, 6), 1.0)
    assert_true(b.payload.isa[PolygonPayload]())
    ref polygon = b.payload[PolygonPayload]
    assert_equal(len(polygon.vertices), 4)
    assert_equal(polygon.vertices[2], Point(5, 3))
    assert_equal(polygon.grow, 2.0)
    # Rounded, a corner grows its radius whatever the join.
    var rounded = rect_command(Transform(), s, 0, 0, 10, 6)
    rounded.payload[RectPayload].corner_radius = 1.0
    var grown = shadow_command(rounded, 1.0)
    assert_equal(grown.payload[RectPayload].corner_radius, 3.0)


def test_a_sharp_triangle_bevels_past_the_mitre_limit() raises -> None:
    var s = _shadowed()
    s.stroke_enabled = False
    s.shadow_spread = 1.0
    # A corner of about 11°, far sharper than the limit's 29°.
    var c = triangle_command(Transform(), s, 0, 0, 50, 5, 50, -5)
    assert_true(shadow_command(c, 1.0).payload.isa[PolygonPayload]())
    var wide = triangle_command(Transform(), s, 0, 0, 10, 0, 0, 10)
    assert_true(shadow_command(wide, 1.0).payload.isa[TrianglePayload]())


def test_negative_spread_never_inverts_a_shape() raises -> None:
    var s = _shadowed()
    s.shadow_spread = -20.0
    var r = shadow_command(rect_command(Transform(), s, 0, 0, 10, 6), 1.0)
    assert_equal(r.payload[RectPayload].w, 0.0)
    assert_equal(r.payload[RectPayload].h, 0.0)


def test_triangle_grows_every_edge_by_the_spread() raises -> None:
    var s = _shadowed()
    s.stroke_enabled = False
    s.shadow_spread = 1.0
    # Right isosceles triangle, legs along the axes.
    var c = triangle_command(Transform(), s, 0, 0, 10, 0, 0, 10)
    var sh = shadow_command(c, 1.0)
    # The right-angle vertex moves out one unit along both axes.
    ref triangle = sh.payload[TrianglePayload]
    assert_almost_equal(triangle.corners[0], -1.0)
    assert_almost_equal(triangle.corners[1], -1.0)
    assert_equal(triangle.corner_radius, 0.0)


def test_triangle_silhouette_is_the_shape_its_stroke_is_inset_in() raises -> (
    None
):
    var s = _shadowed()
    s.stroke_thickness = 2
    s.shadow_spread = 0.0
    var c = triangle_command(Transform(), s, 0, 0, 10, 0, 0, 10)
    var sh = shadow_command(c, 1.0)
    # The stroke is an inset ring, so its outer edge is the triangle's.
    for i in range(6):
        assert_almost_equal(
            sh.payload[TrianglePayload].corners[i],
            c.payload[TrianglePayload].corners[i],
        )


def test_a_sector_casts_its_grown_silhouette() raises -> None:
    # The stroke is inset, so the silhouette is the sector; the spread
    # rides along for `sector_quads` to grow it exactly.
    var s = _shadowed()
    s.shadow_spread = 2.0
    var c = sector_command(Transform(), s, 0.0, 0.0, 10.0, 0.5, -4.0)
    assert_true(casts_outer_shadow(c))
    var sh = shadow_command(c, 1.0)
    assert_true(sh.paint.fill_enabled)
    assert_equal(sh.paint.fill_color, s.shadow_color)
    assert_false(sh.paint.stroke_enabled)
    ref cast = sh.payload[SectorPayload]
    ref sector = c.payload[SectorPayload]
    assert_equal(cast.center, sector.center)
    assert_equal(cast.r, sector.r)
    assert_equal(cast.start_angle, sector.start_angle)
    assert_equal(cast.sweep_angle, sector.sweep_angle)
    assert_equal(cast.grow, 2.0)


def test_an_stroke_only_sector_casts_its_ring() raises -> None:
    var s = _ResolvedStyle(
        stroke=Color.RED, stroke_thickness=3, shadow_enabled=True
    )
    s.shadow_spread = 1.0
    var c = sector_command(Transform(), s, 0.0, 0.0, 10.0, 0.0, 1.0)
    var sh = shadow_command(c, 1.0)
    assert_false(sh.paint.fill_enabled)
    assert_equal(sh.paint.stroke_color, s.shadow_color)
    assert_equal(sh.paint.stroke_thickness, 5)
    assert_equal(sh.payload[SectorPayload].grow, 1.0)
    s.stroke_enabled = False
    assert_false(
        casts_outer_shadow(sector_command(Transform(), s, 0, 0, 10, 0, 1))
    )


def test_a_sector_casts_an_inset_shadow() raises -> None:
    var s = _shadowed()
    s.shadow_inset = True
    var c = sector_command(Transform(), s, 0.0, 0.0, 10.0, 0.0, 1.0)
    assert_true(casts_inset_shadow(c))
    assert_false(casts_outer_shadow(c))


def _square() -> List[Point]:
    return [(-10.0, -10.0), (10.0, -10.0), (10.0, 10.0), (-10.0, 10.0)]


def test_a_polygon_casts_its_grown_silhouette() raises -> None:
    # The stroke is inset, so the silhouette is the polygon; the spread
    # rides along for `polygon_quads` to grow it exactly.
    var s = _shadowed()
    s.shadow_spread = 2.0
    var c = polygon_command(Transform(), s, _square())
    assert_true(casts_outer_shadow(c))
    var sh = shadow_command(c, 1.0)
    assert_true(sh.paint.fill_enabled)
    assert_equal(sh.paint.fill_color, s.shadow_color)
    assert_false(sh.paint.stroke_enabled)
    ref cast = sh.payload[PolygonPayload]
    assert_equal(len(cast.vertices), 4)
    for i in range(4):
        assert_equal(cast.vertices[i], c.payload[PolygonPayload].vertices[i])
    assert_equal(cast.grow, 2.0)


def test_an_stroke_only_polygon_casts_its_ring() raises -> None:
    var s = _ResolvedStyle(
        stroke=Color.RED, stroke_thickness=3, shadow_enabled=True
    )
    s.shadow_spread = 1.0
    var c = polygon_command(Transform(), s, _square())
    var sh = shadow_command(c, 1.0)
    assert_false(sh.paint.fill_enabled)
    assert_equal(sh.paint.stroke_color, s.shadow_color)
    assert_equal(sh.paint.stroke_thickness, 5)
    assert_equal(sh.payload[PolygonPayload].grow, 1.0)
    s.stroke_enabled = False
    assert_false(casts_outer_shadow(polygon_command(Transform(), s, _square())))


def test_a_polygon_casts_an_inset_shadow() raises -> None:
    var s = _shadowed()
    s.shadow_inset = True
    var c = polygon_command(Transform(), s, _square())
    assert_true(casts_inset_shadow(c))
    assert_false(casts_outer_shadow(c))


def test_text_casts_an_inset_shadow_on_its_letters() raises -> None:
    var s = _shadowed()
    s.shadow_inset = True
    assert_true(casts_inset_shadow(text_command(Transform(), s, 0, 0, "hi")))
    s.text_color = Color(0, 0, 0, 0)
    assert_false(casts_inset_shadow(text_command(Transform(), s, 0, 0, "hi")))


def test_text_shadow_recolours_the_glyphs() raises -> None:
    var s = _shadowed()
    var c = text_command(Transform(), s, 0.0, 0.0, "hi")
    var sh = shadow_command(c, 1.0)
    assert_equal(sh.payload[TextPayload].style[].text_color, s.shadow_color)
    assert_equal(sh.payload[TextPayload].text, "hi")
    # The style is shared between copies; recolouring the shadow's must
    # leave the text it was cast from as it was.
    assert_equal(c.payload[TextPayload].style[].text_color, s.text_color)


def test_an_image_casts_an_inset_shadow() raises -> None:
    var s = _shadowed()
    s.shadow_inset = True
    var c = image_command(Transform(), s, 0, 0, 4, 4, 7, 4, 4)
    assert_true(casts_inset_shadow(c))
    assert_false(casts_outer_shadow(c))


def test_image_shadow_is_a_silhouette() raises -> None:
    var s = _shadowed()
    var c = image_command(Transform(), s, 0, 0, 4, 4, 7, 4, 4)
    assert_false(c.payload[ImagePayload].silhouette)
    var sh = shadow_command(c, 1.0)
    assert_true(sh.payload[ImagePayload].silhouette)
    assert_equal(sh.paint.fill_color, s.shadow_color)
    assert_equal(sh.payload[ImagePayload].image, 7)


def test_gaussian_cdf_matches_erf() raises -> None:
    var x = -3.875
    while x < 4.0:
        var want = 0.5 * (1.0 + erf(x / sqrt(2.0)))
        assert_almost_equal(gaussian_cdf(x), want, atol=2e-7)
        x += 0.125
    # Past four sigma it saturates, below what an 8-bit channel resolves.
    assert_equal(gaussian_cdf(4.0), 1.0)
    assert_equal(gaussian_cdf(-4.0), 0.0)


def test_coverage_is_half_on_an_edge_and_saturates_by_three_sigma() raises -> (
    None
):
    # A half-plane: the far edges out of reach.
    assert_almost_equal(edge_coverage(0.0, 1e9, 1e9), 0.5, atol=1e-7)
    assert_true(edge_coverage(3.0, 1e9, 1e9) > 0.998)
    assert_true(edge_coverage(-3.0, 1e9, 1e9) < 0.002)
    assert_almost_equal(box_coverage(0.0, 1e9, 1e9, 1e9), 0.5, atol=1e-7)
    assert_true(box_coverage(3.0, 1e9, 1e9, 1e9) > 0.998)
    assert_true(box_coverage(-3.0, 1e9, 1e9, 1e9) < 0.002)
    # A long straight edge of a rounded rectangle.
    var rounded = RoundedRectBlur(10.0, 100.0, 2.0)
    assert_almost_equal(rounded.coverage(10.0, 0.0), 0.5, atol=1e-7)
    assert_true(rounded.coverage(7.0, 0.0) > 0.998)
    assert_true(rounded.coverage(13.0, 0.0) < 0.002)


def test_box_coverage_is_the_separable_erf_form() raises -> None:
    # Centre of a rectangle 2 sigma wide and 1 sigma tall: each axis keeps
    # the share of the Gaussian within its half-extent.
    var want = erf(1.0 / sqrt(2.0)) * erf(0.5 / sqrt(2.0))
    assert_almost_equal(box_coverage(1.0, 1.0, 0.5, 0.5), want, atol=1e-6)
    # Off-centre: x = 0.3 in a slab [-1, 1].
    var slab = 0.5 * (erf(1.3 / sqrt(2.0)) + erf(0.7 / sqrt(2.0)))
    assert_almost_equal(box_coverage(1.3, 0.7, 1e9, 1e9), slab, atol=1e-6)


def test_edge_product_matches_the_box_once_the_shape_is_wide() raises -> None:
    # Far from the opposite edges the two forms agree; narrow, the product
    # overestimates, since cdf(a) * cdf(b) >= cdf(a) + cdf(b) - 1.
    assert_almost_equal(
        edge_coverage(0.5, 10.0, 0.5, 10.0),
        box_coverage(0.5, 10.0, 0.5, 10.0),
        atol=1e-6,
    )
    assert_true(
        edge_coverage(0.5, 0.5, 0.5, 0.5) > box_coverage(0.5, 0.5, 0.5, 0.5)
    )


def _rounded_reference(
    x: Float64, y: Float64, half_w: Float64, half_h: Float64, radius: Float64
) -> Float64:
    """A blurred rounded rectangle centred on the origin (unit sigma),
    integrated row by row, each row one interval blurred along it exactly."""
    var rows = 4000
    var dy = 2.0 * half_h / Float64(rows)
    var total = 0.0
    for j in range(rows):
        var t = -half_h + (Float64(j) + 0.5) * dy
        var into = max(abs(t) - (half_h - radius), 0.0)
        var w = half_w - radius + sqrt(max(radius * radius - into * into, 0.0))
        var along = 0.5 * (erf((w - x) / sqrt(2.0)) - erf((-w - x) / sqrt(2.0)))
        total += exp(-0.5 * (t - y) * (t - y)) * along
    return total * dy / sqrt(2.0 * PI)


def test_a_rounded_rect_blurs_as_faintly_as_its_size() raises -> None:
    # From far smaller than sigma, where the true shadow all but vanishes, to
    # far larger: circles, pills, and corners of a few radii.
    var shapes: List[Tuple[Float64, Float64, Float64, Float64]] = [
        (0.1, 0.1, 0.1, 0.01),
        (0.5, 0.5, 0.5, 0.01),
        (1.0, 1.0, 1.0, 0.03),
        (3.0, 3.0, 3.0, 0.06),
        (10.0, 10.0, 10.0, 0.03),
        (1.0, 1.0, 0.3, 0.03),
        (4.0, 4.0, 1.0, 0.07),
        (20.0, 8.0, 4.0, 0.03),
        (0.5, 4.0, 0.5, 0.09),
        (10.0, 1.0, 1.0, 0.12),
    ]
    for s in shapes:
        var blur = RoundedRectBlur(s[0], s[1], s[2])
        for i in range(9):
            for j in range(9):
                var x = (s[0] + 3.0) * Float64(i) / 8.0
                var y = (s[1] + 3.0) * Float64(j) / 8.0
                assert_almost_equal(
                    blur.coverage(x, y),
                    _rounded_reference(x, y, s[0], s[1], s[2]),
                    atol=s[3],
                    msg=String(s[0], " by ", s[1], " at ", x, ", ", y),
                )


def test_a_rounded_rects_blur_is_symmetric_and_rounds_corners() raises -> None:
    var blur = RoundedRectBlur(10.0, 5.0, 3.0)
    assert_almost_equal(blur.coverage(9.0, 4.0), blur.coverage(-9.0, -4.0))
    # Fainter at the corner than a sharp one's quarter.
    assert_true(blur.coverage(10.0, 5.0) < 0.25)
    # A lane per point gives what each point gives alone, on an edge, in a
    # corner, inside, and outside.
    var x = SIMD[DType.float64, 4](10.0, 9.5, 0.0, 12.0)
    var y = SIMD[DType.float64, 4](0.0, 4.5, 0.0, 7.0)
    var lanes = blur.coverage(x, y)
    for i in range(4):
        assert_almost_equal(lanes[i], blur.coverage(x[i], y[i]), atol=1e-12)


def _blurred_line(
    cap: StrokeCap, thickness: Float64 = 6, blur: Float64 = 4
) -> BlurredSilhouette:
    """A line from (0, 0) to (20, 0), 6 thick and its shadow blurred by 4
    (sigma 2) unless given."""
    var s = _ResolvedStyle(
        stroke=Color.BLACK,
        stroke_thickness=thickness,
        stroke_cap=cap,
        shadow_blur=blur,
    )
    var sh = shadow_command(line_command(Transform(), s, 0, 0, 20, 0), 1.0)
    return BlurredSilhouette(sh, thickness)


def _capsule_reference(
    x: Float64, y: Float64, core_half: Float64, radius: Float64
) -> Float64:
    """A blurred capsule centred on the origin (unit sigma), integrated row
    by row: each row of a capsule is one interval, blurred along it
    exactly, so only the sum across is numeric."""
    var rows = 20000
    var dy = 2.0 * radius / Float64(rows)
    var total = 0.0
    for j in range(rows):
        var t = -radius + (Float64(j) + 0.5) * dy
        var w = core_half + sqrt(max(radius * radius - t * t, 0.0))
        var along = 0.5 * (erf((w - x) / sqrt(2.0)) - erf((-w - x) / sqrt(2.0)))
        total += exp(-0.5 * (t - y) * (t - y)) * along
    return total * dy / sqrt(2.0 * PI)


def _line_end() -> Float64:
    """`_blurred_line`'s coverage on its axis where its silhouette ends: half
    along, times the 6-thick band's blur across (3 / sigma 2 = 1.5 either
    side)."""
    return 0.5 * (gaussian_cdf(1.5) - gaussian_cdf(-1.5))


def test_a_butt_line_shadow_fades_past_its_end() raises -> None:
    var b = _blurred_line(StrokeCap.FLAT)
    assert_almost_equal(b.coverage(20, 0), _line_end(), atol=1e-6)
    assert_true(b.coverage(23, 0) < 0.07)


def test_a_round_line_shadow_is_a_blurred_capsule() raises -> None:
    var b = _blurred_line(StrokeCap.ROUND)
    # In sigma units (2): a core from -5 to 5 around (10, 0), radius 1.5.
    for p in [(23.0, 0.0), (23.0, 3.0), (21.0, 2.0), (10.0, 4.0)]:
        assert_almost_equal(
            b.coverage(p[0], p[1]),
            _capsule_reference((p[0] - 10.0) / 2.0, p[1] / 2.0, 5.0, 1.5),
            atol=1e-5,
        )
    assert_almost_equal(b.coverage(23, 0), b.coverage(-3, 0), atol=1e-12)
    assert_true(b.x1 >= 26.0 and b.x0 <= -6.0)


def test_a_round_cap_is_inside_a_square_one() raises -> None:
    # So its blur is fainter everywhere past the line's end.
    var round = _blurred_line(StrokeCap.ROUND)
    var square = _blurred_line(StrokeCap.SQUARE)
    for p in [(21.0, 0.0), (23.0, 0.0), (23.0, 3.0), (25.0, 1.0)]:
        assert_true(round.coverage(p[0], p[1]) < square.coverage(p[0], p[1]))


def test_a_thin_round_line_blurs_as_faintly_as_a_butt_one() raises -> None:
    # 2 thick under blur 20 (sigma 10): away from the ends, both are the
    # same thin band blurred, about 8% dark rather than half.
    var round = _blurred_line(StrokeCap.ROUND, thickness=2, blur=20)
    var flat = _blurred_line(StrokeCap.FLAT, thickness=2, blur=20)
    # Flat: the band across (0.1 sigma either side) times 1 sigma along.
    var band = gaussian_cdf(0.1) - gaussian_cdf(-0.1)
    var along = gaussian_cdf(1.0) - gaussian_cdf(-1.0)
    assert_almost_equal(flat.coverage(10, 0), band * along, atol=1e-6)
    # Round: the same, its caps adding their little area.
    var r = round.coverage(10, 0)
    assert_almost_equal(r, _capsule_reference(0.0, 0.0, 1.0, 0.1), atol=1e-5)
    assert_true(r > flat.coverage(10, 0) and r < 0.1)


def test_a_square_line_shadow_reaches_the_corner() raises -> None:
    var b = _blurred_line(StrokeCap.SQUARE)
    assert_almost_equal(b.coverage(23, 0), _line_end(), atol=1e-6)
    assert_almost_equal(b.coverage(23, 3), 0.25, atol=2e-3)
    assert_almost_equal(b.coverage(-3, -3), 0.25, atol=2e-3)


def test_a_butt_line_of_no_length_casts_nothing() raises -> None:
    var s = _ResolvedStyle(
        stroke=Color.BLACK, stroke_thickness=6, shadow_blur=4
    )
    assert_false(casts_outer_shadow(line_command(Transform(), s, 5, 5, 5, 5)))
    s.stroke_cap = StrokeCap.ROUND
    assert_true(casts_outer_shadow(line_command(Transform(), s, 5, 5, 5, 5)))


def _mask_mass(cap: StrokeCap) -> Int:
    var s = _ResolvedStyle(
        stroke=Color.BLACK, stroke_thickness=8, stroke_cap=cap, shadow_blur=4
    )
    var c = bezier_command(
        Transform(),
        s,
        Bezier(Point(10, 10), Point(20, 30), Point(40, 30), Point(50, 10)),
    )
    var mask = shape_shadow_mask(c, Transform(), 1.0, 0, _NEAR)
    var total = 0
    for a in mask.mask.pixels:
        total += Int(a)
    return total


def test_a_bezier_shadow_mask_includes_its_caps() raises -> None:
    var flat = _mask_mass(StrokeCap.FLAT)
    assert_true(_mask_mass(StrokeCap.ROUND) > flat)
    assert_true(_mask_mass(StrokeCap.SQUARE) > _mask_mass(StrokeCap.ROUND))


def _assert_cut_mask_agrees(cut: PlacedMask, whole: PlacedMask) raises:
    """Each pixel of a 64 x 64 surface has the same alpha in both masks, but
    for the rounding of the blur's running sums."""
    for y in range(64):
        for x in range(64):
            var a = Int(
                cut.mask.pixels[(y - cut.y) * cut.mask.width + x - cut.x]
            )
            var b = Int(
                whole.mask.pixels[
                    (y - whole.y) * whole.mask.width + x - whole.x
                ]
            )
            assert_true(abs(a - b) <= 1, String("at ", x, ", ", y))


def test_a_shadow_mask_cut_to_the_surface_draws_the_same() raises -> None:
    # A triangle whose slanted edge crosses the surface, its corners far off.
    var c = polygon_command(
        Transform(),
        _ResolvedStyle(),
        [Point(-300.0, -300.0), Point(360.0, -300.0), Point(-300.0, 360.0)],
    )
    var surface = PixelBox(0, 0, 64, 64)
    var cut = shape_shadow_mask(c, c.transform, 1.0, 12, surface)
    var whole = shape_shadow_mask(c, c.transform, 1.0, 12, _NEAR)
    assert_true(cut.mask.width < whole.mask.width)
    _assert_cut_mask_agrees(cut, whole)


def test_a_huge_shapes_masks_are_the_surfaces_size() raises -> None:
    var c = polygon_command(
        Transform(),
        _ResolvedStyle(),
        [
            Point(-5000.0, -5000.0),
            Point(5000.0, -5000.0),
            Point(5000.0, 5000.0),
            Point(-5000.0, 5000.0),
        ],
    )
    var surface = PixelBox(0, 0, 64, 64)
    var outer = shape_shadow_mask(c, c.transform, 1.0, 12, surface)
    assert_true(outer.mask.width < 200 and outer.mask.height < 200)
    var inset = inset_uncovered(c, c.transform, c.transform, 1.0, 4, surface)
    assert_equal(inset.value().mask.width, 64)
    assert_equal(inset.value().mask.height, 64)
    var rect = rect_command(
        Transform(), _ResolvedStyle(), 0.0, 0.0, 10000.0, 10000.0
    )
    var analytic = inset_uncovered(
        rect, rect.transform, rect.transform, 1.0, 4, surface
    )
    assert_equal(analytic.value().mask.width, 64)
    assert_equal(analytic.value().mask.height, 64)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
