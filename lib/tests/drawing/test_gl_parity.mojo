"""One shape kind at a time, rendered on both backends, compared structurally.

The CPU replay is the reference implementation — every geometry decision the
GL path makes exists to agree with it — and `lib/tests/drawing/test_tessellate.mojo`
only checks the arithmetic that leads up to a triangle. This is the other
half: that the triangle, once rasterised by a driver, lands where the CPU put
it.

**Why the comparison is structural, not pixel-exact.** Two rasterisers cannot
agree on exact pixels and neither is wrong for it: coverage is integer
arithmetic in `_raster.blend` and float arithmetic in the fragment shader, an
edge that falls between two pixel centres is claimed by the CPU's fill rule
or the GPU's and the two rules are not the same rule, and a glyph's coverage
multiplies the fill alpha on both sides but in a different order and
precision. A prior version of this test asserted a one-pixel dilation of each
backend's ink mask, which worked but pinned both rasterisers to *hard* edges
forever — an antialiased GPU edge is not a one-pixel dilation of a hard one,
so that tolerance would have had to widen until it caught nothing.

So this test asserts what a real divergence breaks and a fill-rule
disagreement or antialiasing cannot: each shape's bounding box, centroid and
pixel coverage, each within a tolerance sized for rasteriser disagreement,
plus the interior colour away from every edge. One frame per shape kind,
rather than everything at once, because a failure then names the shape
instead of a pixel count.

Both directions were verified by breaking an emitter on purpose before this
was committed: shifting `_mapped_quad` down two pixels on the rect case fails
the bounding-box assertion, and changing the tessellator's fill colour fails
the interior colour assertion.

**Every shape is compared twice**: with antialiasing off, and at `MEDIUM`,
the level `run` and `run_headless` draw at, where the CPU samples each
pixel on a grid and the GPU multisamples. The same tolerances hold at both:
an antialiased edge moves a shape's ink mask by no more than a fill rule
does. At `MEDIUM` the interior colour also skips pixels near an edge
between two colours inside the ink, such as a stroke against its shadow,
which the two backends smooth differently, just as they do the shape's
outer edge. The second pass sees what the first can't: a translucent
shape whose pieces overlap is painted twice there by both backends with
antialiasing off, so they agree, but at `MEDIUM` the CPU merges every
piece's coverage before blending and the GPU doesn't.

**It skips with no GL context at all.** SDL3's offscreen video driver gives a
working GL 3.3 context with no display, so `pixi run test` falls back to it
when `DISPLAY`, `WAYLAND_DISPLAY` and `XDG_RUNTIME_DIR` are all unset — this
test only skips if `GLWindow` construction itself raises.
"""

from std.math import abs, max, min
from std.testing import TestSuite, assert_true

from create import *
from create.drawing._surface import MemorySurface
from create._native import Slot, at
from create.app._driver import _Driver, _Host
from create.app._step import step
from create.drawing._gl import GL
from create.drawing._gl_target import _GLTarget
from create.drawing._gl_backend import GLRenderer
from create.drawing.canvas import _PersistentCanvasState
from create.app._window import GLWindow

comptime _DESIGN_W = 200
comptime _DESIGN_H = 150
comptime _PIXEL_W = 240
"""Wider than the design, so `FIT` leaves a letterbox bar on each side while
the scale factor stays exactly 1 — a resampled image would be comparing two
interpolation rules rather than two backends."""
comptime _PIXEL_H = 150

comptime _CONTENT_X0 = (_PIXEL_W - _DESIGN_W) // 2
comptime _CONTENT_X1 = _CONTENT_X0 + _DESIGN_W
comptime _CONTENT_Y0 = (_PIXEL_H - _DESIGN_H) // 2
comptime _CONTENT_Y1 = _CONTENT_Y0 + _DESIGN_H
"""The FIT-mapped content rect, at the scale-1 mapping documented on
`_PIXEL_W`. Masking outside it excludes the letterbox bars, which are a
constant black rather than `_BACKGROUND` and would otherwise swamp every
shape's bounding box and centroid with two fixed strips neither backend
moves."""

comptime _BACKGROUND = Color(0x20, 0x30, 0x40)
comptime _INK_THRESHOLD = 8
"""How far from the background a pixel has to be to count as rendered on."""

comptime _BBOX_TOLERANCE = 2
"""Pixels either edge of a shape's bounding box may differ by. Sized for the
fill-rule disagreement documented above, same as the old dilation radius."""
comptime _CENTROID_TOLERANCE = 1.5
"""How far a shape's ink centroid may differ, in pixels."""
comptime _COVERAGE_TOLERANCE = 0.10
"""Relative difference the two backends' ink pixel counts may differ by."""
comptime _INTERIOR_ERROR_LIMIT = 2.0
"""Mean absolute channel error, out of 255, at pixels at least one pixel
inside both backends' ink — i.e. nowhere near an edge disagreement."""
comptime _FLAT_LIMIT = 24
"""How far, out of 255, a channel may vary across an antialiased frame's
interior pixel's neighbourhood: more than a gradient changes over
`_INTERIOR_MARGIN` pixels, less than an edge between two colours."""
comptime _INTERIOR_MARGIN = 3
"""Pixels a candidate must stay clear of any ink/background disagreement.
1 was enough while every shape's edges were straight, but a rounded
corner's fill/stroke boundary is itself a curve, and the GPU tessellator
renders it as a fan of straight segments rather than the CPU rasteriser's
exact circle test — the same kind of disagreement the outer edge is
already allowed, just one pixel wider where two colours meet on an arc."""

comptime _SHAPE_RECT = 0
comptime _SHAPE_STROKED_RECT = 1
comptime _SHAPE_CIRCLE = 2
comptime _SHAPE_LINE = 3
comptime _SHAPE_TRIANGLE = 4
comptime _SHAPE_IMAGE = 5
comptime _SHAPE_TEXT = 6
comptime _SHAPE_ROTATED_RECT = 7
comptime _SHAPE_ROUNDED_RECT = 8
comptime _SHAPE_ROUNDED_TRIANGLE = 9
comptime _SHAPE_SHADOWED_RECT = 10
comptime _SHAPE_SHADOWED_CIRCLE = 11
comptime _SHAPE_SHADOWED_TRIANGLE = 12
comptime _SHAPE_SHADOWED_LINE = 13
comptime _SHAPE_SHADOWED_TEXT = 14
comptime _SHAPE_SHADOWED_IMAGE = 15
comptime _SHAPE_BLURRED_RECT = 16
comptime _SHAPE_BLURRED_RING = 17
comptime _SHAPE_BLURRED_CIRCLE = 18
comptime _SHAPE_BLURRED_TRIANGLE = 19
comptime _SHAPE_BLURRED_TRIANGLE_RING = 20
comptime _SHAPE_BLURRED_LINE = 21
comptime _SHAPE_BLURRED_TEXT = 22
comptime _SHAPE_BLURRED_IMAGE = 23
comptime _SHAPE_INSET_RECT = 24
comptime _SHAPE_BLURRED_INSET_RECT = 25
comptime _SHAPE_INSET_ROUNDED_RECT = 26
comptime _SHAPE_BLURRED_INSET_ROUNDED_RECT = 27
comptime _SHAPE_INSET_CIRCLE = 28
comptime _SHAPE_BLURRED_INSET_CIRCLE = 29
comptime _SHAPE_INSET_TRIANGLE = 30
comptime _SHAPE_BLURRED_INSET_TRIANGLE = 31
comptime _SHAPE_BEZIER = 32
comptime _SHAPE_TRANSLUCENT_BEZIER = 33
comptime _SHAPE_SHADOWED_BEZIER = 34
comptime _SHAPE_BLURRED_BEZIER = 35
comptime _SHAPE_SPLINE = 36
comptime _SHAPE_TRANSLUCENT_CLOSED_SPLINE = 37
comptime _SHAPE_SHADOWED_CLOSED_SPLINE = 38
comptime _SHAPE_BLURRED_CLOSED_SPLINE = 39
comptime _SHAPE_TRANSLUCENT_ARC = 40
comptime _SHAPE_SECTOR = 41
comptime _SHAPE_TRANSLUCENT_PAC_MAN = 42
comptime _SHAPE_STROKED_DISC_SECTOR = 43
comptime _SHAPE_SHADOWED_SECTOR = 44
comptime _SHAPE_BLURRED_SECTOR_RING = 45
comptime _SHAPE_POLYGON = 46
comptime _SHAPE_CONCAVE_POLYGON = 47
comptime _SHAPE_TRANSLUCENT_STAR = 48
comptime _SHAPE_PENTAGRAM = 49
comptime _SHAPE_SHADOWED_STAR = 50
comptime _SHAPE_BLURRED_POLYGON_RING = 51
comptime _SHAPE_GRADIENT_RECT = 52
comptime _SHAPE_GRADIENT_ROUNDED_RECT = 53
comptime _SHAPE_RADIAL_CIRCLE = 54
comptime _SHAPE_RADIAL_ELLIPSE = 55
comptime _SHAPE_ROTATED_GRADIENT_RECT = 56
comptime _SHAPE_TRANSLUCENT_GRADIENT_RECT = 57
comptime _SHAPE_GRADIENT_TRIANGLE = 58
comptime _SHAPE_GRADIENT_ROUNDED_TRIANGLE = 59
comptime _SHAPE_GRADIENT_SECTOR = 60
comptime _SHAPE_GRADIENT_STAR = 61
comptime _SHAPE_ITALIC_TEXT = 62
comptime _SHAPE_ROUNDED_STAR = 63
comptime _SHAPE_ROUNDED_PENTAGRAM = 64
comptime _SHAPE_ROUNDED_PAC_MAN = 65
comptime _SHAPE_GRADIENT_ROUNDED_SECTOR = 66
comptime _SHAPE_ROTATED_IMAGE = 67
comptime _SHAPE_BLURRED_ROTATED_IMAGE = 68
comptime _SHAPE_ROTATED_TEXT = 69
comptime _SHAPE_BLURRED_ROTATED_TEXT = 70
comptime _SHAPE_STYLE_ROUNDED_RECT = 71
comptime _SHAPE_ROUND_CAPPED_LINE = 72
comptime _SHAPE_SQUARE_CAPPED_LINE = 73
comptime _SHAPE_ROUND_CAPPED_BEZIER = 74
comptime _SHAPE_SQUARE_CAPPED_BEZIER = 75
comptime _SHAPE_ROUND_CAPPED_ARC = 76
comptime _SHAPE_SQUARE_CAPPED_ARC = 77
comptime _SHAPE_BLURRED_ROUND_LINE = 78
comptime _SHAPE_BLURRED_SQUARE_LINE = 79
comptime _SHAPE_BLURRED_ROUND_BEZIER = 80
comptime _SHAPE_BLURRED_SQUARE_BEZIER = 81
comptime _SHAPE_ALIGNED = 82
"""The first of 32 aligned-stroke cases: eight region kinds, each centred and
outside, each without and then with a blurred shadow (`_draw_aligned`)."""
comptime _SHAPE_DASHED = 114
"""The first of 20 dashed-stroke cases: the eight region kinds, a line and a
Bézier, each without and then with a blurred shadow (`_draw_dashed`)."""
comptime _SHAPE_INSET = 134
"""The first of the inset shadows cut from masks, one per kind
(`_draw_inset`, named by `_INSET_NAMES`)."""
comptime _INSET_NAMES: List[String] = [
    "inset rounded triangle",
    "inset sector",
    "blurred inset sector",
    "inset star",
    "blurred inset ellipse",
    "inset bezier",
    "blurred inset round line",
    "inset text",
    "blurred inset turned text",
    "inset image",
    "blurred inset turned image",
]
comptime _SHAPE_PATHS = _SHAPE_INSET + len(_INSET_NAMES)
"""The first of the path cases (`_draw_path`, named by `_PATH_NAMES`)."""
comptime _PATH_NAMES: List[String] = [
    "translucent stroked path ring",
    "stroked path tab",
    "blurred path ring",
    "dashed path ring",
    "stroked open path",
]
comptime _SHAPE_COUNT = _SHAPE_PATHS + len(_PATH_NAMES)

