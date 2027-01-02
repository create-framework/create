"""The CPU replay: every recorded command rasterised onto a `Surface`.

`CpuReplay.replay` is what `Backend.present` runs on the CPU backend, and
what every capture and pixel read runs on either backend. Rectangles and
circles are rasterised from their equations, row by row; every other shape
through the pieces `shape_pieces` cuts it into; text and images by blitting.
Shadows, clips, and antialiasing are applied around those here, so no
rasteriser in `_raster.mojo` knows about any of them.
"""

from std.collections import Dict, Optional
from std.math import max, min, abs, sqrt, ceil, floor
from std.memory import ArcPointer, unsafe_memcpy

from create.math.transform import Transform
from ._shade import placed_shader, shade_rect
from create.image._source import _Source
from create.math._transform32 import _Transform32

from ._command import (
    CirclePayload,
    ClearPayload,
    FilterPayload,
    ImagePayload,
    LetterboxPayload,
    RectPayload,
    TextPayload,
    TrianglePayload,
    RenderCommand,
    _fill_box,
    covers_pixels,
)
from ._lower import (
    is_lowered,
    is_plain_triangle,
    strokes_over_itself,
    shape_pieces,
    shape_shadow_mask,
)
from ._pieces import Pieces, fill_pieces
from ._pixel_box import PixelBox
from ._blur import (
    BlurredMask,
    PlacedMask,
    ShadowPart,
    blur_image_alpha,
    shadow_mask_key,
)
from ._shadow_cache import CachedShadow, ShadowCache
from ._raster import (
    FillPaint,
    _InsetShade,
    blend,
    blit_alpha,
    blit_image,
    blit_image_mapped,
    fill_all,
    fill_pixels,
    fill_span,
    fill_triangle,
)
from ._image_mapping import (
    image_mapping,
    mask_mapping,
    upright,
    upright_rect,
)
from ._clip import _Clip, _ClipRows
from ._transform import (
    glyph_transform,
    stroke_thickness_px,
    pixel_scale,
    text_upright,
    uniform,
)
from ._stroke import aligned_stroke, stroke_offset, widened_hairline
from ._shadow import (
    BlurredSilhouette,
    blurs_analytically,
    casts_inset_shadow,
    casts_outer_shadow,
    image_shadow_mask,
    local_stroke_thickness,
    shadow_blur_px,
    shadow_command,
    shadow_transform,
)
from create.geometry._fillet import rect_corner_radius
from ._inset import inset_layer, inset_uncovered
from ._surface import PlacedSurface, Surface
from ._resources import Resources
from ._pool import (
    _Pool,
    claim_shared_pool,
    release_shared_pool,
    shared_pool,
)
from ._bounds import clip_boxes, meets, shadow_box, shape_box
from ._text import LaidGlyph, draw_glyphs, draw_glyphs_mapped
from .antialiasing import Antialiasing
from ._coverage import CoverageScratch, composite_coverage
from create.color.color import Color


def device_bounds(
    m: Transform,
    lx0: Float64,
    ly0: Float64,
    lx1: Float64,
    ly1: Float64,
    width: Int,
    height: Int,
) -> Tuple[Int, Int, Int, Int]:
    """Device-space scan bounds for the local box `[lx0, lx1] x [ly0, ly1]`.

    Returns `(x_min, y_min, x_max, y_max)`, half-open on the maxima and
    clipped to `width` x `height`. The bounds come from the four *corners*,
    not the edge midpoints: under a rotation the midpoints are no longer the
    extremes, and scanning between them clips the shape.
    """
    var p0 = m._apply_xy(lx0, ly0)
    var p1 = m._apply_xy(lx1, ly0)
    var p2 = m._apply_xy(lx1, ly1)
    var p3 = m._apply_xy(lx0, ly1)
    var x_min = max(Int(min(min(p0[0], p1[0]), min(p2[0], p3[0]))), 0)
    var x_max = min(Int(max(max(p0[0], p1[0]), max(p2[0], p3[0]))) + 1, width)
    var y_min = max(Int(min(min(p0[1], p1[1]), min(p2[1], p3[1]))), 0)
    var y_max = min(Int(max(max(p0[1], p1[1]), max(p2[1], p3[1]))) + 1, height)
    return (x_min, y_min, x_max, y_max)


def _fill_paint(c: RenderCommand, m: Transform) -> FillPaint:
    """What `c`'s fill paints, for a command mapped to device pixels by `m`:
    its colour, or its gradient, image, or shader placed over its
    `_fill_box`."""
    if c.paint._fill_shader():
        return FillPaint(placed_shader(c, m))
    var fill_image = c.paint._fill_image()
    if fill_image:
        ref image = fill_image.value()
        if not image._visible():
            # A clear asks for its paint without checking that it's visible.
            return Color.TRANSPARENT
        var box = _fill_box(c)
        return FillPaint(
            image, image._device_mapping(m.inverse(), box[0], box[1])
        )
    var fill_gradient = c.paint._fill_gradient()
    if not fill_gradient:
        return c.paint.fill_color
    ref gradient = fill_gradient.value()
    var box = _fill_box(c)
    return FillPaint(
        gradient, gradient._device_mapping(m.inverse(), box[0], box[1])
    )


def _frame_scale(scale: Float64, pre: Transform) -> Float64:
    """The pixels to a unit that commands were recorded at, for a replay at
    `scale` whose `pre` maps the frame's pixels to its own. A shadow is moved
    in the frame's pixels, before `pre`."""
    return scale / abs(pre._xx)


def _blurred_shadow[
    o: Origin[mut=True]
](s: Surface[o], sh: RenderCommand, scale: Float64, m: Transform):
    """Paint the shadow command `sh` blurred, pixel by pixel.

    Coverage is sampled at pixel centres in the silhouette's local frame, so
    a rotated or sheared shadow blurs along its own axes. Runs that come out
    at full alpha go through `fill_span` together; only the soft band
    composites pixel by pixel.
    """
    var shape = BlurredSilhouette(sh, local_stroke_thickness(sh, m, scale))
    var reach = shape.reach()
    var b = device_bounds(
        m,
        shape.x0 - reach,
        shape.y0 - reach,
        shape.x1 + reach,
        shape.y1 + reach,
        s.width,
        s.height,
    )
    var minv = m.inverse()
    var color = sh.paint.shadow_color
    var full = Float64(color.alpha)
    # Eight pixels' coverage at a time, a lane each: a round cap's
    # integral fills a register of `Float32` lanes.
    comptime lanes = 8
    var offsets = SIMD[DType.float64, lanes](
        0.5, 1.5, 2.5, 3.5, 4.5, 5.5, 6.5, 7.5
    )
    for py in range(max(b[1], s._row_lo), min(b[3], s._row_hi)):
        var row = py * s.width * 4
        var run = -1
        for x in range(b[0], b[2], lanes):
            var l = minv._apply_xy(
                Float64(x) + offsets,
                SIMD[DType.float64, lanes](Float64(py) + 0.5),
            )
            var alphas = (full * shape.coverage[lanes](l[0], l[1]) + 0.5).cast[
                DType.int64
            ]()
            for k in range(min(lanes, b[2] - x)):
                var px = x + k
                var a = Int(alphas[k])
                if a >= Int(color.alpha):
                    if run < 0:
                        run = px
                    continue
                if run >= 0:
                    fill_span(s, row + run * 4, px - run, color)
                    run = -1
                if a > 0:
                    blend(
                        s,
                        row + px * 4,
                        Color(color.red, color.green, color.blue, UInt8(a)),
                    )
        if run >= 0:
            fill_span(s, row + run * 4, b[2] - run, color)


def _circle_row_span(
    pcx: Float64, dy: Float64, rad2: Float64, lo_bound: Int, hi_bound: Int
) -> Tuple[Int, Int]:
    """Integer columns in `[lo_bound, hi_bound)` where `(col - pcx)**2 + dy**2
    <= rad2`, the test that decides a pixel of a uniform circle. `sqrt` only
    seeds the bounds; each side is then walked outward while the exact same
    expression still passes and inward while it fails, which keeps the
    result bit-exact with testing every column, although `sqrt` rounds
    differently from repeated multiplication. Returns an empty range
    (`lo > hi`) rather than raising when no column qualifies.
    """
    if lo_bound >= hi_bound:
        return (lo_bound, lo_bound - 1)
    var rem = rad2 - dy * dy
    if rem < 0.0:
        return (lo_bound, lo_bound - 1)
    var half = sqrt(rem)

    var lo = Int(pcx - half)
    while lo - 1 >= lo_bound:
        var dx = Float64(lo - 1) - pcx
        if dx * dx + dy * dy <= rad2:
            lo -= 1
        else:
            break
    while lo < hi_bound:
        var dx = Float64(lo) - pcx
        if dx * dx + dy * dy <= rad2:
            break
        lo += 1

    var hi = Int(pcx + half)
    while hi + 1 < hi_bound:
        var dx = Float64(hi + 1) - pcx
        if dx * dx + dy * dy <= rad2:
            hi += 1
        else:
            break
    while hi >= lo_bound:
        var dx = Float64(hi) - pcx
        if dx * dx + dy * dy <= rad2:
            break
        hi -= 1

    return (max(lo, lo_bound), min(hi, hi_bound - 1))


def _affine_row_span(
    v0: Float64,
    step: Float64,
    inv_step: Float64,
    col0: Int,
    lo: Float64,
    hi: Float64,
    col_lo: Int,
    col_hi: Int,
) -> Tuple[Int, Int]:
    """Integer columns in `[col_lo, col_hi)` where `lo <= v0 + (col -
    col0)*step <= hi`: one axis of the rotated rect's containment test,
    solved directly instead of walked pixel by pixel. `step` is one of the
    inverse matrix's two affine coefficients (`minv[0,0]` or `minv[1,0]`),
    constant for the whole shape (not just one row), so the caller passes
    its reciprocal `inv_step` precomputed once rather than paying a
    division on every row: `step` itself is still needed for the exact
    `== 0.0` test, since multiplying by an `inv_step` of `inf` would not
    reproduce it. `v0` is the local coordinate at column `col0`: a fixed
    reference column, independent of the `[col_lo, col_hi)` clip range,
    since a caller solving an inner span clips to the outer span's columns
    while `v0` still comes from the row's start. Returns an empty range
    (`lo > hi`) rather than raising when no column qualifies. Not required
    to be bit-exact with a per-pixel walk: see the non-uniform branches
    this feeds, whose exactness policy already accepts a rounded-endpoint
    edge.

    `step` is treated as zero below a small threshold, not just at exactly
    `0.0`: a composed matrix that is mathematically axis-aligned (such as a
    rotate/counter-rotate pair meant to cancel) still leaves a residual on
    the order of 1e-16 in `minv[0,0]`/`minv[1,0]` after floating-point matrix
    multiplication, which `uniform()` rejects. Dividing by that residual
    turns it into an inv_step of ~1e15, which amplifies the last bit of
    rounding noise in `step` into a huge, unstable `t0`/`t1`: different
    enough frame to frame under a continuously varying transform to make the
    solved span flicker between "whole row" and "nothing". A real rotation
    or shear is many orders of magnitude above this threshold, so treating
    smaller values as zero costs no legitimate case.
    """
    if col_lo >= col_hi or lo > hi:
        return (col_lo, col_lo - 1)
    if abs(step) < 1e-9:
        if v0 < lo or v0 > hi:
            return (col_lo, col_lo - 1)
        return (col_lo, col_hi - 1)
    var t0 = (lo - v0) * inv_step
    var t1 = (hi - v0) * inv_step
    var c_lo = min(t0, t1)
    var c_hi = max(t0, t1)
    var start = max(Int(ceil(c_lo)) + col0, col_lo)
    var end = min(Int(floor(c_hi)) + col0, col_hi - 1)
    return (start, end)


