"""`RenderCommand`s to device-space triangles, with no graphics API in sight.

The GPU backend's geometry is decided here rather than in `_gpu_renderer.mojo` so
that it is testable without a device, a window, or a GPU: everything below is
arithmetic over `Float64` producing a `List[Float32]`, and
`lib/tests/drawing/test_tessellate.mojo` asserts on the numbers directly.

**The transform is baked per vertex, not passed as a uniform.**
`_command.mojo` anticipates the matrix becoming a vertex-shader uniform, but a
per-command uniform forces one draw call per command, which is the whole cost
the batching exists to remove. Applying it on the CPU with the same
`create.math.matrix.apply` the CPU replay uses also means the two backends
cannot drift geometrically: a vertex here and a scanned pixel there come from
one function.

**Fill stops where the stroke starts.** The CPU replay decides per pixel (a
pixel is fill *or* stroke, never blended twice), so a translucent shape does
not darken under its own stroke. Overlaying a full-size fill quad with a
stroke ring would blend twice and diverge on every alpha edge, so a stroked
shape's fill is emitted inset to the stroke's inner edge instead.

Stroke width is resolved in device pixels through `stroke_thickness_px` (so the
one-pixel floor is shared with the CPU path) and converted back to local units
where the ring has to follow a rotated edge.
"""

from std.math import abs, ceil, cos, floor, max, min, sin, sqrt
from std.memory import bitcast
from create.math import PI

from create.math.transform import Transform
from create.math.point import Point

from ._command import (
    CirclePayload,
    ImagePayload,
    LetterboxPayload,
    RectPayload,
    RenderCommand,
    TrianglePayload,
    _fill_box,
)
from ._curve import _MIN_CIRCLE_SEGMENTS, circle_segments
from ._lower import is_plain_triangle, shape_pieces
from ._pieces import Pieces
from create.image.image_scaling import ImageScaling
from ._image_mapping import (
    _enlarges,
    image_corners,
    image_mapping,
    upright,
    upright_rect,
)
from create.geometry._fillet import rect_corner_radius
from ._shadow import (
    SIL_RECT,
    SIL_TRIANGLE,
    BlurredSilhouette,
    InsetRegion,
    inset_interior,
    local_stroke_thickness,
    shadow_transform,
)
from ._texture_size import texture_size
from ._transform import pixel_scale, stroke_thickness_px
from create.color.color import Color

comptime _VERTEX_FLOATS = 10
"""`x, y, u, v, rgba, mode, s0, s1, s2, s3`: one interleaved vertex, 40 bytes.

`rgba` is the colour's four bytes in one slot, red first in memory, which the
attribute layout reads as four normalised bytes: the same values in the
shader as four floats would give, in a quarter of the space.

`s0..s3` are per-mode shape parameters, zero for every mode that ignores
them. They exist for blurred shadows, whose coverage the fragment shader
computes from quantities that vary affinely across a triangle (edge
distances, a position relative to a centre), so the rasteriser's
interpolation evaluates them exactly."""
comptime _COLOR = 4
"""The slot of a vertex's `rgba`."""
comptime _MODE = 5
"""The slot of a vertex's `mode`."""
comptime _SHAPE = 6
"""The slot of a vertex's `s0`; `s1..s3` follow it."""

comptime MODE_SOLID: Float32 = 0.0
"""Colour only: the fragment shader takes this branch without sampling, so a
solid's UVs are never read and solids batch with anything."""
comptime MODE_MASK: Float32 = 1.0
"""Glyph: the sampled red channel scales the vertex colour's alpha. `s0` is
1 for an upright glyph, which reads its texel whole (see `emit_glyph`), and
0 for a turned one, which reads the atlas bilinearly."""
comptime MODE_TEXTURE: Float32 = 2.0
"""Image: the sampled RGBA multiplies the vertex colour. `s0` is the image
slot the texture is on (`FramePlanner._bind`). `s1` is 0 for pixels shaded or
drawn for the frame, read one texel a pixel. For an image it is 1, and its texels
are mixed premultiplied, so a transparent texel's colour doesn't bleed into its
edge, plus what `_snap_bits` adds."""
comptime MODE_SILHOUETTE: Float32 = 3.0
"""Image shadow: the vertex colour, its alpha scaled by the sampled alpha.
`s0` is the image slot, as for `MODE_TEXTURE`, and `s1` 1 to read the texel
whole, for an upright glyph too large for the atlas (see `emit_glyph`), or for
an image what `_snap_bits` gives."""
comptime MODE_SHADOW_BOX: Float32 = 4.0
"""Blurred rectangle, rounded rectangle, circle, or flat- or square-capped
line shadow: `uv` is the
position relative to the box's centre, `s0, s1` its half-extents, `s2` its
corner radius, and `s3` its ring thickness, all over sigma."""
comptime MODE_SHADOW_EDGES: Float32 = 5.0
"""Blurred triangle shadow: `s0..s2` are the signed distances inside its
three edges and `s3` its ring thickness, all over sigma."""
comptime MODE_INSET_BOX: Float32 = 6.0
"""Inset shadow of a rectangle, rounded rectangle, or circle:
`MODE_SHADOW_BOX`'s parameters with no ring, the coverage inverted. Every other region's or
curve's inset shadow is its interior drawn again in `MODE_SILHOUETTE`
(`emit_masked_pieces`)."""

comptime MODE_GRADIENT: Float32 = 8.0
"""Gradient fill: `uv` is the gradient's device mapping at the vertex (the
parameter itself, or for a radial gradient the position whose length it
is), `s0` is 1 for radial and 0 for linear, and `s1` the ramp texture row.
The colour is unread."""
comptime MODE_IMAGE_FILL: Float32 = 10.0
"""Image fill, `_ImageFill._sample` in the shader's `image_fill`: `uv` is the
texel coordinate at the vertex, `s0` the image slot, `s1` 1 for a covering
image (clamped at its edges) and 0 for a tiled one (wrapped), plus what
`_snap_bits` adds, and `s2, s3` the width and height of the image's texture in texels. The colour is the tint."""
comptime MODE_SHADOW_CAPSULE: Float32 = 9.0
"""Blurred round-capped line shadow, `capsule_coverage`: `uv` is the position
relative to the capsule's centre in its own frame, `s0` its core's
half-length and `s1` its radius, all over sigma."""

comptime _HARD_SHADOW_SHARPNESS = 64.0
"""The inverse sigma, per device pixel, standing in for a blur of 0 in the
inset modes: steep enough that no pixel centre lands in the ramp unless it
sits on the silhouette's edge to within a sixty-fourth of a pixel."""