comptime _SHADOW_INK = Color(0x10, 0x10, 0x10)
"""Opaque and far from `_BACKGROUND`, so a shadow counts as ink and its
colour is compared like any fill's."""


def _shadowed(s: Style) -> Style:
    """`s` casting a hard, opaque shadow down-right."""
    return s.with(
        shadow_enabled=True,
        shadow=_SHADOW_INK,
        shadow_offset=Vector(8, -8),
        shadow_blur=0.0,
    )


def _blurred(s: Style) -> Style:
    """`s` casting a soft shadow: sigma 4, so it fades out 16 pixels past
    the silhouette. Both backends evaluate the same coverage functions at
    pixel centres, so the soft band compares like any interior colour."""
    return _shadowed(s).with(shadow_blur=8.0)


def _inset(s: Style, blur: Float64 = 0.0) -> Style:
    """`s` with an opaque inset shadow, its band along the top-left inner
    edges. Over a light fill the band is compared like any interior colour;
    over no fill it is the only ink inside the stroke."""
    return _shadowed(s).with(shadow_inset=True, shadow_blur=blur)


def _aligned_parts(i: Int) -> Tuple[Int, StrokeAlign, Bool]:
    """The `i`-th aligned case's region kind, alignment and whether it casts
    a blurred shadow."""
    var alignment = StrokeAlign.CENTER if (i // 8) % 2 == 0 else (
        StrokeAlign.OUTSIDE
    )
    return (i % 8, alignment, i >= 16)


def _draw_aligned(mut canvas: Canvas, i: Int) raises:
    var parts = _aligned_parts(i)
    var kind = parts[0]
    var look = Style(
        fill=Color(0x40, 0xC0, 0xE0),
        stroke=Color(0x30, 0x30, 0xA0),
        stroke_thickness=8,
        stroke_alignment=parts[1],
    )
    if parts[2]:
        look = _blurred(look)
    with canvas.style(look):
        _draw_region(canvas, kind)


def _dashed_parts(i: Int) -> Tuple[Int, Bool]:
    """The `i`-th dashed case's kind (`_draw_dashed`) and whether it casts a
    blurred shadow."""
    return (i % 10, i >= 10)


def _draw_dashed(mut canvas: Canvas, i: Int) raises:
    """A dashed stroke on each kind: preset dashes with round caps on the
    odd kinds, exact lengths with butt caps on the even ones."""
    var parts = _dashed_parts(i)
    var kind = parts[0]
    var look = Style(
        fill=Color(0x40, 0xC0, 0xE0),
        stroke=Color(0x30, 0x30, 0xA0),
        stroke_thickness=6,
        stroke_dash=StrokeDash.DASHED if kind % 2 == 1 else StrokeDash(14, 8),
        stroke_cap=StrokeCap.ROUND if kind % 2 == 1 else StrokeCap.BUTT,
    )
    if parts[1]:
        look = _blurred(look)
    with canvas.style(look):
        if kind < 8:
            _draw_region(canvas, kind)
        elif kind == 8:
            canvas.line((-80, -40), (80, 30))
        else:
            canvas.bezier((-80, -40), (-20, 60), (20, -60), (80, 40))


def _draw_path(mut canvas: Canvas, i: Int) raises:
    """A shape of two outlines, its hole showing the background, one of
    lines and a curve, and an open path (`_PATH_NAMES`)."""
    var ring = Shape(Circle((0, 0), 80)).add(Ellipse((10, 0), 70, 50))
    if i == 0:
        with canvas.style(
            fill=Color(0xE0, 0x60, 0x40, 0xA0),
            stroke=Color(0x30, 0x30, 0xA0, 0xA0),
            stroke_thickness=6,
        ):
            canvas.draw(ring)
    elif i == 1:
        var tab = (
            Path((-70, -50))
            .line_to((70, -50))
            .line_to((70, 10))
            .bezier_to((70, 90), (-70, 90), (-70, 10))
            .close()
        )
        with canvas.style(
            fill=Color(0x40, 0xC0, 0xE0),
            stroke=Color(0x30, 0x30, 0xA0),
            stroke_thickness=5,
        ):
            canvas.draw(tab)
    elif i == 2:
        with canvas.style(
            _blurred(Style(fill=Color(0xFF, 0xC0, 0x20), stroke_thickness=4))
        ):
            canvas.draw(ring)
    elif i == 3:
        with canvas.style(
            fill=Color(0x40, 0xC0, 0xE0),
            stroke=Color(0x30, 0x30, 0xA0),
            stroke_thickness=6,
            stroke_dash=StrokeDash(14, 8),
        ):
            canvas.draw(ring)
    else:
        var hook = (
            Path((-70, -50))
            .line_to((50, -50))
            .arc_to((50, 0), PI)
            .bezier_to((20, 80), (-40, 80), (-70, 20))
        )
        with canvas.style(
            fill=Color(0x40, 0xC0, 0xE0),
            stroke=Color(0x30, 0x30, 0xA0, 0xC0),
            stroke_thickness=8,
            stroke_cap=StrokeCap.ROUND,
        ):
            canvas.draw(hook)


def _draw_region(mut canvas: Canvas, kind: Int) raises:
    """One of the eight region kinds the aligned and dashed cases share."""
    if kind == 0:
        canvas.rectangle((0, 0), 80, 50)
    elif kind == 1:
        canvas.rectangle((0, 0), 80, 50, corner_radius=12)
    elif kind == 2:
        canvas.circle((0, 0), 35)
    elif kind == 3:
        canvas.sector((0, 0), 50, 0.3, 4.0)
    elif kind == 4:
        canvas.draw(Polygon.star((0, 0), 55, 25, 5))
    elif kind == 5:
        with canvas.transform(Transform(rotation=0.4)):
            canvas.ellipse((0, 0), 100, 50)
    elif kind == 6:
        canvas.capsule((-35, -15), (35, 15), 22)
    else:
        canvas.triangle((-45, -30), (45, -30), (0, 40), corner_radius=8)