def _ellipse_row_span(
    a: Float64,
    b: Float64,
    c: Float64,
    inv_2a: Float64,
    col0: Int,
    col_lo: Int,
    col_hi: Int,
) -> Tuple[Int, Int]:
    """Integer columns in `[col_lo, col_hi)` where `a*t^2 + b*t + c <= 0`,
    `t = col - col0`: the rotated/sheared circle's per-row containment
    test, solved directly instead of walked pixel by pixel. Substituting the
    row's affine local-space coordinates (taken at reference column `col0`)
    into `dx^2 + dy^2 <= radius^2` turns it into this quadratic in `t`; `a`
    is `step_x^2 + step_y^2`, always positive for a non-degenerate
    transform and constant for the whole shape, so the caller passes
    `inv_2a = 1/(2a)` precomputed once instead of dividing by it on every
    row. The qualifying columns (if any) are the single interval between
    its two roots, offset back to absolute columns by `col0`. `col0` is
    independent of `[col_lo, col_hi)`, since a caller solving an inner span
    clips to the outer span's columns while the quadratic's coefficients
    still come from the row's start. Returns an empty range (`lo > hi`)
    when the row misses the shape entirely.

    `a` is treated as zero below a small threshold, mirroring
    `_affine_row_span`'s `step` guard: a composed matrix that is
    mathematically axis-aligned can still leave `step_x`/`step_y` as ~1e-16
    residuals rather than exact zero, and squaring them into `a` does not
    make them any less capable of sending `inv_2a` (computed by the caller
    as `1/(2a)`) to a huge, sign-unstable value. When `a` degenerates this
    way, `b` (built from the same tiny steps) degenerates with it, so
    solving the linear fallback would hit the identical blow-up, instead,
    since `c` is the implicit function's value already evaluated at the row's
    reference column `col0`, a negligible `a` means the row barely varies
    across its clip range at all, so `c`'s sign alone decides the whole run.
    """
    if col_lo >= col_hi:
        return (col_lo, col_lo - 1)
    if abs(a) < 1e-18:
        if c > 0.0:
            return (col_lo, col_lo - 1)
        return (col_lo, col_hi - 1)
    var disc = b * b - 4.0 * a * c
    if disc < 0.0:
        return (col_lo, col_lo - 1)
    var sq = sqrt(disc)
    var r0 = (-b - sq) * inv_2a
    var r1 = (-b + sq) * inv_2a
    var start = max(Int(ceil(r0)) + col0, col_lo)
    var end = min(Int(floor(r1)) + col0, col_hi - 1)
    return (start, end)


def _circle_arc_row[
    o: Origin[mut=True]
](
    s: Surface[o],
    row_off: Int,
    pcx: Float64,
    dy: Float64,
    pr2: Float64,
    pr_inner2: Float64,
    x0: Int,
    x1: Int,
    full_fill: Bool,
    stroke_visible: Bool,
    fill_enabled: Bool,
    fill_col: FillPaint,
    stroke_col: Color,
):
    """One row of a circle (or a rounded rect's corner quarter-disc,
    restricted to `[x0, x1)`), factored out of `_circle`'s own uniform
    branch. `full_fill` paints the whole span in the fill, for a circle
    with no stroke. A stroke too thick to leave any fill comes as a
    negative `pr_inner2`, which no column is within, so the whole span is
    stroke, as a rectangle's and every other shape's is.
    """
    var outer = _circle_row_span(pcx, dy, pr2, x0, x1)
    var ol = outer[0]
    var oh = outer[1]
    if ol > oh:
        return
    if full_fill:
        fill_span(s, (row_off + ol) * 4, oh - ol + 1, fill_col)
    elif stroke_visible:
        var inner = _circle_row_span(pcx, dy, pr_inner2, ol, oh + 1)
        var il = inner[0]
        var ih = inner[1]
        if il <= ih:
            if fill_enabled:
                fill_span(s, (row_off + il) * 4, ih - il + 1, fill_col)
            if il > ol:
                fill_span(s, (row_off + ol) * 4, il - ol, stroke_col)
            if ih < oh:
                fill_span(s, (row_off + ih + 1) * 4, oh - ih, stroke_col)
        else:
            fill_span(s, (row_off + ol) * 4, oh - ol + 1, stroke_col)


def _fillet_disc_row_span(
    a: Float64,
    inv_2a: Float64,
    step_x: Float64,
    step_y: Float64,
    A0: Float64,
    B0: Float64,
    cx: Float64,
    cy: Float64,
    r2: Float64,
    col0: Int,
    col_lo: Int,
    col_hi: Int,
) -> Tuple[Int, Int]:
    """`_ellipse_row_span` specialised to one fillet corner's circle, centred
    at `(cx, cy)` in local space rather than at the shape's own centre:
    `a`/`inv_2a` stay the caller's precomputed, transform-only constants."""
    var dx0 = A0 - cx
    var dy0 = B0 - cy
    var bcoef = 2.0 * (dx0 * step_x + dy0 * step_y)
    var c0 = dx0 * dx0 + dy0 * dy0 - r2
    return _ellipse_row_span(a, bcoef, c0, inv_2a, col0, col_lo, col_hi)


def _rounded_box_row(
    x: Float64,
    y: Float64,
    w: Float64,
    h: Float64,
    radius: Float64,
    yc: Float64,
    width: Int,
) -> Tuple[Int, Int]:
    """The columns `[lo, hi)` whose centres lie in the device box `[x, x+w)`
    x `[y, y+h)` with corners of `radius`, on the row whose centre is at
    `yc`, clamped to `[0, width)`; `hi <= lo` when it misses the row."""
    if w <= 0.0 or h <= 0.0 or yc < y or yc >= y + h:
        return (0, 0)
    var left = x
    var right = x + w
    var r = min(radius, min(w, h) / 2.0)
    var dy = 0.0
    if yc < y + r:
        dy = y + r - yc
    elif yc > y + h - r:
        dy = yc - (y + h - r)
    if dy > 0.0:
        var chord = sqrt(max(r * r - dy * dy, 0.0))
        left = x + r - chord
        right = x + w - r + chord
    return (
        max(Int(ceil(left - 0.5)), 0),
        min(Int(ceil(right - 0.5)), width),
    )


def _rounded_rect_row_span(
    A0: Float64,
    B0: Float64,
    col0: Int,
    step_x: Float64,
    step_y: Float64,
    inv_step_x: Float64,
    inv_step_y: Float64,
    a: Float64,
    inv_2a: Float64,
    lx0: Float64,
    ly0: Float64,
    lx1: Float64,
    ly1: Float64,
    r: Float64,
    r2: Float64,
    col_lo: Int,
    col_hi: Int,
) -> Tuple[Int, Int]:
    """One row's covered columns inside a rounded rect `[lx0,lx1] x
    [ly0,ly1]` with corner radius `r`, under a non-uniform transform.

    A rounded rect is convex, so a row's covered columns are always one
    interval: this finds it as the union of up to three column-contiguous
    sub-solves, ordered by local `y` (monotone in `col` for a fixed row):
    the bottom and top corner bands each solve a straight strip plus two
    fillet discs, the middle band solves the sharp rect's own x-range
    outright, and merging by min/max of endpoints is valid precisely
    because that union stays contiguous. `r <= 0` skips all of it for the
    plain two-axis rect test `_rect`'s sharp path already used.
    """
    if r <= 0.0:
        var xr = _affine_row_span(
            A0, step_x, inv_step_x, col0, lx0, lx1, col_lo, col_hi
        )
        var yr = _affine_row_span(
            B0, step_y, inv_step_y, col0, ly0, ly1, col_lo, col_hi
        )
        return (max(xr[0], yr[0]), min(xr[1], yr[1]))

    var y_bot = _affine_row_span(
        B0, step_y, inv_step_y, col0, ly0, ly0 + r, col_lo, col_hi
    )
    var y_mid = _affine_row_span(
        B0, step_y, inv_step_y, col0, ly0 + r, ly1 - r, col_lo, col_hi
    )
    var y_top = _affine_row_span(
        B0, step_y, inv_step_y, col0, ly1 - r, ly1, col_lo, col_hi
    )

    var lo = col_hi
    var hi = col_lo - 1

    if y_mid[0] <= y_mid[1]:
        var xr = _affine_row_span(
            A0, step_x, inv_step_x, col0, lx0, lx1, y_mid[0], y_mid[1] + 1
        )
        if xr[0] <= xr[1]:
            lo = min(lo, xr[0])
            hi = max(hi, xr[1])

    if y_bot[0] <= y_bot[1]:
        var run_lo = y_bot[0]
        var run_hi = y_bot[1] + 1
        var xr = _affine_row_span(
            A0, step_x, inv_step_x, col0, lx0 + r, lx1 - r, run_lo, run_hi
        )
        if xr[0] <= xr[1]:
            lo = min(lo, xr[0])
            hi = max(hi, xr[1])
        var dl = _fillet_disc_row_span(
            a,
            inv_2a,
            step_x,
            step_y,
            A0,
            B0,
            lx0 + r,
            ly0 + r,
            r2,
            col0,
            run_lo,
            run_hi,
        )
        if dl[0] <= dl[1]:
            lo = min(lo, dl[0])
            hi = max(hi, dl[1])
        var dr = _fillet_disc_row_span(
            a,
            inv_2a,
            step_x,
            step_y,
            A0,
            B0,
            lx1 - r,
            ly0 + r,
            r2,
            col0,
            run_lo,
            run_hi,
        )
        if dr[0] <= dr[1]:
            lo = min(lo, dr[0])
            hi = max(hi, dr[1])

    if y_top[0] <= y_top[1]:
        var run_lo = y_top[0]
        var run_hi = y_top[1] + 1
        var xr = _affine_row_span(
            A0, step_x, inv_step_x, col0, lx0 + r, lx1 - r, run_lo, run_hi
        )
        if xr[0] <= xr[1]:
            lo = min(lo, xr[0])
            hi = max(hi, xr[1])
        var dl = _fillet_disc_row_span(
            a,
            inv_2a,
            step_x,
            step_y,
            A0,
            B0,
            lx0 + r,
            ly1 - r,
            r2,
            col0,
            run_lo,
            run_hi,
        )
        if dl[0] <= dl[1]:
            lo = min(lo, dl[0])
            hi = max(hi, dl[1])
        var dr = _fillet_disc_row_span(
            a,
            inv_2a,
            step_x,
            step_y,
            A0,
            B0,
            lx1 - r,
            ly1 - r,
            r2,
            col0,
            run_lo,
            run_hi,
        )
        if dr[0] <= dr[1]:
            lo = min(lo, dr[0])
            hi = max(hi, dr[1])

    return (lo, hi)


