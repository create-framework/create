"""A `RenderCommand`'s shadow, as another `RenderCommand`.

Both replays paint an outer shadow by rendering the command this builds
before the command itself, so what a shadow *is* (where it lands, which
silhouette it takes, how spread grows it) is decided once, here, and the CPU
and GPU paths cannot drift on it.

**One layer.** A shadow is a single silhouette in `shadow_color`, never a
fill-shadow plus a stroke-shadow: those overlap along the stroke, and a
translucent shadow colour would darken the overlap twice. With the fill
visible the silhouette is the whole shape out to the stroke's outer edge;
with only the stroke visible it is the ring.

**Growing a shape by `d`** (the stroke's outward extent plus spread) moves
every edge out by `d` and turns every sharp corner by the stroke join, as a
stroke's edge is turned (`grow_region`): a mitre keeps it sharp, a round
join rounds it by `d` about the original vertex, and a rounded corner's
radius grows by `d`. A round corner is a larger `corner_radius` on the grown
rectangle or triangle; a bevelled one is the polygon through its corners.
A sector or polygon carries the growth itself (its `grow`), and
`sector_quads` or `polygon_quads` tiles it exactly.

**Blur** is a Gaussian of standard deviation `sigma = shadow_blur / 2`, as in
CSS, evaluated analytically per pixel rather than by blurring an image: the
coverage functions at the bottom of this file give the blurred silhouette's
alpha at a point from its distances to the silhouette's edges. They are
spelled out again in the GPU shader, so keep the two in step.
"""

from std.math import abs, asin, exp, log, max, min, sqrt

from create.math.vector import Vector
from create.math.transform import Transform
from create.math.point import Point

from ._command import (
    CirclePayload,
    CurvesPayload,
    ImagePayload,
    LinePayload,
    PolygonPayload,
    RectPayload,
    RenderCommand,
    SectorPayload,
    TextPayload,
    TrianglePayload,
    _GEOM_SLOTS,
    _grow_triangle,
    grow_region,
)
from create.geometry._fillet import rect_corner_radius
from create.color.color import Color
from ._blur import PlacedMask, blur_source_box
from ._image_mapping import image_mapping, upright, upright_rect
from ._pixel_box import PixelBox
from ._raster import blit_image, blit_image_mapped
from ._surface import MemorySurface, PlacedSurface
from ._transform import stroke_thickness_px, pixel_scale
from .stroke_align import StrokeAlign
from .stroke_cap import StrokeCap


def casts_outer_shadow(c: RenderCommand) -> Bool:
    """Whether `c` paints an outer shadow before itself.

    Only render calls cast one (never a clear or the letterbox), and only
    when they paint something a silhouette could be taken from.
    """
    if not c.paint._shadow_visible() or c.paint.shadow_inset:
        return False
    if c.is_region():
        return c.paint._fill_visible() or c.paint._stroke_visible()
    if c.payload.isa[LinePayload]() or c.payload.isa[CurvesPayload]():
        return _strokes_something(c)
    if c.payload.isa[TextPayload]():
        return c.payload[TextPayload].style[].text_color.alpha > 0
    return c.payload.isa[ImagePayload]()


def casts_inset_shadow(c: RenderCommand) -> Bool:
    """Whether `c` paints an inset shadow over itself.

    A shape with an interior takes one whether or not its fill is visible,
    as in CSS: the shadow is inside the shape, not on it. A line's or a
    curve's inside is its stroke, text's its letters, and an image's its
    opaque pixels.
    """
    if not c.paint._shadow_visible() or not c.paint.shadow_inset:
        return False
    if c.payload.isa[LinePayload]() or c.payload.isa[CurvesPayload]():
        return _strokes_something(c)
    if c.payload.isa[TextPayload]():
        return c.payload[TextPayload].style[].text_color.alpha > 0
    return c.is_region() or c.payload.isa[ImagePayload]()


def _strokes_something(c: RenderCommand) -> Bool:
    """Whether the line or curve `c` paints anything: its stroke, when it is
    visible, unless `c` is a flat-capped line of no length."""
    if c.payload.isa[LinePayload]():
        ref line = c.payload[LinePayload]
        if c.paint.stroke_cap == StrokeCap.FLAT and line.start == line.end:
            return False
    return c.paint._stroke_visible()


def insets_analytically(c: RenderCommand) -> Bool:
    """Whether `c`'s inset shadow is evaluated per pixel from its equations
    (`InsetRegion`) rather than rasterised from its pieces (see
    `_inset.mojo`): a rectangle or a circle, whose interior and silhouette
    are exact boxes."""
    return c.payload.isa[RectPayload]() or c.payload.isa[CirclePayload]()


def shadow_transform(c: RenderCommand, scale: Float64) -> Transform:
    """`c.transform` moved by the shadow offset.

    Screen-fixed by default: the offset becomes a device translation composed
    *after* the transform, so a rotating shape keeps its shadow falling the
    same way: only its length follows the pixel scale (autoscale, camera
    zoom). Device rows run downwards, hence `-oy`. With
    `shadow_follows_transform` the offset is local, composed *before* the
    transform, and turns with the shape.
    """
    var o = c.paint.shadow_offset
    if c.paint.shadow_follows_transform:
        return c.transform @ Transform(translation=Vector(o.x, o.y))
    var sf = pixel_scale(c.transform, scale)
    return Transform(translation=Vector(o.x * sf, -o.y * sf)) @ c.transform