def _draw_inset(mut canvas: Canvas, i: Int, block: Image) raises:
    """The `i`-th inset case: a hard, opaque inset shadow over a light fill,
    or soft where the name says blurred. `block` is a solid image."""
    if i == 0:
        # Rounded far more than the offset, so the silhouette's rounded
        # corners land well inside the interior.
        with canvas.style(
            _inset(Style(fill=Color(0xF0, 0xE0, 0xC0), stroke_enabled=False))
        ):
            canvas.triangle((-60, -45), (50, -45), (-5, 50), corner_radius=30)
    elif i == 1:
        # No fill: the band is the only ink inside the stroke.
        var s = _inset(
            Style(stroke=Color(0x30, 0x60, 0xC0), stroke_thickness=4)
        )
        s = s.with(shadow_spread=3.0)
        with canvas.style(s):
            canvas.sector((-10, -5), 60, 0.3, 4.5)
    elif i == 2:
        with canvas.style(
            _inset(
                Style(fill=Color(0xF0, 0xE0, 0xC0), stroke_enabled=False),
                8.0,
            )
        ):
            canvas.sector((-10, -5), 60, 0.3, 4.5)
    elif i == 3:
        var s = _inset(
            Style(
                fill=Color(0xF0, 0xE0, 0xC0),
                stroke=Color(0x30, 0x60, 0xC0),
                stroke_thickness=4,
            )
        )
        s = s.with(shadow_spread=2.0)
        with canvas.style(s):
            canvas.draw(Polygon.star((-10, 0), 70, 35, 5))
    elif i == 4:
        with canvas.style(
            _inset(
                Style(fill=Color(0xF0, 0xE0, 0xC0), stroke_enabled=False),
                8.0,
            )
        ):
            canvas.ellipse((-10, 0), 150, 100)
    elif i == 5:
        # Thick, so the stroke has an inside a few pixels from every edge.
        with canvas.style(
            _inset(Style(stroke=Color(0xF0, 0xE0, 0xC0), stroke_thickness=24))
        ):
            canvas.bezier((-70, -40), (-60, 60), (40, -60), (60, 40))
    elif i == 6:
        with canvas.style(
            _inset(
                Style(
                    stroke=Color(0xF0, 0xE0, 0xC0),
                    stroke_thickness=30,
                    stroke_cap=StrokeCap.ROUND,
                ),
                8.0,
            )
        ):
            canvas.line((-60, -30), (50, 30))
    elif i == 7:
        # Large and bold, so the stems have an inside away from their edges.
        with canvas.style(
            _inset(
                Style(
                    text_color=Color(0xF0, 0xE0, 0xC0),
                    font_size=110,
                    font_weight=FontWeight.BLACK,
                )
            )
        ):
            canvas.text("HI", (0, 0))
    elif i == 8:
        with canvas.style(
            _inset(
                Style(
                    text_color=Color(0xF0, 0xE0, 0xC0),
                    font_size=110,
                    font_weight=FontWeight.BLACK,
                ),
                8.0,
            )
        ):
            with canvas.transform(Transform(rotation=0.3)):
                canvas.text("HI", (0, 0))
    elif i == 9:
        # Large, so the band and the untouched middle both have an inside
        # away from the edges.
        with canvas.style(_inset(Style())):
            canvas.image(block, (-10, 0), 100, 100)
    elif i == 10:
        with canvas.style(_inset(Style(), 8.0)):
            with canvas.transform(Transform(rotation=0.5)):
                canvas.image(block, (-10, 0), 100, 100)


def _shape_name(shape: Int) -> String:
    if shape >= _SHAPE_PATHS:
        return materialize[_PATH_NAMES]()[shape - _SHAPE_PATHS]
    if shape >= _SHAPE_INSET:
        return materialize[_INSET_NAMES]()[shape - _SHAPE_INSET]
    if shape >= _SHAPE_DASHED:
        var parts = _dashed_parts(shape - _SHAPE_DASHED)
        var kinds: List[String] = [
            "rect",
            "rounded rect",
            "circle",
            "sector",
            "star",
            "turned ellipse",
            "capsule",
            "rounded triangle",
            "line",
            "bezier",
        ]
        return ("blurred " if parts[1] else "") + "dashed " + kinds[parts[0]]
    if shape >= _SHAPE_ALIGNED:
        var parts = _aligned_parts(shape - _SHAPE_ALIGNED)
        var kinds: List[String] = [
            "rect",
            "rounded rect",
            "circle",
            "sector",
            "star",
            "turned ellipse",
            "capsule",
            "rounded triangle",
        ]
        return (
            ("blurred " if parts[2] else "")
            + kinds[parts[0]]
            + " stroked "
            + String(parts[1])
        )
    if shape == _SHAPE_RECT:
        return "rect"
    elif shape == _SHAPE_STROKED_RECT:
        return "stroked rect"
    elif shape == _SHAPE_CIRCLE:
        return "circle"
    elif shape == _SHAPE_LINE:
        return "line"
    elif shape == _SHAPE_TRIANGLE:
        return "triangle"
    elif shape == _SHAPE_IMAGE:
        return "image"
    elif shape == _SHAPE_TEXT:
        return "text"
    elif shape == _SHAPE_ITALIC_TEXT:
        return "italic text"
    elif shape == _SHAPE_ROTATED_RECT:
        return "rotated rect"
    elif shape == _SHAPE_ROUNDED_RECT:
        return "rounded rect"
    elif shape == _SHAPE_ROUNDED_TRIANGLE:
        return "rounded triangle"
    elif shape == _SHAPE_SHADOWED_RECT:
        return "shadowed rect"
    elif shape == _SHAPE_SHADOWED_CIRCLE:
        return "shadowed circle"
    elif shape == _SHAPE_SHADOWED_TRIANGLE:
        return "shadowed triangle"
    elif shape == _SHAPE_SHADOWED_LINE:
        return "shadowed line"
    elif shape == _SHAPE_SHADOWED_TEXT:
        return "shadowed text"
    elif shape == _SHAPE_SHADOWED_IMAGE:
        return "shadowed image"
    elif shape == _SHAPE_BLURRED_RECT:
        return "blurred rect"
    elif shape == _SHAPE_BLURRED_RING:
        return "blurred rounded ring"
    elif shape == _SHAPE_BLURRED_CIRCLE:
        return "blurred circle"
    elif shape == _SHAPE_BLURRED_TRIANGLE:
        return "blurred triangle"
    elif shape == _SHAPE_BLURRED_TRIANGLE_RING:
        return "blurred triangle ring"
    elif shape == _SHAPE_BLURRED_TEXT:
        return "blurred text"
    elif shape == _SHAPE_BLURRED_IMAGE:
        return "blurred image"
    elif shape == _SHAPE_INSET_RECT:
        return "inset rect"
    elif shape == _SHAPE_BLURRED_INSET_RECT:
        return "blurred inset rect"
    elif shape == _SHAPE_INSET_ROUNDED_RECT:
        return "inset rounded rect"
    elif shape == _SHAPE_BLURRED_INSET_ROUNDED_RECT:
        return "blurred inset rounded rect"
    elif shape == _SHAPE_INSET_CIRCLE:
        return "inset circle"
    elif shape == _SHAPE_BLURRED_INSET_CIRCLE:
        return "blurred inset circle"
    elif shape == _SHAPE_INSET_TRIANGLE:
        return "inset triangle"
    elif shape == _SHAPE_BLURRED_INSET_TRIANGLE:
        return "blurred inset rounded triangle"
    elif shape == _SHAPE_BEZIER:
        return "bezier"
    elif shape == _SHAPE_TRANSLUCENT_BEZIER:
        return "translucent bezier"
    elif shape == _SHAPE_SHADOWED_BEZIER:
        return "shadowed bezier"
    elif shape == _SHAPE_BLURRED_BEZIER:
        return "blurred bezier"
    elif shape == _SHAPE_SPLINE:
        return "spline"
    elif shape == _SHAPE_TRANSLUCENT_CLOSED_SPLINE:
        return "translucent closed spline"
    elif shape == _SHAPE_SHADOWED_CLOSED_SPLINE:
        return "shadowed closed spline"
    elif shape == _SHAPE_BLURRED_CLOSED_SPLINE:
        return "blurred closed spline"
    elif shape == _SHAPE_TRANSLUCENT_ARC:
        return "translucent arc"
    elif shape == _SHAPE_SECTOR:
        return "sector"
    elif shape == _SHAPE_TRANSLUCENT_PAC_MAN:
        return "translucent pac-man sector"
    elif shape == _SHAPE_STROKED_DISC_SECTOR:
        return "stroked whole-turn sector"
    elif shape == _SHAPE_SHADOWED_SECTOR:
        return "shadowed sector"
    elif shape == _SHAPE_BLURRED_SECTOR_RING:
        return "blurred sector ring"
    elif shape == _SHAPE_POLYGON:
        return "polygon"
    elif shape == _SHAPE_CONCAVE_POLYGON:
        return "concave polygon"
    elif shape == _SHAPE_TRANSLUCENT_STAR:
        return "translucent star"
    elif shape == _SHAPE_PENTAGRAM:
        return "pentagram"
    elif shape == _SHAPE_ROUNDED_STAR:
        return "translucent rounded star"
    elif shape == _SHAPE_ROUNDED_PENTAGRAM:
        return "rounded pentagram"
    elif shape == _SHAPE_ROUNDED_PAC_MAN:
        return "translucent rounded pac-man sector"
    elif shape == _SHAPE_GRADIENT_ROUNDED_SECTOR:
        return "gradient rounded sector"
    elif shape == _SHAPE_STYLE_ROUNDED_RECT:
        return "rectangle rounded by the style"
    elif shape == _SHAPE_ROUND_CAPPED_LINE:
        return "round-capped line"
    elif shape == _SHAPE_SQUARE_CAPPED_LINE:
        return "square-capped line"
    elif shape == _SHAPE_ROUND_CAPPED_BEZIER:
        return "translucent round-capped bezier"
    elif shape == _SHAPE_SQUARE_CAPPED_BEZIER:
        return "square-capped bezier"
    elif shape == _SHAPE_ROUND_CAPPED_ARC:
        return "translucent round-capped arc"
    elif shape == _SHAPE_SQUARE_CAPPED_ARC:
        return "square-capped arc"
    elif shape == _SHAPE_BLURRED_ROUND_LINE:
        return "blurred round-capped line"
    elif shape == _SHAPE_BLURRED_SQUARE_LINE:
        return "blurred square-capped line"
    elif shape == _SHAPE_BLURRED_ROUND_BEZIER:
        return "blurred round-capped bezier"
    elif shape == _SHAPE_BLURRED_SQUARE_BEZIER:
        return "blurred square-capped bezier"
    elif shape == _SHAPE_SHADOWED_STAR:
        return "shadowed star"
    elif shape == _SHAPE_BLURRED_POLYGON_RING:
        return "blurred polygon ring"
    elif shape == _SHAPE_GRADIENT_RECT:
        return "gradient rect"
    elif shape == _SHAPE_GRADIENT_ROUNDED_RECT:
        return "stroked rounded gradient rect"
    elif shape == _SHAPE_RADIAL_CIRCLE:
        return "radial circle"
    elif shape == _SHAPE_RADIAL_ELLIPSE:
        return "off-centre radial ellipse"
    elif shape == _SHAPE_ROTATED_GRADIENT_RECT:
        return "rotated gradient rect"
    elif shape == _SHAPE_TRANSLUCENT_GRADIENT_RECT:
        return "translucent gradient rect"
    elif shape == _SHAPE_GRADIENT_TRIANGLE:
        return "gradient triangle"
    elif shape == _SHAPE_GRADIENT_ROUNDED_TRIANGLE:
        return "rounded gradient triangle"
    elif shape == _SHAPE_GRADIENT_SECTOR:
        return "gradient sector"
    elif shape == _SHAPE_GRADIENT_STAR:
        return "gradient star"
    elif shape == _SHAPE_ROTATED_IMAGE:
        return "rotated image"
    elif shape == _SHAPE_BLURRED_ROTATED_IMAGE:
        return "blurred rotated image"
    elif shape == _SHAPE_ROTATED_TEXT:
        return "rotated text"
    elif shape == _SHAPE_BLURRED_ROTATED_TEXT:
        return "blurred rotated text"
    else:
        return "blurred line"


