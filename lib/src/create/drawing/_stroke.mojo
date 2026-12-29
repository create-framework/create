"""Stroke alignment: a region's stroke moved out from its edge.

Every region kind draws its stroke as an inset ring, inside the shape's
edge. `CENTER` and `OUTSIDE` reuse that: the shape is grown by how far the
stroke moves out (`stroke_offset`), and the inset ring of the grown shape is
the aligned stroke, its fill the grown shape eroded by the thickness. Both
replays align a command once, before its shadows and the shape itself
(`CpuReplay._one`, `FramePlanner._command`), so the shape, its hard, blurred, and
inset shadows, pixel reads, and captures all see the same geometry, and no
rasteriser knows about alignment.

`widened_hairline` keeps a stroke at least a pixel thick where the CPU replay
draws it on a grid finer than the frame's.
"""

from create.math.transform import Transform

from ._command import RenderCommand, grow_region
from ._shadow import local_stroke_thickness
from ._transform import pixel_scale
from .stroke_align import StrokeAlign


def stroke_offset(c: RenderCommand, m: Transform, scale: Float64) -> Float64:
    """How far `c`'s stroke moves out past its edge, in local units: 0 when
    nothing is to align (`INSIDE`, no visible stroke, or a kind without an
    inside). A fraction of the stroke as the rasterisers draw it under the
    device matrix `m`, whole pixels, so `OUTSIDE` puts its inner edge on
    the shape's exactly."""
    if not c.is_region():
        return 0.0
    var fraction = c.paint.stroke_alignment._offset_fraction()
    if fraction == 0.0 or not c.paint._stroke_visible():
        return 0.0
    return fraction * local_stroke_thickness(c, m, scale)


def aligned_stroke(c: RenderCommand, offset: Float64) -> RenderCommand:
    """`c` grown by `offset` (from `stroke_offset`), so its inset stroke
    is the aligned one, and marked `INSIDE` so nothing grows it twice.

    `grow_region` grows it, turning its corners by the stroke join, so the
    stroke's outer edge is the one a stroke centred on the edge would
    have. `stroke_grow` records the grow, so `_fill_box` keeps a gradient
    where the shape is.
    """
    var a = c.copy()
    a.paint.stroke_alignment = StrokeAlign.INSIDE
    a.stroke_grow = offset
    grow_region(a, offset)
    return a^


def widened_hairline(
    c: RenderCommand, m: Transform, scale: Float64
) -> Optional[RenderCommand]:
    """`c` with its stroke a pixel thick under the device matrix `m`, when it
    is thinner than that; `None` when there is nothing to widen.

    `stroke_thickness_px` keeps a stroke to at least one pixel of the grid it
    is drawn on, which antialiased is a fraction of a pixel of the frame. The
    GPU, the shadows, and `stroke_offset` all go by the frame's pixels."""
    if not c.paint._stroke_visible():
        return None
    var density = pixel_scale(m, scale)
    if density <= 0.0 or c.paint.stroke_thickness * density >= 1.0:
        return None
    var widened = c.copy()
    widened.paint.stroke_thickness = 1.0 / density
    return widened^