def _drawn_as_pieces(c: RenderCommand) -> Bool:
    """Whether `_shape_pixels` draws the shape `c` as the pieces
    `shape_pieces` cuts it into, rather than by a rasteriser of its own."""
    var dashed = c.paint._stroke_dashed()
    if c.payload.isa[RectPayload]() or c.payload.isa[CirclePayload]():
        return dashed
    return not is_plain_triangle(c)


struct _Prepared(Movable):
    """What a command is drawn from besides its own fields, made by
    `CpuReplay._prepare_commands` before the frame's first command is drawn: its text
    laid out, and its shadow masks and inset layer built, so drawing it
    changes no cache, builds nothing, and calls no FreeType."""

    var glyphs: List[LaidGlyph]
    """A text command's glyphs, unless it casts an inset shadow."""
    var shadow_glyphs: List[LaidGlyph]
    """A text command's outer shadow's glyphs, at the shadow's transform
    and blur."""
    var shadow: Optional[PlacedMask]
    """A blurred outer shadow built for this frame alone: a turned image's,
    or a lowered shape's."""
    var cached_shadow: Optional[CachedShadow[ArcPointer[BlurredMask]]]
    """An upright image's blurred outer shadow: a share of the mask in
    `CpuReplay.shadow_masks`, kept if the cache is emptied."""
    var inset_layer: Optional[PlacedSurface]
    """Text or an image drawn on its own with its inset shadow mixed in
    (`inset_layer`), composited in its place."""
    var uncovered: Optional[ArcPointer[PlacedMask]]
    """How much of a region's or a curve's interior its inset shadow's
    silhouette leaves uncovered (`inset_uncovered`)."""
    var pieces: Optional[ArcPointer[Pieces]]
    """A shape's convex pieces (`shape_pieces`), cut once for the frame
    rather than once for every window of rows it is drawn in: cutting a
    polygon of many edges costs far more than filling its pieces. Only
    for a shape drawn as pieces with no inset shadow."""
    var draws: Bool
    """Whether the command itself reaches a pixel it could be seen on. When it
    doesn't, only its shadow is drawn."""
    var casts: Bool
    """Whether its outer shadow does, if it has one."""
    var row_lo: Int
    var row_hi: Int
    """The device rows the command can write, shadows included, half-open
    and cut to the surface and to the box of its clip: a window drawing none
    of them skips it. Empty for a command that nothing shows of."""

    def __init__(out self):
        self.glyphs = List[LaidGlyph]()
        self.shadow_glyphs = List[LaidGlyph]()
        self.shadow = None
        self.cached_shadow = None
        self.inset_layer = None
        self.uncovered = None
        self.pieces = None
        self.draws = True
        self.casts = True
        self.row_lo = Int.max
        self.row_hi = Int.min

    def reach(mut self, rows: Tuple[Int, Int]):
        """Widen the command's rows to hold `rows`, half-open."""
        self.row_lo = min(self.row_lo, rows[0])
        self.row_hi = max(self.row_hi, rows[1])

    def reach(mut self, box: Optional[PixelBox]):
        """Widen the command's rows to hold `box`'s; every row for `None`, a
        part whose box isn't known."""
        if box:
            self.reach((box.value().y0, box.value().y1))
        else:
            self.reach((Int.min, Int.max))

    def misses(self, row_lo: Int, row_hi: Int) -> Bool:
        """Whether the command writes none of rows `row_lo` up to
        `row_hi`."""
        return self.row_hi <= row_lo or self.row_lo >= row_hi


def _glyph_box(
    c: RenderCommand, m: Transform, scale: Float64, glyphs: List[LaidGlyph]
) -> PixelBox:
    """The device pixels the text command `c` writes from `glyphs`, laid out
    for it under `m`: where `CpuReplay._text` blits them. Empty for no
    glyphs."""
    var out = PixelBox(Int.max, Int.max, Int.min, Int.min)
    var is_upright = text_upright(m)
    ref text = c.payload[TextPayload]
    var mapped = glyph_transform(
        m, text.position.x, text.position.y, pixel_scale(m, scale)
    )
    for ref g in glyphs:
        ref mask = g.glyph[]
        var box = PixelBox(g.x, g.y, g.x + mask.width, g.y + mask.height)
        if not is_upright:
            var to = mask_mapping(mapped, g.x, g.y, mask.width, mask.height)
            box = PixelBox(to.x0, to.y0, to.x1 + 1, to.y1 + 1)
        out = PixelBox(
            min(out.x0, box.x0),
            min(out.y0, box.y0),
            max(out.x1, box.x1),
            max(out.y1, box.y1),
        )
    return out


struct _Frame(Movable):
    """What `CpuReplay._prepare` builds for a frame and `CpuReplay._draw`
    reads: everything a command is drawn from beside its own fields."""

    var clips: List[_ClipRows]
    """Every `canvas.clip` level of the frame as the rows it keeps, in id
    order: a command's `clip` id less one indexes it."""
    var boxes: List[PixelBox]
    """A box round what each of `clips` keeps, in the same order
    (`clip_boxes`)."""
    var prepared: List[_Prepared]
    """One per command, in the same order."""
    var skip_letterbox: Bool
    """Draw no letterbox bars, for a capture that has none."""
    var skip_clear: Bool
    """Draw no clears, for a capture with a transparent background."""

    @always_inline
    def __init__(
        out self,
        *,
        var clips: List[_ClipRows],
        var boxes: List[PixelBox],
        var prepared: List[_Prepared],
        skip_letterbox: Bool,
        skip_clear: Bool,
    ):
        self.clips = clips^
        self.boxes = boxes^
        self.prepared = prepared^
        self.skip_letterbox = skip_letterbox
        self.skip_clear = skip_clear


def _layout_text(
    mut res: Resources,
    c: RenderCommand,
    scale: Float64,
    m: Transform,
    blur: Int,
) raises -> List[LaidGlyph]:
    """The text command `c` laid out as `CpuReplay._text` draws it under
    `m`: upright, around the mapped anchor in device pixels; otherwise
    around the origin, for `glyph_transform` to map."""
    var sf = pixel_scale(m, scale)
    ref text = c.payload[TextPayload]
    var wrap = text.wrap_pixels(sf)
    var x = 0.0
    var y = 0.0
    if text_upright(m):
        var p = m._apply_xy(text.position.x, text.position.y)
        x = p[0]
        y = p[1]
    var placed = res.text[].layout(
        text.text, x, y, text.style[], sf, blur, wrap
    )
    return res.text[].laid(placed)


struct _Scratch(Movable):
    """What drawing a command works in and changes, apart from the pixels:
    one per thread that draws, so nothing a thread changes is shared."""

    var coverage_runs: List[Int]
    var coverage: CoverageScratch
    """`CpuReplay._shape`'s working memory, kept so a frame of antialiased
    shapes allocates once."""
    var inset_paint: Optional[FillPaint]
    """While `CpuReplay._with_inset_shadow` draws a region or a curve, its
    interior's paint with the inset shadow mixed in."""

    def __init__(out self):
        self.coverage_runs = List[Int]()
        self.coverage = CoverageScratch()
        self.inset_paint = None

    def fill_paint(self, c: RenderCommand, m: Transform) -> FillPaint:
        """What the region `c`'s fill paints: its colour or gradient, with
        the inset shadow mixed in while `_with_inset_shadow` draws it."""
        if self.inset_paint and c.is_region():
            return self.inset_paint.value()
        return _fill_paint(c, m)

    def stroke_paint(self, c: RenderCommand) -> FillPaint:
        """What `c`'s stroke paints: its colour, or for a line or a curve,
        whose stroke is its interior, the inset shadow mixed into it."""
        if self.inset_paint and not c.is_region():
            return self.inset_paint.value()
        return c.paint.stroke_color


comptime _TILE_ROWS = 32
"""The rows of a frame each tile of a replay draws: more tiles than threads,
so a thread that finishes early takes another. Measured on 6 cores and 12
threads, tiles of 16 rows draw as fast and tiles of 64 rows about 9% slower
(`pixi run benchmark raster`)."""

comptime _TILED_COMMANDS = 64
"""A frame of at least this many commands draws in tiles whatever its
size: by then its drawing outweighs waking the pool, which costs 25 to 40
microseconds."""

comptime _TILED_PIXELS = 1280 * 720
"""A frame of at least this many pixels draws in tiles once it has more
than a clear: below it, a frame of a few commands draws faster on the
calling thread alone."""


def _draws_in_tiles(width: Int, height: Int, commands: Int) -> Bool:
    """Whether a `width` x `height` frame of `commands` commands is worth
    drawing in tiles, rather than on the calling thread alone: it has at
    least two tiles of rows, and enough commands or pixels to gain from
    them."""
    if height <= _TILE_ROWS:
        return False
    return commands >= _TILED_COMMANDS or (
        commands >= 2 and width * height >= _TILED_PIXELS
    )


struct _TileJob(Movable):
    """What every tile of a replay reads, handed to the pool by address.
    The replay, its resources, the prepared frame, the commands, and the
    scratches stay where they are, alive and unchanged until every tile is
    drawn, and each thread writes only its own scratch and its tile's
    rows."""

    var replay: Int
    var resources: Int
    var frame: Int
    var commands: Int
    var scratches: Int
    """A `List[_Scratch]`, one for each of the pool's threads."""
    var surface: Surface[MutUntrackedOrigin]
    var scale: Float64
    var pre: Transform
    var rows: Int
    """The rows of each tile."""
    var first: Int
    var last: Int
    """The commands each tile draws, `first` up to `last`."""

    def __init__(
        out self,
        replay: Int,
        resources: Int,
        frame: Int,
        commands: Int,
        scratches: Int,
        surface: Surface[MutUntrackedOrigin],
        scale: Float64,
        pre: Transform,
        rows: Int,
        first: Int,
        last: Int,
    ):
        self.replay = replay
        self.resources = resources
        self.frame = frame
        self.commands = commands
        self.scratches = scratches
        self.surface = surface
        self.scale = scale
        self.pre = pre
        self.rows = rows
        self.first = first
        self.last = last