def _bezier(mut canvas: Canvas):
    """An S-curve with a sharp bend."""
    canvas.draw(Bezier((-90, -50), (-60, 90), (60, -90), (90, 50)))


def _spline(mut canvas: Canvas, closed: Bool):
    """A wave through five unevenly spaced points; closed, a lopsided loop
    that turns sharply where it closes. The loop doesn't cross itself:
    where a translucent stroke does, only the CPU's antialiased replay
    paints it once."""
    canvas.spline(
        [(-90, -40), (-50, 50), (0, 10), (20, 30), (80, 40)], closed=closed
    )


@fieldwise_init
struct _Parity(Program):
    """One command kind the GL backend implements, picked by `shape`."""

    var image: Image
    var block: Image
    """Opaque and large enough that its blurred shadow clears the ink
    threshold; drawn at native size, like `image`, so neither backend
    resamples the image itself."""
    var shape: Int

    @staticmethod
    def create(mut context: Context, mut canvas: Canvas) raises -> _Parity:
        return _Parity.create(context, _SHAPE_RECT)

    @staticmethod
    def create(mut context: Context, shape: Int) raises -> _Parity:
        context.window.set_design_size(_DESIGN_W, _DESIGN_H)
        return _Parity(
            Image.load("../fixtures/test_2x2.png"),
            Image.solid(30, 30, Color(0xE0, 0x90, 0x40)),
            shape,
        )

    def update(mut self, mut context: Context, mut canvas: Canvas) raises:
        canvas.background(_BACKGROUND)

        if self.shape >= _SHAPE_PATHS:
            _draw_path(canvas, self.shape - _SHAPE_PATHS)
        elif self.shape >= _SHAPE_INSET:
            _draw_inset(canvas, self.shape - _SHAPE_INSET, self.block)
        elif self.shape >= _SHAPE_DASHED:
            _draw_dashed(canvas, self.shape - _SHAPE_DASHED)
        elif self.shape >= _SHAPE_ALIGNED:
            _draw_aligned(canvas, self.shape - _SHAPE_ALIGNED)
        elif self.shape == _SHAPE_RECT:
            with canvas.style():
                canvas.disable_stroke()
                canvas.fill(Color(0xE0, 0x40, 0x40))
                canvas.rectangle((-20, 20), 50, 30)
        elif self.shape == _SHAPE_STROKED_RECT:
            with canvas.style():
                canvas.fill(Color(0x40, 0xC0, 0xE0))
                canvas.stroke(Color.BLACK, thickness=4)
                canvas.rectangle((10, 40), 50, 30)
        elif self.shape == _SHAPE_CIRCLE:
            with canvas.style():
                canvas.disable_stroke()
                canvas.fill(Color(0xF0, 0xC0, 0x30))
                canvas.circle((-60, -20), 24)
        elif self.shape == _SHAPE_LINE:
            with canvas.style():
                canvas.stroke(Color(0x80, 0xFF, 0x80), thickness=3)
                canvas.line((-90, -60), (90, -60))
        elif self.shape == _SHAPE_TRIANGLE:
            with canvas.style():
                canvas.disable_stroke()
                canvas.fill(Color(0xA0, 0x60, 0xF0))
                canvas.triangle((20, -50), (70, -50), (45, -5))
        elif self.shape == _SHAPE_IMAGE:
            # Native size: at a scale of 1 neither backend resamples, so this
            # is testing the blit, not the filter.
            canvas.image(self.image, (70, 50), 2, 2)
        elif self.shape == _SHAPE_TEXT:
            with canvas.style():
                canvas.disable_stroke()
                canvas.text_color(Color.WHITE)
                canvas.font_size(16)
                canvas.text_alignment(Align.CENTER)
                canvas.text("parity", (0, 0))
        elif self.shape == _SHAPE_ITALIC_TEXT:
            with canvas.style(
                stroke_enabled=False,
                text_color=Color.WHITE,
                font_size=16,
                italic=True,
            ):
                canvas.text("parity", (0, 0))
        elif self.shape == _SHAPE_ROTATED_RECT:
            # Rotation defeats the axis-aligned fast path on both backends,
            # so this exercises the CPU's non-uniform inverse-mapping branch
            # against the GL tessellator's per-vertex transform — the one
            # shape kind the parity set otherwise never touches.
            with canvas.style():
                canvas.disable_stroke()
                canvas.fill(Color(0x60, 0xE0, 0x90))
                with canvas.transform(Transform(rotation=0.5)):
                    canvas.rectangle((30, -70), 40, 20)
        elif self.shape == _SHAPE_ROUNDED_RECT:
            # Filled and stroked, so both the fill's cross decomposition and
            # the stroke's inset ring get exercised on both backends.
            with canvas.style():
                canvas.fill(Color(0xE0, 0x90, 0x40))
                canvas.stroke(Color.BLACK, thickness=4)
                canvas.rectangle((-70, 40), 44, 30, corner_radius=10)
        elif self.shape == _SHAPE_SHADOWED_RECT:
            # Stroked, so the silhouette has to cover the ring as one layer.
            with canvas.style(
                _shadowed(
                    Style(
                        fill=Color(0x40, 0xC0, 0xE0),
                        stroke=Color.BLACK,
                        stroke_thickness=4,
                    )
                )
            ):
                canvas.rectangle((10, 20), 50, 30, corner_radius=6)
        elif self.shape == _SHAPE_SHADOWED_CIRCLE:
            with canvas.style(
                _shadowed(
                    Style(fill=Color(0xF0, 0xC0, 0x30), stroke_enabled=False)
                )
            ):
                canvas.circle((-60, -20), 24)
        elif self.shape == _SHAPE_SHADOWED_TRIANGLE:
            # Stroked: the silhouette grows by half the centred band.
            with canvas.style(
                _shadowed(
                    Style(
                        fill=Color(0xA0, 0x60, 0xF0),
                        stroke=Color.BLACK,
                        stroke_thickness=4,
                    )
                )
            ):
                canvas.triangle((20, -50), (70, -50), (45, -5))
        elif self.shape == _SHAPE_SHADOWED_LINE:
            with canvas.style(
                _shadowed(
                    Style(stroke=Color(0x80, 0xFF, 0x80), stroke_thickness=3)
                )
            ):
                canvas.line((-90, -40), (90, -40))
        elif self.shape == _SHAPE_SHADOWED_TEXT:
            with canvas.style(
                _shadowed(
                    Style(
                        stroke_enabled=False,
                        text_color=Color.WHITE,
                        font_size=16,
                    )
                )
            ):
                canvas.text("parity", (0, 0))
        elif self.shape == _SHAPE_SHADOWED_IMAGE:
            # Native size, like the plain image: the silhouette is the same
            # blit through the image's alpha.
            with canvas.style(_shadowed(Style())):
                canvas.image(self.image, (70, 50), 2, 2)
        elif self.shape == _SHAPE_BLURRED_RECT:
            # Sharp corners: the exact separable form.
            with canvas.style(
                _blurred(
                    Style(fill=Color(0x40, 0xC0, 0xE0), stroke_enabled=False)
                )
            ):
                canvas.rectangle((-20, 10), 60, 40)
        elif self.shape == _SHAPE_BLURRED_RING:
            # Stroke only, and thicker than sigma, so the hole shows.
            with canvas.style(
                _blurred(
                    Style(
                        stroke=Color(0xE0, 0x90, 0x40),
                        stroke_thickness=12,
                    )
                )
            ):
                canvas.rectangle((-10, 10), 90, 70, corner_radius=14)
        elif self.shape == _SHAPE_BLURRED_CIRCLE:
            with canvas.style(
                _blurred(
                    Style(fill=Color(0xF0, 0xC0, 0x30), stroke_enabled=False)
                )
            ):
                canvas.circle((-40, 0), 28)
        elif self.shape == _SHAPE_BLURRED_TRIANGLE:
            with canvas.style(
                _blurred(
                    Style(
                        fill=Color(0xA0, 0x60, 0xF0),
                        stroke=Color.BLACK,
                        stroke_thickness=4,
                    )
                )
            ):
                canvas.triangle((-50, -40), (40, -40), (0, 45))
        elif self.shape == _SHAPE_BLURRED_TRIANGLE_RING:
            with canvas.style(
                _blurred(
                    Style(stroke=Color(0x80, 0xFF, 0x80), stroke_thickness=12)
                )
            ):
                canvas.triangle((-60, -45), (50, -45), (-5, 50))
        elif self.shape == _SHAPE_BLURRED_LINE:
            # Diagonal, so the quad follows the stroke's own frame.
            with canvas.style(
                _blurred(
                    Style(stroke=Color(0x80, 0xFF, 0x80), stroke_thickness=6)
                )
            ):
                canvas.line((-70, -40), (50, 40))
        elif self.shape == _SHAPE_BLURRED_TEXT:
            # Large, so the blurred stems stay above the ink threshold.
            with canvas.style(
                _blurred(
                    Style(
                        stroke_enabled=False,
                        text_color=Color.WHITE,
                        font_size=40,
                    )
                )
            ):
                canvas.text("Il", (0, 0))
        elif self.shape == _SHAPE_BLURRED_IMAGE:
            # Both backends blit the same cached mask one-to-one.
            with canvas.style(_blurred(Style())):
                canvas.image(self.block, (-20, 10), 30, 30)
        elif self.shape == _SHAPE_INSET_RECT:
            with canvas.style(
                _inset(
                    Style(
                        fill=Color(0xF0, 0xE0, 0xC0),
                        stroke=Color(0x30, 0x60, 0xC0),
                        stroke_thickness=4,
                    )
                )
            ):
                canvas.rectangle((-10, 5), 100, 70)
        elif self.shape == _SHAPE_BLURRED_INSET_RECT:
            with canvas.style(
                _inset(
                    Style(fill=Color(0xF0, 0xE0, 0xC0), stroke_enabled=False),
                    8.0,
                )
            ):
                canvas.rectangle((-10, 5), 100, 70)
        elif self.shape == _SHAPE_INSET_ROUNDED_RECT:
            # No fill: the band is the only ink inside the stroke.
            var s = _inset(
                Style(
                    stroke=Color(0x30, 0x60, 0xC0),
                    stroke_thickness=4,
                )
            )
            s = s.with(shadow_spread=3.0)
            with canvas.style(s):
                canvas.rectangle((-10, 5), 100, 70, corner_radius=16)
        elif self.shape == _SHAPE_BLURRED_INSET_ROUNDED_RECT:
            with canvas.style(
                _inset(
                    Style(
                        fill=Color(0xF0, 0xE0, 0xC0),
                        stroke=Color(0x30, 0x60, 0xC0),
                        stroke_thickness=4,
                    ),
                    8.0,
                )
            ):
                canvas.rectangle((-10, 5), 100, 70, corner_radius=16)
        elif self.shape == _SHAPE_INSET_CIRCLE:
            with canvas.style(
                _inset(
                    Style(stroke=Color(0x30, 0x60, 0xC0), stroke_thickness=4)
                )
            ):
                canvas.circle((-20, 0), 40)
        elif self.shape == _SHAPE_BLURRED_INSET_CIRCLE:
            with canvas.style(
                _inset(
                    Style(fill=Color(0xF0, 0xE0, 0xC0), stroke_enabled=False),
                    8.0,
                )
            ):
                canvas.circle((-20, 0), 40)
        elif self.shape == _SHAPE_INSET_TRIANGLE:
            with canvas.style(
                _inset(
                    Style(
                        fill=Color(0xF0, 0xE0, 0xC0),
                        stroke=Color(0x30, 0x60, 0xC0),
                        stroke_thickness=4,
                    )
                )
            ):
                canvas.triangle((-60, -45), (50, -45), (-5, 50))
        elif self.shape == _SHAPE_BLURRED_INSET_TRIANGLE:
            with canvas.style(
                _inset(
                    Style(
                        fill=Color(0xF0, 0xE0, 0xC0),
                        stroke_enabled=False,
                    ),
                    8.0,
                )
            ):
                canvas.triangle(
                    (-60, -45), (50, -45), (-5, 50), corner_radius=10
                )
        elif self.shape == _SHAPE_BEZIER:
            with canvas.style():
                canvas.stroke(Color(0x80, 0xFF, 0x80), thickness=5)
                _bezier(canvas)
        elif self.shape == _SHAPE_TRANSLUCENT_BEZIER:
            # Translucent, so a joint painted twice would show as a darker
            # seam in the interior colour.
            with canvas.style():
                canvas.stroke(Color(0x20, 0x40, 0xFF, 0x80), thickness=8)
                _bezier(canvas)
        elif self.shape == _SHAPE_SHADOWED_BEZIER:
            with canvas.style(
                _shadowed(
                    Style(stroke=Color(0x80, 0xFF, 0x80), stroke_thickness=5)
                )
            ):
                _bezier(canvas)
        elif self.shape == _SHAPE_BLURRED_BEZIER:
            with canvas.style(
                _blurred(
                    Style(stroke=Color(0x80, 0xFF, 0x80), stroke_thickness=5)
                )
            ):
                _bezier(canvas)
        elif self.shape == _SHAPE_SPLINE:
            with canvas.style():
                canvas.stroke(Color(0x80, 0xFF, 0x80), thickness=5)
                _spline(canvas, closed=False)
        elif self.shape == _SHAPE_TRANSLUCENT_CLOSED_SPLINE:
            # Translucent, so a seam painted twice would show darker.
            with canvas.style():
                canvas.stroke(Color(0x20, 0x40, 0xFF, 0x80), thickness=8)
                _spline(canvas, closed=True)
        elif self.shape == _SHAPE_SHADOWED_CLOSED_SPLINE:
            with canvas.style(
                _shadowed(
                    Style(stroke=Color(0x80, 0xFF, 0x80), stroke_thickness=5)
                )
            ):
                _spline(canvas, closed=True)
        elif self.shape == _SHAPE_BLURRED_CLOSED_SPLINE:
            with canvas.style(
                _blurred(
                    Style(stroke=Color(0x80, 0xFF, 0x80), stroke_thickness=5)
                )
            ):
                _spline(canvas, closed=True)
        elif self.shape == _SHAPE_TRANSLUCENT_ARC:
            # Clockwise past a turn, so it closes; translucent, so the
            # closing joint would show darker if painted twice.
            with canvas.style():
                canvas.stroke(Color(0x20, 0x40, 0xFF, 0x80), thickness=8)
                canvas.arc((0, 0), 70, 0.5, -7.0)
        elif self.shape == _SHAPE_SECTOR:
            # Under a half turn, rotated, filled and stroked.
            with canvas.style():
                canvas.fill(Color(0x50, 0xA0, 0xD0))
                canvas.stroke(Color.BLACK, thickness=6)
                with canvas.transform(Transform(rotation=0.4)):
                    canvas.sector((-40, -55), 110, 0.2, 1.1)
        elif self.shape == _SHAPE_TRANSLUCENT_PAC_MAN:
            # Past a half turn, clockwise, so the tip is round; translucent,
            # so a seam between fill and stroke would show darker.
            with canvas.style():
                canvas.fill(Color(0xFF, 0xC0, 0x20, 0x80))
                canvas.stroke(Color(0x20, 0x40, 0xFF, 0x80), thickness=10)
                canvas.sector((0, 0), 65, -0.6, -(TAU - 1.2))
        elif self.shape == _SHAPE_STROKED_DISC_SECTOR:
            # A whole turn, stroke only: a ring.
            with canvas.style():
                canvas.disable_fill()
                canvas.stroke(Color(0x80, 0xFF, 0x80), thickness=8)
                canvas.sector((0, 0), 60, 1.0, TAU)
        elif self.shape == _SHAPE_SHADOWED_SECTOR:
            # Past a half turn and spread, so the shadow reaches round the
            # tip into the missing wedge.
            var s = _shadowed(
                Style(fill=Color(0xFF, 0xC0, 0x20), stroke_thickness=4)
            )
            s = s.with(shadow_spread=6.0)
            with canvas.style(s):
                canvas.sector((-10, 10), 60, 0.6, TAU - 1.2)
        elif self.shape == _SHAPE_BLURRED_SECTOR_RING:
            # Stroke only, under a half turn: the blurred mask of a ring.
            var s = _blurred(
                Style(stroke=Color(0x80, 0xFF, 0x80), stroke_thickness=8)
            )
            s = s.with(shadow_spread=3.0)
            with canvas.style(s):
                canvas.sector((-50, -40), 110, 0.2, 1.2)
        elif self.shape == _SHAPE_POLYGON:
            # A hexagon under rotation and non-uniform scale, stroked.
            with canvas.style():
                canvas.fill(Color(0x50, 0xA0, 0xD0))
                canvas.stroke(Color.BLACK, thickness=6)
                with canvas.transform(
                    Transform(rotation=0.3)
                    @ Transform(scale_x=1.3, scale_y=0.8)
                ):
                    canvas.draw(Polygon.regular((0, 0), 70, 6))
        elif self.shape == _SHAPE_CONCAVE_POLYGON:
            # An L: the stroke rounds off round the reflex corner.
            with canvas.style():
                canvas.fill(Color(0xFF, 0xC0, 0x20))
                canvas.stroke(Color.BLACK, thickness=8)
                canvas.polygon(
                    (-80, -70),
                    (80, -70),
                    (80, -10),
                    (-20, -10),
                    (-20, 70),
                    (-80, 70),
                )
        elif self.shape == _SHAPE_TRANSLUCENT_STAR:
            # Translucent, so a seam between quads would show darker.
            with canvas.style():
                canvas.fill(Color(0xFF, 0xC0, 0x20, 0x80))
                canvas.stroke(Color(0x20, 0x40, 0xFF, 0x80), thickness=8)
                canvas.draw(Polygon.star((0, 0), 80, 35, 5))
        elif self.shape == _SHAPE_PENTAGRAM:
            # Five self-crossing edges: the centre is wound twice.
            var tips = Polygon.regular((0, 0), 80, 5).vertices.copy()
            with canvas.style():
                canvas.fill(Color(0x80, 0xFF, 0x80))
                canvas.stroke(Color.BLACK, thickness=3)
                canvas.polygon(tips[0], tips[2], tips[4], tips[1], tips[3])
        elif self.shape == _SHAPE_ROUNDED_STAR:
            # Rounded tips and notches, translucent so a seam would show.
            with canvas.style():
                canvas.fill(Color(0xFF, 0xC0, 0x20, 0x80))
                canvas.stroke(Color(0x20, 0x40, 0xFF, 0x80), thickness=8)
                canvas.draw(Polygon.star((0, 0), 80, 35, 5, corner_radius=12))
        elif self.shape == _SHAPE_ROUNDED_PENTAGRAM:
            var tips = Polygon.regular((0, 0), 80, 5).vertices.copy()
            with canvas.style():
                canvas.fill(Color(0x80, 0xFF, 0x80))
                canvas.stroke(Color.BLACK, thickness=3)
                canvas.polygon(
                    tips[0], tips[2], tips[4], tips[1], tips[3], corner_radius=8
                )
        elif self.shape == _SHAPE_SHADOWED_STAR:
            # Spread, so the shadow rounds off every tip and fills the
            # notches between them.
            var s = _shadowed(
                Style(fill=Color(0xFF, 0xC0, 0x20), stroke_thickness=4)
            )
            s = s.with(shadow_spread=6.0)
            with canvas.style(s):
                canvas.draw(Polygon.star((-10, 10), 70, 30, 5))
        elif self.shape == _SHAPE_BLURRED_POLYGON_RING:
            # Stroke only, concave: the blurred mask of a ring.
            var s = _blurred(
                Style(stroke=Color(0x80, 0xFF, 0x80), stroke_thickness=8)
            )
            s = s.with(shadow_spread=3.0)
            with canvas.style(s):
                canvas.polygon(
                    (-80, -70),
                    (60, -70),
                    (60, -10),
                    (-20, -10),
                    (-20, 50),
                    (-80, 50),
                )
        elif self.shape == _SHAPE_GRADIENT_RECT:
            # Three stops, one off-centre, so the ramp has a bend in it.
            with canvas.style(stroke_enabled=False):
                canvas.fill(
                    Gradient.linear(
                        [
                            (0.0, Color(0xFF, 0x40, 0x20)),
                            (0.3, Color(0x20, 0xFF, 0x80)),
                            (1.0, Color(0x40, 0x20, 0xFF)),
                        ]
                    )
                )
                canvas.rectangle((0, 0), 160, 110)
        elif self.shape == _SHAPE_GRADIENT_ROUNDED_RECT:
            with canvas.style():
                canvas.stroke(Color.BLACK, thickness=5)
                canvas.fill(
                    Gradient.linear(
                        Color(0xFF, 0xE0, 0x40),
                        Color(0xC0, 0x20, 0x80),
                        direction=Vector(1, 1),
                    )
                )
                canvas.rectangle((0, 0), 150, 100, corner_radius=18)
        elif self.shape == _SHAPE_RADIAL_CIRCLE:
            with canvas.style(stroke_enabled=False):
                canvas.fill(
                    Gradient.radial(Color.WHITE, Color(0x20, 0x60, 0xFF))
                )
                canvas.circle((0, 0), 60)
        elif self.shape == _SHAPE_RADIAL_ELLIPSE:
            # A long box, so the radial is an ellipse, centred off its middle.
            with canvas.style(stroke_enabled=False):
                canvas.fill(
                    Gradient.radial(
                        Color(0xFF, 0xFF, 0xA0),
                        Color(0x80, 0x20, 0x20),
                        center=(-0.4, 0.3),
                    )
                )
                canvas.rectangle((0, 0), 170, 90)
        elif self.shape == _SHAPE_ROTATED_GRADIENT_RECT:
            with canvas.style(stroke_enabled=False):
                canvas.fill(
                    Gradient.linear(
                        Color(0xFF, 0x80, 0x20), Color(0x20, 0x80, 0xFF)
                    )
                )
                with canvas.transform(Transform(rotation=0.6)):
                    canvas.rectangle((0, 0), 120, 70)
        elif self.shape == _SHAPE_TRANSLUCENT_GRADIENT_RECT:
            with canvas.style(stroke_enabled=False):
                canvas.fill(
                    Gradient.linear(
                        Color(0xFF, 0x40, 0x40, 0xF0),
                        Color(0xFF, 0x40, 0x40, 0x30),
                        direction=Vector.RIGHT,
                    )
                )
                canvas.rectangle((0, 0), 160, 100)
        elif self.shape == _SHAPE_GRADIENT_TRIANGLE:
            with canvas.style():
                canvas.stroke(Color.BLACK, thickness=3)
                canvas.fill(
                    Gradient.linear(
                        Color(0xFF, 0xD0, 0x20), Color(0xD0, 0x20, 0x20)
                    )
                )
                canvas.triangle((-80, -60), (80, -50), (10, 65))
        elif self.shape == _SHAPE_GRADIENT_ROUNDED_TRIANGLE:
            with canvas.style(stroke_enabled=False):
                canvas.fill(
                    Gradient.radial(
                        Color(0xA0, 0xFF, 0xA0), Color(0x20, 0x60, 0x20)
                    )
                )
                canvas.triangle(
                    (-80, -60), (80, -50), (10, 65), corner_radius=12
                )
        elif self.shape == _SHAPE_GRADIENT_SECTOR:
            with canvas.style():
                canvas.stroke(Color.BLACK, thickness=3)
                canvas.fill(
                    Gradient.linear(
                        Color(0x40, 0xFF, 0x40),
                        Color(0x20, 0x20, 0xC0),
                        direction=Vector.RIGHT,
                    )
                )
                canvas.sector((0, 0), 65.0, 0.4, 4.8)
        elif self.shape == _SHAPE_ROUNDED_PAC_MAN:
            # Past a half turn: a concave tip, its notch filled.
            with canvas.style():
                canvas.fill(Color(0xFF, 0xC0, 0x20, 0x80))
                canvas.stroke(Color(0x20, 0x40, 0xFF, 0x80), thickness=6)
                canvas.sector((0, 0), 80.0, 0.6, 5.1, corner_radius=14)
        elif self.shape == _SHAPE_GRADIENT_ROUNDED_SECTOR:
            with canvas.style():
                canvas.stroke(Color.BLACK, thickness=3)
                canvas.fill(
                    Gradient.linear(
                        Color(0x40, 0xFF, 0x40),
                        Color(0x20, 0x20, 0xC0),
                        direction=Vector.RIGHT,
                    )
                )
                canvas.sector((0, 0), 65.0, 0.4, 1.8, corner_radius=12)
        elif self.shape == _SHAPE_STYLE_ROUNDED_RECT:
            with canvas.style(
                fill=Color(0x40, 0xC0, 0xE0),
                stroke=Color.BLACK,
                stroke_thickness=4,
                corner_radius=18,
            ):
                canvas.rectangle((0, 0), 140, 90)
        elif self.shape == _SHAPE_ROUND_CAPPED_LINE:
            with canvas.style(
                stroke=Color(0x80, 0xFF, 0x80),
                stroke_thickness=16,
                stroke_cap=StrokeCap.ROUND,
            ):
                with canvas.transform(Transform(rotation=0.3)):
                    canvas.line((-70, 0), (70, 0))
        elif self.shape == _SHAPE_SQUARE_CAPPED_LINE:
            with canvas.style(
                stroke=Color(0x80, 0xFF, 0x80),
                stroke_thickness=16,
                stroke_cap=StrokeCap.SQUARE,
            ):
                with canvas.transform(Transform(rotation=0.3)):
                    canvas.line((-70, 0), (70, 0))
        elif self.shape == _SHAPE_ROUND_CAPPED_BEZIER:
            # Translucent, so a cap painted over its end quad would show as
            # a darker seam.
            with canvas.style(
                stroke=Color(0x20, 0x40, 0xFF, 0x80),
                stroke_thickness=14,
                stroke_cap=StrokeCap.ROUND,
            ):
                _bezier(canvas)
        elif self.shape == _SHAPE_SQUARE_CAPPED_BEZIER:
            with canvas.style(
                stroke=Color(0x80, 0xFF, 0x80),
                stroke_thickness=14,
                stroke_cap=StrokeCap.SQUARE,
            ):
                _bezier(canvas)
        elif self.shape == _SHAPE_ROUND_CAPPED_ARC:
            with canvas.style(
                stroke=Color(0x20, 0x40, 0xFF, 0x80),
                stroke_thickness=14,
                stroke_cap=StrokeCap.ROUND,
            ):
                canvas.arc((0, 0), 50, 0.5, 4.0)
        elif self.shape == _SHAPE_SQUARE_CAPPED_ARC:
            with canvas.style(
                stroke=Color(0x80, 0xFF, 0x80),
                stroke_thickness=14,
                stroke_cap=StrokeCap.SQUARE,
            ):
                canvas.arc((0, 0), 50, 0.5, 4.0)
        elif (
            self.shape == _SHAPE_BLURRED_ROUND_LINE
            or self.shape == _SHAPE_BLURRED_SQUARE_LINE
        ):
            var cap = (
                StrokeCap.ROUND if self.shape
                == _SHAPE_BLURRED_ROUND_LINE else StrokeCap.SQUARE
            )
            with canvas.style(
                _blurred(
                    Style(
                        stroke=Color(0x80, 0xFF, 0x80),
                        stroke_thickness=16,
                        stroke_cap=cap,
                    )
                )
            ):
                with canvas.transform(Transform(rotation=0.3)):
                    canvas.line((-60, 0), (60, 0))
        elif (
            self.shape == _SHAPE_BLURRED_ROUND_BEZIER
            or self.shape == _SHAPE_BLURRED_SQUARE_BEZIER
        ):
            var cap = (
                StrokeCap.ROUND if self.shape
                == _SHAPE_BLURRED_ROUND_BEZIER else StrokeCap.SQUARE
            )
            with canvas.style(
                _blurred(
                    Style(
                        stroke=Color(0x80, 0xFF, 0x80),
                        stroke_thickness=14,
                        stroke_cap=cap,
                    )
                )
            ):
                _bezier(canvas)
        elif self.shape == _SHAPE_GRADIENT_STAR:
            with canvas.style(stroke_enabled=False):
                canvas.fill(
                    Gradient.linear(
                        Color(0xFF, 0xA0, 0x40), Color(0xFF, 0x60, 0xC0)
                    )
                )
                canvas.draw(Polygon.star((0, 0), 70, 30, 5))
        elif self.shape == _SHAPE_ROTATED_IMAGE:
            # A solid block, so the GPU's linear filter and the CPU's nearest
            # texel agree inside it and only the rim can differ.
            with canvas.transform(Transform(rotation=0.5)):
                canvas.image(self.block, (20, -10), 40, 40)
        elif self.shape == _SHAPE_BLURRED_ROTATED_IMAGE:
            # Not upright, so both backends blit the same uncached mask.
            with canvas.style(_blurred(Style())):
                with canvas.transform(Transform(rotation=0.5)):
                    canvas.image(self.block, (-20, 10), 30, 30)
        elif self.shape == _SHAPE_ROTATED_TEXT:
            # The same masks as upright text, read bilinearly on both.
            with canvas.style(
                stroke_enabled=False,
                text_color=Color.WHITE,
                font_size=24,
                text_alignment=Align.CENTER,
            ):
                with canvas.transform(Transform(rotation=0.5)):
                    canvas.text("parity", (0, 0))
        elif self.shape == _SHAPE_BLURRED_ROTATED_TEXT:
            with canvas.style(
                _blurred(
                    Style(
                        stroke_enabled=False,
                        text_color=Color.WHITE,
                        font_size=40,
                    )
                )
            ):
                with canvas.transform(Transform(rotation=0.5)):
                    canvas.text("Il", (0, 0))
        else:
            # Scalene (one acute, one obtuse vertex) and stroked, so both
            # the per-vertex `PI - theta` span math and the centred-stroke
            # convention are exercised against the CPU's.
            with canvas.style():
                canvas.fill(Color(0x50, 0xA0, 0xD0))
                canvas.stroke(Color.BLACK, thickness=4)
                canvas.triangle((40, 5), (95, 15), (65, 70), corner_radius=9)


