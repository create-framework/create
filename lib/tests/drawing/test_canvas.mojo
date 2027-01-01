# The rendering tests: render through the real Canvas into an owned buffer and
# assert on the pixels that come out. Everything here runs headless, so the
# geometry conventions the library promises — centred origin, y up, centred
# shapes, source-over alpha — are checked rather than eyeballed.
from std.math import isnan
from std.os import remove
from std.testing import (
    TestSuite,
    assert_equal,
    assert_almost_equal,
    assert_false,
    assert_true,
)

from create import *
from create.app.headless import run_headless
from create.image.image import Image
from create.geometry import (
    Circle,
    Line,
    Polygon,
    Rectangle,
    Sector,
    Triangle,
)
from create.math.matrix import identity
from create.math.point import Point
from create.math.vector import Vector
from create.drawing.canvas import _PersistentCanvasState


struct Background(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color(10, 20, 30))


def test_background_fills_every_pixel() raises -> None:
    var m = run_headless[Background](width=16, height=16)
    var want = Color(10, 20, 30)
    for y in range(16):
        for x in range(16):
            assert_equal(
                m.pixel(x, y), want, "pixel " + String(x) + "," + String(y)
            )


struct CentredRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((0.0, 0.0), 20.0, 20.0)


def test_rect_is_centre_positioned() raises -> None:
    # A 20x20 rect at the origin covers pixels [40, 60) on both axes. If shapes
    # were top-left anchored like Processing's, it would sit in the corner.
    var m = run_headless[CentredRect](width=100, height=100)
    assert_equal(m.pixel(50, 50), Color.RED)
    assert_equal(m.pixel(41, 41), Color.RED)
    assert_equal(m.pixel(58, 58), Color.RED)
    assert_equal(m.pixel(38, 38), Color.BLACK)
    assert_equal(m.pixel(61, 61), Color.BLACK)
    # The top-left corner, where a Processing-style rect would have landed.
    assert_equal(m.pixel(5, 5), Color.BLACK)


struct HighRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.GREEN)
        canvas.rectangle((0.0, 30.0), 10.0, 10.0)


def test_positive_y_renders_above_centre() raises -> None:
    # The load-bearing orientation test: world y grows upward, so +30 must land
    # in *lower*-numbered rows. Row 20 is 30 pixels above centre, row 80 is 30
    # below it — a y-down mapping would swap the two assertions.
    var m = run_headless[HighRect](width=100, height=100)
    assert_equal(m.pixel(50, 20), Color.GREEN)
    assert_equal(m.pixel(50, 80), Color.BLACK)


struct CentredCircle(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.CYAN)
        canvas.circle((0.0, 0.0), 20.0)


def test_circle_is_centred_and_radial() raises -> None:
    var m = run_headless[CentredCircle](width=100, height=100)
    assert_equal(m.pixel(50, 50), Color.CYAN)
    # Well inside the radius on each axis — y up means both rows are in.
    assert_equal(m.pixel(68, 50), Color.CYAN)
    assert_equal(m.pixel(50, 32), Color.CYAN)
    # Outside the radius, but inside the square that bounds it: the corner
    # catches a circle rasterised as a box.
    assert_equal(m.pixel(66, 66), Color.BLACK)
    assert_equal(m.pixel(75, 50), Color.BLACK)
    # And not anchored top-left.
    assert_equal(m.pixel(5, 5), Color.BLACK)


struct UprightTriangle(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.MAGENTA)
        # Apex up, base below — in world terms, since y grows upward.
        canvas.triangle((0.0, 30.0), (-30.0, -30.0), (30.0, -30.0))


def test_triangle_fills_its_interior_only() raises -> None:
    var m = run_headless[UprightTriangle](width=100, height=100)
    # Centroid, and a point low in the wide part of the triangle.
    assert_equal(m.pixel(50, 50), Color.MAGENTA)
    assert_equal(m.pixel(35, 70), Color.MAGENTA)
    # The apex is at the top of the buffer, so the upper corners are outside.
    assert_equal(m.pixel(25, 25), Color.BLACK)
    assert_equal(m.pixel(75, 25), Color.BLACK)
    # Below the base.
    assert_equal(m.pixel(50, 85), Color.BLACK)


struct AlphaOverRed(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.RED)
        canvas.disable_stroke()
        canvas.fill(Color(0, 0, 255, 128))
        canvas.rectangle((0.0, 0.0), 40.0, 40.0)


def test_alpha_composites_source_over() raises -> None:
    var m = run_headless[AlphaOverRed](width=64, height=64)
    assert_equal(m.pixel(32, 32), Color(0, 0, 255, 128).over(Color.RED))
    assert_equal(m.pixel(2, 2), Color.RED)


struct ThickLine(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.stroke(Color.WHITE, thickness=3)
        canvas.line((-10.0, 0.0), (10.0, 0.0))


def test_stroke_thickness_scales_to_pixels() raises -> None:
    # 50x50 design in a 100x100 buffer is a 2x scale, so a 3-unit stroke is 6
    # pixels thick: rows 47..52 around the centre row.
    var m = run_headless[ThickLine](
        width=50, height=50, frames=1, window_size=(100, 100)
    )
    for row in range(47, 53):
        assert_equal(m.pixel(50, row), Color.WHITE, "pixel 50," + String(row))
    assert_equal(m.pixel(50, 46), Color.BLACK)
    assert_equal(m.pixel(50, 53), Color.BLACK)


struct FitBars(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLUE)


struct ExtendNoBars(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLUE)


def test_fit_paints_letterbox_bars() raises -> None:
    # A 100x50 design in a 100x100 buffer scales by 1 and leaves 25 rows of bar
    # top and bottom, painted after render so they also clip the design area.
    var m = run_headless[FitBars](
        width=100, height=50, frames=1, window_size=(100, 100)
    )
    assert_equal(m.pixel(50, 5), Color.BLACK)
    assert_equal(m.pixel(50, 95), Color.BLACK)
    assert_equal(m.pixel(50, 50), Color.BLUE)


def test_extend_has_no_letterbox_bars() raises -> None:
    # Same shape under EXTEND: the world grows into the leftover instead.
    var m = run_headless[ExtendNoBars](
        width=100,
        height=50,
        frames=1,
        window_size=(100, 100),
        autoscale=Autoscale.EXTEND,
    )
    assert_equal(m.pixel(50, 5), Color.BLUE)
    assert_equal(m.pixel(50, 95), Color.BLUE)


struct RotatedRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.YELLOW)
        with canvas.transform(Transform(rotation=PI / 4.0)):
            canvas.rectangle((0.0, 0.0), 20.0, 20.0)


def test_rotation_takes_the_inverse_mapped_path() raises -> None:
    # Rotating a square 45 degrees swaps which points are inside: the corners of
    # the axis-aligned box fall out, and the diagonal tips fall in.
    var m = run_headless[RotatedRect](width=100, height=100)
    assert_equal(m.pixel(50, 50), Color.YELLOW)
    # World (0, 13) — outside the unrotated square, inside the rotated one.
    assert_equal(m.pixel(50, 37), Color.YELLOW)
    # World (-9, 9) — inside the unrotated square, outside the rotated one.
    assert_equal(m.pixel(41, 41), Color.BLACK)


struct SharpRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((0.0, 0.0), 40.0, 40.0, corner_radius=0)


def test_corner_radius_zero_matches_sharp_rect() raises -> None:
    # A 40x40 rect at the origin covers device pixels [30, 70) on both axes.
    # corner_radius=0 must leave every corner square, not just mostly so.
    var m = run_headless[SharpRect](width=100, height=100)
    assert_equal(m.pixel(31, 31), Color.RED)
    assert_equal(m.pixel(68, 68), Color.RED)


struct RoundedRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((0.0, 0.0), 40.0, 40.0, corner_radius=10)


def test_rect_corner_radius_rounds_the_corner() raises -> None:
    # Same 40x40 rect, corner_radius 10: the top-left fillet is a disc of
    # radius 10 centred on device pixel (40, 40).
    var m = run_headless[RoundedRect](width=100, height=100)
    # Right at the sharp rect's own corner — well outside the fillet disc.
    assert_equal(m.pixel(31, 31), Color.BLACK)
    # Close to the fillet's own centre — inside the disc, so still filled.
    assert_equal(m.pixel(39, 39), Color.RED)


struct RoundedRectStroked(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.stroke(Color.BLUE, thickness=2)
        canvas.fill(Color.RED)
        canvas.rectangle((0.0, 0.0), 40.0, 40.0, corner_radius=10)


def test_rect_corner_radius_stroke_follows_the_arc() raises -> None:
    # Same fillet, centred on device pixel (40, 40), radius 10, with a 2-unit
    # stroke: outer ring at distance 10, inner edge at distance 8. Probing
    # along the diagonal (not an axis) is what actually exercises the arc
    # rather than a square corner's straight edges.
    var m = run_headless[RoundedRectStroked](width=100, height=100)
    # Distance from (40, 40) is about 9.9 — inside the outer radius, outside
    # the inner one: on the ring.
    assert_equal(m.pixel(33, 33), Color.BLUE)
    # Distance about 11.3 — outside the fillet disc entirely.
    assert_equal(m.pixel(32, 32), Color.BLACK)
    # Distance about 7.1 — inside the inner radius: fill, not stroke.
    assert_equal(m.pixel(35, 35), Color.RED)


def test_rect_corner_radius_keeps_the_flat_edge() raises -> None:
    # Away from either corner, the top edge of the same rect is untouched by
    # rounding — still the sharp rect's own straight boundary at row 30/31.
    var m = run_headless[RoundedRect](width=100, height=100)
    assert_equal(m.pixel(50, 31), Color.RED)
    assert_equal(m.pixel(50, 29), Color.BLACK)


struct ScaledRoundedRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((0.0, 0.0), 20.0, 20.0, corner_radius=5)


def test_corner_radius_scales_to_pixels() raises -> None:
    # 50x50 design in a 100x100 buffer is a 2x scale: a 20x20 world rect with
    # a 5-unit corner_radius covers the same device pixels — [30, 70) with a
    # 10-pixel fillet — as RoundedRect's own 40x40-at-1x case above.
    var m = run_headless[ScaledRoundedRect](
        width=50, height=50, frames=1, window_size=(100, 100)
    )
    assert_equal(m.pixel(31, 31), Color.BLACK)
    assert_equal(m.pixel(39, 39), Color.RED)


struct RotatedRoundedRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.YELLOW)
        with canvas.transform(Transform(rotation=PI / 4.0)):
            canvas.rectangle((0.0, 0.0), 20.0, 20.0, corner_radius=6)


def test_rect_corner_radius_under_rotation() raises -> None:
    # Same rotated square as test_rotation_takes_the_inverse_mapped_path, but
    # with corner_radius 6. World (0, 13) maps to local (9.19, 9.19) — right
    # next to the local corner vertex (10, 10) — so a fillet that size must
    # now exclude it, where the sharp rotated square included it.
    var m = run_headless[RotatedRoundedRect](width=100, height=100)
    assert_equal(m.pixel(50, 50), Color.YELLOW)
    assert_equal(m.pixel(50, 37), Color.BLACK)
    # Deep interior, far from any corner: unaffected by rounding.
    assert_equal(m.pixel(46, 46), Color.YELLOW)