def _draw_tile(context: Int, tile: Int, thread: Int) raises:
    """Draw tile `tile` of the replay `context` describes (a `_TileJob`),
    with thread `thread`'s scratch."""
    ref job = Pointer[_TileJob, MutUntrackedOrigin](
        unsafe_from_address=context
    )[]
    ref replay = Pointer[CpuReplay, MutUntrackedOrigin](
        unsafe_from_address=job.replay
    )[]
    ref scratches = Pointer[List[_Scratch], MutUntrackedOrigin](
        unsafe_from_address=job.scratches
    )[]
    var lo = tile * job.rows
    replay._draw(
        Pointer[Resources, MutUntrackedOrigin](
            unsafe_from_address=job.resources
        )[],
        Pointer[_Frame, MutUntrackedOrigin](unsafe_from_address=job.frame)[],
        scratches[thread],
        job.surface,
        Pointer[List[RenderCommand], MutUntrackedOrigin](
            unsafe_from_address=job.commands
        )[],
        job.scale,
        job.pre,
        lo,
        min(lo + job.rows, job.surface.height),
        job.first,
        job.last,
    )


struct CpuReplay(Movable):
    """The CPU replay: recorded commands rasterised onto a `Surface`.

    Holds only its own working memory and the CPU's image shadow cache; what
    a replay reads beside the commands (the images and glyph cache, the
    frame's clips, the antialiasing level) is handed to `replay` by the
    `Backend`, as `GPURenderer.render` is handed the same. Every capture and
    pixel read replays here too, whichever backend presents the frame.
    """

    var antialiasing: Antialiasing
    """The level the replay in progress runs at, set by `replay`."""
    var scratch: _Scratch
    """The serial replay's working memory, kept between replays."""
    var scratches: List[_Scratch]
    """A tiled replay's working memory, one for each of the pool's
    threads, kept between replays."""
    var shadow_masks: ShadowCache[ArcPointer[BlurredMask]]
    """Upright images' blurred silhouettes, kept between replays, each of
    which is a frame to the cache."""

    def __init__(out self):
        self.antialiasing = Antialiasing.OFF
        self.scratch = _Scratch()
        self.scratches = List[_Scratch]()
        self.shadow_masks = ShadowCache[ArcPointer[BlurredMask]]()

    def replay[
        o: Origin[mut=True]
    ](
        mut self,
        mut res: Resources,
        s: Surface[o],
        cmds: List[RenderCommand],
        clips: List[_Clip],
        antialiasing: Antialiasing,
        scale: Float64,
        pre: Transform = Transform(),
        skip_letterbox: Bool = False,
        skip_clear: Bool = False,
    ) raises:
        """Render `cmds` onto `s`, in order.

        `scale` is the frame's autoscale factor: the fallback pixel scale for
        commands whose transform flattens them. It is constant for a frame, so
        it travels here rather than on every command.

        `pre` multiplies every command's transform on the left, and exists
        because a capture replays a frame whose commands were recorded against
        a *different* mapping: `Canvas` bakes the window's base matrix into
        each one, so writing that same frame into a design-sized buffer needs
        `capture_base @ window_base_inverse` in front of it. On the live path
        it is the identity.

        `skip_letterbox` drops the bars, for a capture that is bar-free by
        contract; `skip_clear` drops every clear too, for one with a
        transparent background.

        `res` holds the images and the glyph cache the commands draw from,
        `clips` the frame's `canvas.clip` levels their `clip` ids index, and
        `antialiasing` the level to replay at.

        The frame is prepared first (`_prepare`), every clip's rows and every
        command's layouts, masks, and layers, so no row table moves while a
        surface points into it, and then drawn from that (`_draw`): in tiles
        of rows on the process's pool of threads (`_draw_tiles`), unless it
        is too small to gain from them (`_draws_in_tiles`), the pool has one
        thread, or a replay on another thread holds it: then on the calling
        thread alone. A small frame never starts the pool.
        """
        var frame = self._prepare(
            res,
            s,
            cmds,
            clips,
            antialiasing,
            scale,
            pre,
            skip_letterbox,
            skip_clear,
        )
        # A filter reads every pixel drawn before it, which may lie in
        # another tile, so the commands before it are drawn in full first.
        var first = 0
        for i in range(len(cmds)):
            if cmds[i].payload.isa[FilterPayload]():
                if frame.prepared[i].misses(0, s.height):
                    continue
                self._draw_range(res, frame, s, cmds, scale, pre, first, i)
                self._filter(frame, s, cmds[i], pre)
                first = i + 1
        self._draw_range(res, frame, s, cmds, scale, pre, first, len(cmds))

    def _draw_range[
        o: Origin[mut=True]
    ](
        mut self,
        res: Resources,
        frame: _Frame,
        s: Surface[o],
        cmds: List[RenderCommand],
        scale: Float64,
        pre: Transform,
        first: Int,
        last: Int,
    ) raises:
        """Draw commands `first` up to `last` of `frame` onto the whole of
        `s`: in tiles on the pool when the frame gains from them and the pool
        is free, otherwise on the calling thread."""
        if last <= first:
            return
        var tiled = False
        if (
            _draws_in_tiles(s.width, s.height, len(cmds))
            and claim_shared_pool()
        ):
            try:
                ref pool = shared_pool()
                tiled = pool.threads() > 1
                if tiled:
                    self._draw_tiles(
                        pool,
                        res,
                        frame,
                        s,
                        cmds,
                        scale,
                        pre,
                        first=first,
                        last=last,
                    )
            finally:
                release_shared_pool()
        if not tiled:
            var scratch = self.scratch^
            self.scratch = _Scratch()
            self._draw(
                res,
                frame,
                scratch,
                s,
                cmds,
                scale,
                pre,
                0,
                s.height,
                first,
                last,
            )
            self.scratch = scratch^

    def _filter[
        o: Origin[mut=True]
    ](
        self, frame: _Frame, s: Surface[o], c: RenderCommand, pre: Transform
    ) raises:
        """Replace the pixels of `s`'s window of rows with the colours the
        filter `c`'s shader gives them, reading a copy of `s` as it was, and
        only where `c`'s clip keeps them, mixed with what was there by how
        much of each pixel it keeps."""
        var m = pre @ c.transform
        var width = s.width
        var height = s.height
        var box = PixelBox(0, max(s._row_lo, 0), width, min(s._row_hi, height))
        if c.clip != 0:
            box = box.clipped(frame.boxes[c.clip - 1])
        if box.is_empty():
            return
        var source = List[UInt8](length=width * height * 4, fill=0)
        unsafe_memcpy(
            dest=source.unsafe_ptr(), src=s.px, count=width * height * 4
        )
        var placed = placed_shader(c, m)
        placed.source = _Source(
            source.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin](),
            width,
            height,
            _Transform32(m),
        )
        var shaded = shade_rect(
            placed, box.x0, box.y0, box.width(), box.height()
        )
        _ = source^
        var px = s.px
        if c.clip == 0:
            unsafe_memcpy(
                dest=px.unsafe_offset(box.y0 * width * 4),
                src=shaded.unsafe_ptr(),
                count=box.height() * width * 4,
            )
            return
        ref rows = frame.clips[c.clip - 1]
        for row in range(box.y0, box.y1):
            for k in range(rows.starts[row], rows.starts[row + 1]):
                var x0 = max(rows.spans[2 * k], box.x0)
                var x1 = min(rows.spans[2 * k + 1], box.x1)
                var cover = rows.covers[k]
                for x in range(x0, x1):
                    var d = (row * width + x) * 4
                    var t = ((row - box.y0) * box.width() + x - box.x0) * 4
                    var new = Color(
                        shaded[t], shaded[t + 1], shaded[t + 2], shaded[t + 3]
                    )
                    if cover < 255:
                        var old = Color(
                            px[unsafe_offset=d],
                            px[unsafe_offset=d + 1],
                            px[unsafe_offset=d + 2],
                            px[unsafe_offset=d + 3],
                        )
                        new = old.lerp(new, Float64(cover) / 255.0)
                    px[unsafe_offset=d] = new.red
                    px[unsafe_offset=d + 1] = new.green
                    px[unsafe_offset=d + 2] = new.blue
                    px[unsafe_offset=d + 3] = new.alpha

    def _draw_tiles[
        o: Origin[mut=True]
    ](
        mut self,
        mut pool: _Pool,
        res: Resources,
        frame: _Frame,
        s: Surface[o],
        cmds: List[RenderCommand],
        scale: Float64,
        pre: Transform,
        rows: Int = _TILE_ROWS,
        *,
        first: Int = 0,
        last: Int = -1,
    ) raises:
        """Draw commands `first` up to `last` (every command, by default) of
        `frame` onto `s` in tiles of `rows` rows, on `pool`'s threads at
        once. Raises the first error a tile raises, once every tile is
        drawn."""
        while len(self.scratches) < pool.threads():
            self.scratches.append(_Scratch())
        var surface = Surface[MutUntrackedOrigin](
            s.px.unsafe_origin_cast[MutUntrackedOrigin](), s.width, s.height
        )
        surface._blend_mode = s._blend_mode
        surface._clip = s._clip
        surface._recording = s._recording
        var job = _TileJob(
            Int(Pointer(to=self)),
            Int(Pointer(to=res)),
            Int(Pointer(to=frame)),
            Int(Pointer(to=cmds)),
            Int(Pointer(to=self.scratches)),
            surface,
            scale,
            pre,
            rows,
            first,
            len(cmds) if last < 0 else last,
        )
        var tiles = (s.height + rows - 1) // rows
        pool.run[_draw_tile](Int(Pointer(to=job)), tiles)
        # Passed only by address, so kept alive past the call by hand.
        _ = job^

    def _prepare[
        o: Origin[mut=True]
    ](
        mut self,
        mut res: Resources,
        s: Surface[o],
        cmds: List[RenderCommand],
        clips: List[_Clip],
        antialiasing: Antialiasing,
        scale: Float64,
        pre: Transform,
        skip_letterbox: Bool,
        skip_clear: Bool,
    ) raises -> _Frame:
        """Everything `_draw` reads beside the commands, built once for the
        frame: the clips' rows, and each command's `_Prepared`. This is the
        replay's only step that changes `self` or `res`, so every window of
        the frame can then be drawn from it in any order."""
        self.antialiasing = antialiasing
        self.shadow_masks.begin_frame()
        var scratch = self.scratch^
        self.scratch = _Scratch()
        var surface = PixelBox(0, 0, s.width, s.height)
        var boxes = clip_boxes(clips, pre, scale, surface)
        var rows = self._clip_rows(res, scratch, clips, boxes, s, scale, pre)
        self.scratch = scratch^
        var prepared = self._prepare_commands(
            res, cmds, boxes, scale, pre, surface
        )
        return _Frame(
            clips=rows^,
            boxes=boxes^,
            prepared=prepared^,
            skip_letterbox=skip_letterbox,
            skip_clear=skip_clear,
        )

    def _draw[
        o: Origin[mut=True]
    ](
        self,
        res: Resources,
        frame: _Frame,
        mut scratch: _Scratch,
        s: Surface[o],
        cmds: List[RenderCommand],
        scale: Float64,
        pre: Transform,
        row_lo: Int,
        row_hi: Int,
        first: Int = 0,
        last: Int = -1,
    ) raises:
        """Draw commands `first` up to `last` of `cmds` (every command, by
        default) onto rows `row_lo` up to `row_hi` of `s`, in order, from
        `frame`, which `_prepare` built from the same commands. Only
        `scratch` and the window's pixels change, so windows that don't
        overlap may be drawn at once, each with a scratch of its own, and
        drawn one after another they give the whole replay's pixels. A
        filter is skipped: `replay` applies it between ranges."""
        var w = s._within_rows(row_lo, row_hi)
        var end = len(cmds) if last < 0 else last
        for i in range(first, end):
            ref c = cmds[i]
            var skipped = (
                frame.skip_letterbox and c.payload.isa[LetterboxPayload]()
            ) or (frame.skip_clear and c.payload.isa[ClearPayload]())
            if skipped or c.payload.isa[FilterPayload]():
                continue
            if frame.prepared[i].misses(row_lo, row_hi):
                continue
            if c.clip == 0:
                self._one(res, scratch, w, c, scale, pre, frame.prepared[i])
            else:
                # The rows are only read; a surface holds them untracked.
                var clip = Pointer(to=frame.clips[c.clip - 1])
                # No raster loop then walks rows the clip keeps nothing of.
                ref box = frame.boxes[c.clip - 1]
                self._one(
                    res,
                    scratch,
                    w._within_rows(
                        max(w._row_lo, box.y0), min(w._row_hi, box.y1)
                    )._with_clip(
                        clip.unsafe_mut_cast[True]().unsafe_origin_cast[
                            MutUntrackedOrigin
                        ]()
                    ),
                    c,
                    scale,
                    pre,
                    frame.prepared[i],
                )

    def _prepare_commands(
        mut self,
        mut res: Resources,
        cmds: List[RenderCommand],
        boxes: List[PixelBox],
        scale: Float64,
        pre: Transform,
        surface: PixelBox,
    ) raises -> List[_Prepared]:
        """One `_Prepared` per command of `cmds`, made as `_one` will draw
        it: a command whose stroke `_one` aligns is prepared aligned too.
        What can't be seen, off `surface` or outside the box in `boxes` of
        the command's clip, is not prepared, and is skipped when the frame is
        drawn."""
        var out = List[_Prepared](capacity=len(cmds))
        for ref c in cmds:
            var p = _Prepared()
            var visible = surface if c.clip == 0 else boxes[c.clip - 1]
            if covers_pixels(c) and not visible.is_empty():
                var offset = stroke_offset(c, pre @ c.transform, scale)
                if offset > 0.0:
                    self._prepare_one(
                        res,
                        p,
                        aligned_stroke(c, offset),
                        scale,
                        pre,
                        surface,
                        visible,
                    )
                else:
                    self._prepare_one(res, p, c, scale, pre, surface, visible)
            p.row_lo = max(p.row_lo, visible.y0)
            p.row_hi = min(p.row_hi, visible.y1)
            if p.row_hi <= p.row_lo:
                p.row_lo = 0
                p.row_hi = 0
            out.append(p^)
        return out^

    def _prepare_one(
        mut self,
        mut res: Resources,
        mut p: _Prepared,
        c: RenderCommand,
        scale: Float64,
        pre: Transform,
        surface: PixelBox,
        visible: PixelBox,
    ) raises:
        """Fill `p` with what `_replay` draws `c` from, deciding each part
        as `_replay` does, from the part of `surface` it can be seen on,
        `visible`: the command and its outer shadow are each checked against
        it before anything is built for them, or, for text, once laying it out
        has bounded it."""
        var m = pre @ c.transform
        var text = c.payload.isa[TextPayload]()
        var image = c.payload.isa[ImagePayload]()
        if casts_outer_shadow(c):
            var sh = shadow_command(c, _frame_scale(scale, pre))
            var sm = pre @ sh.transform
            var blur = shadow_blur_px(c, sm, scale)
            var box = shadow_box(sh, sm, scale, blur)
            # `_one` skips a hard shadow that covers nothing.
            p.casts = meets(box, visible) and covers_pixels(sh)
            if not p.casts:
                pass
            elif text:
                p.shadow_glyphs = _layout_text(res, sh, scale, sm, blur)
                box = _glyph_box(sh, sm, scale, p.shadow_glyphs)
                p.casts = meets(box, visible)
                if p.casts:
                    p.reach(box)
            else:
                p.reach(box)
                if blur > 0 and image:
                    self._prepare_image_shadow(
                        res, p, sh, sm, blur, surface, visible
                    )
                elif blur > 0 and not blurs_analytically(sh):
                    p.shadow = shape_shadow_mask(sh, sm, scale, blur, visible)
        # The inset shadow of a region or a curve stays inside it.
        var box = shape_box(c, m, scale)
        p.draws = meets(box, visible)
        if not p.draws:
            return
        if casts_inset_shadow(c):
            var sm = pre @ shadow_transform(c, _frame_scale(scale, pre))
            var grid = self.antialiasing._cpu_grid()
            if text or image:
                p.inset_layer = inset_layer(
                    c, m, sm, scale, grid, visible, res.text[], res.images
                )
                if p.inset_layer:
                    ref layer = p.inset_layer.value()
                    p.reach((layer.y, layer.y + layer.pixels.height))
                return
            var uncovered = inset_uncovered(c, m, sm, scale, grid, visible)
            if uncovered:
                p.uncovered = ArcPointer(uncovered.take())
        if text:
            p.glyphs = _layout_text(res, c, scale, m, 0)
            box = _glyph_box(c, m, scale, p.glyphs)
            p.draws = meets(box, visible)
            if p.draws:
                p.reach(box)
            return
        p.reach(box)
        # `_replay` draws an inset-shadowed shape through
        # `_with_inset_shadow`, which cuts its own pieces.
        if not casts_inset_shadow(c) and c.is_shape() and _drawn_as_pieces(c):
            # Cut as `_shape` would cut it: on the antialiasing grid.
            var grid = self.antialiasing._cpu_grid()
            var g = Float64(grid)
            var fine = Transform(scale=g) @ m
            var widened = widened_hairline(c, m, scale)
            var within = PixelBox(
                visible.x0 * grid,
                visible.y0 * grid,
                visible.x1 * grid,
                visible.y1 * grid,
            )
            p.pieces = ArcPointer(
                shape_pieces(
                    widened.value(), fine, scale * g, within=within
                ) if widened else shape_pieces(
                    c, fine, scale * g, within=within
                )
            )

    def _prepare_image_shadow(
        mut self,
        mut res: Resources,
        mut p: _Prepared,
        c: RenderCommand,
        m: Transform,
        blur: Int,
        surface: PixelBox,
        visible: PixelBox,
    ):
        """The image silhouette command `c` blurred by `blur` device
        pixels, where it reaches `visible`: a share of the mask cached for
        its size when upright, or a mask built for it under a transform that
        turns it. The cached mask is made for the whole `surface`, so an image
        drawn under several clips shares it."""
        ref image = c.payload[ImagePayload]
        if image.image not in res.images:
            return
        try:
            ref img = res.images[image.image]
            if not upright(m):
                p.shadow = image_shadow_mask(
                    c, m, img.pixels[].unsafe_ptr(), blur, visible
                )
                return
            var r = upright_rect(
                m, image.center.x, image.center.y, image.w, image.h
            )
            var needed = ShadowPart.needed(r, visible, blur)
            if needed.box.is_empty():
                return
            var key = shadow_mask_key(
                image.image, r.width, r.height, blur, image.scaling
            )
            p.cached_shadow = self.shadow_masks.find(key, needed)
            if not p.cached_shadow:
                var part = ShadowPart.around(r, surface, blur)
                var made = ArcPointer(
                    blur_image_alpha(
                        img.pixels[].unsafe_ptr(),
                        img.width,
                        img.height,
                        part,
                        Float64(blur) / 2.0,
                        image.scaling,
                    )
                )
                _ = self.shadow_masks.add(key, part, made)
                p.cached_shadow = self.shadow_masks.find(key, needed)
        except:
            pass  # unreachable: both keys were just checked

    def _clip_rows[
        o: Origin[mut=True]
    ](
        self,
        res: Resources,
        mut scratch: _Scratch,
        clips: List[_Clip],
        boxes: List[PixelBox],
        s: Surface[o],
        scale: Float64,
        pre: Transform,
    ) raises -> List[_ClipRows]:
        """Every clip of the frame as the rows of `s` it keeps, in id order.

        Each region is replayed through `_one` onto a recording surface
        `grid` times finer, as `_shape` antialiases a shape, so its rows keep
        exactly the coverage the same shape would paint, and then
        intersected with its parent's, which comes earlier. Only the rows of
        its box in `boxes` are replayed, and none of a clip that keeps
        nothing.
        """
        var grid = self.antialiasing._cpu_grid()
        var g = Float64(grid)
        var out = List[_ClipRows](capacity=len(clips))
        for i in range(len(clips)):
            ref box = boxes[i]
            if box.is_empty():
                out.append(_ClipRows(s.height))
                continue
            var runs = List[Int]()
            var recorder = Pointer(to=runs).unsafe_origin_cast[
                MutUntrackedOrigin
            ]()
            var fine = (
                Surface[o](s.px, s.width * grid, s.height * grid)
                ._recording_into(recorder)
                ._within_rows(box.y0 * grid, box.y1 * grid)
            )
            var region = clips[i].region.copy()
            self._one(
                res,
                scratch,
                fine,
                region,
                scale * g,
                Transform(scale=g) @ pre,
                _Prepared(),
            )
            var own = _ClipRows(runs, s.width, s.height, clips[i].invert, grid)
            _ = runs^
            var parent = clips[i].parent
            if parent == 0:
                out.append(own^)
            else:
                out.append(own.intersect(out[parent - 1]))
        return out^

    def _one[
        o: Origin[mut=True]
    ](
        self,
        res: Resources,
        mut scratch: _Scratch,
        s: Surface[o],
        c: RenderCommand,
        scale: Float64,
        pre: Transform,
        prepared: _Prepared,
        as_shadow: Bool = False,
    ) raises:
        """Replay `c` onto `s`, its stroke aligned first: the one place, so
        its shadows and the shape itself see the same geometry. Copies `c`
        only when there is something to align.

        `prepared` is what `_prepare` made for the command; `as_shadow`
        says `c` is that command's outer shadow, drawn from its shadow's
        part.

        A region, text, or an image whose transform can't be undone, such as
        after `canvas.scale(0)`, covers nothing, shadows included, and is
        skipped here, so no rasteriser inverts it (see `covers_pixels`)."""
        if not covers_pixels(c):
            return
        var offset = stroke_offset(c, pre @ c.transform, scale)
        if offset > 0.0:
            self._replay(
                res,
                scratch,
                s,
                aligned_stroke(c, offset),
                scale,
                pre,
                prepared,
                as_shadow,
            )
        else:
            self._replay(res, scratch, s, c, scale, pre, prepared, as_shadow)

    def _replay[
        o: Origin[mut=True]
    ](
        self,
        res: Resources,
        mut scratch: _Scratch,
        s: Surface[o],
        c: RenderCommand,
        scale: Float64,
        pre: Transform,
        prepared: _Prepared,
        as_shadow: Bool,
    ) raises:
        # The one place the pre-matrix is composed, so no per-kind helper has
        # to remember to do it.
        var m = pre @ c.transform
        # Likewise the blend mode: every raster loop reads it off the surface.
        var t = s._with_blend_mode(c.paint.blend_mode)
        # An outer shadow is the command's silhouette, replayed under it
        # through this same dispatch.
        if prepared.casts and casts_outer_shadow(c):
            var sh = shadow_command(c, _frame_scale(scale, pre))
            var sm = pre @ sh.transform
            var blur = shadow_blur_px(c, sm, scale)
            if blur == 0:
                self._one(
                    res, scratch, s, sh, scale, pre, prepared, as_shadow=True
                )
            elif blurs_analytically(sh):
                _blurred_shadow(t, sh, scale, sm)
            elif c.payload.isa[TextPayload]():
                self._text(t, sh, scale, sm, prepared.shadow_glyphs)
            elif c.payload.isa[ImagePayload]():
                self._image_shadow(t, sh, sm, prepared)
            elif is_lowered(sh) and prepared.shadow:
                ref placed = prepared.shadow.value()
                blit_alpha(
                    t,
                    placed.mask.pixels.unsafe_ptr(),
                    placed.mask.width,
                    placed.mask.height,
                    placed.x,
                    placed.y,
                    c.paint.shadow_color,
                )
        if not prepared.draws and not as_shadow:
            return
        # An inset shadow is drawn with the command, inside it.
        if casts_inset_shadow(c):
            self._with_inset_shadow(scratch, t, c, scale, m, prepared)
            return
        if c.payload.isa[ClearPayload]():
            if c.paint.fill_source:
                var paint = scratch.fill_paint(c, m)
                for row in range(t._row_lo, t._row_hi):
                    fill_span(t, row * t.width * 4, t.width, paint)
            else:
                fill_all(t, c.paint.fill_color)
        elif c.is_shape():
            # A shadow is its own command, so it cuts its own pieces.
            if as_shadow:
                self._shape(scratch, t, c, scale, m)
            else:
                self._shape(scratch, t, c, scale, m, prepared.pieces)
        elif c.payload.isa[ImagePayload]():
            self._image(res, t, c, scale, m)
        elif c.payload.isa[TextPayload]():
            if as_shadow:
                self._text(t, c, scale, m, prepared.shadow_glyphs)
            else:
                self._text(t, c, scale, m, prepared.glyphs)
        elif c.payload.isa[LetterboxPayload]():
            self._letterbox(t, c)

    def _with_inset_shadow[
        o: Origin[mut=True]
    ](
        self,
        mut scratch: _Scratch,
        s: Surface[o],
        c: RenderCommand,
        scale: Float64,
        m: Transform,
        prepared: _Prepared,
    ) raises:
        """Draw `c` with its inset shadow composited in the same pass (see
        `_inset.mojo`), from what `_prepare` built for it: text and images
        as one layer with the shadow mixed in, a region or a curve with the
        shadow mixed into the paint of its interior, its fill or a curve's
        stroke. A region whose fill is hidden is drawn with a transparent
        one, so its interior still takes the shadow."""
        if c.payload.isa[TextPayload]() or c.payload.isa[ImagePayload]():
            if prepared.inset_layer:
                ref layer = prepared.inset_layer.value()
                blit_image(
                    s,
                    layer.pixels.data.unsafe_ptr(),
                    layer.pixels.width,
                    layer.pixels.height,
                    layer.x,
                    layer.y,
                    layer.pixels.width,
                    layer.pixels.height,
                )
            return
        if not prepared.uncovered:
            # No interior to cast it in.
            self._shape(scratch, s, c, scale, m)
            return
        var shade = _InsetShade(
            c.paint.shadow_color, prepared.uncovered.value()
        )
        var drawn = c.copy()
        var base: FillPaint
        if not c.is_region():
            base = c.paint.stroke_color
        elif c.paint._fill_visible():
            base = _fill_paint(c, m)
        else:
            base = Color.TRANSPARENT
            # Visible to every rasteriser's test; what it paints is `base`.
            drawn.paint.fill_enabled = True
            drawn.paint.fill_source = None
            drawn.paint.fill_color = Color.WHITE
        scratch.inset_paint = FillPaint(base, shade)
        self._shape(scratch, s, drawn, scale, m)
        scratch.inset_paint = None

    def _shape[
        o: Origin[mut=True]
    ](
        self,
        mut scratch: _Scratch,
        s: Surface[o],
        c: RenderCommand,
        scale: Float64,
        m: Transform,
        pieces: Optional[ArcPointer[Pieces]] = None,
    ) raises:
        """Draw the shape `c`, antialiased at `antialiasing`, from `pieces`
        when `_prepare` cut them.

        Antialiased, the shape is drawn by its own rasteriser onto a
        recording surface `grid` times finer, its device mapping and pixel
        scale both multiplied by `grid`, and the runs it records composited
        as coverage (`_coverage.mojo`). So each pixel is painted once, however
        the shape's pieces overlap. Without antialiasing, a shape is painted
        straight onto `s`, unless its stroke may overlap itself where that
        would show (`strokes_over_itself`): that one is composited as
        coverage too, on a grid of 1. A recording surface is a clip region
        being rasterised, already on the grid by `_clip_rows`, so it records
        the shape's runs as they are.

        A stroke is at least a pixel of `s` thick, not of the finer grid, so
        a thinner one is widened first (`widened_hairline`).
        """
        var grid = self.antialiasing._cpu_grid()
        if (grid == 1 and not strokes_over_itself(c)) or s._recording:
            self._shape_pixels(scratch, s, c, scale, m, pieces)
            return
        var runs = scratch.coverage_runs^
        scratch.coverage_runs = List[Int]()
        runs.clear()
        var recorder = Pointer(to=runs).unsafe_origin_cast[MutUntrackedOrigin]()
        # The window's rows, `grid` times finer: nothing outside is recorded.
        var fine = (
            Surface[o](s.px, s.width * grid, s.height * grid)
            ._recording_into(recorder)
            ._within_rows(s._row_lo * grid, s._row_hi * grid)
        )
        var g = Float64(grid)
        var fine_m = Transform(scale=g) @ m
        # Pieces already cut hold a widened stroke.
        var widened = Optional[RenderCommand]()
        if not pieces:
            widened = widened_hairline(c, m, scale)
        if widened:
            self._shape_pixels(
                scratch, fine, widened.value(), scale * g, fine_m
            )
        else:
            self._shape_pixels(scratch, fine, c, scale * g, fine_m, pieces)
        var coverage = scratch.coverage^
        scratch.coverage = CoverageScratch()
        # The one paint the per-pixel runs take: a region's fill, or a
        # line's or a curve's stroke with its inset shadow.
        var paint = scratch.fill_paint(c, m) if c.is_region() else (
            scratch.stroke_paint(c)
        )
        composite_coverage(s, runs, grid, paint, coverage)
        scratch.coverage = coverage^
        scratch.coverage_runs = runs^

    def _shape_pixels[
        o: Origin[mut=True]
    ](
        self,
        scratch: _Scratch,
        s: Surface[o],
        c: RenderCommand,
        scale: Float64,
        m: Transform,
        prepared: Optional[ArcPointer[Pieces]] = None,
    ) raises:
        """Draw the shape `c` by pixel centres: a rectangle or a circle by
        its own rasteriser, a plain triangle in one pass, every other kind
        as the pieces `shape_pieces` cuts it into: a dashed stroke too.
        `prepared`, when given, is those pieces, already cut."""
        var dashed = c.paint._stroke_dashed()
        if c.payload.isa[RectPayload]() and not dashed:
            self._rect(scratch, s, c, scale, m)
        elif c.payload.isa[CirclePayload]() and not dashed:
            self._circle(scratch, s, c, scale, m)
        elif is_plain_triangle(c):
            if c.paint._fill_visible():
                ref g = c.payload[TrianglePayload].corners
                var p1 = m._apply_xy(g[0], g[1])
                var p2 = m._apply_xy(g[2], g[3])
                var p3 = m._apply_xy(g[4], g[5])
                fill_triangle(
                    s,
                    p1[0],
                    p1[1],
                    p2[0],
                    p2[1],
                    p3[0],
                    p3[1],
                    scratch.fill_paint(c, m),
                )
        elif prepared:
            self._pieces(scratch, s, c, m, prepared.value()[])
        else:
            var within = PixelBox(0, s._row_lo, s.width, s._row_hi)
            self._pieces(
                scratch, s, c, m, shape_pieces(c, m, scale, within=within)
            )

    def _pieces[
        o: Origin[mut=True]
    ](
        self,
        scratch: _Scratch,
        s: Surface[o],
        c: RenderCommand,
        m: Transform,
        pieces: Pieces,
    ):
        """Fill `c`'s pieces, its fill's and its stroke's."""
        if pieces.has_fill():
            fill_pieces(
                s,
                pieces.fill_quads,
                pieces.fill_polygons,
                scratch.fill_paint(c, m),
            )
        if pieces.has_stroke():
            fill_pieces(
                s,
                pieces.stroke_quads,
                pieces.stroke_polygons,
                scratch.stroke_paint(c),
            )

    def _rect[
        o: Origin[mut=True]
    ](
        self,
        scratch: _Scratch,
        s: Surface[o],
        c: RenderCommand,
        scale: Float64,
        m: Transform,
    ):
        var W = s.width
        ref rect = c.payload[RectPayload]
        if rect.w == 0.0 or rect.h == 0.0:
            return
        var x = rect.center.x
        var y = rect.center.y
        var lx0 = x - rect.w / 2.0
        var ly0 = y - rect.h / 2.0
        var lx1 = x + rect.w / 2.0
        var ly1 = y + rect.h / 2.0

        var r_local = rect_corner_radius(rect.corner_radius, rect.w, rect.h)

        if uniform(m) and r_local <= 0.0:
            # Axis-aligned and sharp: map the two opposite corners and order
            # them, since the y flip in the base mapping sends the smaller
            # world y to the larger pixel row. Rounded corners take the
            # general path below, which splits each row into fill and stroke
            # so a translucent rectangle composites once.
            var p0 = m._apply_xy(lx0, ly0)
            var p1 = m._apply_xy(lx1, ly1)
            var x0 = Int(min(p0[0], p1[0]))
            var y0 = Int(min(p0[1], p1[1]))
            var iw = Int(abs(p1[0] - p0[0]))
            var ih = Int(abs(p1[1] - p0[1]))
            # The stroke is an inset ring, so the fill stops where it starts.
            var sw = 0
            if c.paint._stroke_visible():
                sw = stroke_thickness_px(c.paint, m, scale)
            if 2 * sw >= iw or 2 * sw >= ih:
                # Thicker than the rectangle: all stroke, nothing to fill.
                if sw > 0:
                    fill_pixels(
                        s, x0, y0, x0 + iw, y0 + ih, c.paint.stroke_color
                    )
                elif c.paint._fill_visible():
                    fill_pixels(
                        s, x0, y0, x0 + iw, y0 + ih, scratch.fill_paint(c, m)
                    )
                return
            if c.paint._fill_visible():
                fill_pixels(
                    s,
                    x0 + sw,
                    y0 + sw,
                    x0 + iw - sw,
                    y0 + ih - sw,
                    scratch.fill_paint(c, m),
                )
            if sw > 0:
                var sc = c.paint.stroke_color
                fill_pixels(s, x0, y0, x0 + iw, y0 + sw, sc)
                fill_pixels(s, x0, y0 + ih - sw, x0 + iw, y0 + ih, sc)
                fill_pixels(s, x0, y0 + sw, x0 + sw, y0 + ih - sw, sc)
                fill_pixels(s, x0 + iw - sw, y0 + sw, x0 + iw, y0 + ih - sw, sc)
        elif uniform(m):
            # Axis-aligned and rounded: per row, the outer rounded span and
            # the inner one (inset by the stroke, its corners `sw` smaller
            # and sharp once the stroke is wider than they are); stroke
            # either side of the inner span, fill inside it, so a
            # translucent rectangle composites once.
            var p0 = m._apply_xy(lx0, ly0)
            var p1 = m._apply_xy(lx1, ly1)
            var x0 = Float64(Int(min(p0[0], p1[0])))
            var y0 = Float64(Int(min(p0[1], p1[1])))
            var iw = Float64(Int(abs(p1[0] - p0[0])))
            var ih = Float64(Int(abs(p1[1] - p0[1])))
            var pr = r_local * pixel_scale(m, scale)
            var fill_visible = c.paint._fill_visible()
            var sw = 0.0
            if c.paint._stroke_visible():
                sw = Float64(stroke_thickness_px(c.paint, m, scale))
            var fill_col = scratch.fill_paint(c, m)
            var stroke_col = c.paint.stroke_color
            for row in range(
                max(Int(y0), s._row_lo), min(Int(y0 + ih), s._row_hi)
            ):
                var yc = Float64(row) + 0.5
                var outer = _rounded_box_row(x0, y0, iw, ih, pr, yc, W)
                if outer[1] <= outer[0]:
                    continue
                var row_off = row * W
                if sw == 0.0:
                    if fill_visible:
                        fill_span(
                            s,
                            (row_off + outer[0]) * 4,
                            outer[1] - outer[0],
                            fill_col,
                        )
                    continue
                var inner = _rounded_box_row(
                    x0 + sw,
                    y0 + sw,
                    iw - 2.0 * sw,
                    ih - 2.0 * sw,
                    max(pr - sw, 0.0),
                    yc,
                    W,
                )
                if inner[1] <= inner[0]:
                    fill_span(
                        s,
                        (row_off + outer[0]) * 4,
                        outer[1] - outer[0],
                        stroke_col,
                    )
                    continue
                if inner[0] > outer[0]:
                    fill_span(
                        s,
                        (row_off + outer[0]) * 4,
                        inner[0] - outer[0],
                        stroke_col,
                    )
                if fill_visible:
                    fill_span(
                        s,
                        (row_off + inner[0]) * 4,
                        inner[1] - inner[0],
                        fill_col,
                    )
                if outer[1] > inner[1]:
                    fill_span(
                        s,
                        (row_off + inner[1]) * 4,
                        outer[1] - inner[1],
                        stroke_col,
                    )
        else:
            # Rotated/sheared: the inverse mapping is still affine (no
            # perspective row), so a device column maps to local space by
            # `local0 + col * (minv[0,0], minv[1,0])`, linear in `col`. The
            # rect's containment test is two independent range checks (`lx`
            # inside `[lx0,lx1]`, `ly` inside `[ly0,ly1]`), and each is linear
            # in `col`, so `_affine_row_span` solves the qualifying column
            # range directly per axis instead of walking pixels; the row's
            # covered run is their intersection. A stroke splits that run
            # into an inner fill span (same solve, shrunk by the stroke
            # width) and up to two stroke spans flanking it, mirroring the
            # uniform circle branch below. Not bit-exact with the old
            # per-pixel test (an edge pixel may land one column off), which
            # this phase's exactness policy accepts and `test_gpu_parity.mojo`
            # gates.
            var minv = m.inverse()
            var b = device_bounds(m, lx0, ly0, lx1, ly1, s.width, s.height)
            var sw_f = local_stroke_thickness(c, m, scale)
            var step_x = minv._xx
            var step_y = minv._yx
            var inv_step_x = 1.0 / step_x if step_x != 0.0 else 0.0
            var inv_step_y = 1.0 / step_y if step_y != 0.0 else 0.0
            if r_local <= 0.0:
                var fill_enabled = c.paint._fill_visible()
                var stroke_enabled = c.paint._stroke_visible()
                var fill_col = scratch.fill_paint(c, m)
                var stroke_col = c.paint.stroke_color
                for row in range(max(b[1], s._row_lo), min(b[3], s._row_hi)):
                    var local0 = minv._apply_xy(
                        Float64(b[0]) + 0.5, Float64(row) + 0.5
                    )
                    var A = local0[0]
                    var B = local0[1]
                    var row_off = row * W
                    var xr = _affine_row_span(
                        A, step_x, inv_step_x, b[0], lx0, lx1, b[0], b[2]
                    )
                    var yr = _affine_row_span(
                        B, step_y, inv_step_y, b[0], ly0, ly1, b[0], b[2]
                    )
                    var outer_lo = max(xr[0], yr[0])
                    var outer_hi = min(xr[1], yr[1])
                    if outer_lo > outer_hi:
                        continue
                    if not stroke_enabled:
                        if fill_enabled:
                            fill_span(
                                s,
                                (row_off + outer_lo) * 4,
                                outer_hi - outer_lo + 1,
                                fill_col,
                            )
                        continue
                    var xi = _affine_row_span(
                        A,
                        step_x,
                        inv_step_x,
                        b[0],
                        lx0 + sw_f,
                        lx1 - sw_f,
                        outer_lo,
                        outer_hi + 1,
                    )
                    var yi = _affine_row_span(
                        B,
                        step_y,
                        inv_step_y,
                        b[0],
                        ly0 + sw_f,
                        ly1 - sw_f,
                        outer_lo,
                        outer_hi + 1,
                    )
                    var inner_lo = max(xi[0], yi[0])
                    var inner_hi = min(xi[1], yi[1])
                    if inner_lo <= inner_hi:
                        if fill_enabled:
                            fill_span(
                                s,
                                (row_off + inner_lo) * 4,
                                inner_hi - inner_lo + 1,
                                fill_col,
                            )
                        if inner_lo > outer_lo:
                            fill_span(
                                s,
                                (row_off + outer_lo) * 4,
                                inner_lo - outer_lo,
                                stroke_col,
                            )
                        if inner_hi < outer_hi:
                            fill_span(
                                s,
                                (row_off + inner_hi + 1) * 4,
                                outer_hi - inner_hi,
                                stroke_col,
                            )
                    else:
                        fill_span(
                            s,
                            (row_off + outer_lo) * 4,
                            outer_hi - outer_lo + 1,
                            stroke_col,
                        )
            else:
                # Same outer/inner span shape as the sharp path above, but
                # both spans come from `_rounded_rect_row_span` instead of a
                # plain two-axis intersection. The inner (fill) shape is
                # inset by the stroke width on both the rect and its
                # radius; when that leaves the radius at or below zero,
                # `_rounded_rect_row_span`'s own `r <= 0` branch falls back
                # to the sharp two-axis test, so a corner too thick for its
                # stroke gets a sharp inner silhouette rather than a
                # negative radius.
                var fill_enabled = c.paint._fill_visible()
                var stroke_enabled = c.paint._stroke_visible()
                var fill_col = scratch.fill_paint(c, m)
                var stroke_col = c.paint.stroke_color
                var r2 = r_local * r_local
                var a = step_x * step_x + step_y * step_y
                var inv_2a = 1.0 / (2.0 * a) if abs(a) >= 1e-18 else 0.0
                var inner_r = r_local - sw_f
                var inner_r2 = inner_r * inner_r if inner_r > 0.0 else 0.0
                for row in range(max(b[1], s._row_lo), min(b[3], s._row_hi)):
                    var local0 = minv._apply_xy(
                        Float64(b[0]) + 0.5, Float64(row) + 0.5
                    )
                    var A0 = local0[0]
                    var B0 = local0[1]
                    var row_off = row * W
                    var outer = _rounded_rect_row_span(
                        A0,
                        B0,
                        b[0],
                        step_x,
                        step_y,
                        inv_step_x,
                        inv_step_y,
                        a,
                        inv_2a,
                        lx0,
                        ly0,
                        lx1,
                        ly1,
                        r_local,
                        r2,
                        b[0],
                        b[2],
                    )
                    var outer_lo = outer[0]
                    var outer_hi = outer[1]
                    if outer_lo > outer_hi:
                        continue
                    if not stroke_enabled:
                        if fill_enabled:
                            fill_span(
                                s,
                                (row_off + outer_lo) * 4,
                                outer_hi - outer_lo + 1,
                                fill_col,
                            )
                        continue
                    var inner = _rounded_rect_row_span(
                        A0,
                        B0,
                        b[0],
                        step_x,
                        step_y,
                        inv_step_x,
                        inv_step_y,
                        a,
                        inv_2a,
                        lx0 + sw_f,
                        ly0 + sw_f,
                        lx1 - sw_f,
                        ly1 - sw_f,
                        inner_r,
                        inner_r2,
                        outer_lo,
                        outer_hi + 1,
                    )
                    var inner_lo = inner[0]
                    var inner_hi = inner[1]
                    if inner_lo <= inner_hi:
                        if fill_enabled:
                            fill_span(
                                s,
                                (row_off + inner_lo) * 4,
                                inner_hi - inner_lo + 1,
                                fill_col,
                            )
                        if inner_lo > outer_lo:
                            fill_span(
                                s,
                                (row_off + outer_lo) * 4,
                                inner_lo - outer_lo,
                                stroke_col,
                            )
                        if inner_hi < outer_hi:
                            fill_span(
                                s,
                                (row_off + inner_hi + 1) * 4,
                                outer_hi - inner_hi,
                                stroke_col,
                            )
                    else:
                        fill_span(
                            s,
                            (row_off + outer_lo) * 4,
                            outer_hi - outer_lo + 1,
                            stroke_col,
                        )

    def _circle[
        o: Origin[mut=True]
    ](
        self,
        scratch: _Scratch,
        s: Surface[o],
        c: RenderCommand,
        scale: Float64,
        m: Transform,
    ):
        var W = s.width
        var H = s.height
        ref circle = c.payload[CirclePayload]
        var cx = circle.center.x
        var cy = circle.center.y
        var r = circle.r
        if r == 0.0:
            return
        var r2 = r * r

        if uniform(m):
            # A uniform scale keeps a circle a circle, so it stays a distance
            # test, just in pixels rather than world units.
            var p = m._apply_xy(cx, cy)
            # Pixel centres sit at +0.5, so moving the centre back by half a
            # pixel lets the row spans test integer columns and rows.
            var pcx = p[0] - 0.5
            var pcy = p[1] - 0.5
            var pr = r * pixel_scale(m, scale)
            var pr2 = pr * pr
            var pr_inner = pr - Float64(stroke_thickness_px(c.paint, m, scale))
            # No column is within a negative square: a stroke too thick to
            # leave any fill covers the whole circle.
            var pr_inner2 = pr_inner * pr_inner if pr_inner > 0.0 else -1.0
            var x0 = max(Int(pcx - pr), 0)
            var y0 = max(Int(pcy - pr), s._row_lo)
            var x1 = min(Int(pcx + pr) + 1, W)
            var y1 = min(Int(pcy + pr) + 1, s._row_hi)
            # Whether every row's whole span is fill: only with no stroke.
            var full_fill = (
                c.paint._fill_visible() and not c.paint._stroke_visible()
            )
            var fill_enabled = c.paint._fill_visible()
            var stroke_enabled = c.paint._stroke_visible()
            var fill_col = scratch.fill_paint(c, m)
            var stroke_col = c.paint.stroke_color
            for row in range(y0, y1):
                var dy = Float64(row) - pcy
                _circle_arc_row(
                    s,
                    row * W,
                    pcx,
                    dy,
                    pr2,
                    pr_inner2,
                    x0,
                    x1,
                    full_fill,
                    stroke_enabled,
                    fill_enabled,
                    fill_col,
                    stroke_col,
                )
        else:
            # Same trick as the rotated rect branch above, adapted to a
            # quadratic: a device column maps to local space by `local0 +
            # col * (step_x, step_y)`, so substituting into `dx^2 + dy^2 <=
            # r^2` turns the row's containment test into `a*col^2 + b*col +
            # c <= 0` with `a = step_x^2 + step_y^2` constant across the
            # whole shape. `_ellipse_row_span` solves that directly instead
            # of walking pixels; stroke handling mirrors the uniform branch
            # above (outer span, then a shrunk inner span for the fill,
            # flanked by up to two stroke spans). Not bit-exact with the old
            # per-pixel walk, which this phase's exactness policy accepts.
            var minv = m.inverse()
            var b = device_bounds(m, cx - r, cy - r, cx + r, cy + r, W, H)
            var step_x = minv._xx
            var step_y = minv._yx
            var fill_enabled = c.paint._fill_visible()
            var stroke_enabled = c.paint._stroke_visible()
            var fill_col = scratch.fill_paint(c, m)
            var stroke_col = c.paint.stroke_color
            var full_fill = not stroke_enabled
            var a = step_x * step_x + step_y * step_y
            var inv_2a = 1.0 / (2.0 * a)
            var r_inner = r - local_stroke_thickness(c, m, scale)
            var r_inner2 = r_inner * r_inner if r_inner > 0.0 else -1.0
            for row in range(max(b[1], s._row_lo), min(b[3], s._row_hi)):
                var local0 = minv._apply_xy(
                    Float64(b[0]) + 0.5, Float64(row) + 0.5
                )
                var dx0 = local0[0] - cx
                var dy0 = local0[1] - cy
                var row_off = row * W
                var bcoef = 2.0 * (dx0 * step_x + dy0 * step_y)
                var c_outer = dx0 * dx0 + dy0 * dy0 - r2
                var outer = _ellipse_row_span(
                    a, bcoef, c_outer, inv_2a, b[0], b[0], b[2]
                )
                var ol = outer[0]
                var oh = outer[1]
                if ol > oh:
                    continue
                if full_fill:
                    if fill_enabled:
                        fill_span(s, (row_off + ol) * 4, oh - ol + 1, fill_col)
                    continue
                var c_inner = dx0 * dx0 + dy0 * dy0 - r_inner2
                var inner = _ellipse_row_span(
                    a, bcoef, c_inner, inv_2a, b[0], ol, oh + 1
                )
                var il = inner[0]
                var ih = inner[1]
                if il <= ih:
                    if fill_enabled:
                        fill_span(s, (row_off + il) * 4, ih - il + 1, fill_col)
                    if il > ol:
                        fill_span(s, (row_off + ol) * 4, il - ol, stroke_col)
                    if ih < oh:
                        fill_span(
                            s, (row_off + ih + 1) * 4, oh - ih, stroke_col
                        )
                else:
                    fill_span(s, (row_off + ol) * 4, oh - ol + 1, stroke_col)

    def _image[
        o: Origin[mut=True]
    ](
        self,
        res: Resources,
        s: Surface[o],
        c: RenderCommand,
        scale: Float64,
        m: Transform,
    ) raises:
        ref image = c.payload[ImagePayload]
        if image.image not in res.images:
            return
        # Bound by reference so the pixels stay in the cache rather than being
        # copied out of it once per render.
        ref img = res.images[image.image]
        var silhouette = Optional(
            c.paint.fill_color
        ) if image.silhouette else None
        if not upright(m):
            blit_image_mapped(
                s,
                img.pixels[].unsafe_ptr(),
                img.width,
                img.height,
                image_mapping(
                    m,
                    image.center.x,
                    image.center.y,
                    image.w,
                    image.h,
                    img.width,
                    img.height,
                ),
                silhouette,
                image.tint,
                self.antialiasing._cpu_grid(),
                image.scaling,
            )
            return
        var r = upright_rect(
            m, image.center.x, image.center.y, image.w, image.h
        )
        blit_image(
            s,
            img.pixels[].unsafe_ptr(),
            img.width,
            img.height,
            r.x,
            r.y,
            r.width,
            r.height,
            silhouette,
            image.tint,
            image.scaling,
        )

    def _image_shadow[
        o: Origin[mut=True]
    ](self, s: Surface[o], c: RenderCommand, m: Transform, prepared: _Prepared):
        """The silhouette command `c` blurred, from the mask `_prepare`
        built: laid over the same destination rect `_image` uses when
        upright, or placed where it was built for a turned image."""
        if prepared.shadow:
            ref placed = prepared.shadow.value()
            blit_alpha(
                s,
                placed.mask.pixels.unsafe_ptr(),
                placed.mask.width,
                placed.mask.height,
                placed.x,
                placed.y,
                c.paint.fill_color,
            )
        elif prepared.cached_shadow:
            ref image = c.payload[ImagePayload]
            var r = upright_rect(
                m, image.center.x, image.center.y, image.w, image.h
            )
            ref shadow = prepared.cached_shadow.value()
            ref mask = shadow.mask[]
            blit_alpha(
                s,
                mask.pixels.unsafe_ptr(),
                mask.width,
                mask.height,
                r.x + shadow.part.box.x0 - mask.pad,
                r.y + shadow.part.box.y0 - mask.pad,
                c.paint.fill_color,
            )

    def _text[
        o: Origin[mut=True]
    ](
        self,
        s: Surface[o],
        c: RenderCommand,
        scale: Float64,
        m: Transform,
        glyphs: List[LaidGlyph],
    ):
        """Draw the text command `c` from `glyphs`, laid out for it by
        `_prepare`. Upright, the layout is already in device pixels;
        otherwise each glyph is mapped through `glyph_transform`. `canvas.text`
        already skips recording when `text_color` is fully transparent; text
        has no other visibility gate (fill is unrelated)."""
        ref text = c.payload[TextPayload]
        var color = text.style[].text_color
        if text_upright(m):
            draw_glyphs(s, glyphs, color)
        else:
            var sf = pixel_scale(m, scale)
            draw_glyphs_mapped(
                s,
                glyphs,
                glyph_transform(m, text.position.x, text.position.y, sf),
                color,
            )

    def _letterbox[o: Origin[mut=True]](self, s: Surface[o], c: RenderCommand):
        var W = s.width
        var H = s.height
        ref bars = c.payload[LetterboxPayload]
        var cx0 = Int(bars.x0)
        var cy0 = Int(bars.y0)
        var cx1 = Int(bars.x1)
        var cy1 = Int(bars.y1)
        var col = c.paint.fill_color
        if cy0 > 0:
            fill_pixels(s, 0, 0, W, cy0, col)
        if cy1 < H:
            fill_pixels(s, 0, cy1, W, H, col)
        if cx0 > 0:
            fill_pixels(s, 0, cy0, cx0, cy1, col)
        if cx1 < W:
            fill_pixels(s, cx1, cy0, W, cy1, col)