def _mask(pixels: List[UInt8]) -> List[Bool]:
    """Which pixels are not the background, restricted to the content rect.

    Outside it is the letterbox, painted the same fixed colour by both
    backends regardless of what `_Parity` renders — never ink, so a shape can
    never be found out there.
    """
    var m = List[Bool](length=_PIXEL_W * _PIXEL_H, fill=False)
    for y in range(_CONTENT_Y0, _CONTENT_Y1):
        for x in range(_CONTENT_X0, _CONTENT_X1):
            var i = y * _PIXEL_W + x
            var dr = Int(pixels[i * 4]) - Int(_BACKGROUND.red)
            var dg = Int(pixels[i * 4 + 1]) - Int(_BACKGROUND.green)
            var db = Int(pixels[i * 4 + 2]) - Int(_BACKGROUND.blue)
            m[i] = max(max(abs(dr), abs(dg)), abs(db)) > _INK_THRESHOLD
    return m^


def _mask_stats(
    mask: List[Bool],
) -> Tuple[Int, Int, Int, Int, Float64, Float64, Int]:
    """Bounding box `(x0, y0, x1, y1)`, centroid `(cx, cy)`, and ink count, in
    one pass. Bbox is `(-1, -1, -1, -1)` and centroid `(0, 0)` when empty.
    """
    var x0 = _PIXEL_W
    var y0 = _PIXEL_H
    var x1 = -1
    var y1 = -1
    var sx = 0
    var sy = 0
    var count = 0
    for y in range(_PIXEL_H):
        for x in range(_PIXEL_W):
            if mask[y * _PIXEL_W + x]:
                x0 = min(x0, x)
                y0 = min(y0, y)
                x1 = max(x1, x)
                y1 = max(y1, y)
                sx += x
                sy += y
                count += 1
    if count == 0:
        return (-1, -1, -1, -1, 0.0, 0.0, 0)
    return (
        x0,
        y0,
        x1,
        y1,
        Float64(sx) / Float64(count),
        Float64(sy) / Float64(count),
        count,
    )