def shadow_blur_px(c: RenderCommand, m: Transform, scale: Float64) -> Int:
    """`c`'s shadow blur in whole device pixels under `m`, the shadow
    command's full transform: 0 for a hard shadow. Both replays round it
    here, so they agree on when a shadow is hard and which cached mask a
    soft one uses."""
    return Int(c.paint.shadow_blur * pixel_scale(m, scale) + 0.5)


def shadow_command(c: RenderCommand, scale: Float64) -> RenderCommand:
    """The hard silhouette `c` casts, ready to replay before `c`.

    Assumes `casts_outer_shadow(c)`. Blur is carried along in the style for
    the replays that soften it; the geometry here is the unblurred shape.
    Spread is in world units, like the stroke thickness, and widens a
    stroke by twice itself, one spread either side.
    """
    var s = c.copy()
    s.transform = shadow_transform(c, scale)
    s.paint.shadow_enabled = False
    # `c` is already aligned; its silhouette must not move out again.
    s.paint.stroke_alignment = StrokeAlign.INSIDE
    # A shadow is one colour: the fill's gradient, image, or shader stays with
    # the shape.
    s.paint.fill_source = None
    var color = c.paint.shadow_color
    var spread = c.paint.shadow_spread

    if c.payload.isa[TextPayload]():
        s.payload[TextPayload].recolor(color)
        return s^
    if c.payload.isa[ImagePayload]():
        s.paint.fill_color = color
        s.payload[ImagePayload].silhouette = True
        return s^

    var ring = (
        not c.paint._fill_visible()
        or c.payload.isa[LinePayload]()
        or c.payload.isa[CurvesPayload]()
    )
    if ring:
        # The stroke alone, dilated by `spread` on both sides.
        s.paint.fill_enabled = False
        s.paint.stroke_color = color
        s.paint.stroke_enabled = True
        s.paint.stroke_thickness = max(
            c.paint.stroke_thickness + 2.0 * spread, 0.0
        )
        # A triangle's ring is its stroke thickened, in place.
        grow_region(s, spread, grow_triangle=False)
        return s^

    s.paint.fill_color = color
    s.paint.fill_enabled = True
    s.paint.stroke_enabled = False
    # Every region's stroke is an inset ring (an aligned one of the grown
    # shape), so the fill's edge is already the outer edge.
    grow_region(s, spread)
    return s^


def image_layer[
    so: Origin
](
    c: RenderCommand,
    m: Transform,
    src: Pointer[UInt8, so],
    within: PixelBox,
    grid: Int = 1,
    silhouette: Optional[Color] = None,
) -> PlacedSurface:
    """The image command `c`, its pixels at `src`, drawn on its own onto
    transparent pixels where `m` places them, cut to `within`: blitted as
    `CpuReplay._image` blits it, in its tint or as a `silhouette` of one
    colour, its edge under a turn antialiased on a `grid` x `grid` of samples a
    pixel."""
    ref image = c.payload[ImagePayload]
    if upright(m):
        var r = upright_rect(
            m, image.center.x, image.center.y, image.w, image.h
        )
        var box = PixelBox(r.x, r.y, r.x + r.width, r.y + r.height).clipped(
            within
        )
        if box.is_empty():
            return PlacedSurface.empty()
        var scratch = MemorySurface(box.width(), box.height())
        blit_image(
            scratch.surface(),
            src,
            image.image_w,
            image.image_h,
            r.x - box.x0,
            r.y - box.y0,
            r.width,
            r.height,
            silhouette,
            image.tint,
            image.scaling,
        )
        return PlacedSurface(scratch^, box.x0, box.y0)
    var mapping = image_mapping(
        m,
        image.center.x,
        image.center.y,
        image.w,
        image.h,
        image.image_w,
        image.image_h,
    )
    var box = PixelBox(mapping.x0, mapping.y0, mapping.x1, mapping.y1).clipped(
        within
    )
    if box.is_empty():
        return PlacedSurface.empty()
    var scratch = MemorySurface(box.width(), box.height())
    blit_image_mapped(
        scratch.surface(),
        src,
        image.image_w,
        image.image_h,
        mapping.translated(-box.x0, -box.y0),
        silhouette,
        image.tint,
        grid,
        image.scaling,
    )
    return PlacedSurface(scratch^, box.x0, box.y0)


def image_mask[
    so: Origin
](
    c: RenderCommand,
    m: Transform,
    src: Pointer[UInt8, so],
    within: PixelBox,
    grid: Int = 1,
) -> PlacedMask:
    """The opaque pixels of the image command `c` as an alpha mask where `m`
    places them, cut to `within`: its `image_layer` as a white
    silhouette."""
    return image_layer(c, m, src, within, grid, Optional(Color.WHITE)).mask()