def _arc_segments(radius_px: Float64, span: Float64) -> Int:
    """How many segments one fillet arc is worth.

    `circle_segments` prorated by how much of a full turn the arc actually
    sweeps, with the same floor so a tiny sliver still reads as a curve
    rather than a corner cut off with a single straight edge.
    """
    var full = circle_segments(radius_px)
    var frac = abs(span) / (2.0 * PI)
    return max(_MIN_CIRCLE_SEGMENTS // 4, Int(ceil(Float64(full) * frac)))


struct VertexBuffer(Movable):
    """The frame's triangles, as interleaved vertices and the indices that
    join them, ready to upload.

    A quad is four vertices and six indices, and a fan shares its centre and
    each point of its rim rather than every triangle repeating its corners:
    a circle's fan of `n` triangles is `n + 2` vertices rather than `3n`.

    Two reused lists: `clear()` keeps their capacity, so a steady frame
    allocates nothing after the first.
    """

    var data: List[Float32]
    var indices: List[UInt32]
    """Three a triangle, each a vertex's index in `data`."""
    var _circles: List[List[SIMD[DType.float64, 2]]]
    """The unit circle cut into `n` segments, at index `n`: the cosine and
    sine of each of its `n + 1` points, the last the first again. Worked out
    on first use, so a circle costs no trigonometry after the first of its
    segment count."""
    var max_texture_size: Int
    """The most texels a side of a texture may have, which an image larger
    than that is shrunk to; `FramePlanner` sets it to the graphics card's."""

    def __init__(out self):
        self.max_texture_size = Int.max
        self.data = List[Float32]()
        self.indices = List[UInt32]()
        self._circles = List[List[SIMD[DType.float64, 2]]]()

    def cut_unit_circle(mut self, n: Int):
        """Make `_circles[n]` the `n + 1` points of the unit circle cut
        into `n` segments, counter-clockwise from `(1, 0)`, as `(cos, sin)`
        pairs, unless it already is."""
        while len(self._circles) <= n:
            self._circles.append(List[SIMD[DType.float64, 2]]())
        if len(self._circles[n]) == 0:
            var step = 2.0 * PI / Float64(n)
            var points = List[SIMD[DType.float64, 2]](capacity=n + 1)
            for i in range(n + 1):
                var a = Float64(i) * step
                points.append(SIMD[DType.float64, 2](cos(a), sin(a)))
            self._circles[n] = points^

    def clear(mut self):
        """Drop the vertices and indices, keep the allocations."""
        self.data.clear()
        self.indices.clear()

    def count(self) -> Int:
        """Vertices, not floats."""
        return len(self.data) // _VERTEX_FLOATS

    def index_count(self) -> Int:
        """Indices: three a triangle."""
        return len(self.indices)

    def bounds(self, first: Int = 0) -> SIMD[DType.float32, 4]:
        """The smallest box holding every vertex from `first` on, as
        `(x0, y0, x1, y1)`: empty, `x0 > x1`, when there are none."""
        var low = SIMD[DType.float32, 2](Float32.max)
        var high = SIMD[DType.float32, 2](-Float32.max)
        var p = self.data.unsafe_ptr()
        for i in range(first, self.count()):
            var at = p.unsafe_offset(i * _VERTEX_FLOATS).unsafe_load[width=2]()
            low = min(low, at)
            high = max(high, at)
        return low.join(high)

    def join(mut self, a: Int, b: Int, c: Int):
        """The triangle through vertices `a`, `b`, and `c`."""
        var at = len(self.indices)
        self.indices.resize(unsafe_uninit_length=at + 3)
        var p = self.indices.unsafe_ptr().unsafe_offset(at)
        p.unsafe_store(UInt32(a))
        p.unsafe_offset(1).unsafe_store(UInt32(b))
        p.unsafe_offset(2).unsafe_store(UInt32(c))

    def join_quad(mut self, first: Int):
        """The quad through the four vertices from `first` on, in order
        around its edge, as two triangles."""
        self.join(first, first + 1, first + 2)
        self.join(first, first + 2, first + 3)

    def push(
        mut self,
        x: Float64,
        y: Float64,
        u: Float64,
        v: Float64,
        color: Color,
        mode: Float32,
        s0: Float64 = 0.0,
        s1: Float64 = 0.0,
        s2: Float64 = 0.0,
        s3: Float64 = 0.0,
    ):
        """One vertex, already in device pixels, joined to nothing yet:
        its index is `count()` before the push.

        The list grows once and the floats are stored behind it, rather
        than appended one by one: an append checks the capacity each time,
        and a check for each float measured as most of the cost of
        building a frame's vertices.
        """
        var at = len(self.data)
        self.data.resize(unsafe_uninit_length=at + _VERTEX_FLOATS)
        var p = self.data.unsafe_ptr().unsafe_offset(at)
        var rgba = SIMD[DType.uint8, 4](
            color.red, color.green, color.blue, color.alpha
        )
        p.unsafe_store(Float32(x))
        p.unsafe_offset(1).unsafe_store(Float32(y))
        p.unsafe_offset(2).unsafe_store(Float32(u))
        p.unsafe_offset(3).unsafe_store(Float32(v))
        # The four bytes as one float's bits, red first in memory.
        p.unsafe_offset(_COLOR).unsafe_store(bitcast[DType.float32, 1](rgba))
        p.unsafe_offset(_MODE).unsafe_store(mode)
        p.unsafe_offset(_SHAPE).unsafe_store(Float32(s0))
        p.unsafe_offset(_SHAPE + 1).unsafe_store(Float32(s1))
        p.unsafe_offset(_SHAPE + 2).unsafe_store(Float32(s2))
        p.unsafe_offset(_SHAPE + 3).unsafe_store(Float32(s3))

    def triangle(
        mut self,
        ax: Float64,
        ay: Float64,
        bx: Float64,
        by: Float64,
        cx: Float64,
        cy: Float64,
        color: Color,
    ):
        """A solid triangle. `MODE_SOLID` never samples, so the UVs are
        unread and left at the origin."""
        var first = self.count()
        self.push(ax, ay, 0.0, 0.0, color, MODE_SOLID)
        self.push(bx, by, 0.0, 0.0, color, MODE_SOLID)
        self.push(cx, cy, 0.0, 0.0, color, MODE_SOLID)
        self.join(first, first + 1, first + 2)

    def quad(
        mut self,
        x0: Float64,
        y0: Float64,
        x1: Float64,
        y1: Float64,
        x2: Float64,
        y2: Float64,
        x3: Float64,
        y3: Float64,
        color: Color,
    ):
        """A solid quad as two triangles, corners in order around the edge."""
        var first = self.count()
        self.push(x0, y0, 0.0, 0.0, color, MODE_SOLID)
        self.push(x1, y1, 0.0, 0.0, color, MODE_SOLID)
        self.push(x2, y2, 0.0, 0.0, color, MODE_SOLID)
        self.push(x3, y3, 0.0, 0.0, color, MODE_SOLID)
        self.join_quad(first)


def _mapped_quad(
    mut vb: VertexBuffer,
    m: Transform,
    x0: Float64,
    y0: Float64,
    x1: Float64,
    y1: Float64,
    color: Color,
):
    """The local axis-aligned box `[x0, x1] x [y0, y1]`, mapped by `m`.

    All four corners go through `m`, so a rotated box stays a rotated box
    rather than being re-derived as an axis-aligned device rect.
    """
    _mapped_corners(vb, m, (x0, y0), (x1, y0), (x1, y1), (x0, y1), color)


def _mapped_corners(
    mut vb: VertexBuffer,
    m: Transform,
    p0: Point,
    p1: Point,
    p2: Point,
    p3: Point,
    color: Color,
):
    """The convex quad through four local corners, in order round it, each
    mapped by `m`."""
    var a = m._apply_xy(p0.x, p0.y)
    var b = m._apply_xy(p1.x, p1.y)
    var c = m._apply_xy(p2.x, p2.y)
    var d = m._apply_xy(p3.x, p3.y)
    vb.quad(a[0], a[1], b[0], b[1], c[0], c[1], d[0], d[1], color)


def _corner_fan(
    mut vb: VertexBuffer,
    m: Transform,
    ccx: Float64,
    ccy: Float64,
    r: Float64,
    angle0: Float64,
    span: Float64,
    n: Int,
    color: Color,
    apex: Optional[Point] = None,
):
    """A solid fan of `n` segments sweeping `span` radians from `angle0`,
    every vertex mapped individually so a sheared corner still comes out as
    a genuine ellipse arc. The rect's corners always sweep a fixed quarter
    turn (`span = PI/2`); the triangle's sweep `PI - theta` per vertex, so
    `span` is a parameter rather than a fixed quarter turn. The fan's
    triangles meet at `apex`, or at the arc's centre without one."""
    var step = span / Float64(n)
    var tip = apex.or_else(Point(ccx, ccy))
    var centre = m._apply_xy(tip.x, tip.y)
    # The centre and each point of the rim are one vertex, shared by the
    # triangles that meet there.
    var first = vb.count()
    vb.push(centre[0], centre[1], 0.0, 0.0, color, MODE_SOLID)
    for i in range(n + 1):
        var a = angle0 + Float64(i) * step
        var p = m._apply_xy(ccx + cos(a) * r, ccy + sin(a) * r)
        vb.push(p[0], p[1], 0.0, 0.0, color, MODE_SOLID)
    _join_fan(vb, first, n)


def _corner_ring_fan(
    mut vb: VertexBuffer,
    m: Transform,
    ccx: Float64,
    ccy: Float64,
    r_outer: Float64,
    r_inner: Float64,
    angle0: Float64,
    n: Int,
    color: Color,
):
    """A quarter annulus between `r_inner`, more than 0, and `r_outer`, same
    centre."""
    var step = (PI / 2.0) / Float64(n)
    # Each point of either arc is one vertex, shared by the quads that meet
    # there: inner then outer, at each of the `n + 1` steps.
    var first = vb.count()
    for i in range(n + 1):
        var a = angle0 + Float64(i) * step
        var c = cos(a)
        var s = sin(a)
        var inner = m._apply_xy(ccx + c * r_inner, ccy + s * r_inner)
        var outer = m._apply_xy(ccx + c * r_outer, ccy + s * r_outer)
        vb.push(inner[0], inner[1], 0.0, 0.0, color, MODE_SOLID)
        vb.push(outer[0], outer[1], 0.0, 0.0, color, MODE_SOLID)
    _join_ring(vb, first, n)


def _join_fan(mut vb: VertexBuffer, first: Int, n: Int):
    """Join the `n` triangles of a fan whose centre, then the `n + 1` points
    of its rim, were pushed from `first` on."""
    for i in range(n):
        vb.join(first, first + 1 + i, first + 2 + i)


def _join_ring(mut vb: VertexBuffer, first: Int, n: Int):
    """Join the `n` quads of a ring whose `n + 1` pairs of points, inner
    then outer, were pushed from `first` on."""
    for i in range(n):
        var at = first + 2 * i
        # inner, outer, the next outer, the next inner: around the quad
        vb.join(at, at + 1, at + 3)
        vb.join(at, at + 3, at + 2)


def _rounded_rect_fill(
    mut vb: VertexBuffer,
    m: Transform,
    x0: Float64,
    y0: Float64,
    x1: Float64,
    y1: Float64,
    r: Float64,
    n: Int,
    color: Color,
):
    """The local-space cross decomposition: a full-height centre band, a
    shorter band on each side, and a quarter-circle fan of `n` segments at
    each corner, the same split `_cpu_replay.mojo::_rect`'s uniform branch
    uses, cheap here because every vertex is mapped individually anyway.

    `n` is the caller's, not derived from `r`: inside a stroke ring the
    fill's arcs must be the ring's inner arcs, segment for segment, or the
    two polylines cross and slivers of the corner are drawn twice."""
    _mapped_quad(vb, m, x0 + r, y0, x1 - r, y1, color)
    _mapped_quad(vb, m, x0, y0 + r, x0 + r, y1 - r, color)
    _mapped_quad(vb, m, x1 - r, y0 + r, x1, y1 - r, color)
    _corner_fan(vb, m, x0 + r, y0 + r, r, PI, PI / 2.0, n, color)
    _corner_fan(vb, m, x1 - r, y0 + r, r, 3.0 * PI / 2.0, PI / 2.0, n, color)
    _corner_fan(vb, m, x1 - r, y1 - r, r, 0.0, PI / 2.0, n, color)
    _corner_fan(vb, m, x0 + r, y1 - r, r, PI / 2.0, PI / 2.0, n, color)


def _rounded_rect_ring(
    mut vb: VertexBuffer,
    m: Transform,
    x0: Float64,
    y0: Float64,
    x1: Float64,
    y1: Float64,
    ix0: Float64,
    iy0: Float64,
    ix1: Float64,
    iy1: Float64,
    r: Float64,
    inner_r: Float64,
    n: Int,
    color: Color,
):
    """The stroke ring's own cross decomposition: four straight bands
    between the tangent points, plus a corner annulus fan at each corner.
    Inner and outer corner centres coincide (insetting by `sw` shrinks the
    radius by exactly `sw` too), so each corner is one concentric fan.

    A stroke at least as thick as the radius (`inner_r` 0 or less) has a
    sharp inner edge, whose corners lie past the arcs' centres. The bands
    then widen towards the outer edge's tangent points, and each corner is a
    fan from its inner corner, as a rounded triangle's is, so the pieces
    share their edges rather than overlap."""
    if inner_r <= 0.0:
        _mapped_corners(
            vb, m, (x0 + r, y0), (x1 - r, y0), (ix1, iy0), (ix0, iy0), color
        )
        _mapped_corners(
            vb, m, (x1, y0 + r), (x1, y1 - r), (ix1, iy1), (ix1, iy0), color
        )
        _mapped_corners(
            vb, m, (x1 - r, y1), (x0 + r, y1), (ix0, iy1), (ix1, iy1), color
        )
        _mapped_corners(
            vb, m, (x0, y1 - r), (x0, y0 + r), (ix0, iy0), (ix0, iy1), color
        )
        comptime turn = PI / 2.0
        _corner_fan(
            vb, m, x0 + r, y0 + r, r, PI, turn, n, color, Point(ix0, iy0)
        )
        _corner_fan(
            vb,
            m,
            x1 - r,
            y0 + r,
            r,
            3.0 * turn,
            turn,
            n,
            color,
            Point(ix1, iy0),
        )
        _corner_fan(
            vb, m, x1 - r, y1 - r, r, 0.0, turn, n, color, Point(ix1, iy1)
        )
        _corner_fan(
            vb, m, x0 + r, y1 - r, r, turn, turn, n, color, Point(ix0, iy1)
        )
        return
    _mapped_quad(vb, m, x0 + r, iy1, x1 - r, y1, color)
    _mapped_quad(vb, m, x0 + r, y0, x1 - r, iy0, color)
    _mapped_quad(vb, m, x0, y0 + r, ix0, y1 - r, color)
    _mapped_quad(vb, m, ix1, y0 + r, x1, y1 - r, color)
    _corner_ring_fan(vb, m, x0 + r, y0 + r, r, inner_r, PI, n, color)
    _corner_ring_fan(
        vb, m, x1 - r, y0 + r, r, inner_r, 3.0 * PI / 2.0, n, color
    )
    _corner_ring_fan(vb, m, x1 - r, y1 - r, r, inner_r, 0.0, n, color)
    _corner_ring_fan(vb, m, x0 + r, y1 - r, r, inner_r, PI / 2.0, n, color)


def _shade_fill(
    mut vb: VertexBuffer, first: Int, c: RenderCommand, fill_slot: Int
):
    """Turn the fill vertices `c` emitted from `first` on into gradient or
    image ones, when `c` fills with a gradient or an image and `fill_slot`
    holds it: the ramp texture row of a gradient, the image slot of an
    image (`FramePlanner._fill_slot`).

    The fill emitters leave every vertex in device pixels, where both a
    gradient's device mapping and an image's texel mapping are affine, so
    each vertex takes the mapping's value at its own position and
    interpolation does the rest exactly: the same pass `emit_inset_shadow`
    makes for its silhouette.
    """
    if fill_slot < 0:
        return
    var inverse = c.transform.inverse()
    var box = _fill_box(c)
    var fill_image = c.paint._fill_image()
    if fill_image:
        ref image = fill_image.value()
        var texels = image._device_mapping(inverse, box[0], box[1])
        var width = Float64(image.image.width())
        var height = Float64(image.image.height())
        if not image.cover:
            # A vertex holds `Float32`s, too coarse for the texel coordinates
            # of a shape far from the origin. The tiles repeat, so count from
            # the tile under the shape's centre instead.
            var middle = image._texel_at(box[0], box[0], box[1])
            texels.u[2] -= floor(middle[0] / width) * width
            texels.v[2] -= floor(middle[1] / height) * height
        # In the texture's texels, which are fewer than the image's when it
        # is too large for one.
        var held_width = Float64(
            texture_size(image.image.width(), vb.max_texture_size)
        )
        var held_height = Float64(
            texture_size(image.image.height(), vb.max_texture_size)
        )
        # Before the texture's own size comes into it, as the CPU decides it.
        var bits = _snap_bits(image._snaps(texels))
        var clamps = 1.0 if image.cover else 0.0
        texels.u *= held_width / width
        texels.v *= held_height / height
        var tint = SIMD[DType.uint8, 4](
            image.tint.red, image.tint.green, image.tint.blue, image.tint.alpha
        )
        for i in range(first, vb.count()):
            var at = i * _VERTEX_FLOATS
            var x = Float64(vb.data[at])
            var y = Float64(vb.data[at + 1])
            var uv = texels.at(x, y)
            vb.data[at + 2] = Float32(uv[0])
            vb.data[at + 3] = Float32(uv[1])
            vb.data[at + _COLOR] = bitcast[DType.float32, 1](tint)
            vb.data[at + _MODE] = MODE_IMAGE_FILL
            vb.data[at + _SHAPE] = Float32(fill_slot)
            vb.data[at + _SHAPE + 1] = Float32(clamps + bits)
            vb.data[at + _SHAPE + 2] = Float32(held_width)
            vb.data[at + _SHAPE + 3] = Float32(held_height)
        return
    var fill_gradient = c.paint._fill_gradient()
    if not fill_gradient:
        return
    ref gradient = fill_gradient.value()
    var mapping = gradient._device_mapping(inverse, box[0], box[1])
    for i in range(first, vb.count()):
        var at = i * _VERTEX_FLOATS
        var x = Float64(vb.data[at])
        var y = Float64(vb.data[at + 1])
        vb.data[at + 2] = Float32(
            mapping.u[0] * x + mapping.u[1] * y + mapping.u[2]
        )
        vb.data[at + 3] = Float32(
            mapping.v[0] * x + mapping.v[1] * y + mapping.v[2]
        )
        vb.data[at + _MODE] = MODE_GRADIENT
        vb.data[at + _SHAPE] = 1.0 if mapping.radial else 0.0
        vb.data[at + _SHAPE + 1] = Float32(fill_slot)


def emit_fill(mut vb: VertexBuffer, c: RenderCommand, scale: Float64):
    """The fill of the region `c` alone, in its fill colour, stopping where
    its stroke starts though the stroke isn't emitted: for a fill whose
    vertices are turned to sample a shader's colours before the stroke is
    drawn. Nothing when the stroke leaves no fill."""
    if c.payload.isa[RectPayload]() and not c.paint._stroke_dashed():
        emit_rect(vb, c, scale, fill_only=True)
    elif c.payload.isa[CirclePayload]() and not c.paint._stroke_dashed():
        emit_circle(vb, c, scale, fill_only=True)
    elif is_plain_triangle(c):
        emit_plain_triangle(vb, c)
    else:
        var pieces = shape_pieces(c, c.transform, scale)
        pieces.clear_stroke()
        emit_pieces(vb, c, pieces)


def emit_rect(
    mut vb: VertexBuffer,
    c: RenderCommand,
    scale: Float64,
    fill_slot: Int = -1,
    *,
    fill_only: Bool = False,
):
    """Fill quad plus, when stroked, a four-quad ring inset from the edge.

    Rounded corners need no uniform/non-uniform split like
    `_cpu_replay.mojo::_rect` does: every vertex here is already mapped
    individually, so a sheared rounded corner comes out as the ellipse arc
    it should be for free, exactly as `emit_circle` already relies on.

    `fill_slot` is where the renderer holds the fill's gradient ramp or
    image, if the fill has one; see `_shade_fill`. Every fill emitter takes
    it.
    `fill_only` leaves the stroke out, the fill still inset to its inner
    edge; see `emit_fill`.
    """
    var m = c.transform
    var first = vb.count()
    ref rect = c.payload[RectPayload]
    var lx0 = rect.center.x - rect.w / 2.0
    var ly0 = rect.center.y - rect.h / 2.0
    var lx1 = rect.center.x + rect.w / 2.0
    var ly1 = rect.center.y + rect.h / 2.0
    var r = rect_corner_radius(rect.corner_radius, rect.w, rect.h)

    if r <= 0.0:
        if not c.paint._stroke_visible():
            if c.paint._fill_visible():
                _mapped_quad(vb, m, lx0, ly0, lx1, ly1, c.paint.fill_color)
                _shade_fill(vb, first, c, fill_slot)
            return

        # The ring is built in local units so it follows a rotated edge, but
        # its thickness is decided in pixels so the CPU path's one-pixel
        # floor holds.
        var sw = Float64(stroke_thickness_px(c.paint, m, scale)) / pixel_scale(
            m, scale
        )
        var ix0 = lx0 + sw
        var iy0 = ly0 + sw
        var ix1 = lx1 - sw
        var iy1 = ly1 - sw
        if ix0 >= ix1 or iy0 >= iy1:
            # Thicker than the rectangle: all stroke, nothing left to fill.
            if not fill_only:
                _mapped_quad(vb, m, lx0, ly0, lx1, ly1, c.paint.stroke_color)
            return

        if c.paint._fill_visible():
            # Inset, not full-size: see the module docstring on double
            # blending.
            _mapped_quad(vb, m, ix0, iy0, ix1, iy1, c.paint.fill_color)
            _shade_fill(vb, first, c, fill_slot)
        if fill_only:
            return
        var sc = c.paint.stroke_color
        _mapped_quad(vb, m, lx0, ly0, lx1, iy0, sc)
        _mapped_quad(vb, m, lx0, iy1, lx1, ly1, sc)
        _mapped_quad(vb, m, lx0, iy0, ix0, iy1, sc)
        _mapped_quad(vb, m, ix1, iy0, lx1, iy1, sc)
        return

    var sf = pixel_scale(m, scale)
    # One count for the fill's corners and the ring's, as `emit_circle`.
    var n = _arc_segments(r * sf, PI / 2.0)
    if not c.paint._stroke_visible():
        if c.paint._fill_visible():
            _rounded_rect_fill(
                vb, m, lx0, ly0, lx1, ly1, r, n, c.paint.fill_color
            )
            _shade_fill(vb, first, c, fill_slot)
        return

    var sw = Float64(stroke_thickness_px(c.paint, m, scale)) / sf
    var ix0 = lx0 + sw
    var iy0 = ly0 + sw
    var ix1 = lx1 - sw
    var iy1 = ly1 - sw
    if ix0 >= ix1 or iy0 >= iy1:
        # Thicker than the rectangle: all stroke, nothing left to fill.
        if not fill_only:
            _rounded_rect_fill(
                vb, m, lx0, ly0, lx1, ly1, r, n, c.paint.stroke_color
            )
        return

    var inner_r = r - sw
    if c.paint._fill_visible():
        if inner_r > 0.0:
            _rounded_rect_fill(
                vb, m, ix0, iy0, ix1, iy1, inner_r, n, c.paint.fill_color
            )
        else:
            # The inset silhouette has collapsed: a sharp inner rect, same
            # fallback `emit_rect`'s own sharp path takes at `ix0 >= ix1`.
            _mapped_quad(vb, m, ix0, iy0, ix1, iy1, c.paint.fill_color)
        _shade_fill(vb, first, c, fill_slot)
    if fill_only:
        return
    _rounded_rect_ring(
        vb,
        m,
        lx0,
        ly0,
        lx1,
        ly1,
        ix0,
        iy0,
        ix1,
        iy1,
        r,
        inner_r,
        n,
        c.paint.stroke_color,
    )


def emit_circle(
    mut vb: VertexBuffer,
    c: RenderCommand,
    scale: Float64,
    fill_slot: Int = -1,
    *,
    fill_only: Bool = False,
):
    """A fan for the fill and a ring of quads for the stroke.

    Both are generated in local space and mapped per vertex, so a non-uniform
    transform turns the circle into the ellipse it should be. `fill_only`
    leaves the stroke out, as in `emit_rect`.
    """
    var m = c.transform
    ref circle = c.payload[CirclePayload]
    var cx = circle.center.x
    var cy = circle.center.y
    var r = circle.r
    if r <= 0.0:
        return
    var sf = pixel_scale(m, scale)
    var n = circle_segments(r * sf)

    var inner = r - Float64(stroke_thickness_px(c.paint, m, scale)) / sf
    var stroked = c.paint._stroke_visible() and inner > 0.0
    # Matching the CPU replay: a stroke at least as wide as the radius
    # leaves no fill, and covers the whole disc as one fan.
    var solid_all = c.paint._stroke_visible() and inner <= 0.0
    var fill_r = inner if stroked else r
    var fill_c = c.paint.fill_color
    var fill_on = c.paint._fill_visible() and not solid_all
    var shaded = fill_on
    if solid_all and not fill_only:
        fill_on = True
        fill_c = c.paint.stroke_color
        fill_r = r

    var centre = m._apply_xy(cx, cy)
    # The fan first, then the ring, so the fan's vertices are one run for
    # `_shade_fill`.
    var first = vb.count()
    # The centre and each point of the rim are one vertex, shared by the
    # triangles that meet there, in the fan and in the ring.
    vb.cut_unit_circle(n)
    if fill_on:
        vb.push(centre[0], centre[1], 0.0, 0.0, fill_c, MODE_SOLID)
        for i in range(n + 1):
            var u = vb._circles[n][i]
            var p = m._apply_xy(cx + u[0] * fill_r, cy + u[1] * fill_r)
            vb.push(p[0], p[1], 0.0, 0.0, fill_c, MODE_SOLID)
        _join_fan(vb, first, n)
        if shaded:
            _shade_fill(vb, first, c, fill_slot)
    if stroked and not fill_only:
        var ring = vb.count()
        var sc = c.paint.stroke_color
        for i in range(n + 1):
            var u = vb._circles[n][i]
            var p = m._apply_xy(cx + u[0] * inner, cy + u[1] * inner)
            var q = m._apply_xy(cx + u[0] * r, cy + u[1] * r)
            vb.push(p[0], p[1], 0.0, 0.0, sc, MODE_SOLID)
            vb.push(q[0], q[1], 0.0, 0.0, sc, MODE_SOLID)
        _join_ring(vb, ring, n)


def emit_pieces(
    mut vb: VertexBuffer, c: RenderCommand, pieces: Pieces, fill_slot: Int = -1
):
    """`c`'s pieces from `shape_pieces`, the same ones the CPU fills: the
    fill, shaded by its gradient as one run of vertices, then the stroke."""
    if pieces.has_fill():
        var first = vb.count()
        _emit_quads(vb, pieces.fill_quads, c.paint.fill_color)
        for polygon in pieces.fill_polygons:
            _emit_convex(vb, polygon, c.paint.fill_color)
        _shade_fill(vb, first, c, fill_slot)
    if pieces.has_stroke():
        _emit_quads(vb, pieces.stroke_quads, c.paint.stroke_color)
        for polygon in pieces.stroke_polygons:
            _emit_convex(vb, polygon, c.paint.stroke_color)


def emit_masked_pieces(
    mut vb: VertexBuffer,
    pieces: Pieces,
    color: Color,
    x: Float64,
    y: Float64,
    w: Float64,
    h: Float64,
    slot: Int = 0,
):
    """`pieces`, fill and stroke alike, in `color`, its alpha scaled by a
    mask on image slot `slot` that lies one texel a pixel over the device rect
    at `(x, y)`, `w` x `h`: an inset shadow's interior drawn again through
    how much of it the silhouette leaves uncovered. Each vertex samples the
    mask at its own device position, which interpolation carries exactly
    across the pieces."""
    var first = vb.count()
    _emit_quads(vb, pieces.fill_quads, color)
    for polygon in pieces.fill_polygons:
        _emit_convex(vb, polygon, color)
    _emit_quads(vb, pieces.stroke_quads, color)
    for polygon in pieces.stroke_polygons:
        _emit_convex(vb, polygon, color)
    for i in range(first, vb.count()):
        var at = i * _VERTEX_FLOATS
        vb.data[at + 2] = Float32((Float64(vb.data[at]) - x) / w)
        vb.data[at + 3] = Float32((Float64(vb.data[at + 1]) - y) / h)
        vb.data[at + _MODE] = MODE_SILHOUETTE
        vb.data[at + _SHAPE] = Float32(slot)


def emit_plain_triangle(
    mut vb: VertexBuffer, c: RenderCommand, fill_slot: Int = -1
):
    """A triangle with no rounding and no stroke (`is_plain_triangle`):
    its mapped corners, one triangle."""
    if not c.paint._fill_visible():
        return
    var m = c.transform
    ref g = c.payload[TrianglePayload].corners
    var p1 = m._apply_xy(g[0], g[1])
    var p2 = m._apply_xy(g[2], g[3])
    var p3 = m._apply_xy(g[4], g[5])
    var first = vb.count()
    vb.triangle(p1[0], p1[1], p2[0], p2[1], p3[0], p3[1], c.paint.fill_color)
    _shade_fill(vb, first, c, fill_slot)


def _emit_convex(mut vb: VertexBuffer, corners: List[Point], color: Color):
    """The convex polygon `corners` as a fan of triangles from its first
    corner, each corner one vertex."""
    if len(corners) < 3:
        return
    var first = vb.count()
    for p in corners:
        vb.push(p.x, p.y, 0.0, 0.0, color, MODE_SOLID)
    for i in range(1, len(corners) - 1):
        vb.join(first, first + i, first + i + 1)


def _emit_quads(mut vb: VertexBuffer, corners: List[Point], color: Color):
    """Each quad of `corners`, four corners apiece, as two triangles."""
    for q in range(0, len(corners), 4):
        vb.quad(
            corners[q].x,
            corners[q].y,
            corners[q + 1].x,
            corners[q + 1].y,
            corners[q + 2].x,
            corners[q + 2].y,
            corners[q + 3].x,
            corners[q + 3].y,
            color,
        )


def emit_letterbox(
    mut vb: VertexBuffer, c: RenderCommand, width: Int, height: Int
):
    """The bars outside the device content rect: the one untransformed kind.

    Its payload is already in framebuffer pixels (see `letterbox_command`), so the
    command's matrix is the identity and applying it would be meaningless
    rather than merely redundant. `width` and `height` are the drawable's, not
    the viewport's: the bars have to reach the real edge of the frame.
    """
    ref bars = c.payload[LetterboxPayload]
    var cx0 = bars.x0
    var cy0 = bars.y0
    var cx1 = bars.x1
    var cy1 = bars.y1
    var w = Float64(width)
    var h = Float64(height)
    var col = c.paint.fill_color
    if cy0 > 0.0:
        vb.quad(0.0, 0.0, w, 0.0, w, cy0, 0.0, cy0, col)
    if cy1 < h:
        vb.quad(0.0, cy1, w, cy1, w, h, 0.0, h, col)
    if cx0 > 0.0:
        vb.quad(0.0, cy0, cx0, cy0, cx0, cy1, 0.0, cy1, col)
    if cx1 < w:
        vb.quad(cx1, cy0, w, cy0, w, cy1, cx1, cy1, col)


def _snap_bits(snaps: Tuple[Bool, Bool]) -> Float64:
    """What a vertex's `s1` carries for an image read a whole texel at a time
    across (2) and down (4), under `ImageScaling.SHARP`: bits the shader's
    `snapped` reads."""
    return (2.0 if snaps[0] else 0.0) + (4.0 if snaps[1] else 0.0)


def emit_image(
    mut vb: VertexBuffer,
    c: RenderCommand,
    scale: Float64,
    slot: Int = 0,
):
    """One textured quad. Upright, it is the CPU replay's device rect
    (`upright_rect`). Under a transform that turns the image, it is the
    image's four mapped corners. A blurred silhouette is a device mask,
    drawn by `emit_silhouette_mask` instead.

    The image's texture is on image slot `slot`.

    `v` grows with device y, which grows downward, so row 0 of the image
    lands at the top of the quad and the image is not flipped.
    """
    var m = c.transform
    # `MODE_TEXTURE` multiplies the sampled pixels by the image's tint (white
    # passes them through); a silhouette paints its own colour through the
    # sampled alpha instead.
    ref image = c.payload[ImagePayload]
    var tint = c.paint.fill_color if image.silhouette else image.tint
    var mode = MODE_SILHOUETTE if image.silhouette else MODE_TEXTURE
    var s0 = Float64(slot)
    var s1 = 0.0 if image.silhouette else 1.0
    if not upright(m):
        if image.scaling == ImageScaling.SHARP:
            var at = image_mapping(
                m,
                image.center.x,
                image.center.y,
                image.w,
                image.h,
                image.image_w,
                image.image_h,
            )
            s1 += _snap_bits(
                (_enlarges(at.u_dx, at.u_dy), _enlarges(at.v_dx, at.v_dy))
            )
        var p = image_corners(
            m, image.center.x, image.center.y, image.w, image.h
        )
        var first = vb.count()
        vb.push(p[0].x, p[0].y, 0.0, 0.0, tint, mode, s0, s1)
        vb.push(p[1].x, p[1].y, 1.0, 0.0, tint, mode, s0, s1)
        vb.push(p[2].x, p[2].y, 1.0, 1.0, tint, mode, s0, s1)
        vb.push(p[3].x, p[3].y, 0.0, 1.0, tint, mode, s0, s1)
        vb.join_quad(first)
        return
    var r = upright_rect(m, image.center.x, image.center.y, image.w, image.h)
    if image.scaling == ImageScaling.SHARP:
        s1 += _snap_bits((r.width >= image.image_w, r.height >= image.image_h))
    var x0 = Float64(r.x)
    var y0 = Float64(r.y)
    var x1 = Float64(r.x + r.width)
    var y1 = Float64(r.y + r.height)
    var first = vb.count()
    vb.push(x0, y0, 0.0, 0.0, tint, mode, s0, s1)
    vb.push(x1, y0, 1.0, 0.0, tint, mode, s0, s1)
    vb.push(x1, y1, 1.0, 1.0, tint, mode, s0, s1)
    vb.push(x0, y1, 0.0, 1.0, tint, mode, s0, s1)
    vb.join_quad(first)


def emit_silhouette_mask(
    mut vb: VertexBuffer,
    x: Float64,
    y: Float64,
    w: Float64,
    h: Float64,
    color: Color,
    mode: Float32 = MODE_SILHOUETTE,
    slot: Int = 0,
    whole: Bool = False,
):
    """One quad in device pixels over a whole texture on image slot `slot`,
    placed where `blit_alpha` would put it, so texels land one-to-one on
    device pixels. `MODE_SILHOUETTE` scales `color`'s alpha by the sampled
    alpha, as for a blurred mask; `MODE_TEXTURE` draws the texture's
    pixels, as for an inset shadow's layer. `whole` has `MODE_SILHOUETTE`
    read each texel whole rather than filter a linear texture, as
    `emit_glyph` reads the atlas."""
    var s0 = Float64(slot)
    var s1 = 1.0 if whole else 0.0
    var first = vb.count()
    vb.push(x, y, 0.0, 0.0, color, mode, s0, s1)
    vb.push(x + w, y, 1.0, 0.0, color, mode, s0, s1)
    vb.push(x + w, y + h, 1.0, 1.0, color, mode, s0, s1)
    vb.push(x, y + h, 0.0, 1.0, color, mode, s0, s1)
    vb.join_quad(first)


def emit_glyph(
    mut vb: VertexBuffer,
    x: Float64,
    y: Float64,
    w: Float64,
    h: Float64,
    u0: Float64,
    v0: Float64,
    u1: Float64,
    v1: Float64,
    color: Color,
):
    """One glyph quad in device pixels, sampling `[u0, u1] x [v0, v1]`.

    The rect is already placed: `TextRenderer.layout` decided where, which is
    why nothing about alignment or pen advance appears here. `MODE_MASK` makes
    the sampled coverage scale the colour's alpha, matching `blit_glyph`.

    The glyph lies texel on pixel, so `s0 = 1` has the shader read the texel
    under the fragment whole rather than filter the atlas. A driver may
    shade a multisampled pixel at each sample, as macOS's does, and a
    bilinear read there would blend in the next texel, spreading faint ink
    into pixels `blit_glyph` leaves blank.
    """
    var first = vb.count()
    vb.push(x, y, u0, v0, color, MODE_MASK, 1.0)
    vb.push(x + w, y, u1, v0, color, MODE_MASK, 1.0)
    vb.push(x + w, y + h, u1, v1, color, MODE_MASK, 1.0)
    vb.push(x, y + h, u0, v1, color, MODE_MASK, 1.0)
    vb.join_quad(first)


def emit_mapped_glyph(
    mut vb: VertexBuffer,
    m: Transform,
    x: Float64,
    y: Float64,
    w: Float64,
    h: Float64,
    u0: Float64,
    v0: Float64,
    u1: Float64,
    v1: Float64,
    color: Color,
    mode: Float32 = MODE_MASK,
    slot: Int = 0,
):
    """`emit_glyph` for text that is not upright: the glyph's rect from an
    upright layout, its four corners mapped onto the device by `m`
    (`glyph_transform`). The atlas's linear filter is the CPU's bilinear
    read of the mask. A glyph too large for the atlas has a texture of its
    own, on image slot `slot`, read by `MODE_SILHOUETTE`."""
    var a = m._apply_xy(x, y)
    var b = m._apply_xy(x + w, y)
    var c = m._apply_xy(x + w, y + h)
    var d = m._apply_xy(x, y + h)
    var first = vb.count()
    vb.push(a[0], a[1], u0, v0, color, mode, Float64(slot))
    vb.push(b[0], b[1], u1, v0, color, mode, Float64(slot))
    vb.push(c[0], c[1], u1, v1, color, mode, Float64(slot))
    vb.push(d[0], d[1], u0, v1, color, mode, Float64(slot))
    vb.join_quad(first)


def _emit_region(
    mut vb: VertexBuffer,
    region: InsetRegion,
    m: Transform,
    sf: Float64,
    stroke_inset: Float64,
    color: Color,
):
    """`region` filled, mapped by `m`, with the fill emitters' own
    decompositions, so its edge follows the command's fill exactly.
    `stroke_inset` is how far in of the shape's own edge `region` lies: a
    rounded rectangle's corners take their segment count from the shape's
    radius, as `emit_rect`'s fill does."""
    ref g = region.geom
    var r = min(region.radius, min(g[2], g[3]))
    var x0 = g[0] - g[2]
    var y0 = g[1] - g[3]
    var x1 = g[0] + g[2]
    var y1 = g[1] + g[3]
    if r <= 0.0:
        _mapped_quad(vb, m, x0, y0, x1, y1, color)
    else:
        var n = _arc_segments((r + stroke_inset) * sf, PI / 2.0)
        _rounded_rect_fill(vb, m, x0, y0, x1, y1, r, n, color)


def emit_inset_shadow(mut vb: VertexBuffer, c: RenderCommand, scale: Float64):
    """`c`'s inset shadow (`c` a rectangle or circle): its interior
    tessellated, every vertex carrying the silhouette's shape parameters.

    The interior is the geometry, so the shadow is clipped to it for free.
    The silhouette (the interior shrunk by the spread, placed by the shadow
    transform) lives in a frame that differs from the interior's only by
    an affine map, so its parameters are affine across every triangle and
    interpolate exactly, as `emit_blurred_shadow`'s do. Each vertex's are
    computed from its device position, which is where the emitters leave
    it.
    """
    var m = c.transform
    var thickness = local_stroke_thickness(c, m, scale)
    var interior = inset_interior(c, thickness)
    if interior.empty:
        return
    var sm = shadow_transform(c, scale)
    var sf = pixel_scale(m, scale)
    var shape = BlurredSilhouette(
        interior.shrunk(c.paint.shadow_spread), c.paint.shadow_blur
    )
    var blur = Int(c.paint.shadow_blur * pixel_scale(sm, scale) + 0.5)
    var k = shape.inv_sigma
    if blur == 0:
        k = _HARD_SHADOW_SHARPNESS * pixel_scale(sm, scale)
    var first = vb.count()
    var stroke_inset = thickness if c.paint._stroke_visible() else 0.0
    _emit_region(vb, interior, m, sf, stroke_inset, c.paint.shadow_color)
    var sminv = sm.inverse()
    ref g = shape.outer
    for i in range(first, vb.count()):
        var at = i * _VERTEX_FLOATS
        var l = sminv._apply_xy(Float64(vb.data[at]), Float64(vb.data[at + 1]))
        vb.data[at + 2] = Float32((l[0] - g[0]) * k)
        vb.data[at + 3] = Float32((l[1] - g[1]) * k)
        vb.data[at + _MODE] = MODE_INSET_BOX
        vb.data[at + _SHAPE] = Float32(g[2] * k)
        vb.data[at + _SHAPE + 1] = Float32(g[3] * k)
        vb.data[at + _SHAPE + 2] = Float32(g[4] * k)


def emit_blurred_shadow(
    mut vb: VertexBuffer, sh: RenderCommand, scale: Float64
):
    """One quad covering the shadow command `sh` blurred, out to where its
    coverage rounds to nothing.

    The fragment shader evaluates `BlurredSilhouette.coverage` from the
    vertex's shape parameters. Every one it interpolates (a position in the
    silhouette's own frame, a distance inside an edge) is affine in the
    local position, so the rasteriser's interpolation gives each fragment
    exactly the value at its centre; the rest are constant across the quad.
    """
    var m = sh.transform
    var shape = BlurredSilhouette(sh, local_stroke_thickness(sh, m, scale))
    var k = shape.inv_sigma
    var reach = shape.reach()
    var ring = shape.ring * k
    var color = sh.paint.shadow_color
    ref g = shape.outer
    # Local corners, in order around the quad.
    var xs = Array[Float64, 4](fill=0.0)
    var ys = Array[Float64, 4](fill=0.0)
    if shape.kind == SIL_RECT or shape.kind == SIL_TRIANGLE:
        xs[0] = shape.x0 - reach
        ys[0] = shape.y0 - reach
        xs[1] = shape.x1 + reach
        ys[1] = ys[0]
        xs[2] = xs[1]
        ys[2] = shape.y1 + reach
        xs[3] = xs[0]
        ys[3] = ys[2]
    else:
        # A line's box in its own frame, so a diagonal stroke's quad hugs it
        # rather than covering its axis-aligned bounds.
        var ux = g[2]
        var uy = g[3]
        var along = Array[Float64, 4](fill=0.0)
        var across = Array[Float64, 4](fill=0.0)
        along[0] = -reach
        along[1] = g[4] + reach
        along[2] = along[1]
        along[3] = along[0]
        across[0] = -(g[5] + reach)
        across[1] = across[0]
        across[2] = g[5] + reach
        across[3] = across[2]
        for i in range(4):
            xs[i] = g[0] + along[i] * ux + across[i] * uy
            ys[i] = g[1] + along[i] * uy - across[i] * ux
    var first = vb.count()
    for i in range(4):
        var x = xs[i]
        var y = ys[i]
        var p = m._apply_xy(x, y)
        if shape.kind == SIL_RECT:
            vb.push(
                p[0],
                p[1],
                (x - g[0]) * k,
                (y - g[1]) * k,
                color,
                MODE_SHADOW_BOX,
                g[2] * k,
                g[3] * k,
                g[4] * k,
                ring,
            )
        elif shape.kind == SIL_TRIANGLE:
            vb.push(
                p[0],
                p[1],
                0.0,
                0.0,
                color,
                MODE_SHADOW_EDGES,
                (g[0] * x + g[1] * y + g[2]) * k,
                (g[3] * x + g[4] * y + g[5]) * k,
                (g[6] * x + g[7] * y + g[8]) * k,
                ring,
            )
        else:
            var dx = x - g[0]
            var dy = y - g[1]
            var half = g[4] / 2.0
            var u = (dx * g[2] + dy * g[3] - half) * k
            var v = (dx * g[3] - dy * g[2]) * k
            if g[6] > 0.0:
                vb.push(
                    p[0],
                    p[1],
                    u,
                    v,
                    color,
                    MODE_SHADOW_CAPSULE,
                    (half - g[6]) * k,
                    g[6] * k,
                    0.0,
                    0.0,
                )
            else:
                vb.push(
                    p[0],
                    p[1],
                    u,
                    v,
                    color,
                    MODE_SHADOW_BOX,
                    half * k,
                    g[5] * k,
                    0.0,
                    0.0,
                )
    vb.join_quad(first)