def _assert_structural_match(
    shape_name: String, cpu_mask: List[Bool], gpu_mask: List[Bool]
) raises:
    var cx0: Int
    var cy0: Int
    var cx1: Int
    var cy1: Int
    var ccx: Float64
    var ccy: Float64
    var ccount: Int
    cx0, cy0, cx1, cy1, ccx, ccy, ccount = _mask_stats(cpu_mask)
    var gx0: Int
    var gy0: Int
    var gx1: Int
    var gy1: Int
    var gcx: Float64
    var gcy: Float64
    var gcount: Int
    gx0, gy0, gx1, gy1, gcx, gcy, gcount = _mask_stats(gpu_mask)

    assert_true(ccount > 0, shape_name + ": the CPU backend drew nothing")
    assert_true(gcount > 0, shape_name + ": the GPU backend drew nothing")

    assert_true(
        abs(cx0 - gx0) <= _BBOX_TOLERANCE,
        shape_name
        + ": bbox left edge, cpu="
        + String(cx0)
        + " gpu="
        + String(gx0),
    )
    assert_true(
        abs(cy0 - gy0) <= _BBOX_TOLERANCE,
        shape_name
        + ": bbox top edge, cpu="
        + String(cy0)
        + " gpu="
        + String(gy0),
    )
    assert_true(
        abs(cx1 - gx1) <= _BBOX_TOLERANCE,
        shape_name
        + ": bbox right edge, cpu="
        + String(cx1)
        + " gpu="
        + String(gx1),
    )
    assert_true(
        abs(cy1 - gy1) <= _BBOX_TOLERANCE,
        shape_name
        + ": bbox bottom edge, cpu="
        + String(cy1)
        + " gpu="
        + String(gy1),
    )

    assert_true(
        abs(ccx - gcx) <= _CENTROID_TOLERANCE,
        shape_name + ": centroid x, cpu=" + String(ccx) + " gpu=" + String(gcx),
    )
    assert_true(
        abs(ccy - gcy) <= _CENTROID_TOLERANCE,
        shape_name + ": centroid y, cpu=" + String(ccy) + " gpu=" + String(gcy),
    )

    var rel = abs(Float64(ccount - gcount)) / Float64(max(ccount, gcount))
    assert_true(
        rel <= _COVERAGE_TOLERANCE,
        shape_name
        + ": coverage, cpu="
        + String(ccount)
        + " gpu="
        + String(gcount)
        + " ("
        + String(rel * 100.0)
        + "% off)",
    )