def image_shadow_mask[
    so: Origin
](
    c: RenderCommand,
    m: Transform,
    src: Pointer[UInt8, so],
    blur: Int,
    surface: PixelBox,
) -> PlacedMask:
    """The silhouette of the image command `c`, its pixels at `src`, mapped
    by a transform that does not keep it upright, rasterised into an alpha
    mask and blurred by `blur` device pixels: only the part whose blur can
    reach `surface`.

    An upright image's mask is cached by size (`shadow_mask_key`); this one
    depends on the whole transform, so like a Bézier's it is built afresh
    each frame. The mask is the pixels `blit_image_mapped` covers on the
    device, sampled at pixel centres, so a hard and a blurred shadow line
    up.
    """
    return image_mask(c, m, src, blur_source_box(surface, blur)).blurred(blur)


# --- Blur coverage -----------------------------------------------------------
#
# Distances are signed, positive inside the silhouette, and already divided by
# sigma: that is what the GPU path interpolates per vertex, and it keeps a zero
# sigma (a hard shadow) out of these functions entirely.


comptime Lanes[w: SIMDLength] = SIMD[DType.float64, w]
"""`w` values worked out at once: the coverage functions take a lane per
pixel, so a row of pixels costs a quarter of the calls, and `Float64` is one
lane."""


@always_inline
def gaussian_cdf[
    dtype: DType, w: SIMDLength, //
](x: SIMD[dtype, w]) -> SIMD[dtype, w] where dtype.is_floating_point():
    """The standard normal CDF: the share of a unit Gaussian left of `x`.

    Abramowitz and Stegun 7.1.26 for `erf`, good to 1.5e-7: GLSL has no
    `erf`, so the shader uses the same polynomial and both replays agree.
    """
    # Past four sigma the result rounds to 0 or 1 in any 8-bit channel, and
    # skipping `exp` there makes a blurred shadow's interior nearly free.
    var high = x.ge(4.0)
    var low = x.le(-4.0)
    if high.reduce_and():
        return 1.0
    if low.reduce_and():
        return 0.0
    var z = abs(x) * 0.7071067811865476  # over sqrt(2)
    var t = 1.0 / (1.0 + 0.3275911 * z)
    var poly = t * (
        0.254829592
        + t
        * (
            -0.284496736
            + t * (1.421413741 + t * (-1.453152027 + t * 1.061405429))
        )
    )
    var erf = 1.0 - poly * exp(-z * z)
    var cdf = x.ge(0.0).select(0.5 * (1.0 + erf), 0.5 * (1.0 - erf))
    return high.select(
        SIMD[dtype, w](1.0), low.select(SIMD[dtype, w](0.0), cdf)
    )


@always_inline
def box_coverage[
    w: SIMDLength, //
](left: Lanes[w], right: Lanes[w], bottom: Lanes[w], top: Lanes[w]) -> Lanes[w]:
    """A blurred rectangle's alpha, exactly, from a point's distances to its
    four edges.

    The Gaussian is separable, so the blurred rectangle is the product of
    two blurred slabs, and a slab is the share of the Gaussian between its
    two edges: `cdf(left) + cdf(right) - 1`. Being isotropic, it holds for a
    rotated rectangle measured in its own frame.
    """
    var x = gaussian_cdf(left) + gaussian_cdf(right) - 1.0
    var y = gaussian_cdf(bottom) + gaussian_cdf(top) - 1.0
    return max(x, 0.0) * max(y, 0.0)


@always_inline
def edge_coverage[
    w: SIMDLength, //
](d0: Lanes[w], d1: Lanes[w], d2: Lanes[w], d3: Lanes[w] = 1e9) -> Lanes[w]:
    """A blurred convex polygon's alpha, approximately, from a point's
    distances to up to four edges (a triangle leaves `d3` at its default).

    The product of the blurred half-planes: exact along an edge far from
    the others, slightly heavy where the shape narrows below a few sigma:
    there is no closed form for a blurred triangle. A rectangle has one, so
    it goes through `box_coverage` instead.
    """
    return (
        gaussian_cdf(d0)
        * gaussian_cdf(d1)
        * gaussian_cdf(d2)
        * gaussian_cdf(d3)
    )