struct SharpTriangle(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        # Right angle at world (-20, -20), legs of length 20 along +x and +y.
        canvas.triangle(
            (-20.0, -20.0), (0.0, -20.0), (-20.0, 0.0), corner_radius=0
        )


def test_corner_radius_zero_matches_sharp_triangle() raises -> None:
    # The right angle is at the device's (30, 70), a pixel's corner: the pixel
    # inside it, (30, 69), is painted, and corner_radius=0 leaves it square.
    var m = run_headless[SharpTriangle](
        width=100, height=100, antialiasing=Antialiasing.OFF
    )
    assert_equal(m.pixel(30, 69), Color.RED)
    assert_equal(m.pixel(30, 70), Color.BLACK)
    assert_equal(m.pixel(29, 69), Color.BLACK)
    assert_equal(m.pixel(37, 63), Color.RED)


struct RoundedTriangle(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        # Right angle at world (-20, -20), legs of length 20 along +x and +y —
        # same corner shape as corner_fillet's own known right-angle test.
        # The other two vertices are 45 degrees, which clamp the requested
        # radius 5 down to `10 * tan(PI / 8)` (about 4.14, via
        # triangle_corner_radius), so the right angle's own fillet centre
        # ends up at world (-15.86, -15.86), device pixel (34, 66) — offset
        # from the vertex by the clamped radius, not the requested one.
        canvas.triangle(
            (-20.0, -20.0), (0.0, -20.0), (-20.0, 0.0), corner_radius=5
        )


def test_triangle_corner_radius_rounds_the_corner() raises -> None:
    var m = run_headless[RoundedTriangle](width=100, height=100)
    # Right at the sharp triangle's own vertex — distance from the fillet
    # centre is the clamped radius times sqrt(2), about 5.86, well outside
    # the disc.
    assert_equal(m.pixel(30, 70), Color.BLACK)
    # Close to the fillet's own centre — inside the disc, so still filled.
    assert_equal(m.pixel(35, 65), Color.RED)
    # Deep interior, far from the rounded corner: unaffected by rounding.
    assert_equal(m.pixel(35, 62), Color.RED)


struct RoundedTriangleStroked(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.stroke(Color.BLUE, thickness=4)
        canvas.stroke_alignment(StrokeAlign.CENTER)
        canvas.fill(Color.RED)
        canvas.triangle(
            (-20.0, -20.0), (0.0, -20.0), (-20.0, 0.0), corner_radius=5
        )


def test_triangle_corner_radius_stroke_is_centred() raises -> None:
    # Same fillet as RoundedTriangle (radius clamped to about 4.14), with a
    # 4-unit stroke, aligned `CENTER`. The stroke band is centred on the arc,
    # so it straddles both sides of the fillet boundary
    # — bleeding outward, past the arc, into the wedge that was cut away
    # from the original sharp corner. A rect-style inset stroke would
    # leave that whole wedge as bare background instead.
    var m = run_headless[RoundedTriangleStroked](width=100, height=100)
    # On the arc itself, toward the old sharp vertex.
    assert_equal(m.pixel(31, 69), Color.BLUE)
    # Further out along the same direction, past the arc — in the cut-away
    # wedge — but still within the centred band's outward half.
    assert_equal(m.pixel(30, 68), Color.BLUE)
    # Past the old sharp vertex and past the stroke band entirely: plain
    # background.
    assert_equal(m.pixel(25, 71), Color.BLACK)
    # Well inside the fillet disc: fill, not stroke.
    assert_equal(m.pixel(35, 65), Color.RED)


struct ThinRoundedTriangle(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        # A requested radius far larger than this sliver triangle could ever
        # support — triangle_corner_radius must clamp it, not let the
        # fillets balloon past the triangle's own edges.
        canvas.triangle(
            (0.0, 20.0), (-30.0, -20.0), (30.0, -21.0), corner_radius=1000
        )


def test_triangle_corner_radius_clamps_to_incircle() raises -> None:
    var m = run_headless[ThinRoundedTriangle](width=100, height=100)
    # Centroid: still filled, so the clamp didn't collapse the shape.
    assert_equal(m.pixel(50, 57), Color.RED)
    # Just outside the sliver's own sharp hull, near an end tip — an
    # unclamped radius would have ballooned a fillet disc out past the
    # triangle's own edges and painted here; the clamp must keep it BLACK.
    assert_equal(m.pixel(20, 60), Color.BLACK)
    assert_equal(m.pixel(80, 60), Color.BLACK)


struct RotatedRoundedTriangle(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.YELLOW)
        with canvas.transform(Transform(rotation=PI / 4.0)):
            canvas.triangle(
                (-20.0, -20.0), (0.0, -20.0), (-20.0, 0.0), corner_radius=6
            )


def test_triangle_corner_radius_under_rotation() raises -> None:
    # Same right triangle as RoundedTriangle, rotated 45 degrees — this
    # takes the non-uniform (local-space) branch of the rounded-triangle
    # fill, since a pure rotation still has off-diagonal matrix terms.
    var m = run_headless[RotatedRoundedTriangle](width=100, height=100)
    # Deep interior: unaffected by rounding or rotation.
    assert_equal(m.pixel(50, 68), Color.YELLOW)
    # Local (-20, -20) is the right-angle vertex being rounded away. Rotated
    # 45 degrees it lands at world (0, -28.28) — device pixel (50, 78),
    # which the sharp (unrounded) version of this same triangle does fill,
    # but the rounded corner cuts away.
    assert_equal(m.pixel(50, 78), Color.BLACK)


struct ImageBlit(Program):
    var image: Image

    def __init__(out self, var image: Image):
        self.image = image^

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.image = Image.load("../fixtures/test_2x2.bmp")

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.image(self.image, (0.0, 0.0))


def test_image_blits_unflipped() raises -> None:
    # test_2x2.bmp: top-left red, top-right white, bottom-left blue, bottom-
    # right white. Images are not y-flipped — only their anchor is mapped — so
    # the image's top row stays on top.
    var m = run_headless[ImageBlit](width=100, height=100)
    assert_equal(m.pixel(49, 49), Color.RED)
    assert_equal(m.pixel(50, 49), Color.WHITE)
    assert_equal(m.pixel(49, 50), Color.BLUE)
    assert_equal(m.pixel(50, 50), Color.WHITE)


struct PngImageBlit(Program):
    var image: Image

    def __init__(out self, var image: Image):
        self.image = image^

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.image = Image.load("../fixtures/test_2x2.png")

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.image(self.image, (0.0, 0.0))


def test_png_image_blits_unflipped() raises -> None:
    # test_2x2.png: top-left=red, top-right=green, bottom-left=blue,
    # bottom-right=white -- proves the decode-to-screen path for a format
    # other than BMP, sharing the already-covered raster blit.
    var m = run_headless[PngImageBlit](width=100, height=100)
    assert_equal(m.pixel(49, 49), Color.RED)
    assert_equal(m.pixel(50, 49), Color(0, 255, 0))
    assert_equal(m.pixel(49, 50), Color.BLUE)
    assert_equal(m.pixel(50, 50), Color.WHITE)


comptime _ROTATED = 0
comptime _MIRRORED = 1
comptime _STRETCHED = 2


struct TransformedImageBlit[transform: Int](Program):
    """The 2x2 PNG fixture drawn 20 units square under the transform `transform`
    names."""

    var image: Image

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.image = Image.load("../fixtures/test_2x2.png")

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        var m = Transform(rotation=PI / 2.0)
        comptime if Self.transform == _MIRRORED:
            m = Transform(scale_x=-1.0, scale_y=1.0)
        elif Self.transform == _STRETCHED:
            m = Transform(scale_x=2.0, scale_y=0.5)
        with canvas.transform(m):
            canvas.image(self.image, (0.0, 0.0), 20, 20)


def test_image_turns_with_the_transform() raises -> None:
    # A quarter turn counter-clockwise carries each quadrant of the image
    # (red, green / blue, white) one corner on.
    var m = run_headless[TransformedImageBlit[_ROTATED]](width=100, height=100)
    assert_equal(m.pixel(45, 45), Color(0, 255, 0))
    assert_equal(m.pixel(55, 45), Color.WHITE)
    assert_equal(m.pixel(45, 55), Color.RED)
    assert_equal(m.pixel(55, 55), Color.BLUE)
    # It still covers 20 units square, centred.
    assert_equal(m.pixel(40, 40), Color(0, 255, 0))
    assert_equal(m.pixel(39, 50), Color.BLACK)
    assert_equal(m.pixel(60, 50), Color.BLACK)


def test_image_mirrors_with_the_transform() raises -> None:
    var m = run_headless[TransformedImageBlit[_MIRRORED]](width=100, height=100)
    assert_equal(m.pixel(45, 45), Color(0, 255, 0))
    assert_equal(m.pixel(55, 45), Color.RED)
    assert_equal(m.pixel(45, 55), Color.WHITE)
    assert_equal(m.pixel(55, 55), Color.BLUE)


def test_image_stretches_with_a_non_uniform_scale() raises -> None:
    # Upright, so the plain blit, but 40 wide and 10 tall.
    var m = run_headless[TransformedImageBlit[_STRETCHED]](
        width=100, height=100
    )
    assert_equal(m.pixel(30, 45), Color.RED)
    assert_equal(m.pixel(69, 45), Color(0, 255, 0))
    assert_equal(m.pixel(30, 54), Color.BLUE)
    assert_equal(m.pixel(29, 50), Color.BLACK)
    assert_equal(m.pixel(50, 44), Color.BLACK)
    assert_equal(m.pixel(50, 55), Color.BLACK)


struct StyleAcrossFrames(Program):
    # Frame 1 sets a style and renders nothing; frame 2 renders without setting
    # one. Style is per-frame, so frame 2 must get the defaults back.
    var frame: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.frame = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        self.frame = app.time.frame_count()

        canvas.background(Color.BLACK)
        if self.frame == 1:
            canvas.fill(Color.RED)
            canvas.disable_stroke()
        else:
            canvas.rectangle((0, 0), 20, 20)


def test_style_does_not_survive_the_frame_boundary() raises -> None:
    # Only the last frame's buffer comes back, so red here would mean frame
    # 1's fill leaked forward. Default fill is transparent, so frame 2's
    # rectangle lets the black background show through.
    var m = run_headless[StyleAcrossFrames](width=100, height=100, frames=2)
    assert_equal(m.pixel(50, 50), Color.BLACK)


struct GuardedStyle(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        with canvas.style():
            canvas.fill(Color.BLUE)
            canvas.rectangle((-25, 0), 20, 20)
        canvas.rectangle((25, 0), 20, 20)


def test_style_guard_restores_on_scope_exit() raises -> None:
    var m = run_headless[GuardedStyle](width=100, height=100)
    assert_equal(m.pixel(25, 50), Color.BLUE)
    assert_equal(m.pixel(75, 50), Color.RED)


struct KeywordStyle(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.stroke(Color.GREEN, thickness=4)
        canvas.fill(Color.RED)
        # Names only the fill, so the green stroke set above is kept.
        with canvas.style(fill=Color.BLUE):
            canvas.rectangle((-25, 0), 20, 20)
        canvas.rectangle((25, 0), 20, 20)


def test_style_keywords_change_only_what_they_name() raises -> None:
    var m = run_headless[KeywordStyle](width=100, height=100)
    assert_equal(m.pixel(25, 50), Color.BLUE)
    assert_equal(m.pixel(16, 50), Color.GREEN)  # stroke kept
    assert_equal(m.pixel(75, 50), Color.RED)  # restored on exit
    assert_equal(m.pixel(66, 50), Color.GREEN)


struct KeywordSwitches(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.stroke(Color.GREEN, thickness=4)
        canvas.fill(Color.RED)
        with canvas.style(stroke_enabled=False):
            canvas.rectangle((-30, 0), 16, 16)
        # A color switches fill on, but an explicit `fill_enabled` beside it
        # wins.
        with canvas.style(fill=Color.BLUE, fill_enabled=False):
            canvas.rectangle((30, 0), 16, 16)


def test_style_keywords_switch_fill_and_stroke() raises -> None:
    var m = run_headless[KeywordSwitches](width=100, height=100)
    assert_equal(m.pixel(13, 50), Color.RED)  # stroke off, fill reaches edge
    assert_equal(m.pixel(80, 50), Color.BLACK)  # fill off
    assert_equal(m.pixel(73, 50), Color.GREEN)  # stroke untouched


struct AppliedStyle(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.stroke(Color.GREEN, thickness=4)
        canvas.fill(Color.RED)
        # Sets no stroke, so the block keeps the green one set above.
        with canvas.style(Style(fill=Color.BLUE)):
            canvas.rectangle((-25, 0), 20, 20)
        canvas.rectangle((25, 0), 20, 20)


def test_style_object_changes_only_what_it_sets() raises -> None:
    var m = run_headless[AppliedStyle](width=100, height=100)
    assert_equal(m.pixel(25, 50), Color.BLUE)
    assert_equal(m.pixel(16, 50), Color.GREEN)  # the stroke set before
    assert_equal(m.pixel(75, 50), Color.RED)  # restored on exit
    assert_equal(m.pixel(66, 50), Color.GREEN)


struct NestedStyles(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        var outer = Style(fill=Color.RED, stroke_enabled=False)
        var inner = Style(fill=Color.BLUE, stroke_enabled=False)
        with canvas.style(outer):
            with canvas.style(inner):
                canvas.rectangle((-30, 0), 16, 16)
            canvas.rectangle((0, 0), 16, 16)
        canvas.rectangle((30, 0), 16, 16)


def test_style_objects_nest() raises -> None:
    var m = run_headless[NestedStyles](width=100, height=100)
    assert_equal(m.pixel(20, 50), Color.BLUE)
    assert_equal(m.pixel(50, 50), Color.RED)
    # Back to the frame's own style: transparent fill, black stroke.
    assert_equal(m.pixel(80, 50), Color.BLACK)


struct BareStyleCall(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        _ = canvas.style(Style(fill=Color.BLUE, stroke_enabled=False))
        canvas.rectangle((0, 0), 20, 20)


def test_style_object_outside_a_with_block_holds() raises -> None:
    var m = run_headless[BareStyleCall](width=100, height=100)
    assert_equal(m.pixel(50, 50), Color.BLUE)


def _red_square(mut canvas: Canvas, position: Point):
    """20x20, red, no stroke — the caster in the shadow tests."""
    canvas.fill(Color.RED)
    canvas.disable_stroke()
    canvas.rectangle(position, 20, 20)


struct ShadowSetters(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.shadow(Color.BLUE, offset=Vector(10, -10), blur=0)
        _red_square(canvas, (-60, 0))
        canvas.disable_shadow()
        _red_square(canvas, (0, 0))
        # Back on, with the colour and offset it had.
        canvas.enable_shadow()
        _red_square(canvas, (60, 0))


def test_the_shadow_setter_switches_shadows_on_and_off() raises -> None:
    var m = run_headless[ShadowSetters](width=200, height=100)
    assert_equal(m.pixel(40, 50), Color.RED)
    assert_equal(m.pixel(55, 65), Color.BLUE)  # down-right, y up
    assert_equal(m.pixel(25, 35), Color.BLACK)
    assert_equal(m.pixel(115, 65), Color.BLACK)  # off
    assert_equal(m.pixel(175, 65), Color.BLUE)  # on again


struct ShadowParts(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.shadow(Color.BLUE, offset=Vector(10, -10), blur=0)
        canvas.disable_shadow()
        # A part without a colour switches it back on in the one it had.
        canvas.shadow(offset=Vector(-10, -10))
        _red_square(canvas, (0, 0))


def test_a_shadow_part_alone_keeps_the_colour() raises -> None:
    var m = run_headless[ShadowParts](width=100, height=100)
    assert_equal(m.pixel(35, 65), Color.BLUE)  # down-left now
    assert_equal(m.pixel(65, 65), Color.BLACK)


struct ShadowKeywords(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.shadow(Color.GREEN, offset=Vector(10, -10), blur=0)
        canvas.disable_shadow()
        with canvas.style(shadow=Color.BLUE, shadow_blur=12):
            _red_square(canvas, (-75, 0))
        # Restored on exit: green, and off again.
        _red_square(canvas, (-25, 0))
        # A part without a colour switches the shadow on in the current
        # colour, but an explicit `shadow_enabled=False` beside it wins.
        with canvas.style(shadow_spread=0):
            _red_square(canvas, (25, 0))
        with canvas.style(shadow_spread=0, shadow_enabled=False):
            _red_square(canvas, (75, 0))


def test_shadow_keywords_go_through_the_setter_and_restore() raises -> None:
    var m = run_headless[ShadowKeywords](width=200, height=100)
    # Blurred: shadow-tinted past the square, fading, never red.
    var near = m.pixel(37, 62)
    var far = m.pixel(47, 72)
    assert_equal(near.red, 0)
    assert_true(near.blue > far.blue)
    assert_true(far.blue > 0)
    assert_equal(m.pixel(90, 65), Color.BLACK)  # restored: off
    assert_equal(m.pixel(140, 65), Color.GREEN)  # on, colour kept
    assert_equal(m.pixel(190, 65), Color.BLACK)  # enabled=False wins


struct ShadowFollowsTransform(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.shadow(Color.BLUE, offset=Vector(10, -10), blur=0)
        with canvas.transform(
            Transform(translation=Vector(-40, 0)) @ Transform(rotation=PI / 2.0)
        ):
            _red_square(canvas, (0, 0))
        canvas.shadow(follows_transform=True)
        with canvas.transform(
            Transform(translation=Vector(40, 0)) @ Transform(rotation=PI / 2.0)
        ):
            _red_square(canvas, (0, 0))


def test_a_shadow_can_follow_the_transform() raises -> None:
    var m = run_headless[ShadowFollowsTransform](width=200, height=100)
    # Screen-fixed: down-right despite the quarter turn.
    assert_equal(m.pixel(65, 65), Color.BLUE)
    assert_equal(m.pixel(65, 35), Color.BLACK)
    # Turned with the shape: (10, -10) rotated a quarter turn is up-right.
    assert_equal(m.pixel(145, 35), Color.BLUE)
    assert_equal(m.pixel(145, 65), Color.BLACK)


struct InsetKeyword(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        with canvas.style(
            shadow=Color.BLUE,
            shadow_offset=Vector(6, -6),
            shadow_blur=0,
            shadow_inset=True,
        ):
            _red_square(canvas, (0, 0))


def test_the_inset_keyword_paints_inside() raises -> None:
    var m = run_headless[InsetKeyword](width=100, height=100)
    assert_equal(m.pixel(42, 42), Color.BLUE)  # the band, top-left
    assert_equal(m.pixel(56, 56), Color.RED)
    assert_equal(m.pixel(65, 65), Color.BLACK)  # nothing outside


struct StrokedRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.fill(Color.RED)
        canvas.stroke(Color.BLUE, thickness=4)
        canvas.rectangle((0.0, 0.0), 40.0, 40.0)


def test_rect_stroke_renders_all_four_bands() raises -> None:
    # The border is four separate fill_pixels calls, so a single-corner
    # assertion would miss three of them.
    var m = run_headless[StrokedRect](width=100, height=100)
    assert_equal(m.pixel(50, 31), Color.BLUE)  # top band
    assert_equal(m.pixel(50, 68), Color.BLUE)  # bottom band
    assert_equal(m.pixel(31, 50), Color.BLUE)  # left band
    assert_equal(m.pixel(68, 50), Color.BLUE)  # right band
    assert_equal(m.pixel(50, 50), Color.RED)  # well inside the border


struct StrokedCircle(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.fill(Color.GREEN)
        canvas.stroke(Color.WHITE, thickness=4)
        canvas.circle((0.0, 0.0), 20.0)


def test_circle_stroke_renders_the_ring() raises -> None:
    var m = run_headless[StrokedCircle](width=100, height=100)
    # Radius 20, stroke thickness 4: the ring is d in (16, 20].
    assert_equal(m.pixel(69, 50), Color.WHITE)  # just inside the outer radius
    assert_equal(m.pixel(65, 50), Color.GREEN)  # just inside the inner radius
    assert_equal(m.pixel(75, 50), Color.BLACK)  # outside the outer radius


struct StrokedTriangle(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.fill(Color.ORANGE)
        canvas.stroke(Color.WHITE, thickness=4)
        canvas.triangle((0.0, 30.0), (-30.0, -30.0), (30.0, -30.0))


def test_triangle_stroke_renders_the_edges() raises -> None:
    var m = run_headless[StrokedTriangle](width=100, height=100)
    # (-15, 0) sits exactly on the apex-to-base-left edge.
    assert_equal(m.pixel(35, 50), Color.WHITE)
    assert_equal(m.pixel(50, 50), Color.ORANGE)  # well inside the fill


struct BezierBothWays(Program):
    """One curve through each `bezier` overload: an arch above, a bowl
    below."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.stroke(Color.WHITE, thickness=4)
        canvas.bezier((-40.0, 20.0), (-20.0, 40.0), (20.0, 40.0), (40.0, 20.0))
        canvas.draw(
            Bezier((-40.0, -20.0), (-20.0, -40.0), (20.0, -40.0), (40.0, -20.0))
        )


def test_bezier_strokes_through_both_overloads() raises -> None:
    var m = run_headless[BezierBothWays](width=100, height=100)
    # Each curve's midpoint is 35 from the centre: rows 15 and 85.
    assert_equal(m.pixel(50, 15), Color.WHITE)
    assert_equal(m.pixel(50, 85), Color.WHITE)
    # Not a region: nothing fills between the ends.
    assert_equal(m.pixel(50, 50), Color.BLACK)
    assert_equal(m.pixel(50, 30), Color.BLACK)


def _zoomed_curve() -> Bezier:
    return Bezier((-5.0, -4.0), (-5.0, 8.0), (5.0, -8.0), (5.0, 4.0))


struct ZoomedBezier(Program):
    """A small curve magnified 8 times by the camera."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.camera = Camera(zoom=8.0)
        canvas.stroke(Color.WHITE, thickness=1)
        canvas.draw(_zoomed_curve())


def test_bezier_stays_smooth_under_camera_zoom() raises -> None:
    var m = run_headless[ZoomedBezier](
        width=100, height=100, antialiasing=Antialiasing.OFF
    )
    # The stroke is 8 px wide, so a pixel centre within 4 px of the true
    # curve is inked. Flattened at world size, the chords would stray from
    # it at this zoom; flattened in device pixels they stay within a
    # quarter pixel, so the band follows the curve to well under a pixel.
    var b = _zoomed_curve()
    var samples = List[Point]()
    for i in range(501):
        var p = b.at(Float64(i) / 500.0)
        samples.append(Point(50.0 + 8.0 * p.x, 50.0 - 8.0 * p.y))
    var checked = 0
    for y in range(100):
        for x in range(100):
            var centre = Point(Float64(x) + 0.5, Float64(y) + 0.5)
            var nearest = 0
            var distance = Float64.max
            for i in range(len(samples)):
                var d = (centre - samples[i]).magnitude()
                if d < distance:
                    distance = d
                    nearest = i
            # Past the flat ends the band stops short of `distance`.
            if nearest < 5 or nearest > 495:
                continue
            if distance <= 3.6:
                assert_equal(m.pixel(x, y), Color.WHITE, String(x, ", ", y))
                checked += 1
            elif distance >= 4.4:
                assert_equal(m.pixel(x, y), Color.BLACK, String(x, ", ", y))
    assert_true(checked > 500)


struct UnstrokedBezier(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        var before = len(canvas._state._backend[].buffer.commands)
        canvas.bezier((-40.0, 0.0), (-20.0, 40.0), (20.0, 40.0), (40.0, 0.0))
        if len(canvas._state._backend[].buffer.commands) != before:
            raise Error("a stroke-less bezier was recorded")


def test_an_unstroked_bezier_records_nothing() raises -> None:
    var m = run_headless[UnstrokedBezier](width=100, height=100)
    assert_equal(m.pixel(50, 20), Color.BLACK)


def _square_corners() -> List[Point]:
    return [(-30.0, -30.0), (30.0, -30.0), (30.0, 30.0), (-30.0, 30.0)]


struct ClosedSpline(Program):
    """A closed spline through a square's corners, by its points, with a
    hard red shadow."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.stroke(Color.WHITE, thickness=4)
        canvas.shadow(Color.RED, blur=0)
        canvas.spline(_square_corners(), closed=True)


struct OpenSpline(Program):
    """The same points as an open `Spline` value."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.stroke(Color.WHITE, thickness=4)
        canvas.draw(Spline(_square_corners()))


def test_spline_passes_through_every_point() raises -> None:
    var closed = run_headless[ClosedSpline](width=100, height=100)
    var open = run_headless[OpenSpline](width=100, height=100)
    for p in _square_corners():
        var x = 50 + Int(p.x)
        var y = 50 - Int(p.y)
        assert_equal(closed.pixel(x, y), Color.WHITE, String(p))
        assert_equal(open.pixel(x, y), Color.WHITE, String(p))
    # Not a region: nothing fills the middle.
    assert_equal(closed.pixel(50, 50), Color.BLACK)
    assert_equal(open.pixel(50, 50), Color.BLACK)


def test_a_closed_spline_strokes_its_closing_curve() raises -> None:
    var closed = run_headless[ClosedSpline](width=100, height=100)
    var open = run_headless[OpenSpline](width=100, height=100)
    # The curve from the last corner back to the first bulges out to
    # x = -37.5 at its middle: device column 12.
    assert_equal(closed.pixel(12, 50), Color.WHITE)
    assert_equal(open.pixel(12, 50), Color.BLACK)
    # Its shadow, 4 right and 4 down, clear of the stroke.
    assert_equal(closed.pixel(17, 54), Color.RED)


struct UnrecordedSpline(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        var before = len(canvas._state._backend[].buffer.commands)
        # One distinct point is no curve.
        canvas.spline([(10.0, 10.0), (10.0, 10.0)])
        canvas.disable_stroke()
        canvas.spline(_square_corners())
        if len(canvas._state._backend[].buffer.commands) != before:
            raise Error("a spline that draws nothing was recorded")


def test_a_spline_that_draws_nothing_records_nothing() raises -> None:
    var m = run_headless[UnrecordedSpline](width=100, height=100)
    assert_equal(m.pixel(80, 20), Color.BLACK)


struct ArcEveryWay(Program):
    """An arc through each overload, running both ways round."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.stroke(Color.WHITE, thickness=4)
        # The upper half.
        canvas.arc((0.0, 0.0), 30.0, 0.0, PI)
        # Clockwise from +x: the lower right quarter.
        canvas.arc((0.0, 0.0), 20, 0.0, -PI / 2.0)
        # Counter-clockwise from -x: the lower left quarter.
        canvas.draw(Arc((0.0, 0.0), 40, PI, PI / 2.0))


def test_arc_strokes_through_every_overload() raises -> None:
    var m = run_headless[ArcEveryWay](width=100, height=100)
    assert_equal(m.pixel(50, 20), Color.WHITE)
    # Radius 20 at -45°, and not at -135°.
    assert_equal(m.pixel(64, 64), Color.WHITE)
    assert_equal(m.pixel(36, 64), Color.BLACK)
    # Radius 40 at -135°, and not at -45°.
    assert_equal(m.pixel(21, 78), Color.WHITE)
    assert_equal(m.pixel(78, 78), Color.BLACK)
    # Not a region: nothing fills the middle.
    assert_equal(m.pixel(50, 50), Color.BLACK)


struct ArcRing(Program):
    """A whole turn, or just short of one, with a hard red shadow."""

    var sweep: Float64

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.sweep = TAU

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.stroke(Color.WHITE, thickness=4)
        canvas.shadow(Color.RED, blur=0)
        canvas.arc((0.0, 0.0), 30.0, 0.0, self.sweep)


struct ArcGap(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.stroke(Color.WHITE, thickness=4)
        canvas.arc((0.0, 0.0), 30.0, 0.0, TAU - 0.1)


def test_a_whole_turn_arc_closes() raises -> None:
    var ring = run_headless[ArcRing](width=100, height=100)
    var gap = run_headless[ArcGap](width=100, height=100)
    # Just below the start, which a flat end at angle 0 would leave bare.
    assert_equal(ring.pixel(80, 50), Color.WHITE)
    assert_equal(gap.pixel(80, 50), Color.BLACK)
    # The shadow ring, 4 right and 4 down, inside the stroke's own.
    assert_equal(ring.pixel(54, 24), Color.RED)


struct UnrecordedArc(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        var before = len(canvas._state._backend[].buffer.commands)
        canvas.arc((0.0, 0.0), 0.0, 0.0, PI)
        canvas.arc((0.0, 0.0), 30.0, 1.0, 0.0)
        canvas.disable_stroke()
        canvas.arc((0.0, 0.0), 30.0, 0.0, PI)
        if len(canvas._state._backend[].buffer.commands) != before:
            raise Error("an arc that draws nothing was recorded")


def test_an_arc_that_draws_nothing_records_nothing() raises -> None:
    var m = run_headless[UnrecordedArc](width=100, height=100)
    assert_equal(m.pixel(50, 20), Color.BLACK)


struct SectorEveryWay(Program):
    """A quarter through each overload, running both ways round."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.fill(Color.WHITE)
        canvas.disable_stroke()
        # Counter-clockwise from +x: the upper right quarter.
        canvas.sector((0.0, 0.0), 30.0, 0.0, PI / 2.0)
        # Clockwise from -x: the upper left quarter.
        canvas.sector((0.0, 0.0), 20, PI, -PI / 2.0)
        # Clockwise from -y: the lower left quarter.
        canvas.draw(Sector((0.0, 0.0), 40, -PI / 2.0, -PI / 2.0))


def test_sector_fills_through_every_overload() raises -> None:
    var m = run_headless[SectorEveryWay](width=100, height=100)
    assert_equal(m.pixel(65, 35), Color.WHITE)
    assert_equal(m.pixel(40, 40), Color.WHITE)
    assert_equal(m.pixel(30, 70), Color.WHITE)
    # The lower right quarter is left out.
    assert_equal(m.pixel(70, 70), Color.BLACK)


def _stroked_quarter(mut canvas: Canvas, filled: Bool):
    """A quarter with a 4-unit white stroke, filled red or not at all."""
    canvas.background(Color.BLACK)
    canvas.fill(Color.RED)
    if not filled:
        canvas.disable_fill()
    canvas.stroke(Color.WHITE, thickness=4)
    canvas.sector((0.0, 0.0), 40.0, 0.0, PI / 2.0)


struct StrokedSector(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        _stroked_quarter(canvas, filled=True)


struct StrokeOnlySector(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        _stroked_quarter(canvas, filled=False)


def _assert_quarter_stroke(m: Image) raises:
    # Just inside the arc, and just above the start edge.
    assert_equal(m.pixel(76, 23), Color.WHITE)
    assert_equal(m.pixel(70, 48), Color.WHITE)
    # Just below the start edge: outside.
    assert_equal(m.pixel(70, 52), Color.BLACK)


def test_sector_stroke_is_inset() raises -> None:
    var filled = run_headless[StrokedSector](width=100, height=100)
    var hollow = run_headless[StrokeOnlySector](width=100, height=100)
    _assert_quarter_stroke(filled)
    _assert_quarter_stroke(hollow)
    assert_equal(filled.pixel(70, 30), Color.RED)
    assert_equal(hollow.pixel(70, 30), Color.BLACK)


struct TranslucentPacMan(Program):
    """Past a half turn, so its tip is round, fill and stroke the same
    translucent colour."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.fill(Color(255, 255, 255, 128))
        canvas.stroke(Color(255, 255, 255, 128), thickness=6)
        canvas.sector((0.0, 0.0), 40.0, 0.6, TAU - 1.2)


def test_a_translucent_sector_composites_once() raises -> None:
    var m = run_headless[TranslucentPacMan](
        width=100, height=100, antialiasing=Antialiasing.OFF
    )
    var once = m.pixel(30, 50)
    assert_true(once != Color.BLACK)
    for y in range(100):
        for x in range(100):
            var c = m.pixel(x, y)
            if c != Color.BLACK and c != once:
                raise Error(
                    String("pixel (", x, ", ", y, ") painted twice: ", c)
                )
    # The mouth is left out.
    assert_equal(m.pixel(80, 50), Color.BLACK)


struct PolygonEveryWay(Program):
    """An L through the value overload, a triangle through the variadic one."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.fill(Color.WHITE)
        canvas.disable_stroke()
        canvas.draw(
            Polygon(
                (-40.0, -40.0),
                (0.0, -40.0),
                (0.0, 0.0),
                (-20.0, 0.0),
                (-20.0, 40.0),
                (-40.0, 40.0),
            )
        )
        canvas.polygon((10.0, 10.0), (40.0, 10.0), (40.0, 40.0))


def test_polygon_fills_through_every_overload() raises -> None:
    var m = run_headless[PolygonEveryWay](width=100, height=100)
    # The L's foot and upright.
    assert_equal(m.pixel(30, 70), Color.WHITE)
    assert_equal(m.pixel(20, 20), Color.WHITE)
    # Its notch is left out.
    assert_equal(m.pixel(40, 40), Color.BLACK)
    # The triangle, above its diagonal and below it.
    assert_equal(m.pixel(85, 20), Color.WHITE)
    assert_equal(m.pixel(65, 20), Color.BLACK)


struct StrokedSquare(Program):
    """A 60-wide square, red with an 8-unit white stroke."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.fill(Color.RED)
        canvas.stroke(Color.WHITE, thickness=8)
        canvas.polygon(
            (-30.0, -30.0), (30.0, -30.0), (30.0, 30.0), (-30.0, 30.0)
        )


def test_polygon_stroke_is_inset() raises -> None:
    var m = run_headless[StrokedSquare](width=100, height=100)
    # Inside the edge at x = 80: stroke to 72, then fill.
    assert_equal(m.pixel(76, 50), Color.WHITE)
    assert_equal(m.pixel(68, 50), Color.RED)
    assert_equal(m.pixel(82, 50), Color.BLACK)
    # The convex corner stays sharp.
    assert_equal(m.pixel(79, 79), Color.WHITE)


struct TranslucentStar(Program):
    """Fill and stroke the same translucent colour, turned and squashed."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.fill(Color(255, 255, 255, 128))
        canvas.stroke(Color(255, 255, 255, 128), thickness=5)
        with canvas.transform(
            Transform(rotation=0.4) @ Transform(scale_x=1.2, scale_y=0.8)
        ):
            canvas.draw(Polygon.star((0.0, 0.0), 40.0, 16.0, 5))
        # Self-crossing too: a pentagram beside it.
        var tips = Polygon.regular((0.0, 0.0), 12.0, 5).vertices.copy()
        with canvas.transform(Transform(translation=Vector(30.0, -30.0))):
            canvas.polygon(tips[0], tips[2], tips[4], tips[1], tips[3])


def test_a_translucent_polygon_composites_once() raises -> None:
    var m = run_headless[TranslucentStar](
        width=100, height=100, antialiasing=Antialiasing.OFF
    )
    var once = m.pixel(50, 50)
    assert_true(once != Color.BLACK)
    assert_equal(m.pixel(80, 80), once)
    for y in range(100):
        for x in range(100):
            var c = m.pixel(x, y)
            if c != Color.BLACK and c != once:
                raise Error(
                    String("pixel (", x, ", ", y, ") painted twice: ", c)
                )


struct RotatedSectorUnderCamera(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.camera = Camera(Point(10.0, 0.0), 2.0)
        canvas.fill(Color.WHITE)
        canvas.disable_stroke()
        # The upper right quarter turned a quarter: the upper left, in
        # world space, twice the size on screen, its tip at (-20, 0).
        with canvas.transform(Transform(rotation=PI / 2.0)):
            canvas.sector((0.0, 0.0), 15.0, 0.0, PI / 2.0)


def test_a_sector_follows_the_transform_and_camera() raises -> None:
    var m = run_headless[RotatedSectorUnderCamera](width=100, height=100)
    assert_equal(m.pixel(20, 40), Color.WHITE)
    assert_equal(m.pixel(40, 40), Color.BLACK)
    assert_equal(m.pixel(20, 60), Color.BLACK)


struct NoFillRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_fill()
        canvas.stroke(Color.WHITE, thickness=4)
        canvas.rectangle((0.0, 0.0), 40.0, 40.0)


def test_no_fill_leaves_the_rect_interior_untouched() raises -> None:
    var m = run_headless[NoFillRect](width=100, height=100)
    assert_equal(m.pixel(50, 50), Color.BLACK)  # interior stayed background
    assert_equal(m.pixel(50, 31), Color.WHITE)  # border still strokes


struct NoFillCircle(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_fill()
        canvas.stroke(Color.WHITE, thickness=4)
        canvas.circle((0.0, 0.0), 20.0)


def test_no_fill_leaves_the_circle_interior_untouched() raises -> None:
    var m = run_headless[NoFillCircle](width=100, height=100)
    assert_equal(m.pixel(60, 50), Color.BLACK)  # interior stayed background
    assert_equal(m.pixel(69, 50), Color.WHITE)  # ring still strokes


struct FillSwitching(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.disable_fill()
        canvas.rectangle((-30, 0), 16, 16)  # off
        canvas.enable_fill()
        canvas.rectangle((0, 0), 16, 16)  # back on, color remembered
        canvas.disable_fill()
        canvas.fill(Color.BLUE)
        canvas.rectangle((30, 0), 16, 16)  # a new color switches it on


def test_fill_enabled_switches_fill_and_keeps_its_color() raises -> None:
    var m = run_headless[FillSwitching](width=100, height=100)
    assert_equal(m.pixel(20, 50), Color.BLACK)
    assert_equal(m.pixel(50, 50), Color.RED)
    assert_equal(m.pixel(80, 50), Color.BLUE)


struct DefaultFill(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.rectangle((-20, 0), 16, 16)  # off by default
        canvas.enable_fill()
        canvas.rectangle((20, 0), 16, 16)  # on, in the scheme's primary


def test_enable_fill_switches_on_the_schemes_primary() raises -> None:
    var m = run_headless[DefaultFill](width=100, height=100)
    assert_equal(m.pixel(30, 50), Color.BLACK)
    assert_equal(m.pixel(70, 50), ColorScheme.light().primary)


struct StrokeSwitching(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.stroke(Color.RED, thickness=4)
        canvas.disable_stroke()
        canvas.rectangle((-30, 0), 16, 16)  # off
        canvas.enable_stroke()
        canvas.rectangle((0, 0), 16, 16)  # back on, color remembered
        canvas.disable_stroke()
        canvas.stroke(Color.BLUE)
        canvas.rectangle((30, 0), 16, 16)  # a new color switches it on


def test_stroke_enabled_switches_stroke_and_keeps_its_color() raises -> None:
    # Sampled one pixel inside each rectangle's left edge, on the inset ring.
    var m = run_headless[StrokeSwitching](width=100, height=100)
    assert_equal(m.pixel(13, 50), Color.BLACK)
    assert_equal(m.pixel(43, 50), Color.RED)
    assert_equal(m.pixel(73, 50), Color.BLUE)


struct RotatedCircle(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.CYAN)
        with canvas.transform(Transform(rotation=PI / 4.0)):
            canvas.circle((0.0, 0.0), 20.0)


def test_circle_under_rotation_matches_the_axis_aligned_result() raises -> None:
    # A circle centred on the origin is rotation-invariant, so a 45-degree
    # turn — which forces the non-uniform, per-pixel path — must produce the
    # exact same pixels as test_circle_is_centred_and_radial's axis-aligned
    # fast path. This is what makes the check a cross-path equivalence test
    # rather than a restatement of either implementation.
    var m = run_headless[RotatedCircle](width=100, height=100)
    assert_equal(m.pixel(50, 50), Color.CYAN)
    assert_equal(m.pixel(68, 50), Color.CYAN)
    assert_equal(m.pixel(50, 32), Color.CYAN)
    assert_equal(m.pixel(66, 66), Color.BLACK)
    assert_equal(m.pixel(75, 50), Color.BLACK)
    assert_equal(m.pixel(5, 5), Color.BLACK)


struct QuarterTurnRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.YELLOW)
        with canvas.transform(Transform(rotation=PI / 2.0)):
            canvas.rectangle((0.0, 0.0), 20.0, 40.0)


struct SwappedRect(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.YELLOW)
        canvas.rectangle((0.0, 0.0), 40.0, 20.0)


def _assert_quarter_turn_pixels(m: Image) raises:
    assert_equal(m.pixel(50, 50), Color.YELLOW)  # centre
    assert_equal(m.pixel(68, 50), Color.YELLOW)  # inside the wide axis
    assert_equal(m.pixel(50, 32), Color.BLACK)  # outside the narrow axis
    assert_equal(m.pixel(5, 5), Color.BLACK)


def test_quarter_turn_matches_dimension_swapped_rect() raises -> None:
    # A quarter turn fails _uniform() (m[0, 1] and m[1, 0] are non-zero) yet
    # is an exact axis-aligned result: a 20x40 rect rotated 90 degrees must
    # cover the same pixels as an unrotated 40x20 rect.
    _assert_quarter_turn_pixels(
        run_headless[QuarterTurnRect](width=100, height=100)
    )
    _assert_quarter_turn_pixels(
        run_headless[SwappedRect](width=100, height=100)
    )


struct GeometryOverloads(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)

        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.draw(Rectangle((-90.0, 40.0), 20.0, 20.0))

        canvas.fill(Color.GREEN)
        canvas.draw(Circle((-30.0, 40.0), 10.0))

        canvas.stroke(Color.BLUE, thickness=3)
        canvas.draw(Line((20.0, 40.0), (40.0, 40.0)))

        canvas.disable_stroke()
        canvas.fill(Color.CYAN)
        canvas.draw(Triangle((90.0, 50.0), (80.0, 30.0), (100.0, 30.0)))

        canvas.fill(Color.MAGENTA)
        canvas.rectangle(Point(-90.0, -40.0), 20.0, 20.0)

        canvas.fill(Color.YELLOW)
        canvas.circle(Point(-30.0, -40.0), 10.0)

        canvas.stroke(Color.ORANGE, thickness=3)
        canvas.line(Point(20.0, -40.0), Point(40.0, -40.0))

        canvas.disable_stroke()
        canvas.fill(Color.LIGHT_GRAY)
        canvas.triangle(
            Point(90.0, -30.0), Point(80.0, -50.0), Point(100.0, -50.0)
        )


def test_geometry_overloads_dispatch_correctly() raises -> None:
    # These are one-line forwards, so the value is dispatch and argument
    # order — that rect(Rectangle((x, y), w, h)) centres on (x, y), not a
    # corner — not the raster.
    var m = run_headless[GeometryOverloads](width=240, height=240)
    assert_equal(m.pixel(30, 80), Color.RED)  # rect(Rectangle)
    assert_equal(m.pixel(90, 80), Color.GREEN)  # circle(Circle)
    assert_equal(m.pixel(150, 80), Color.BLUE)  # line(Line)
    assert_equal(m.pixel(210, 85), Color.CYAN)  # triangle(Triangle)
    assert_equal(m.pixel(30, 160), Color.MAGENTA)  # rect(Point, w, h)
    assert_equal(m.pixel(90, 160), Color.YELLOW)  # circle(Point, r)
    assert_equal(m.pixel(150, 160), Color.ORANGE)  # line(Point, Point)
    assert_equal(m.pixel(210, 165), Color.LIGHT_GRAY)  # triangle(Point x3)
    assert_equal(m.pixel(5, 5), Color.BLACK)


struct ToWorldRoundTrip(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        with canvas.transform(Transform(translation=Vector(10.0, 20.0))):
            var origin = canvas.to_local((10.0, 20.0))
            assert_almost_equal(origin.x, 0.0)
            assert_almost_equal(origin.y, 0.0)
            var back = canvas.to_screen((0.0, 0.0))
            assert_almost_equal(back.x, 10.0)
            assert_almost_equal(back.y, 20.0)

        with canvas.transform(
            Transform(translation=Vector(5.0, -8.0))
            @ Transform(rotation=PI / 3.0)
        ):
            var screen = canvas.to_screen((7.0, -2.0))
            var local = canvas.to_local(screen)
            assert_almost_equal(local.x, 7.0)
            assert_almost_equal(local.y, -2.0)

        # The camera is part of the trip: zoom 2 about (5, 0), then the
        # transform, and back.
        var camera = Camera((5.0, 0.0), zoom=2.0)
        canvas.camera = camera
        with canvas.transform(Transform(translation=Vector(10.0, 20.0))):
            var screen = canvas.to_screen((0.0, 0.0))
            assert_almost_equal(screen.x, 10.0)
            assert_almost_equal(screen.y, 40.0)
            var local = canvas.to_local(screen)
            assert_almost_equal(local.x, 0.0)
            assert_almost_equal(local.y, 0.0)
            var world = camera.to_world(screen)
            assert_almost_equal(world.x, 10.0)
            assert_almost_equal(world.y, 20.0)
            # The overlay suspends the camera, and the conversions with it.
            with canvas.overlay():
                var plain = canvas.to_screen((0.0, 0.0))
                assert_almost_equal(plain.x, 0.0)
                assert_almost_equal(plain.y, 0.0)


def test_to_local_and_to_screen_round_trip_through_camera_and_transform() raises -> (
    None
):
    # Asserted inline in `update` — `run_headless` hands the buffer back, not
    # the program, so there is no field the test function could read after.
    _ = run_headless[ToWorldRoundTrip](width=100, height=100)


struct ScaledToNothing(Program):
    """Everything drawn under `scale=0`, which can't be undone: a gradient
    fill, an inset shadow, and a turned rectangle among them."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        with canvas.transform(Transform(scale=0)):
            var local = canvas.to_local((10.0, 20.0))
            assert_true(isnan(local.x) and isnan(local.y))
            canvas.fill(Gradient.linear(Color.BLUE, Color.ORANGE))
            canvas.stroke(Color.WHITE, 4)
            canvas.shadow(Color.RED, offset=Vector(3, 3), blur=6)
            canvas.shadow(inset=True)
            canvas.rectangle((0, 0), 40, 30)
            canvas.circle((0, 0), 20)
            canvas.shadow(Color.RED, offset=Vector(3, 3), blur=6)
            with canvas.transform(Transform(rotation=0.5)):
                canvas.rectangle((0, 0), 40, 30)
                canvas.circle((0, 0), 20)


def _is_black(frame: Image) -> Bool:
    for y in range(frame.height()):
        for x in range(frame.width()):
            if frame.pixel(x, y) != Color.BLACK:
                return False
    return True


def test_nothing_drawn_under_a_transform_that_cant_be_undone_shows() raises -> (
    None
):
    assert_true(_is_black(run_headless[ScaledToNothing](width=100, height=100)))
    var gpu: Image
    try:
        gpu = run_headless[ScaledToNothing](
            width=100, height=100, backend=RenderBackend.GPU
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    assert_true(_is_black(gpu))


struct StrokesSquashedFlat(Program):
    """Lines and a curve under transforms that can't be undone, each with a
    blurred shadow 10 units below: a stroke keeps its thickness in pixels,
    so it still shows. A line and a curve flattened onto rows 50 and 20,
    and a round-capped line squashed to a dot on row 79: one pixel, the
    thinnest stroke, so drawn with antialiasing off, where a pixel is the
    sample."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.stroke(Color.WHITE, 4)
        canvas.stroke_cap(StrokeCap.ROUND)
        canvas.shadow(Color.RED, offset=Vector(0, -10), blur=6)
        var flat = Transform(scale_x=1, scale_y=0)
        with canvas.transform(flat):
            canvas.line((-30, 0), (30, 0))
        with canvas.transform(Transform(translation=Vector(0, 30))):
            with canvas.transform(flat):
                canvas.bezier((-30, 0), (-10, 40), (10, -40), (30, 0))
        with canvas.transform(Transform(translation=Vector(0.5, -29.5))):
            with canvas.transform(Transform(scale=0)):
                canvas.line((-30, 0), (30, 0))


def _assert_strokes_squashed_flat(frame: Image) raises:
    for row in [19, 20, 49, 50]:
        assert_equal(frame.pixel(50, row), Color.WHITE, "row " + String(row))
    var shadow = frame.pixel(50, 60)
    assert_true(shadow.red > 0 and shadow.green == 0, "the line's shadow")
    assert_true(frame.pixel(50, 79) != Color.BLACK, "the dot")


def test_strokes_under_a_transform_that_cant_be_undone_still_show() raises:
    _assert_strokes_squashed_flat(
        run_headless[StrokesSquashedFlat](
            width=100, height=100, antialiasing=Antialiasing.OFF
        )
    )
    var gpu: Image
    try:
        gpu = run_headless[StrokesSquashedFlat](
            width=100,
            height=100,
            backend=RenderBackend.GPU,
            antialiasing=Antialiasing.OFF,
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    _assert_strokes_squashed_flat(gpu)


struct ThickLineUnderNonUniformScale(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.stroke(Color.WHITE, thickness=3)
        with canvas.transform(Transform(scale_x=3.0, scale_y=1.0)):
            canvas.line((-10.0 / 3.0, 0.0), (10.0 / 3.0, 0.0))


def test_stroke_thickness_under_a_stretch_is_scaled_by_its_average() raises -> (
    None
):
    # The 2x autoscale and the 3x stretch along x scale area by 12, so a
    # 3-unit stroke is 3 * sqrt(12), about 10.4, pixels thick: rows 45..54,
    # and a little of the rows either side.
    var m = run_headless[ThickLineUnderNonUniformScale](
        width=50, height=50, frames=1, window_size=(100, 100)
    )
    for row in range(45, 55):
        assert_equal(m.pixel(50, row), Color.WHITE, "pixel 50," + String(row))
    for row in [44, 55]:
        assert_true(m.pixel(50, row).red < 128, "pixel 50," + String(row))
    assert_equal(m.pixel(50, 43), Color.BLACK)
    assert_equal(m.pixel(50, 56), Color.BLACK)


struct TurnedShapes[units: Int](Program):
    """Shapes turned by 0.3, drawn in a space scaled by `units` with every
    length divided by it, so they land in the same place whatever it is."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        var u = 1.0 / Float64(Self.units)
        canvas.background(Color.BLACK)
        canvas.fill(Color.BLUE)
        canvas.stroke(Color.WHITE, 4 * u)
        canvas.rotate(0.3)
        canvas.scale(Self.units)
        canvas.triangle((-80 * u, 30 * u), (-30 * u, 30 * u), (-55 * u, 80 * u))
        canvas.ellipse((45 * u, 50 * u), 70 * u, 40 * u)
        canvas.draw(
            Polygon(
                [
                    Point(-80 * u, -20 * u),
                    Point(-30 * u, -10 * u),
                    Point(-40 * u, 15 * u),
                    Point(-75 * u, 15 * u),
                ]
            )
        )
        canvas.rectangle((45 * u, 0), 60 * u, 30 * u, corner_radius=8 * u)
        canvas.line((-80 * u, -40 * u), (-20 * u, -40 * u))
        canvas.shadow(Color.RED, offset=Vector(0, -10 * u), blur=6 * u)
        canvas.ellipse((40 * u, -50 * u), 60 * u, 30 * u)


def _assert_same_when_scaled(backend: RenderBackend) raises:
    var plain = run_headless[TurnedShapes[1]](
        width=240, height=240, backend=backend
    )
    var scaled = run_headless[TurnedShapes[20]](
        width=240, height=240, backend=backend
    )
    var differing = 0
    for y in range(240):
        for x in range(240):
            var a = plain.pixel(x, y)
            var b = scaled.pixel(x, y)
            if (
                abs(Int(a.red) - Int(b.red)) > 32
                or abs(Int(a.green) - Int(b.green)) > 32
                or abs(Int(a.blue) - Int(b.blue)) > 32
            ):
                differing += 1
    # Rounding may move a few pixels on an edge.
    assert_true(differing < 20, String(differing) + " pixels differ")


def test_a_scale_keeps_its_strokes_curves_and_shadows_when_turned() raises:
    _assert_same_when_scaled(RenderBackend.CPU)
    try:
        _ = run_headless[TurnedShapes[1]](
            width=240, height=240, backend=RenderBackend.GPU
        )
    except e:
        print("SKIP — no GPU device:", e)
        return
    _assert_same_when_scaled(RenderBackend.GPU)


def _non_background_box(m: Image, bg: Color) -> Tuple[Int, Int, Int, Int]:
    """Bounding box of every pixel that differs from `bg` — `(x0, y0, x1, y1)`,
    inclusive. Returns `(-1, -1, -1, -1)` when nothing was rendered.

    Unlike test_text.mojo's transparent buffers, everything rendered here goes
    onto an opaque background, so ink is found by difference from the known
    background colour rather than by alpha.
    """
    var x0 = m.width()
    var y0 = m.height()
    var x1 = -1
    var y1 = -1
    for y in range(m.height()):
        for x in range(m.width()):
            if m.pixel(x, y) != bg:
                x0 = min(x0, x)
                y0 = min(y0, y)
                x1 = max(x1, x)
                y1 = max(y1, y)
    if x1 < 0:
        return (-1, -1, -1, -1)
    return (x0, y0, x1, y1)


struct TextThroughCanvas(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.text_color(Color.WHITE)
        canvas.font_size(24)
        canvas.text_alignment(Align.TOP_LEFT)
        canvas.text("Hi", (0.0, 0.0))


def test_text_renders_below_and_right_of_a_top_left_anchor() raises -> None:
    # The anchor is the buffer centre (100, 100); LEFT/TOP must put the ink
    # at or past it on both axes, the same shape test_text.mojo checks
    # against TextRenderer directly, but now through Canvas's own style and
    # transform plumbing.
    var m = run_headless[TextThroughCanvas](width=200, height=200)
    var box = _non_background_box(m, Color.BLACK)
    assert_true(box[2] >= 0, "nothing was rendered")
    assert_true(box[0] >= 100, "ink started left of the anchor")
    assert_true(box[1] >= 100, "ink started above the anchor")


comptime _UPRIGHT_TEXT = 0
comptime _TURNED_TEXT = 1
comptime _STRETCHED_TEXT = 2


struct TransformedText[transform: Int](Program):
    """ "Hi" anchored top-left at the centre, under the transform `transform`
    names."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.text_color(Color.WHITE)
        canvas.font_size(24)
        canvas.text_alignment(Align.TOP_LEFT)
        var m = Transform()
        comptime if Self.transform == _TURNED_TEXT:
            m = Transform(rotation=PI / 2.0)
        elif Self.transform == _STRETCHED_TEXT:
            m = Transform(scale_x=2.0, scale_y=1.0)
        with canvas.transform(m):
            canvas.text("Hi", (0.0, 0.0))


def test_text_turns_with_the_transform() raises -> None:
    # A quarter turn counter-clockwise: the text runs up from the anchor
    # instead of right, and its top-left anchor puts it right of the anchor
    # instead of below.
    var upright = _non_background_box(
        run_headless[TransformedText[_UPRIGHT_TEXT]](width=200, height=200),
        Color.BLACK,
    )
    var turned = _non_background_box(
        run_headless[TransformedText[_TURNED_TEXT]](width=200, height=200),
        Color.BLACK,
    )
    assert_true(turned[2] >= 0, "nothing was rendered")
    assert_true(turned[0] >= 99, "ink started left of the anchor")
    assert_true(turned[3] <= 100, "ink ended below the anchor")
    # The same box, on its side.
    var w = upright[2] - upright[0]
    var h = upright[3] - upright[1]
    assert_true(abs((turned[3] - turned[1]) - w) <= 2, "wrong length")
    assert_true(abs((turned[2] - turned[0]) - h) <= 2, "wrong height")


def test_text_stretches_with_a_non_uniform_scale() raises -> None:
    var upright = _non_background_box(
        run_headless[TransformedText[_UPRIGHT_TEXT]](width=200, height=200),
        Color.BLACK,
    )
    var stretched = _non_background_box(
        run_headless[TransformedText[_STRETCHED_TEXT]](width=200, height=200),
        Color.BLACK,
    )
    var w = upright[2] - upright[0]
    var h = upright[3] - upright[1]
    var sw = stretched[2] - stretched[0]
    assert_true(abs(sw - 2 * w) <= 4, "not twice as wide")
    assert_true(abs((stretched[3] - stretched[1]) - h) <= 3, "wrong height")


struct MeasuredText(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.text_color(Color.WHITE)
        canvas.font_size(24)
        canvas.text_alignment(Align.LEFT)
        var width = canvas.text_width("Hi")
        assert_true(width > 0, "Hi measured no width")
        # A caret after "H" sits between the two glyphs.
        assert_true(canvas.text_width("H") < width)
        assert_equal(canvas.text_width(""), 0.0)
        # World units: a doubling transform renders twice the pixels but
        # measures the same.
        with canvas.transform(Transform(scale_x=2.0, scale_y=2.0)):
            assert_almost_equal(canvas.text_width("Hi"), width, atol=0.5)
        canvas.text("Hi", (0.0, 0.0))
        # Mark where the text should end, in red, below it.
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((width, -40.0), 1.0, 10.0)


def test_text_width_matches_the_rendered_ink() raises -> None:
    # Left-aligned at the buffer centre (100, 100), the ink ends within a
    # glyph's side bearing of the measured width, marked in red below it.
    var m = run_headless[MeasuredText](
        width=200, height=200, antialiasing=Antialiasing.OFF
    )
    var red_x = -1
    for x in range(200):
        if m.pixel(x, 140) == Color.RED:
            red_x = x
            break
    assert_true(red_x > 100, "no width marker")
    var ink_right = -1
    for y in range(80, 120):
        for x in range(200):
            if m.pixel(x, y) != Color.BLACK and m.pixel(x, y) != Color.RED:
                ink_right = max(ink_right, x)
    assert_true(abs(ink_right - red_x) <= 3, "ink ends away from the width")


struct TransparentText(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.text_color(Color(255, 255, 255, 0))
        canvas.text("Hi", (0.0, 0.0))


def test_a_transparent_text_color_suppresses_text() raises -> None:
    var m = run_headless[TransparentText](width=200, height=200)
    assert_equal(_non_background_box(m, Color.BLACK)[2], -1)


struct TextBesideShape(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.RED)
        canvas.rectangle((-60.0, 0.0), 40.0, 40.0)
        canvas.text_color(Color.GREEN)
        canvas.font_size(48)
        canvas.text_alignment(Align.CENTER)
        canvas.text("Hi", (40.0, 0.0))


def test_text_color_is_independent_of_fill() raises -> None:
    # Both in one frame: the shape keeps the fill, the glyphs take the text
    # colour, so neither setting reaches the other.
    var m = run_headless[TextBesideShape](width=200, height=200)
    assert_equal(m.pixel(40, 100), Color.RED)  # inside the rectangle
    var ink_is_green = False
    for x in range(120, 190):
        for y in range(70, 130):
            var c = m.pixel(x, y)
            if c != Color.BLACK:
                assert_equal(c.red, 0)
                assert_equal(c.blue, 0)
                ink_is_green = True
    assert_true(ink_is_green, "no glyph ink was rendered")


struct SmallText(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.text_color(Color.WHITE)
        canvas.font_size(12)
        canvas.text_alignment(Align.TOP_LEFT)
        canvas.text("Hi", (0.0, 0.0))


struct BigText(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.text_color(Color.WHITE)
        canvas.font_size(48)
        canvas.text_alignment(Align.TOP_LEFT)
        canvas.text("Hi", (0.0, 0.0))


def test_font_size_grows_the_text_extent() raises -> None:
    var small = _non_background_box(
        run_headless[SmallText](width=200, height=200), Color.BLACK
    )
    var big = _non_background_box(
        run_headless[BigText](width=200, height=200), Color.BLACK
    )
    assert_true(
        (big[2] - big[0]) > (small[2] - small[0]),
        "larger font_size was not wider",
    )


struct QuitOnFrameTwo(Program):
    var frame: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.frame = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        self.frame = app.time.frame_count()
        if self.frame == 2:
            app.window.close()

        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        if self.frame == 1:
            canvas.fill(Color.RED)
        elif self.frame == 2:
            canvas.fill(Color.GREEN)
        else:
            canvas.fill(Color.BLUE)
        canvas.rectangle((0.0, 0.0), 100.0, 100.0)


def test_frame_quit_stops_the_loop() raises -> None:
    # update() quits on frame 2; run_headless checks canvas._quit before each
    # iteration, so frames 3-5 must never run. If they did, the buffer would
    # show frame 5's blue rather than frame 2's green.
    var m = run_headless[QuitOnFrameTwo](width=50, height=50, frames=5)
    assert_equal(m.pixel(25, 25), Color.GREEN)


def _takes_a_bare_canvas(mut canvas: Canvas) raises:
    """Never called — an uncalled `def` body is still type-checked, so this is
    a compile-time guard against `Canvas` ever gaining a parameter. A bare
    `Canvas` reference is what every `update` signature in the library relies
    on; see the `Canvas` docstring.
    """
    canvas.background(Color.BLACK)


struct AnimatorBlit(Program):
    """Eight 2x2 frames, frame i tinted R = i * 20, timed by the run's clock.

    `Animation`, `Animator`, and the `canvas.image` overload all
    arrive through `from create import *` alone.
    """

    var animator: Animator

    def __init__(out self, var animator: Animator):
        self.animator = animator^

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        var frames = List[Image]()
        for i in range(8):
            frames.append(Image.solid(2, 2, Color(UInt8(i * 20), 0, 0)))
        var a = Animator(Animation(frames^, 100.0))
        a.play()
        self.animator = a^

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.image(self.animator, (0.0, 0.0))


def test_animator_blits_the_current_frame() raises -> None:
    # Headless frames are a synthetic 16ms; at 100 fps a frame is held 10ms, so
    # the playhead, started in create at time zero, runs ahead of the loop:
    # frame 1 is at time zero, frame 2 (16ms) on index 1, and frame 4 (48ms,
    # 4.8 frame durations) on index 4. Same render call
    # each time, so the overload reads the live index rather than a frame
    # captured at construction.
    assert_equal(
        run_headless[AnimatorBlit](width=100, height=100, frames=2).pixel(
            50, 50
        ),
        Color(20, 0, 0),
    )
    assert_equal(
        run_headless[AnimatorBlit](width=100, height=100, frames=4).pixel(
            50, 50
        ),
        Color(80, 0, 0),
    )


struct AnimatorSized(Program):
    var animator: Animator

    def __init__(out self, var animator: Animator):
        self.animator = animator^

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        var frames = List[Image]()
        frames.append(Image.solid(2, 2, Color(255, 0, 0)))
        self.animator = Animator(Animation(frames^))

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.image(self.animator, Point(0.0, 0.0), 40, 40)


def test_animator_sized_overload_scales() raises -> None:
    # A 2x2 frame rendered at 40x40 covers the centre out to +/-20 world units.
    var m = run_headless[AnimatorSized](width=100, height=100)
    assert_equal(m.pixel(50, 50), Color.RED)
    assert_equal(m.pixel(31, 31), Color.RED)
    assert_equal(m.pixel(69, 69), Color.RED)
    assert_equal(m.pixel(29, 29), Color.BLACK)


struct AnimatorEveryOverload(Program):
    """Renders through both `canvas.image(Animator, ...)` overloads,
    each from a `Float64` tuple, an `Int` tuple, and a `Point`.

    `mojo precompile` type-checks the overloads themselves; these calls check
    that each resolves from every argument form a sketch writes. The
    assertions below double as the positioning check -- every call must land
    its frame on the same anchor its `Image` counterpart would.
    """

    var animator: Animator

    def __init__(out self, var animator: Animator):
        self.animator = animator^

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        var frames = List[Image]()
        frames.append(Image.solid(2, 2, Color(255, 0, 0)))
        self.animator = Animator(Animation(frames^))

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        # Top row: the unsized overloads, at 1:1 so the 2x2 frame covers its
        # own anchor pixel.
        canvas.image(self.animator, (-40.0, 40.0))
        canvas.image(self.animator, (-20, 40))
        canvas.image(self.animator, Point(0.0, 40.0))
        # Bottom row: the sized overloads, scaled up to 4x4.
        canvas.image(self.animator, (-40.0, -40.0), 4, 4)
        canvas.image(self.animator, (-20, -40), 4, 4)
        canvas.image(self.animator, Point(0.0, -40.0), 4, 4)


def test_every_animator_overload_renders_at_its_anchor() raises -> None:
    # World (x, y) maps to pixel (50 + x, 50 - y) at 1:1 on a 100x100 frame.
    var m = run_headless[AnimatorEveryOverload](width=100, height=100)
    assert_equal(m.pixel(10, 10), Color.RED)  # (a, (Float64, Float64))
    assert_equal(m.pixel(30, 10), Color.RED)  # (a, (Int, Int))
    assert_equal(m.pixel(50, 10), Color.RED)  # (a, Point)
    assert_equal(m.pixel(10, 90), Color.RED)  # (a, (Float64, Float64), w, h)
    assert_equal(m.pixel(30, 90), Color.RED)  # (a, (Int, Int), w, h)
    assert_equal(m.pixel(50, 90), Color.RED)  # (a, Point, w, h)
    # Between the two rows nothing was rendered.
    assert_equal(m.pixel(50, 50), Color.BLACK)


def _half_opaque() raises -> Image:
    """A 2x2 image whose left column is opaque red, its right transparent."""
    var sp = PixelBuffer(2, 2)
    for row in range(2):
        sp.set(0, row, Color(255, 0, 0, 255))
    return Image(sp^)


struct ShadowedImageEveryOverload(Program):
    """Renders through all four `canvas.image` overloads with a hard shadow
    straight down, so each overload's shadow path gets type-checked and its
    silhouette read back."""

    var image: Image
    var animator: Animator

    def __init__(out self, var image: Image, var animator: Animator):
        self.image = image^
        self.animator = animator^

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        var frames = List[Image]()
        frames.append(_half_opaque())
        self.image = _half_opaque()
        self.animator = Animator(Animation(frames^))

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        with canvas.style(
            Style(
                shadow=Color.BLUE,
                shadow_offset=Vector(0, -10),
                shadow_blur=0.0,
                shadow_enabled=True,
            )
        ):
            canvas.image(self.image, (-40, 30))
            canvas.image(self.animator, (-20, 30))
            canvas.image(self.image, (0, 30), 4, 4)
            canvas.image(self.animator, (20, 30), 4, 4)


def test_every_image_overload_casts_its_alpha_as_a_shadow() raises -> None:
    # Anchor (x, 30) lands on pixel (50 + x, 20); the shadow ten rows below.
    var m = run_headless[ShadowedImageEveryOverload](width=100, height=100)
    for x in [10, 30]:
        assert_equal(m.pixel(x - 1, 20), Color.RED)
        # Only the opaque column casts a shadow.
        assert_equal(m.pixel(x - 1, 30), Color.BLUE)
        assert_equal(m.pixel(x, 30), Color.BLACK)
    for x in [50, 70]:
        assert_equal(m.pixel(x - 2, 20), Color.RED)
        assert_equal(m.pixel(x - 2, 30), Color.BLUE)
        assert_equal(m.pixel(x - 1, 30), Color.BLUE)
        assert_equal(m.pixel(x, 30), Color.BLACK)
        assert_equal(m.pixel(x + 1, 30), Color.BLACK)


# --- canvas.save_image -------------------------------------------------------
#
# Every one of these runs a design of 200x100 into a 640x480 buffer, so the
# live frame is scaled by 3.2 and letterboxed — the export is only proving
# anything if the framebuffer it came from looks nothing like it.

comptime _IMG_1X = "/tmp/mojo_create_test_save_image_1x.png"
comptime _IMG_2X = "/tmp/mojo_create_test_save_image_2x.png"
comptime _IMG_ALPHA = "/tmp/mojo_create_test_save_image_alpha.png"


def _saved(path: String) raises -> Image:
    """Read back a file one of these programs wrote, then delete it."""
    var back = Image.load(path)
    remove(path)
    return back^


def _scene(mut canvas: Canvas):
    """A black ground with a 20x20 red square on the origin.

    In design space the square covers x in [90, 110) and y in [40, 60), so the
    export can be checked against design coordinates directly.
    """
    canvas.background(Color.BLACK)
    canvas.disable_stroke()
    canvas.fill(Color.RED)
    canvas.rectangle((0.0, 0.0), 20.0, 20.0)


struct SaveImage(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        _scene(canvas)
        canvas.save_image(_IMG_1X)


struct SaveImage2x(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        _scene(canvas)
        canvas.save_image(_IMG_2X, pixel_scale=2.0)


struct SaveImageTransparent(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        _scene(canvas)
        canvas.save_image(_IMG_ALPHA, transparent=True)


def test_save_image_writes_the_design_size() raises -> None:
    var m = run_headless[SaveImage](
        width=200, height=100, frames=1, window_size=(640, 480)
    )
    # The framebuffer it was captured from is neither that size nor bar-free.
    assert_equal(m.width(), 640)
    assert_equal(m.pixel(320, 5), Color.BLACK)
    var img = _saved(_IMG_1X)
    assert_equal(img.width(), 200)
    assert_equal(img.height(), 100)


def test_save_image_lays_out_in_design_coordinates() raises -> None:
    _ = run_headless[SaveImage](
        width=200, height=100, frames=1, window_size=(640, 480)
    )
    var img = _saved(_IMG_1X)
    assert_equal(img.pixel(100, 50), Color.RED)
    assert_equal(img.pixel(91, 41), Color.RED)
    assert_equal(img.pixel(108, 58), Color.RED)
    assert_equal(img.pixel(50, 50), Color.BLACK)


def test_save_image_has_no_letterbox_bars() raises -> None:
    _ = run_headless[SaveImage](
        width=200, height=100, frames=1, window_size=(640, 480)
    )
    var img = _saved(_IMG_1X)
    # Every corner is the program's own background, not the bar colour the
    # live frame carries at the same relative position.
    assert_equal(img.pixel(0, 0), Color.BLACK)
    assert_equal(img.pixel(199, 0), Color.BLACK)
    assert_equal(img.pixel(0, 99), Color.BLACK)
    assert_equal(img.pixel(199, 99), Color.BLACK)


def test_save_image_scales_the_whole_export() raises -> None:
    _ = run_headless[SaveImage2x](
        width=200, height=100, frames=1, window_size=(640, 480)
    )
    var img = _saved(_IMG_2X)
    assert_equal(img.width(), 400)
    assert_equal(img.height(), 200)
    # The identical layout at twice the resolution: the square now covers
    # [180, 220) x [80, 120).
    assert_equal(img.pixel(200, 100), Color.RED)
    assert_equal(img.pixel(182, 82), Color.RED)
    assert_equal(img.pixel(100, 100), Color.BLACK)


def test_save_image_can_keep_the_background_clear() raises -> None:
    _ = run_headless[SaveImageTransparent](
        width=200, height=100, frames=1, window_size=(640, 480)
    )
    var img = _saved(_IMG_ALPHA)
    assert_equal(img.pixel(100, 50), Color.RED)
    # Nothing was rendered here and the clear was dropped, so the buffer's own
    # alpha 0 survives all the way to the file.
    assert_equal(img.pixel(10, 10), Color(0, 0, 0, 0))


comptime _IMG_REGION = "/tmp/mojo_create_test_save_image_region.png"


struct SaveImageRegion[scale: Float64](Program):
    """Saves the 40x40 region centred on (10, 0) at `scale`, from x = -10
    to 30: the whole red square, from x = -10 to 10, in the region's left
    half, and black to its right."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        _scene(canvas)
        canvas.save_image(
            Rectangle((10.0, 0.0), 40.0, 40.0),
            _IMG_REGION,
            pixel_scale=Self.scale,
        )


def test_save_image_of_a_region_is_the_regions_size() raises -> None:
    _ = run_headless[SaveImageRegion[1.0]](
        width=200, height=100, frames=1, window_size=(640, 480)
    )
    var img = _saved(_IMG_REGION)
    assert_equal(img.width(), 40)
    assert_equal(img.height(), 40)
    _ = run_headless[SaveImageRegion[2.0]](
        width=200, height=100, frames=1, window_size=(640, 480)
    )
    img = _saved(_IMG_REGION)
    assert_equal(img.width(), 80)
    assert_equal(img.height(), 80)


def test_save_image_of_a_region_holds_only_the_region() raises -> None:
    _ = run_headless[SaveImageRegion[1.0]](
        width=200, height=100, frames=1, window_size=(640, 480)
    )
    var img = _saved(_IMG_REGION)
    # The square covers the region's x in [0, 20) and y in [10, 30).
    assert_equal(img.pixel(1, 20), Color.RED)
    assert_equal(img.pixel(18, 11), Color.RED)
    assert_equal(img.pixel(18, 28), Color.RED)
    assert_equal(img.pixel(30, 20), Color.BLACK)
    assert_equal(img.pixel(10, 3), Color.BLACK)


struct SaveImageRegionPastEdge[transparent: Bool](Program):
    """Fills a white rectangle twice the screen's size, then saves the
    40x20 region centred on the screen's right edge."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        with canvas.style(fill=Color.WHITE, stroke_enabled=False):
            canvas.rectangle((0.0, 0.0), 400.0, 200.0)
        canvas.save_image(
            Rectangle((canvas.right(), 0.0), 40.0, 20.0),
            _IMG_REGION,
            transparent=Self.transparent,
        )


def test_save_image_of_a_region_is_clear_past_the_screen() raises -> None:
    _ = run_headless[SaveImageRegionPastEdge[True]](
        width=200, height=100, frames=1, window_size=(640, 480)
    )
    var img = _saved(_IMG_REGION)
    assert_equal(img.pixel(5, 10), Color.WHITE)
    # The rectangle reaches past the screen, but the frame has nothing there.
    assert_equal(img.pixel(35, 10), Color(0, 0, 0, 0))


def test_save_image_of_a_region_is_black_past_the_screen() raises -> None:
    _ = run_headless[SaveImageRegionPastEdge[False]](
        width=200, height=100, frames=1, window_size=(640, 480)
    )
    var img = _saved(_IMG_REGION)
    assert_equal(img.pixel(5, 10), Color.WHITE)
    assert_equal(img.pixel(35, 10), Color.BLACK)


comptime _IMG_BEFORE = "/tmp/mojo_create_test_save_image_before.png"
comptime _IMG_AFTER = "/tmp/mojo_create_test_save_image_after.png"
comptime _IMG_KEPT = "/tmp/mojo_create_test_save_image_kept.png"


struct SaveImageMidFrame(Program):
    """Saves its frame before the red square is drawn, and again after."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.save_image(_IMG_BEFORE)
        _scene(canvas)
        canvas.save_image(_IMG_AFTER)


def test_save_image_holds_what_was_drawn_before_it() raises -> None:
    _ = run_headless[SaveImageMidFrame](
        width=200, height=100, frames=1, window_size=(640, 480)
    )
    assert_equal(_saved(_IMG_BEFORE).pixel(100, 50), Color.BLACK)
    assert_equal(_saved(_IMG_AFTER).pixel(100, 50), Color.RED)


struct SaveImageAutoclearOff(Program):
    """With the autoclear off, draws a red square on frame 1 only, then a
    green one on frame 3, which it saves."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.disable_stroke()
        if app.time.frame_count() == 1:
            canvas.disable_autoclear()
            canvas.background(Color.BLACK)
            canvas.fill(Color.RED)
            canvas.rectangle((-50.0, 0.0), 20.0, 20.0)
        elif app.time.frame_count() == 3:
            canvas.fill(Color.GREEN)
            canvas.rectangle((50.0, 0.0), 20.0, 20.0)
            canvas.save_image(_IMG_KEPT)


def test_save_image_with_the_autoclear_off_keeps_earlier_frames() raises -> (
    None
):
    _ = run_headless[SaveImageAutoclearOff](
        width=200, height=100, frames=3, window_size=(640, 480)
    )
    var img = _saved(_IMG_KEPT)
    assert_equal(img.pixel(50, 50), Color.RED)  # frame 1's, from the window
    assert_equal(img.pixel(150, 50), Color.GREEN)  # this frame's
    assert_equal(img.pixel(100, 50), Color.BLACK)


struct SaveImageFails[screenshot: Bool](Program):
    """Saves into a path that can't be written every frame, catching each
    failure, and paints green while every frame's was caught."""

    var failures: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.failures = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        comptime path = "/dev/null/capture.png"
        try:
            comptime if Self.screenshot:
                canvas.save_screenshot(path)
            else:
                canvas.save_image(path)
        except e:
            if "cannot write the PNG (not a directory)" in String(e):
                self.failures += 1
        var caught = self.failures == app.time.frame_count()
        canvas.background(Color.GREEN if caught else Color.RED)


def test_save_image_raises_where_it_is_called() raises -> None:
    # The run reaches its last frame: the failures never reach present.
    var m = run_headless[SaveImageFails[False]](width=40, height=40, frames=3)
    assert_equal(m.pixel(20, 20), Color.GREEN)


def test_save_screenshot_raises_where_it_is_called() raises -> None:
    var m = run_headless[SaveImageFails[True]](width=40, height=40, frames=3)
    assert_equal(m.pixel(20, 20), Color.GREEN)


comptime _SHOT = "/tmp/mojo_create_test_save_screenshot.png"
comptime _BOTH_SHOT = "/tmp/mojo_create_test_save_both_shot.png"
comptime _BOTH_IMG = "/tmp/mojo_create_test_save_both_image.png"


struct SaveScreenshot(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        _scene(canvas)
        canvas.save_screenshot(_SHOT)


struct SaveBoth(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        _scene(canvas)
        canvas.save_screenshot(_BOTH_SHOT)
        canvas.save_image(_BOTH_IMG)


def test_save_screenshot_writes_the_framebuffer_resolution() raises -> None:
    _ = run_headless[SaveScreenshot](
        width=200, height=100, frames=1, window_size=(640, 480)
    )
    var shot = _saved(_SHOT)
    assert_equal(shot.width(), 640)
    assert_equal(shot.height(), 480)


def test_save_screenshot_keeps_the_letterbox_bars() raises -> None:
    # The exact complement of the save_image assertion: same frame, and the
    # corner that is the program's background there is bar here.
    _ = run_headless[SaveScreenshot](
        width=200, height=100, frames=1, window_size=(640, 480)
    )
    var shot = _saved(_SHOT)
    assert_equal(shot.pixel(320, 5), Color.BLACK)
    assert_equal(shot.pixel(320, 474), Color.BLACK)
    # The design area sits in the middle, scaled by 3.2 rather than 1:1.
    assert_equal(shot.pixel(320, 240), Color.RED)


comptime _SHOT_BEFORE = "/tmp/mojo_create_test_save_screenshot_before.png"
comptime _SHOT_BARS = "/tmp/mojo_create_test_save_screenshot_bars.png"


struct SaveScreenshotMidFrame(Program):
    """Takes a screenshot before the red square is drawn."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.save_screenshot(_SHOT_BEFORE)
        _scene(canvas)


def test_save_screenshot_holds_what_was_drawn_before_it() raises -> None:
    _ = run_headless[SaveScreenshotMidFrame](
        width=200, height=100, frames=1, window_size=(640, 480)
    )
    assert_equal(_saved(_SHOT_BEFORE).pixel(320, 240), Color.BLACK)


struct SaveScreenshotBlueBars(Program):
    """Colours the letterbox blue, and takes a screenshot on frame 2."""

    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        app.window.set_letterbox_color(Color.BLUE)
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        _scene(canvas)
        if app.time.frame_count() == 2:
            canvas.save_screenshot(_SHOT_BARS)


def test_save_screenshot_paints_the_bars_in_the_letterbox_colour() raises:
    _ = run_headless[SaveScreenshotBlueBars](
        width=200, height=100, frames=2, window_size=(640, 480)
    )
    var shot = _saved(_SHOT_BARS)
    assert_equal(shot.pixel(320, 5), Color.BLUE)
    assert_equal(shot.pixel(320, 474), Color.BLUE)
    assert_equal(shot.pixel(320, 100), Color.BLACK)  # the background


def test_both_captures_can_be_saved_in_one_frame() raises -> None:
    _ = run_headless[SaveBoth](
        width=200, height=100, frames=1, window_size=(640, 480)
    )
    var shot = _saved(_BOTH_SHOT)
    var img = _saved(_BOTH_IMG)
    assert_equal(shot.width(), 640)
    assert_equal(img.width(), 200)


def _fresh_canvas() raises -> Canvas:
    var app = App()
    var state = _PersistentCanvasState()
    app.window._set_viewport(state, 100, 100)
    return app._new_canvas(state^)


comptime _SKY = Gradient.linear(Color.BLUE, Color.ORANGE)


def test_style_calls_take_a_role_from_the_scheme() raises -> None:
    var canvas = _fresh_canvas()
    var colors = canvas.color_scheme()
    canvas.disable_fill()
    canvas.disable_stroke()
    canvas.fill(ColorRole.PRIMARY)
    canvas.stroke(ColorRole.OUTLINE, 2)
    canvas.text_color(ColorRole.ON_SURFACE)
    canvas.tint(ColorRole.SECONDARY)
    canvas.shadow(ColorRole.OUTLINE)
    assert_true(canvas._style.fill_enabled)
    assert_equal(canvas._style.fill_color, colors.primary)
    assert_true(canvas._style.stroke_enabled)
    assert_equal(canvas._style.stroke_color, colors.outline)
    assert_equal(canvas._style.stroke_thickness, 2.0)
    assert_equal(canvas._style.text_color, colors.on_surface)
    assert_equal(canvas._style.tint, colors.secondary)
    assert_true(canvas._style.shadow_enabled)
    assert_equal(canvas._style.shadow_color, colors.outline)


def test_a_role_follows_the_colour_scheme() raises -> None:
    var canvas = _fresh_canvas()
    var light = ColorScheme.dark()
    var dark = ColorScheme.light()
    assert_true(light.primary != dark.primary)
    canvas.set_color_scheme(light)
    canvas.fill(ColorRole.PRIMARY)
    canvas.stroke(ColorRole.OUTLINE)
    canvas.text_color(ColorRole.ON_SURFACE)
    canvas.tint(ColorRole.SECONDARY)
    canvas.shadow(ColorRole.OUTLINE)
    canvas.set_color_scheme(dark)
    assert_equal(canvas._style.fill_color, dark.primary)
    assert_equal(canvas._style.stroke_color, dark.outline)
    assert_equal(canvas._style.text_color, dark.on_surface)
    assert_equal(canvas._style.tint, dark.secondary)
    assert_equal(canvas._style.shadow_color, dark.outline)


def test_a_colour_replaces_the_role_before_it() raises -> None:
    var canvas = _fresh_canvas()
    canvas.fill(ColorRole.PRIMARY)
    canvas.fill(Color.RED)
    canvas.stroke(ColorRole.OUTLINE)
    canvas.stroke(Color.BLUE)
    canvas.set_color_scheme(ColorScheme.light())
    assert_equal(canvas._style.fill_color, Color.RED)
    assert_equal(canvas._style.stroke_color, Color.BLUE)


def test_a_style_block_restores_a_role_in_the_scheme_it_ends_in() raises -> (
    None
):
    var canvas = _fresh_canvas()
    var dark = ColorScheme.light()
    canvas.fill(ColorRole.PRIMARY)
    with canvas.style(fill=Color.RED):
        canvas.set_color_scheme(dark)
    assert_equal(canvas._style.fill_color, dark.primary)


def test_a_role_set_by_a_style_block_follows_the_scheme() raises -> None:
    var canvas = _fresh_canvas()
    var dark = ColorScheme.light()
    with canvas.style(Style(fill=ColorRole.PRIMARY, tint=ColorRole.SECONDARY)):
        canvas.set_color_scheme(dark)
        assert_equal(canvas._style.fill_color, dark.primary)
        assert_equal(canvas._style.tint, dark.secondary)


def test_a_look_the_library_resolved_keeps_its_colours() raises -> None:
    var canvas = _fresh_canvas()
    var look = Style(fill=ColorRole.PRIMARY)._resolved(ColorScheme.dark())
    look.fill_color = Color.RED  # adjusted, as a widget's faded look is
    with canvas._with_style(look):
        with canvas.style(stroke=Color.BLUE):
            pass
        canvas.set_color_scheme(ColorScheme.light())
        assert_equal(canvas._style.fill_color, Color.RED)


def test_enable_fill_brings_back_the_colour_set_before() raises -> None:
    var canvas = _fresh_canvas()
    canvas.fill(Color.RED)
    canvas.disable_fill()
    assert_false(canvas._style.fill_enabled)
    canvas.enable_fill()
    assert_true(canvas._style.fill_enabled)
    assert_equal(canvas._style.fill_color, Color.RED)


def test_fill_after_disable_fill_fills_again() raises -> None:
    var canvas = _fresh_canvas()
    canvas.disable_fill()
    canvas.fill(Color.GREEN)
    assert_true(canvas._style.fill_enabled)
    assert_equal(canvas._style.fill_color, Color.GREEN)


def test_stroke_thickness_alone_switches_it_on_and_keeps_the_colour() raises -> (
    None
):
    var canvas = _fresh_canvas()
    canvas.stroke(Color.BLUE, 2)
    canvas.disable_stroke()
    canvas.stroke(thickness=3)
    assert_true(canvas._style.stroke_enabled)
    assert_equal(canvas._style.stroke_color, Color.BLUE)
    assert_equal(canvas._style.stroke_thickness, 3.0)


def test_enable_stroke_brings_back_the_same_stroke() raises -> None:
    var canvas = _fresh_canvas()
    canvas.stroke(Color.BLUE, 5)
    canvas.disable_stroke()
    assert_false(canvas._style.stroke_enabled)
    canvas.enable_stroke()
    assert_true(canvas._style.stroke_enabled)
    assert_equal(canvas._style.stroke_color, Color.BLUE)
    assert_equal(canvas._style.stroke_thickness, 5.0)


def test_a_switch_named_after_its_keyword_takes_a_condition() raises -> None:
    var canvas = _fresh_canvas()
    canvas.fill(Color.RED)
    canvas.fill_enabled(False)
    assert_false(canvas._style.fill_enabled)
    canvas.fill_enabled(True)
    assert_true(canvas._style.fill_enabled)
    assert_equal(canvas._style.fill_color, Color.RED)  # kept while off
    canvas.stroke_enabled(False)
    assert_false(canvas._style.stroke_enabled)
    canvas.shadow_enabled(True)
    assert_true(canvas._style.shadow_enabled)
    canvas.italic(True)
    assert_true(canvas._style.italic)
    canvas.italic(False)
    assert_false(canvas._style.italic)


def test_enable_shadow_brings_back_the_same_shadow() raises -> None:
    var canvas = _fresh_canvas()
    canvas.shadow(Color.RED, offset=Vector(6, -6), blur=3, spread=2)
    canvas.disable_shadow()
    assert_false(canvas._style.shadow_enabled)
    canvas.enable_shadow()
    assert_true(canvas._style.shadow_enabled)
    assert_equal(canvas._style.shadow_color, Color.RED)
    assert_equal(canvas._style.shadow_offset, Vector(6, -6))
    assert_equal(canvas._style.shadow_blur, 3.0)
    assert_equal(canvas._style.shadow_spread, 2.0)


def test_follows_transform_switches_the_shadow_on_and_is_kept() raises -> None:
    var canvas = _fresh_canvas()
    canvas.shadow(follows_transform=True)
    assert_true(canvas._style.shadow_enabled)
    assert_true(canvas._style.shadow_follows_transform)
    canvas.shadow(blur=5)
    assert_true(canvas._style.shadow_follows_transform)
    with canvas.style(shadow_follows_transform=False, shadow_enabled=False):
        assert_false(canvas._style.shadow_follows_transform)
        assert_false(canvas._style.shadow_enabled)
    assert_true(canvas._style.shadow_follows_transform)


def test_fill_gradient_switches_the_fill_on() raises -> None:
    var canvas = _fresh_canvas()
    canvas.fill(_SKY)
    assert_true(canvas._style.fill_enabled)
    assert_equal(canvas._style._fill_gradient().value(), _SKY)


def test_fill_color_clears_the_gradient() raises -> None:
    var canvas = _fresh_canvas()
    canvas.fill(_SKY)
    canvas.fill(Color.RED)
    assert_false(Bool(canvas._style.fill_source))
    assert_equal(canvas._style.fill_color, Color.RED)


def test_disabling_and_enabling_the_fill_keeps_the_gradient() raises -> None:
    var canvas = _fresh_canvas()
    canvas.fill(Color.RED)
    canvas.fill(_SKY)
    canvas.disable_fill()
    canvas.enable_fill()
    assert_equal(canvas._style._fill_gradient().value(), _SKY)
    assert_equal(canvas._style.fill_color, Color.RED)


def test_fill_keyword_paints_a_gradient() raises -> None:
    var canvas = _fresh_canvas()
    canvas.fill(Color.RED)
    with canvas.style(fill=_SKY):
        assert_equal(canvas._style._fill_gradient().value(), _SKY)
        assert_equal(canvas._style.fill_color, Color.RED)
        assert_true(canvas._style.fill_enabled)
    assert_false(Bool(canvas._style.fill_source))
    with canvas.style(fill=_SKY, fill_enabled=False):
        assert_false(canvas._style.fill_enabled)


struct GradientFills(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(_SKY)
        canvas.rectangle((-25, 0), 20, 20)
        with canvas.style(fill=_SKY):
            canvas.rectangle((25, 0), 20, 20)


def test_gradient_fills_render_through_every_overload() raises -> None:
    var m = run_headless[GradientFills](width=100, height=100)
    assert_true(m.pixel(25, 50) != Color.BLACK)
    assert_true(m.pixel(75, 50) != Color.BLACK)


def test_float_size_keywords_take_integer_literals() raises -> None:
    """`thickness`, `font_size`, and `opacity` are Float64 keywords that a
    bare integer still reaches."""
    var canvas = Canvas(10, 10)
    canvas.stroke(thickness=2)
    assert_equal(canvas._style.stroke_thickness, 2.0)
    canvas.stroke(Color.RED, 1.5)
    assert_equal(canvas._style.stroke_thickness, 1.5)
    canvas.font_size(12.5)
    assert_equal(canvas._style.font_size, 12.5)
    with canvas.style(stroke_thickness=3, font_size=20, opacity=1):
        assert_equal(canvas._style.stroke_thickness, 3.0)
        assert_equal(canvas._style.font_size, 20.0)
        assert_equal(canvas._style.opacity, 1.0)
    assert_equal(canvas._style.stroke_thickness, 1.5)


def test_stroke_alignment_is_set_and_scoped() raises -> None:
    var canvas = Canvas(10, 10)
    assert_equal(canvas._style.stroke_alignment, StrokeAlign.INSIDE)
    canvas.stroke_alignment(StrokeAlign.OUTSIDE)
    assert_equal(canvas._style.stroke_alignment, StrokeAlign.OUTSIDE)
    with canvas.style(stroke_alignment=StrokeAlign.CENTER):
        assert_equal(canvas._style.stroke_alignment, StrokeAlign.CENTER)
    assert_equal(canvas._style.stroke_alignment, StrokeAlign.OUTSIDE)
    with canvas.style(stroke_thickness=2):
        assert_equal(canvas._style.stroke_alignment, StrokeAlign.OUTSIDE)


def test_stroke_join_is_set_and_scoped() raises -> None:
    var canvas = Canvas(10, 10)
    assert_equal(canvas._style.stroke_join, StrokeJoin.MITER)
    canvas.stroke_join(StrokeJoin.ROUND)
    assert_equal(canvas._style.stroke_join, StrokeJoin.ROUND)
    with canvas.style(stroke_join=StrokeJoin.BEVEL):
        assert_equal(canvas._style.stroke_join, StrokeJoin.BEVEL)
    assert_equal(canvas._style.stroke_join, StrokeJoin.ROUND)


def test_stroke_cap_is_set_and_scoped() raises -> None:
    var canvas = Canvas(10, 10)
    assert_equal(canvas._style.stroke_cap, StrokeCap.FLAT)
    canvas.stroke_cap(StrokeCap.ROUND)
    assert_equal(canvas._style.stroke_cap, StrokeCap.ROUND)
    with canvas.style(stroke_cap=StrokeCap.SQUARE):
        assert_equal(canvas._style.stroke_cap, StrokeCap.SQUARE)
    assert_equal(canvas._style.stroke_cap, StrokeCap.ROUND)
    with canvas.style(stroke_thickness=2):
        assert_equal(canvas._style.stroke_cap, StrokeCap.ROUND)


def _capped_line(cap: StrokeCap) raises -> Canvas:
    # A 20-thick line from x = -20 to 20: past its ends lies only its cap.
    var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
    canvas.stroke(Color.WHITE, 20)
    canvas.stroke_cap(cap)
    canvas.line((-20, 0), (20, 0))
    return canvas^


def test_a_round_cap_paints_past_the_end_but_not_its_corner() raises -> None:
    var canvas = _capped_line(StrokeCap.ROUND)
    assert_equal(canvas.color_at((29, 0)), Color.WHITE)
    assert_equal(canvas.color_at((-30, 0)), Color.WHITE)
    assert_equal(canvas.color_at((28, 8)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((31, 0)), Color.TRANSPARENT)


def test_a_square_cap_paints_past_the_end_to_its_corner() raises -> None:
    var canvas = _capped_line(StrokeCap.SQUARE)
    assert_equal(canvas.color_at((29, 0)), Color.WHITE)
    assert_equal(canvas.color_at((28, 8)), Color.WHITE)
    assert_equal(canvas.color_at((-29, -9)), Color.WHITE)
    assert_equal(canvas.color_at((31, 0)), Color.TRANSPARENT)


def test_a_butt_cap_ends_at_the_end_point() raises -> None:
    var canvas = _capped_line(StrokeCap.FLAT)
    assert_equal(canvas.color_at((19, 0)), Color.WHITE)
    assert_equal(canvas.color_at((21, 0)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((28, 8)), Color.TRANSPARENT)


def test_a_round_capped_line_of_no_length_is_a_dot() raises -> None:
    var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
    canvas.stroke(Color.WHITE, 20)
    canvas.stroke_cap(StrokeCap.ROUND)
    canvas.line((0, 0), (0, 0))
    assert_equal(canvas.color_at((0, 0)), Color.WHITE)
    assert_equal(canvas.color_at((0, 9)), Color.WHITE)
    assert_equal(canvas.color_at((8, 8)), Color.TRANSPARENT)


def _dotted(cap: StrokeCap) raises -> Canvas:
    var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
    canvas.stroke(Color.WHITE, 20)
    canvas.stroke_cap(cap)
    canvas.stroke_dash(StrokeDash.DASHED)
    canvas.point((0, 0))
    return canvas^


def test_a_point_is_a_round_dot_under_a_butt_cap() raises -> None:
    var canvas = _dotted(StrokeCap.FLAT)
    assert_equal(canvas.color_at((0, 0)), Color.WHITE)
    assert_equal(canvas.color_at((0, 9)), Color.WHITE)
    assert_equal(canvas.color_at((8, 8)), Color.TRANSPARENT)
    assert_equal(canvas.color_at((11, 0)), Color.TRANSPARENT)


def test_a_point_is_square_under_a_square_cap() raises -> None:
    var canvas = _dotted(StrokeCap.SQUARE)
    assert_equal(canvas.color_at((8, 8)), Color.WHITE)
    assert_equal(canvas.color_at((11, 0)), Color.TRANSPARENT)


def test_a_point_keeps_the_cap_and_dash_it_was_drawn_with() raises -> None:
    var canvas = _dotted(StrokeCap.FLAT)
    assert_equal(canvas._style.stroke_cap, StrokeCap.FLAT)
    assert_equal(canvas._style.stroke_dash, StrokeDash.DASHED)


def test_a_point_draws_nothing_without_a_stroke() raises -> None:
    var canvas = Canvas(100, 100, antialiasing=Antialiasing.OFF)
    canvas.stroke(Color.WHITE, 20)
    canvas.disable_stroke()
    canvas.point((0, 0))
    assert_equal(canvas.color_at((0, 0)), Color.TRANSPARENT)


def test_image_draws_at_a_fractional_size() raises -> None:
    var canvas = Canvas(10, 10, antialiasing=Antialiasing.OFF)
    var dot = Image.solid(1, 1, Color.RED)
    canvas.image(dot, (0, 0), 2.5, 2.5)
    assert_equal(canvas.color_at((0.0, 0.0)), Color.RED)
    assert_equal(canvas.color_at((3.0, 0.0)), Color.TRANSPARENT)


def test_image_still_takes_whole_unit_sizes() raises -> None:
    var canvas = Canvas(10, 10, antialiasing=Antialiasing.OFF)
    var dot = Image.solid(1, 1, Color.RED)
    canvas.image(dot, (0, 0), canvas.width(), canvas.height())
    assert_equal(canvas.color_at((4.0, -4.0)), Color.RED)


# A turned `Rectangle` draws as the upright one under `canvas.transform`
# turning about its centre: rounding and stroke turn with it.
struct TurnedRectangle[how: Int](Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.fill(Color.YELLOW)
        canvas.stroke(Color.RED, thickness=3)
        var at = Point(10.0, -5.0)
        comptime if Self.how == 0:
            with canvas.transform(
                Transform(translation=Vector(at))
                @ Transform(rotation=0.6)
                @ Transform(translation=-Vector(at))
            ):
                canvas.rectangle(at, 50.0, 20.0, corner_radius=6)
        elif Self.how == 1:
            canvas.draw(
                Rectangle(at, 50.0, 20.0, corner_radius=6, rotation=0.6)
            )
        else:
            canvas.rectangle(at, 50.0, 20.0, corner_radius=6, rotation=0.6)


def _assert_same_pixels(a: Image, b: Image) raises:
    for y in range(a.height()):
        for x in range(a.width()):
            assert_equal(
                a.pixel(x, y), b.pixel(x, y), String(x) + ", " + String(y)
            )


def test_turned_rectangle_draws_as_the_upright_one_turned() raises -> None:
    var expected = run_headless[TurnedRectangle[0]](width=100, height=100)
    _assert_same_pixels(
        run_headless[TurnedRectangle[1]](width=100, height=100), expected
    )
    _assert_same_pixels(
        run_headless[TurnedRectangle[2]](width=100, height=100), expected
    )
    assert_equal(expected.pixel(60, 55), Color.YELLOW)


struct TurnedClip(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.disable_stroke()
        canvas.fill(Color.GREEN)
        # A 60 by 10 bar stood on end: only a 10 wide, 60 tall strip shows.
        with canvas.clip(Rectangle((0.0, 0.0), 60.0, 10.0, rotation=PI / 2.0)):
            canvas.rectangle((0.0, 0.0), 100.0, 100.0)


def test_turned_rectangle_clips_as_turned() raises -> None:
    var m = run_headless[TurnedClip](
        width=100, height=100, antialiasing=Antialiasing.OFF
    )
    assert_equal(m.pixel(50, 25), Color.GREEN)
    assert_equal(m.pixel(50, 75), Color.GREEN)
    assert_equal(m.pixel(30, 50), Color.BLACK)
    assert_equal(m.pixel(70, 50), Color.BLACK)


def _assert_screen(canvas: Canvas, local: Point, x: Float64, y: Float64) raises:
    var screen = canvas.to_screen(local)
    assert_almost_equal(screen.x, x, atol=1e-9)
    assert_almost_equal(screen.y, y, atol=1e-9)
    var back = canvas.to_local(screen)
    assert_almost_equal(back.x, local.x, atol=1e-9)
    assert_almost_equal(back.y, local.y, atol=1e-9)


struct TransformCalls(Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        # A plain call holds for what is drawn after it.
        canvas.translate(Vector(10, 0))
        _assert_screen(canvas, (0, 0), 10, 0)
        # Processing's order: the turn happens about the point moved to.
        canvas.rotate(PI / 2)
        _assert_screen(canvas, (1, 0), 10, 1)
        # A bare guard keeps the transform, and undoes calls inside it.
        with canvas.transform():
            _assert_screen(canvas, (1, 0), 10, 1)
            canvas.scale(2)
            _assert_screen(canvas, (1, 0), 10, 2)
            canvas.scale(1, 3)
            _assert_screen(canvas, (0, 1), 4, 0)
        _assert_screen(canvas, (1, 0), 10, 1)
        # A guard with a transform applies it inside the current one.
        with canvas.transform(Transform(translation=Vector(5, 0))):
            _assert_screen(canvas, (0, 0), 10, 5)
        _assert_screen(canvas, (0, 0), 10, 0)
        # An overlay suspends the calls and restores them.
        with canvas.overlay():
            _assert_screen(canvas, (1, 0), 1, 0)
            canvas.translate(Vector(50, 50))
        _assert_screen(canvas, (1, 0), 10, 1)


def test_transform_calls_compose_and_guards_restore() raises -> None:
    # Asserted inline in `update`, as `ToWorldRoundTrip` is.
    _ = run_headless[TransformCalls](width=100, height=100, frames=2)


comptime _BY_CALLS = 0
comptime _BY_MATRIX = 1
comptime _BY_TRANSFORM = 2


struct TurnedSquare[way: Int](Program):
    var _unused: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self._unused = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        canvas.background(Color.BLACK)
        canvas.fill(Color.WHITE)
        comptime if Self.way == _BY_CALLS:
            canvas.translate(Vector(15, -5))
            canvas.rotate(0.5)
            canvas.scale(1.5, 0.75)
            canvas.rectangle((0, 0), 30, 20)
        elif Self.way == _BY_MATRIX:
            with canvas.transform(
                Transform(translation=Vector(15, -5))
                @ Transform(rotation=0.5)
                @ Transform(scale_x=1.5, scale_y=0.75)
            ):
                canvas.rectangle((0, 0), 30, 20)
        else:
            with canvas.transform(
                Transform(
                    translation=Vector(15, -5),
                    rotation=0.5,
                    scale_x=1.5,
                    scale_y=0.75,
                )
            ):
                canvas.rectangle((0, 0), 30, 20)


def test_transform_calls_draw_what_a_matrix_draws() raises -> None:
    var by_matrix = run_headless[TurnedSquare[_BY_MATRIX]](
        width=100, height=100
    )
    assert_equal(by_matrix.pixel(65, 55), Color.WHITE)  # the square's centre
    _assert_same_pixels(
        run_headless[TurnedSquare[_BY_CALLS]](width=100, height=100), by_matrix
    )
    _assert_same_pixels(
        run_headless[TurnedSquare[_BY_TRANSFORM]](width=100, height=100),
        by_matrix,
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