def _assert_interior_colour_matches(
    shape_name: String,
    cpu: List[UInt8],
    gpu: List[UInt8],
    cpu_mask: List[Bool],
    gpu_mask: List[Bool],
    smooth_edges: Bool,
) raises:
    """Compares channels only at pixels that are ink in both masks and whose
    full `_INTERIOR_MARGIN`-radius neighbourhood is too, so nowhere near an
    edge, where the two fill rules are entitled to disagree.

    With `smooth_edges`, the frame is antialiased, and the backends smooth
    an edge between two colours inside the ink, such as a stroke against
    its shadow, as differently as the shape's outer edge. So a pixel whose
    neighbourhood on the CPU isn't flat, any pixel in it more than
    `_FLAT_LIMIT` from the pixel's own colour, is skipped too.
    """
    var total = 0
    var count = 0
    for y in range(_INTERIOR_MARGIN, _PIXEL_H - _INTERIOR_MARGIN):
        for x in range(_INTERIOR_MARGIN, _PIXEL_W - _INTERIOR_MARGIN):
            var i = y * _PIXEL_W + x
            if not (cpu_mask[i] and gpu_mask[i]):
                continue
            var interior = True
            for dy in range(-_INTERIOR_MARGIN, _INTERIOR_MARGIN + 1):
                for dx in range(-_INTERIOR_MARGIN, _INTERIOR_MARGIN + 1):
                    var j = (y + dy) * _PIXEL_W + (x + dx)
                    if not (cpu_mask[j] and gpu_mask[j]):
                        interior = False
            if not interior:
                continue
            if smooth_edges and not _flat(cpu, x, y):
                continue
            for ch in range(3):
                var a = Int(cpu[i * 4 + ch])
                var b = Int(gpu[i * 4 + ch])
                total += a - b if a > b else b - a
            count += 1
    if count == 0:
        # Thin shapes (the line, the image at this size) may have no pixel
        # fully surrounded by ink in both masks — nothing to check.
        return
    var mean = Float64(total) / Float64(count * 3)
    assert_true(
        mean < _INTERIOR_ERROR_LIMIT,
        shape_name
        + ": interior colour mean error "
        + String(mean)
        + " exceeds the tolerance",
    )