struct RoundedRectBlur(Copyable, ImplicitlyCopyable, Movable):
    """A blurred rounded rectangle, whose alpha `coverage` gives at a point.
    Every length is divided by sigma. A circle is the case where both half
    extents equal the radius.

    An approximation with no integral in it, from Raph Levien's "Blurred
    rounded rectangles": a Gaussian slab as wide as the shorter side, taken
    across the distance to a rounder outline. The blur rounds the corners
    itself, so the outline's radius grows with sigma, and a superellipse
    keeps its corner close to the shape's own. `strength` is how much of the
    Gaussian fits along the longer side. Within 0.11 of the true alpha at
    every size, worst at the ends of a pill about two sigma thick, and within
    0.06 for a circle. For a shape far wider than sigma it is one Gaussian
    step across the outline.

    What depends only on the shape is worked out once, here. The GPU shader's
    `rounded_box_coverage` works out the same per pixel.
    """

    var core_w: Float64
    var core_h: Float64
    """Half the extents of the outline's straight edges."""
    var radius: Float64
    var power: Float64
    """The superellipse's exponent: 2 is a circle's arc."""
    var thickness: Float64
    """The shorter side."""
    var strength: Float64

    def __init__(out self, half_w: Float64, half_h: Float64, radius: Float64):
        """`half_w`, `half_h`, and `radius` must be above 0."""
        var most = min(half_w, half_h)
        var r = min(radius, most)
        var near = min(sqrt(r * r + 1.15 * 1.15), most)
        self.radius = min(sqrt(r * r + 2.0 * 2.0), most)
        self.power = 2.0 * self.radius / near
        self.thickness = 2.0 * most
        # The ends of a long, thin shape fade early, so it is drawn shorter.
        var shorter = 0.625 * (
            exp(-0.5 * half_w * half_w) - exp(-0.5 * half_h * half_h)
        )
        var w = half_w + min(shorter, 0.0)
        var h = half_h - max(shorter, 0.0)
        self.core_w = w - self.radius
        self.core_h = h - self.radius
        self.strength = 2.0 * gaussian_cdf(max(w, h) - 0.25 * r) - 1.0

    @always_inline
    def coverage[
        w: SIMDLength, //
    ](self, px: Lanes[w], py: Lanes[w]) -> Lanes[w]:
        """The alpha at `(px, py)` relative to the centre."""
        var qx = abs(px) - self.core_w
        var qy = abs(py) - self.core_h
        var ox = max(qx, 0.0)
        var oy = max(qy, 0.0)
        var away: Lanes[w]
        if self.power == 2.0:
            away = sqrt(ox * ox + oy * oy)
        else:
            # Beside a straight edge one of the two is 0, and the distance is
            # the other: only a corner needs the powers, which are slow.
            away = max(ox, oy)
            var corner = ox.gt(0.0) & oy.gt(0.0)
            if corner.reduce_or():
                away = corner.select(
                    away * self._corner(min(ox, oy) / max(away, 1e-300)), away
                )
        var d = away + min(max(qx, qy), 0.0) - self.radius
        return self.strength * (
            gaussian_cdf(self.thickness + d) - gaussian_cdf(d)
        )

    @always_inline
    def _corner[w: SIMDLength, //](self, ratio: Lanes[w]) -> Lanes[w]:
        """`(1 + ratio^power)^(1 / power)`: the superellipse's distance over
        the longer of its two sides, `ratio` the shorter over the longer.

        Through `exp` and `log` in `Float32`, which work on every lane at
        once: `**` goes through the C library one lane at a time, and made a
        shadow several times slower to draw. Its error is far below an 8-bit
        channel's step."""
        var p = Float32(self.power)
        var t = max(ratio.cast[DType.float32](), 1e-30)
        return exp(log(1.0 + exp(p * log(t))) / p).cast[DType.float64]()


comptime _CAP_NODES: Array[Float64, 4] = [
    0.1834346424956498,
    0.5255324099163290,
    0.7966664774136267,
    0.9602898564975363,
]
"""8-point Gauss-Legendre nodes on [-1, 1], the positive half: each is
used with its negation."""
comptime _CAP_WEIGHTS: Array[Float64, 4] = [
    0.3626837833783620,
    0.3137066458778873,
    0.2223810344533745,
    0.1012285362903763,
]


@always_inline
def _small_sin_cos[
    dtype: DType, w: SIMDLength, //
](x: SIMD[dtype, w]) -> Tuple[
    SIMD[dtype, w], SIMD[dtype, w]
] where dtype.is_floating_point():
    """`sin(x)` and `cos(x)` for `|x|` at most π/4, by their Taylor series to
    double precision: `std.math`'s go through the C library one lane at a
    time, which these don't."""
    var x2 = x * x
    var s = 1.0 / 355687428096000.0 - x2 / 121645100408832000.0
    s = 1.0 / 1307674368000.0 - x2 * s
    s = 1.0 / 6227020800.0 - x2 * s
    s = 1.0 / 39916800.0 - x2 * s
    s = 1.0 / 362880.0 - x2 * s
    s = 1.0 / 5040.0 - x2 * s
    s = 1.0 / 120.0 - x2 * s
    s = 1.0 / 6.0 - x2 * s
    s = x - x * x2 * s
    var c = 1.0 / 20922789888000.0 - x2 / 6402373705728000.0
    c = 1.0 / 87178291200.0 - x2 * c
    c = 1.0 / 479001600.0 - x2 * c
    c = 1.0 / 3628800.0 - x2 * c
    c = 1.0 / 40320.0 - x2 * c
    c = 1.0 / 720.0 - x2 * c
    c = 1.0 / 24.0 - x2 * c
    c = 0.5 - x2 * c
    c = 1.0 - x2 * c
    return (s, c)


def _cap_coverage[
    w: SIMDLength, //
](
    px: SIMD[DType.float32, w],
    py: SIMD[DType.float32, w],
    core_half: Float32,
    radius: Float32,
) -> SIMD[DType.float32, w]:
    """The blurred half disc capping a capsule's core at `x = core_half`,
    reaching right; every length over sigma.

    Each slice of the cap at height `t` is the interval from `core_half`
    to `core_half + sqrt(radius² - t²)`, blurred along `x` exactly, then
    weighted by the Gaussian across: an integral over `t`, taken in
    `t = radius · sin(θ)`, which removes the square root's kink at the
    cap's rim. Only the stretch within `BLUR_REACH` of `py` carries any
    weight, so the nodes go there, and stay dense however thick the cap.

    The nodes sit at `mid ± half · node` in each panel, so their sines and
    cosines come from those of `mid` and of `half · node` by the angle sum.
    `half` is at most π/4, so those are `_small_sin_cos`'s, and the panels'
    `mid`, `a0 + half` and `a0 + 3 · half`, follow from `a0`'s, which are
    `lo` and `sqrt(1 - lo²)`: only the two `asin` calls are left to the C
    library.

    In `Float32`, as the GPU works it out: a lane's `exp` costs a third of
    a `Float64`'s, and the integral's error, a few parts in ten million,
    stays far below an 8-bit channel's step.
    """
    var base = gaussian_cdf(core_half - px)
    # Clamped into asin's domain, so a lane with nothing to add still
    # computes finite numbers; `live` drops it at the end.
    var lo = min(max((py - BLUR_REACH) / radius, -1.0), 1.0)
    var hi = max(min((py + BLUR_REACH) / radius, 1.0), -1.0)
    # Too far inside the core for the cap to add anything, or out of its
    # reach across.
    var live = base.lt(1.0) & lo.lt(hi)
    if not live.reduce_or():
        return 0.0
    var a0 = asin(lo)
    var a1 = asin(hi)
    # Two panels: one alone leaves a full-width Gaussian ~1e-3 short.
    var half = (a1 - a0) / 4.0
    var a0_sin = lo
    var a0_cos = sqrt(max(1.0 - lo * lo, 0.0))
    var h = _small_sin_cos(half)
    var h_sin = h[0]
    var h_cos = h[1]
    # Three times `half`, by the triple-angle formulas.
    var h3_sin = h_sin * (3.0 - 4.0 * h_sin * h_sin)
    var h3_cos = h_cos * (4.0 * h_cos * h_cos - 3.0)
    var mid_sin: Array[SIMD[DType.float32, w], 2] = [
        a0_sin * h_cos + a0_cos * h_sin,
        a0_sin * h3_cos + a0_cos * h3_sin,
    ]
    var mid_cos: Array[SIMD[DType.float32, w], 2] = [
        a0_cos * h_cos - a0_sin * h_sin,
        a0_cos * h3_cos - a0_sin * h3_sin,
    ]
    var sum = SIMD[DType.float32, w](0.0)
    comptime for i in range(4):
        comptime node = _CAP_NODES[i]
        comptime weight = _CAP_WEIGHTS[i]
        var step = _small_sin_cos(half * Float32(node))
        var step_sin = step[0]
        var step_cos = step[1]
        comptime for panel in range(2):
            comptime for sign in range(2):
                # sin and cos of `mid ± half · node`.
                var a_sin: SIMD[DType.float32, w]
                var a_cos: SIMD[DType.float32, w]
                comptime if sign == 0:
                    a_sin = (
                        mid_sin[panel] * step_cos + mid_cos[panel] * step_sin
                    )
                    a_cos = (
                        mid_cos[panel] * step_cos - mid_sin[panel] * step_sin
                    )
                else:
                    a_sin = (
                        mid_sin[panel] * step_cos - mid_cos[panel] * step_sin
                    )
                    a_cos = (
                        mid_cos[panel] * step_cos + mid_sin[panel] * step_sin
                    )
                var t = radius * a_sin
                var reach = radius * a_cos
                var u = t - py
                var across = exp(-0.5 * u * u) * _INV_SQRT_TAU
                var along = gaussian_cdf(core_half + reach - px) - base
                sum += Float32(weight) * across * along * reach
    return live.select(sum * half, SIMD[DType.float32, w](0.0))


comptime _INV_SQRT_TAU = 0.3989422804014327
"""1 / sqrt(2π): the unit Gaussian's peak."""


def capsule_coverage[
    w: SIMDLength, //
](px: Lanes[w], py: Lanes[w], core_half: Float64, radius: Float64) -> Lanes[w]:
    """A blurred capsule's alpha at `(px, py)` relative to its centre, in
    its own frame (the core along `x`); every length already divided by
    sigma.

    The core's rectangle is exact (`box_coverage`) and each half-disc cap
    a short integral (`_cap_coverage`), so a thin round-capped stroke
    blurs exactly as faintly as a flat-capped one, where
    `RoundedRectBlur` is up to 0.11 out. A dozen-odd more `exp` per pixel
    than a box, which a line's narrow shadow can afford and a large disc's
    would not: circles keep the approximation.
    """
    var core = box_coverage(
        core_half + px, core_half - px, radius + py, radius - py
    )
    var x = px.cast[DType.float32]()
    var y = py.cast[DType.float32]()
    var h = Float32(core_half)
    var r = Float32(radius)
    var caps = _cap_coverage(x, y, h, r) + _cap_coverage(-x, y, h, r)
    return core + caps.cast[DType.float64]()


# --- Blurred silhouettes -----------------------------------------------------

comptime BLUR_REACH = 4.0
"""How many sigma a blurred shadow reaches past its silhouette before
`gaussian_cdf` rounds it to nothing."""

comptime SIL_RECT = 0
"""`[cx, cy, half_w, half_h, radius]`: a rectangle, rounded or not; a
circle is one with all three extents equal."""
comptime SIL_TRIANGLE = 1
"""`[nx, ny, c] x 3`: each edge's inward unit normal and offset."""
comptime SIL_LINE = 2
"""`[x0, y0, ux, uy, length, half_thickness, radius]`: a stroke's rectangle,
in its own frame, its caps included: lengthened by half the thickness at
both ends under `SQUARE` and `ROUND`, and under `ROUND` rounded by it into
a capsule, which blurs through `capsule_coverage`."""


def blurs_analytically(c: RenderCommand) -> Bool:
    """Whether `c`'s shadow blurs through `BlurredSilhouette` rather than
    as an image: the shapes and lines, whose edges are known exactly. A
    dashed stroke's are not: it is masked like any lowered shape. Nor is a
    line's under a transform that can't be undone, such as `canvas.scale(0)`:
    the silhouette is sampled in its own frame, which such a transform
    leaves no way back to, so it is masked from its device pieces."""
    if c.paint._stroke_dashed() or not c.transform._invertible():
        return False
    return (
        c.payload.isa[RectPayload]()
        or c.payload.isa[CirclePayload]()
        or c.payload.isa[TrianglePayload]()
        or c.payload.isa[LinePayload]()
    )


def local_stroke_thickness(
    c: RenderCommand, m: Transform, scale: Float64
) -> Float64:
    """`c`'s stroke as the rasterisers draw it (rounded to whole pixels,
    never under one), back in local units."""
    return Float64(stroke_thickness_px(c.paint, m, scale)) / pixel_scale(
        m, scale
    )


def _triangle_edges(
    xs: Array[Float64, 3], ys: Array[Float64, 3]
) -> Array[Float64, 9]:
    """Inward unit normal `(nx, ny)` and offset `c` per edge, so the signed
    distance of `(x, y)` inside edge `i` is `nx * x + ny * y + c`."""
    var out = Array[Float64, 9](fill=0.0)
    var cross = (xs[1] - xs[0]) * (ys[2] - ys[0]) - (ys[1] - ys[0]) * (
        xs[2] - xs[0]
    )
    var sign = 1.0 if cross >= 0.0 else -1.0
    for i in range(3):
        var j = (i + 1) % 3
        var ex = xs[j] - xs[i]
        var ey = ys[j] - ys[i]
        var l = sqrt(ex * ex + ey * ey)
        if l <= 0.0:
            continue
        var nx = -ey / l * sign
        var ny = ex / l * sign
        out[3 * i] = nx
        out[3 * i + 1] = ny
        out[3 * i + 2] = -(nx * xs[i] + ny * ys[i])
    return out^


struct BlurredSilhouette(Copyable, Movable):
    """A shadow silhouette with its Gaussian blur, as coverage at any local
    point.

    Built from the command `shadow_command` returns, in that command's
    local units. A ring (a stroke-only shape) is the outer shape minus the
    same shape shrunk by `ring`: blurring is linear, so the blurred ring is
    the difference of the two blurred shapes, exactly. Shrinking by `ring`
    moves every edge in by it and the corner radius down by it, which is
    what every region's stroke is: an inset ring. A
    triangle's `corner_radius` is left out: its blurred corners are the
    product of their two edges'.

    The GPU path evaluates the same formulas from these fields, so the
    fragment shader is the reference for which ones it reads.
    """

    var kind: Int
    var inv_sigma: Float64
    var outer: Array[Float64, 9]
    var ring: Float64
    """How far in the inner edge of a ring sits; 0 for a filled
    silhouette, or a ring too thick to leave a hole."""
    var x0: Float64
    var y0: Float64
    var x1: Float64
    var y1: Float64
    """The outer silhouette's local bounds, before the blur's reach."""
    var rounded: Optional[RoundedRectBlur]
    """The outer silhouette's blur, if it is a `SIL_RECT` with a radius."""
    var rounded_hole: Optional[RoundedRectBlur]
    """The same for the hole of a ring."""

    def __init__(out self, sh: RenderCommand, thickness: Float64):
        """`sh` is a shadow command; `thickness` its stroke in local units
        (see `local_stroke_thickness`)."""
        self.inv_sigma = (
            2.0 / sh.paint.shadow_blur if sh.paint.shadow_blur > 0.0 else 0.0
        )
        self.outer = Array[Float64, 9](fill=0.0)
        self.ring = 0.0
        var ring = not sh.paint._fill_visible()
        if sh.payload.isa[RectPayload]() or sh.payload.isa[CirclePayload]():
            self.kind = SIL_RECT
            var center: Point
            var hw: Float64
            var hh: Float64
            var r: Float64
            if sh.payload.isa[CirclePayload]():
                ref circle = sh.payload[CirclePayload]
                center = circle.center
                hw = circle.r
                hh = hw
                r = hw
            else:
                ref rect = sh.payload[RectPayload]
                center = rect.center
                hw = rect.w / 2.0
                hh = rect.h / 2.0
                r = rect_corner_radius(rect.corner_radius, rect.w, rect.h)
            self.outer[0] = center.x
            self.outer[1] = center.y
            self.outer[2] = hw
            self.outer[3] = hh
            self.outer[4] = r
            self.x0 = center.x - hw
            self.x1 = center.x + hw
            self.y0 = center.y - hh
            self.y1 = center.y + hh
            # Both strokes are inset rings.
            if ring and hw - thickness > 0.0 and hh - thickness > 0.0:
                self.ring = thickness
        elif sh.payload.isa[TrianglePayload]():
            self.kind = SIL_TRIANGLE
            ref corners = sh.payload[TrianglePayload].corners
            # An inset ring, as a rectangle's.
            if ring and _inradius(corners) > thickness:
                self.ring = thickness
            var xs = Array[Float64, 3](fill=0.0)
            var ys = Array[Float64, 3](fill=0.0)
            for k in range(3):
                xs[k] = corners[2 * k]
                ys[k] = corners[2 * k + 1]
            self.outer = _triangle_edges(xs, ys)
            self.x0 = min(xs[0], min(xs[1], xs[2]))
            self.x1 = max(xs[0], max(xs[1], xs[2]))
            self.y0 = min(ys[0], min(ys[1], ys[2]))
            self.y1 = max(ys[0], max(ys[1], ys[2]))
        else:
            self.kind = SIL_LINE
            ref line = sh.payload[LinePayload]
            var ax = line.start.x
            var ay = line.start.y
            var ex = line.end.x - ax
            var ey = line.end.y - ay
            var l = sqrt(ex * ex + ey * ey)
            var h = thickness / 2.0
            var ux = ex / l if l > 0.0 else 1.0
            var uy = ey / l if l > 0.0 else 0.0
            var cap = sh.paint.stroke_cap
            if cap != StrokeCap.FLAT:
                # Both caps reach half the thickness past the ends; a
                # round one is the capsule that rounds them by as much.
                ax -= ux * h
                ay -= uy * h
                l += 2.0 * h
                if cap == StrokeCap.ROUND:
                    self.outer[6] = h
            self.outer[0] = ax
            self.outer[1] = ay
            self.outer[2] = ux
            self.outer[3] = uy
            self.outer[4] = l
            self.outer[5] = h
            var bx = ax + ux * l
            var by = ay + uy * l
            self.x0 = min(ax, bx) - h
            self.x1 = max(ax, bx) + h
            self.y0 = min(ay, by) - h
            self.y1 = max(ay, by) + h
        self.rounded = None
        self.rounded_hole = None
        self._round()

    def __init__(out self, region: InsetRegion, blur: Float64):
        """`region` blurred by `blur` local units: an inset shadow's
        silhouette. Always filled; an empty region covers nothing."""
        self.inv_sigma = 2.0 / blur if blur > 0.0 else 0.0
        self.outer = Array[Float64, 9](fill=0.0)
        self.ring = 0.0
        ref g = region.geom
        self.kind = SIL_RECT
        self.outer[0] = g[0]
        self.outer[1] = g[1]
        if not region.empty:
            self.outer[2] = g[2]
            self.outer[3] = g[3]
            self.outer[4] = min(region.radius, min(g[2], g[3]))
        self.x0 = g[0] - self.outer[2]
        self.x1 = g[0] + self.outer[2]
        self.y0 = g[1] - self.outer[3]
        self.y1 = g[1] + self.outer[3]
        self.rounded = None
        self.rounded_hole = None
        self._round()

    def _round(mut self):
        """Work out the blurs of a rounded rectangle, and of its hole."""
        ref g = self.outer
        if self.kind != SIL_RECT or g[4] <= 0.0 or self.inv_sigma <= 0.0:
            return
        var k = self.inv_sigma
        self.rounded = RoundedRectBlur(g[2] * k, g[3] * k, g[4] * k)
        if self.ring > 0.0 and g[4] > self.ring:
            self.rounded_hole = RoundedRectBlur(
                (g[2] - self.ring) * k,
                (g[3] - self.ring) * k,
                (g[4] - self.ring) * k,
            )

    def reach(self) -> Float64:
        """How far past the silhouette, in local units, any coverage lands."""
        return BLUR_REACH / self.inv_sigma if self.inv_sigma > 0.0 else 0.0

    def _one[
        w: SIMDLength, //
    ](
        self,
        x: Lanes[w],
        y: Lanes[w],
        shrink: Float64,
        rounded: Optional[RoundedRectBlur],
    ) -> Lanes[w]:
        """The outer silhouette's coverage, every edge moved in by `shrink`,
        with `rounded` its blur if its corners are."""
        ref g = self.outer
        var k = self.inv_sigma
        if self.kind == SIL_RECT:
            var dx = x - g[0]
            var dy = y - g[1]
            if rounded:
                return rounded.value().coverage(dx * k, dy * k)
            var hw = g[2] - shrink
            var hh = g[3] - shrink
            return box_coverage(
                (hw + dx) * k, (hw - dx) * k, (hh + dy) * k, (hh - dy) * k
            )
        if self.kind == SIL_TRIANGLE:
            return edge_coverage(
                (g[0] * x + g[1] * y + g[2] - shrink) * k,
                (g[3] * x + g[4] * y + g[5] - shrink) * k,
                (g[6] * x + g[7] * y + g[8] - shrink) * k,
            )
        var dx = x - g[0]
        var dy = y - g[1]
        var along = dx * g[2] + dy * g[3]
        var across = dx * g[3] - dy * g[2]
        if g[6] > 0.0:
            var half = g[4] / 2.0
            return capsule_coverage(
                (along - half) * k, across * k, (half - g[6]) * k, g[6] * k
            )
        return box_coverage(
            along * k,
            (g[4] - along) * k,
            (g[5] + across) * k,
            (g[5] - across) * k,
        )

    def coverage(self, x: Float64, y: Float64) -> Float64:
        """The blurred silhouette's alpha, 0 to 1, at local `(x, y)`."""
        return self.coverage[1](x, y)

    def coverage[w: SIMDLength](self, x: Lanes[w], y: Lanes[w]) -> Lanes[w]:
        """The blurred silhouette's alpha, 0 to 1, at local `(x, y)`, a
        lane per point."""
        var c = self._one(x, y, 0.0, self.rounded)
        var covered = c.gt(0.0)
        if self.ring > 0.0 and covered.reduce_or():
            c = covered.select(
                c - self._one(x, y, self.ring, self.rounded_hole), c
            )
        return max(c, 0.0)


def _inradius(g: Array[Float64, _GEOM_SLOTS]) -> Float64:
    """Twice the area over the perimeter: how far a triangle can shrink."""
    var ax = g[0]
    var ay = g[1]
    var bx = g[2]
    var by = g[3]
    var cx = g[4]
    var cy = g[5]
    var area2 = abs((bx - ax) * (cy - ay) - (by - ay) * (cx - ax))
    var p = (
        sqrt((bx - ax) ** 2 + (by - ay) ** 2)
        + sqrt((cx - bx) ** 2 + (cy - by) ** 2)
        + sqrt((ax - cx) ** 2 + (ay - cy) ** 2)
    )
    return area2 / p if p > 0.0 else 0.0


# --- Inset shadows -----------------------------------------------------------


struct InsetRegion(Copyable, Movable):
    """A filled rectangle or circle with corners rounded by `radius`: what
    an inset shadow is clipped to (the shape inside its stroke), and,
    shifted and shrunk by the spread, the silhouette the shadow is cut from.

    Shrinking by `d` is the reverse of `shadow_command`'s growing: every
    edge moves in by `d` and the corner radius drops by `d`, bottoming out
    at a sharp corner. That is also exactly where a stroke's inner edge
    runs (every region's stroke is an inset ring),
    so the interior is the shape shrunk by the stroke's inward extent. The
    radius is a `Float64` rather than the style's `Int`, because those
    shrinks move it by fractions of a unit. Every other kind's silhouette is
    rasterised from its pieces instead (`_inset.mojo`).
    """

    var geom: Array[Float64, 4]
    """`[cx, cy, half_w, half_h]`, in the command's local units; a circle is
    a square rounded all the way."""
    var radius: Float64
    var empty: Bool
    """Shrunk past nothing: contains no point and covers nothing."""

    def __init__(out self, c: RenderCommand, inset: Float64):
        """`c`'s filled shape (`c` a rect or circle), every edge moved in by
        `inset` local units."""
        self.geom = Array[Float64, 4](fill=0.0)
        self.empty = False
        if c.payload.isa[CirclePayload]():
            ref circle = c.payload[CirclePayload]
            self.geom[0] = circle.center.x
            self.geom[1] = circle.center.y
            self.geom[2] = circle.r
            self.geom[3] = circle.r
            self.radius = circle.r
        else:
            ref rect = c.payload[RectPayload]
            self.radius = rect_corner_radius(rect.corner_radius, rect.w, rect.h)
            self.geom[0] = rect.center.x
            self.geom[1] = rect.center.y
            self.geom[2] = rect.w / 2.0
            self.geom[3] = rect.h / 2.0
        self._shrink(inset)

    def shrunk(self, d: Float64) -> InsetRegion:
        """This region with every edge moved in by `d`; out, for a negative
        `d`."""
        var r = self.copy()
        r._shrink(d)
        return r^

    def _shrink(mut self, d: Float64):
        if self.empty or d == 0.0:
            return
        self.geom[2] -= d
        self.geom[3] -= d
        if self.geom[2] <= 0.0 or self.geom[3] <= 0.0:
            self.empty = True
            return
        self.radius = max(self.radius - d, 0.0)

    def bounds(self) -> Tuple[Float64, Float64, Float64, Float64]:
        """`(x0, y0, x1, y1)`, the local box the region fits in."""
        ref g = self.geom
        return (g[0] - g[2], g[1] - g[3], g[0] + g[2], g[1] + g[3])

    def contains(self, x: Float64, y: Float64) -> Bool:
        """Whether local `(x, y)` is inside, its edge included."""
        if self.empty:
            return False
        ref g = self.geom
        var r = min(self.radius, min(g[2], g[3]))
        var qx = abs(x - g[0]) - (g[2] - r)
        var qy = abs(y - g[1]) - (g[3] - r)
        var ox = max(qx, 0.0)
        var oy = max(qy, 0.0)
        return sqrt(ox * ox + oy * oy) + min(max(qx, qy), 0.0) <= r


def inset_interior(c: RenderCommand, thickness: Float64) -> InsetRegion:
    """What `c`'s inset shadow is clipped to: the shape inside its stroke.

    `thickness` is the stroke in local units, as the rasterisers draw it
    (`local_stroke_thickness`), and ignored when the stroke is off. A
    region's stroke is an inset ring, all of it inside.
    """
    var inset = thickness if c.paint._stroke_visible() else 0.0
    return InsetRegion(c, inset)