def _flat(pixels: List[UInt8], x: Int, y: Int) -> Bool:
    """Whether every pixel within `_INTERIOR_MARGIN` of `(x, y)` is within
    `_FLAT_LIMIT` of its colour in every channel."""
    var i = y * _PIXEL_W + x
    for dy in range(-_INTERIOR_MARGIN, _INTERIOR_MARGIN + 1):
        for dx in range(-_INTERIOR_MARGIN, _INTERIOR_MARGIN + 1):
            var j = (y + dy) * _PIXEL_W + (x + dx)
            for ch in range(3):
                if abs(Int(pixels[i * 4 + ch]) - Int(pixels[j * 4 + ch])) > (
                    _FLAT_LIMIT
                ):
                    return False
    return True


def _create(
    mut context: Context, mut state: _PersistentCanvasState, shape: Int
) raises -> _Parity:
    """`_Parity.create` with the extra `shape` argument, then the mapping.

    Hand-rolled rather than the trait's own `create` because this one needs
    `shape` to pick which command it records. The viewport is derived after
    it returns, exactly as the loops do it — `create` is where the design
    size is pinned.
    """
    var program = _Parity.create(context, shape)
    context.window._set_viewport(state, _PIXEL_W, _PIXEL_H)
    return program^


def _step(
    var program: _Parity,
    mut context: Context,
    var state: _PersistentCanvasState,
) raises -> _PersistentCanvasState:
    """`step` for `program`, through a `_Driver` as the library's loops call
    it."""
    var host = Slot(_Host[_Parity]())
    at[_Host[_Parity]](host.address()).program = program^
    var driver = _Driver.of[_Parity](host.address())
    var stepped = step(driver, context, state^)
    _ = driver^
    _ = host^
    return stepped^


def _cpu_frame(shape: Int, antialiasing: Antialiasing) raises -> MemorySurface:
    """One shape's frame through the CPU backend, onto an owned buffer.

    Not `run_headless`: that drives `Program.create`'s trait method, and `_Parity` needs the extra `shape` argument to pick
    which command it records this frame. Otherwise identical to it.
    """
    var mem = MemorySurface(_PIXEL_W, _PIXEL_H)
    var state = _PersistentCanvasState()
    state._backend[].antialiasing = antialiasing
    var context = Context()
    var program = _create(context, state, shape)
    context.time._start(0)
    context.time._tick(16_000_000)
    state = _step(program^, context, state^)
    state._backend[].present(mem.surface(), state._view.scale)
    return mem^


def _gpu_frame(
    mut win: GLWindow, shape: Int, antialiasing: Antialiasing
) raises -> List[UInt8]:
    """One shape's frame through the GL backend, into an offscreen RGBA
    target.

    A framebuffer object rather than the window's own buffer: the pixel size
    has to be exactly `_PIXEL_W` x `_PIXEL_H` for the comparison to mean
    anything, and a window manager is free to hand back a different drawable.

    Returns rows top-down, matching `MemorySurface` — `GLRenderer.read_frame`
    does the flip.
    """
    var target = _GLTarget(GL(), _PIXEL_W, _PIXEL_H)

    var gl = GLRenderer()
    var state = _PersistentCanvasState()
    state._backend[].antialiasing = antialiasing
    var context = Context()
    var program = _create(context, state, shape)
    context.time._start(0)
    context.time._tick(16_000_000)
    state = _step(program^, context, state^)
    state._backend[].present_gpu(gl, _PIXEL_W, _PIXEL_H, state._view.scale)

    # The same readback `save_screenshot` uses, so the parity test and the
    # library cannot drift in how a GL frame is read or which way up it is.
    var out = gl.read_frame(_PIXEL_W, _PIXEL_H)

    # Rule 3: both renderers' GL objects are freed while the context — still
    # owned by `win`, in the caller — is current.
    _ = state^
    _ = gl^
    _ = target^
    return out^


def test_the_gl_backend_matches_the_cpu_backend() raises -> None:
    var win: GLWindow
    try:
        # Tiny and never rendered into: the frame goes to an FBO, and this exists
        # only because a GL context needs a window to belong to.
        win = GLWindow("parity", 64, 64, offscreen=True)
    except e:
        print("SKIP — no GL context:", e)
        return

    # Each case's failure is kept rather than raised, so a run reports every
    # shape that strays, not only the first.
    var failures = List[String]()
    for antialiasing in [Antialiasing.OFF, Antialiasing.MEDIUM]:
        for shape in range(_SHAPE_COUNT):
            var name = String(_shape_name(shape), " at ", antialiasing)
            var gpu = _gpu_frame(win, shape, antialiasing)
            var cpu = _cpu_frame(shape, antialiasing)

            var cpu_mask = _mask(cpu.data)
            var gpu_mask = _mask(gpu)
            try:
                _assert_structural_match(name, cpu_mask, gpu_mask)
                _assert_interior_colour_matches(
                    name,
                    cpu.data,
                    gpu,
                    cpu_mask,
                    gpu_mask,
                    antialiasing != Antialiasing.OFF,
                )
            except e:
                failures.append(String(e))

    _ = win^
    if failures:
        raise Error(len(failures), " cases failed:\n", "\n".join(failures))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
