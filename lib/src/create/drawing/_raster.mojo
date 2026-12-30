from std.collections import Optional
from std.memory import ArcPointer
from std.math import max, min, abs, ceil, floor, sqrt
from std.sys import size_of

from create.color.blend_mode import BlendMode, _blend_lanes
from create.color.color import Color, _multiplied
from create.color.color import _tinted as _tinted_color
from create.image._source import _Source
from create.math._transform32 import _Transform32
from ._shader_paint import _ShadeRow, _ShaderPaint
from create.text.font import _GlyphInfo
from create.drawing.gradient import (
    Gradient,
    _DeviceMapping,
    _FRACTION_BITS,
    _RAMP_SIZE,
    _dithered,
    _ramp_position,
    _threshold,
)
from ._blur import PlacedMask
from ._image_fill import _ImageFill, _TexelMapping, _image_lanes
from ._lanes import (
    ALPHA_LANES,
    _alpha_of,
    _alphas,
    _lanes_of_colors,
    _pixel,
    _spread,
)
from ._surface import Surface
from ._image_mapping import ImageMapping
from create.math.point import Point


def _blend_pixel[
    o: Origin[mut=True]
](s: Surface[o], off: Int, c: Color, mode: BlendMode):
    """Composite one pixel by a non-`NORMAL` mode, through `_blend_lanes`."""
    var px = s.px
    var src = SIMD[DType.uint8, 4](c.red, c.green, c.blue, 255).cast[
        DType.uint32
    ]()
    var dst = px.unsafe_load[width=4](offset=off).cast[DType.uint32]()
    var out = _blend_lanes[4](
        src, dst, SIMD[DType.uint32, 4](UInt32(c.alpha)), mode
    )
    px.unsafe_store[width=4](offset=off, val=out.cast[DType.uint8]())


def blend[
    o: Origin[mut=True], //, clipped: Bool = True, windowed: Bool = True
](s: Surface[o], off: Int, c: Color):
    """Composite one colour into the framebuffer at `off`, by the surface's
    blend mode, as much as the surface's clip keeps of it.

    Under `NORMAL`, fully opaque and fully transparent colours skip the
    read-back, so the common case costs no more than a raw store;
    `Color.over` owns the mixing. Any other mode goes through `_blend_lanes`.

    `clipped=False` skips the clip test, for a per-pixel loop that has
    checked once that `s` has no clip: the test alone cost an image blit
    ~15%.

    A pixel outside the surface's window of rows (`Surface._within_rows`)
    is left as it is. `windowed=False` skips that test, for a per-pixel
    loop that has clamped its rows to the window once: the test alone
    doubled the cost of an image blit.
    """
    if c.alpha == 0:
        return
    comptime if windowed:
        if off < s._row_lo * s.width * 4 or off >= s._row_hi * s.width * 4:
            return
    comptime if clipped:
        if s._clip:
            _blend_clipped(s, off, c)
            return
    if s._blend_mode != BlendMode.NORMAL:
        _blend_pixel(s, off, c, s._blend_mode)
        return
    var px = s.px
    if c.alpha == 255:
        px[unsafe_offset=off] = c.red
        px[unsafe_offset=off + 1] = c.green
        px[unsafe_offset=off + 2] = c.blue
        px[unsafe_offset=off + 3] = 255
        return
    var out = c.over(
        Color(
            px[unsafe_offset=off],
            px[unsafe_offset=off + 1],
            px[unsafe_offset=off + 2],
            px[unsafe_offset=off + 3],
        )
    )
    px[unsafe_offset=off] = out.red
    px[unsafe_offset=off + 1] = out.green
    px[unsafe_offset=off + 2] = out.blue
    px[unsafe_offset=off + 3] = out.alpha


@no_inline
def _blend_clipped[o: Origin[mut=True]](s: Surface[o], off: Int, c: Color):
    """`blend` on a clipped surface: `c` faded by how much of the pixel at
    byte offset `off` the clip keeps."""
    var index = off // 4
    var row = index // s.width
    var x = index - row * s.width
    ref rows = s._clip.value()[]
    for k in range(rows.starts[row], rows.starts[row + 1]):
        if x < rows.spans[2 * k]:
            return
        if x < rows.spans[2 * k + 1]:
            blend[clipped=False, windowed=False](
                s, off, _kept(c, rows.covers[k])
            )
            return


@always_inline
def _kept(c: Color, cover: Int) -> Color:
    """`c` with its alpha scaled by a clip's `cover`, 255 keeping it all."""
    if cover >= 255:
        return c
    return Color(c.red, c.green, c.blue, UInt8(Int(c.alpha) * cover // 255))


@always_inline
def fill_span[
    o: Origin[mut=True]
](s: Surface[o], off: Int, count: Int, c: Color):
    """Composite `count` consecutive pixels starting at byte offset `off`.

    The caller has already clipped to the surface and worked out the covered
    run; this does no bounds checking of its own. The alpha test is hoisted
    out of the loop rather than left to `blend`, and both branches process
    four pixels (16 bytes) at a time through `SIMD`: the opaque path stores
    the colour four times over without reading the pixels back, and the
    alpha path widens both source and destination to `uint16`
    lanes, computes `(src*a + dst*ia) // 255` across all sixteen bytes at
    once, and narrows back. The source vector's alpha lane carries `255`
    rather than `c.alpha`, which is what makes one blend formula correct for
    both the colour lanes and the alpha lane: see
    `test_fill_span_alpha_matches_over_exhaustively`. That formula holds
    only over opaque pixels, so a group of four that isn't wholly opaque
    goes through `Color.over` one pixel at a time, and a tail of fewer than
    four pixels through `blend`. The four-pixel step is `_composite_lanes`,
    which a gradient's runs share. Every rasteriser that produces a
    horizontal run of pixels goes through this one loop; none of this may
    be re-open-coded at a call site.

    A surface blend mode other than `NORMAL` has no opaque shortcut, and
    runs the same four-pixel `SIMD` loop through `_blend_lanes`.

    A recording surface paints nothing and notes the run instead; see
    `Surface._recording`. Otherwise the run is cut to the surface's window
    of rows (`Surface._within_rows`) by its byte range, so a run of several
    whole rows, such as `fill_all`'s, is cut correctly too, and a clipped
    surface then cuts it into its pieces inside the clip; see
    `Surface._clip`. On a clipped or recording surface, the run must lie
    within one row.
    """
    if c.alpha == 0:
        return
    if s._recording:
        _fill_span_clipped(s, off, count, c)
        return
    var run = _within_window(s, off, count)
    if run[1] <= 0:
        return
    if s._clip:
        _fill_span_clipped(s, run[0], run[1], c)
        return
    _fill_run(s, run[0], run[1], c)


@always_inline
def _within_window[
    o: Origin[mut=True]
](s: Surface[o], off: Int, count: Int) -> Tuple[Int, Int]:
    """The run of `count` pixels from byte offset `off`, cut to the
    surface's window of rows, as its offset and count: a count of 0 or less
    when nothing of it is left. The window's rows are contiguous, so its
    byte range cuts a run of any length."""
    var row_bytes = s.width * 4
    var lo = max(off, s._row_lo * row_bytes)
    var hi = min(off + count * 4, s._row_hi * row_bytes)
    return (lo, (hi - lo) // 4)


@no_inline
def _fill_span_clipped[
    o: Origin[mut=True]
](s: Surface[o], off: Int, count: Int, c: Color):
    """`fill_span` on a clipped or recording surface. Out of line and
    calling `_fill_run` rather than `fill_span`, so the unclipped path stays
    small and non-recursive enough to inline into every raster loop."""
    var index = off // 4
    var row = index // s.width
    var x0 = index - row * s.width
    if s._recording:
        _record_run(s, row, x0, count, _color_key(c))
        return
    ref rows = s._clip.value()[]
    for k in range(rows.starts[row], rows.starts[row + 1]):
        var lo = max(x0, rows.spans[2 * k])
        var hi = min(x0 + count, rows.spans[2 * k + 1])
        var kept = _kept(c, rows.covers[k])
        if hi > lo and kept.alpha > 0:
            _fill_run(s, (row * s.width + lo) * 4, hi - lo, kept)


comptime GRADIENT_KEY = -1
"""The paint key a recording surface notes for the runs of a fill whose colour
changes per pixel (a gradient, an image, a shader, or an inset shadow mixed
in); a solid colour's is `_color_key` of it, never negative."""


def _color_key(c: Color) -> Int:
    """`c` as a recorded run's paint key, which `_key_color` reverses."""
    return (
        (Int(c.red) << 24)
        | (Int(c.green) << 16)
        | (Int(c.blue) << 8)
        | Int(c.alpha)
    )


def _key_color(key: Int) -> Color:
    return Color(
        UInt8((key >> 24) & 255),
        UInt8((key >> 16) & 255),
        UInt8((key >> 8) & 255),
        UInt8(key & 255),
    )


def _record_run[
    o: Origin[mut=True]
](s: Surface[o], row: Int, x0: Int, count: Int, key: Int):
    """Note the run on a recording surface as `(row, lo, hi, key)`."""
    if count > 0:
        ref runs = s._recording.value()[]
        runs.append(row)
        runs.append(x0)
        runs.append(x0 + count)
        runs.append(key)


def _fill_run[
    o: Origin[mut=True]
](s: Surface[o], off: Int, count: Int, c: Color):
    """`fill_span`'s loops, for a run already inside the clip."""
    var px = s.px
    var mode = s._blend_mode
    var src = _lanes_of(c)
    var i = 0
    if c.alpha == 255 and mode == BlendMode.NORMAL:
        # Opaque: stored outright, with nothing to read back.
        var bytes = src.cast[DType.uint8]()
        while i + 4 <= count:
            px.unsafe_store[width=16](offset=off + i * 4, val=bytes)
            i += 4
    else:
        var a = SIMD[DType.uint16, 16](UInt16(c.alpha))
        while i + 4 <= count:
            _composite_lanes(px, off + i * 4, src, a, mode)
            i += 4
    while i < count:
        blend[clipped=False, windowed=False](s, off + i * 4, c)
        i += 1


@always_inline
def _composite_lanes[
    o: Origin[mut=True]
](
    px: Pointer[UInt8, o],
    off: Int,
    src: SIMD[DType.uint16, 16],
    a: SIMD[DType.uint16, 16],
    mode: BlendMode,
):
    """Composite four pixels at byte offset `off`, each as `blend` would.

    Lanes are as `_blend_lanes` takes them: `src` widened bytes with `255`
    in its alpha lanes, and `a` each pixel's alpha in all four of its lanes.
    Under `NORMAL`, the lerp `(src * a + dst * (255 - a)) // 255` is
    `Color.over` exactly over an opaque pixel, its alpha lane included:
    see `test_fill_span_alpha_matches_over_exhaustively`. It holds only
    over opaque pixels, so four that aren't all opaque go through
    `Color.over` one at a time. Any other mode goes through `_blend_lanes`.
    The lanes are 16 bits wide, enough for the lerp's `255 * 255`, so a
    register holds twice the pixels it would at 32; `_blend_lanes` needs
    more, and widens.
    A pixel whose alpha is 0 is left as it is, as `blend` leaves it, and
    four opaque ones under `NORMAL` are stored outright, with nothing to read
    back. `fill_span`, `_shade_span`, and the blits all composite through
    this, so none open-codes it.
    """
    if mode == BlendMode.NORMAL and a.reduce_min() == 255:
        px.unsafe_store[width=16](offset=off, val=src.cast[DType.uint8]())
        return
    var bytes = px.unsafe_load[width=16](offset=off)
    if mode != BlendMode.NORMAL:
        var dst = bytes.cast[DType.uint32]()
        var out = a.eq(0).select(
            dst,
            _blend_lanes[16](
                src.cast[DType.uint32](), dst, a.cast[DType.uint32](), mode
            ),
        )
        px.unsafe_store[width=16](offset=off, val=out.cast[DType.uint8]())
        return
    # Every byte but the alphas set, so OR-ing it into four pixels leaves
    # all 255 only if all four are opaque.
    var colors_set = SIMD[DType.uint8, 16](255)
    comptime for k in range(3, 16, 4):
        colors_set[k] = 0
    if (bytes | colors_set).reduce_and() == 255:
        var dst = bytes.cast[DType.uint16]()
        var ia = SIMD[DType.uint16, 16](255) - a
        var out = ((src * a + dst * ia) // 255).cast[DType.uint8]()
        px.unsafe_store[width=16](offset=off, val=out)
        return
    comptime for k in range(4):
        if a[4 * k] == 0:
            continue
        var c = Color(
            UInt8(src[4 * k]),
            UInt8(src[4 * k + 1]),
            UInt8(src[4 * k + 2]),
            UInt8(a[4 * k]),
        )
        _over_pixel(px, off + k * 4, c)


@always_inline
def _lanes_of(c: Color) -> SIMD[DType.uint16, 16]:
    """`c`'s colour channels four times over, widened, with `255` in the
    alpha lanes: `_composite_lanes`'s `src`."""
    var one = SIMD[DType.uint8, 4](c.red, c.green, c.blue, 255)
    var two = one.join(one)
    return two.join(two).cast[DType.uint16]()


@always_inline
def _over_pixel[o: Origin[mut=True]](px: Pointer[UInt8, o], off: Int, c: Color):
    """`c` composited over the pixel at byte offset `off`, by `Color.over`."""
    var out = c.over(
        Color(
            px[unsafe_offset=off],
            px[unsafe_offset=off + 1],
            px[unsafe_offset=off + 2],
            px[unsafe_offset=off + 3],
        )
    )
    px[unsafe_offset=off] = out.red
    px[unsafe_offset=off + 1] = out.green
    px[unsafe_offset=off + 2] = out.blue
    px[unsafe_offset=off + 3] = out.alpha


@fieldwise_init
struct _PlacedGradient(Copyable, ImplicitlyCopyable, Movable):
    """A gradient placed in device pixels: what a gradient fill samples."""

    var gradient: Gradient
    var mapping: _DeviceMapping


comptime _SHADE_CHUNK = 256
"""How many pixels `_shade_shader` asks the shader for at once, whole groups
of four."""


@fieldwise_init
struct _PlacedShader(Copyable, ImplicitlyCopyable, Movable):
    """A program's shader placed in device pixels: what a shader fill, a
    shader background, or a filter shades. `to_position` and `to_local` map
    a device pixel's centre to the `Pixel`'s `position` and `local`, and
    `tint` multiplies the colours it gives."""

    var paint: _ShaderPaint
    var to_position: _Transform32
    var to_local: _Transform32
    var source: _Source
    var tint: Color

    def shade(
        self,
        x: Int,
        y: Int,
        count: Int,
        colors: Pointer[UInt8, MutUntrackedOrigin],
    ):
        """Write the colours of pixels `x` to `x + count - 1` of row `y` to
        `colors`, four bytes each, tinted."""
        var row = _ShadeRow(
            y=y,
            x=x,
            count=count,
            to_position=self.to_position,
            to_local=self.to_local,
            source=self.source,
            colors=colors,
        )
        self.paint.shade(row)
        self.apply_tint(count, colors)

    def apply_tint(
        self, count: Int, colors: Pointer[UInt8, MutUntrackedOrigin]
    ):
        """Tint the `count` colours at `colors`, four bytes each."""
        if self.tint == Color.WHITE:
            return
        for i in range(count):
            var off = i * 4
            var c = _tinted_color(
                Color(
                    colors[unsafe_offset=off],
                    colors[unsafe_offset=off + 1],
                    colors[unsafe_offset=off + 2],
                    colors[unsafe_offset=off + 3],
                ),
                self.tint,
            )
            colors[unsafe_offset=off] = c.red
            colors[unsafe_offset=off + 1] = c.green
            colors[unsafe_offset=off + 2] = c.blue
            colors[unsafe_offset=off + 3] = c.alpha

    def at(self, x: Int, y: Int) -> Color:
        """The colour of device pixel `(x, y)`, tinted."""
        var bytes = List[UInt8](length=4, fill=0)
        self.shade(
            x,
            y,
            1,
            bytes.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin](),
        )
        return Color(bytes[0], bytes[1], bytes[2], bytes[3])


@fieldwise_init
struct _ImageShade(Copyable, ImplicitlyCopyable, Movable):
    """An image fill placed in device pixels: what an image fill samples."""

    var fill: _ImageFill
    var mapping: _TexelMapping

    def at(self, x: Int, y: Int) -> Color:
        """The colour at device pixel `(x, y)`, sampled at its centre."""
        var texel = self.mapping.at(Float64(x) + 0.5, Float64(y) + 0.5)
        return self.fill._sample(texel[0], texel[1])


@fieldwise_init
struct _InsetShade(Copyable, ImplicitlyCopyable, Movable):
    """An inset shadow mixed into a paint: `color` over the paint, by as much
    as the silhouette leaves `uncovered` at each pixel (255 off the mask)."""

    var color: Color
    var uncovered: ArcPointer[PlacedMask]

    def at(self, x: Int, y: Int) -> Color:
        """The shadow's colour at device pixel `(x, y)`, its alpha scaled by
        how much of the pixel the silhouette leaves uncovered."""
        ref placed = self.uncovered[]
        ref mask = placed.mask
        var mx = x - placed.x
        var my = y - placed.y
        var uncovered = 255
        if mx >= 0 and my >= 0 and mx < mask.width and my < mask.height:
            uncovered = Int(mask.pixels[my * mask.width + mx])
        var a = (Int(self.color.alpha) * uncovered + 127) // 255
        return Color(
            self.color.red, self.color.green, self.color.blue, UInt8(a)
        )

    @always_inline
    def _lanes(self, x: Int, y: Int) -> SIMD[DType.uint16, 16]:
        """The shadow's colours at device pixels `x` to `x + 3` of row `y`,
        as lanes (`_lanes.mojo`): each the colour `at` gives that pixel."""
        ref placed = self.uncovered[]
        ref mask = placed.mask
        var mx = x - placed.x
        var my = y - placed.y
        var uncovered = SIMD[DType.uint32, 4](255)
        if my >= 0 and my < mask.height:
            var row = mask.pixels.unsafe_ptr().unsafe_offset(my * mask.width)
            if mx >= 0 and mx + 4 <= mask.width:
                uncovered = row.unsafe_load[width=4](offset=mx).cast[
                    DType.uint32
                ]()
            else:
                comptime for k in range(4):
                    if mx + k >= 0 and mx + k < mask.width:
                        uncovered[k] = UInt32(row[unsafe_offset=mx + k])
        var a = (UInt32(self.color.alpha) * uncovered + 127) // 255
        var c = SIMD[DType.uint16, 4](
            UInt16(self.color.red),
            UInt16(self.color.green),
            UInt16(self.color.blue),
            0,
        )
        var colors = c.join(c).join(c.join(c))
        return ALPHA_LANES.select(_spread(a.cast[DType.uint16]()), colors)


struct FillPaint(Copyable, ImplicitlyCopyable, Movable):
    """What a fill's runs paint: one colour, or a gradient, an image, or a
    program's shader sampled per pixel, with an inset shadow mixed over it per pixel or not.

    `fill_span`, `fill_pixels`, `fill_quad`, and `fill_triangle` take one, and
    a `Color` converts implicitly, so a caller painting a stroke or a
    shadow passes its colour as before; only the fill-colour call sites build
    a gradient one. The choice is made once per run, never per pixel of a
    solid fill, and a solid one is no more than its colour and a flag.

    An inset shadow is mixed in here, rather than painted over the shape
    afterwards, so that it composites in the same pass as the shape: an
    antialiased edge pixel then takes the shadowed fill for its share, and
    no fill shows through the shadow there.
    """

    var color: Color
    var gradient: Optional[_PlacedGradient]
    var shader: Optional[_PlacedShader]
    var image: Optional[_ImageShade]
    var inset: Optional[_InsetShade]

    @implicit
    @always_inline
    def __init__(out self, color: Color):
        self.color = color
        self.gradient = None
        self.shader = None
        self.image = None
        self.inset = None

    def __init__(out self, gradient: Gradient, mapping: _DeviceMapping):
        self.color = Color.TRANSPARENT
        self.gradient = _PlacedGradient(gradient, mapping)
        self.shader = None
        self.image = None
        self.inset = None

    def __init__(out self, fill: _ImageFill, mapping: _TexelMapping):
        self.color = Color.TRANSPARENT
        self.gradient = None
        self.shader = None
        self.image = _ImageShade(fill, mapping)
        self.inset = None

    def __init__(out self, shader: _PlacedShader):
        self.color = Color.TRANSPARENT
        self.gradient = None
        self.shader = shader
        self.image = None
        self.inset = None

    def __init__(out self, base: FillPaint, inset: _InsetShade):
        """`base` with the inset shadow `inset` over it."""
        self.color = base.color
        self.gradient = base.gradient
        self.shader = base.shader
        self.image = base.image
        self.inset = inset

    def _per_pixel(self) -> Bool:
        """Whether the colour changes from pixel to pixel: a gradient, an
        image, a shader, or an inset shadow mixed in."""
        return (
            Bool(self.gradient)
            or Bool(self.image)
            or Bool(self.shader)
            or Bool(self.inset)
        )

    def _at(self, x: Int, y: Int) -> Color:
        """The colour this paints pixel `(x, y)`, sampled at its centre."""
        var base = self.color
        if self.shader:
            base = self.shader.value().at(x, y)
        elif self.gradient:
            ref shader = self.gradient.value()
            ref m = shader.mapping
            var xc = Float64(x) + 0.5
            var yc = Float64(y) + 0.5
            var u = m.u[0] * xc + m.u[1] * yc + m.u[2]
            var v = m.v[0] * xc + m.v[1] * yc + m.v[2]
            var t = sqrt(u * u + v * v) if m.radial else u
            base = shader.gradient._sample(t, x, y)
        elif self.image:
            base = self.image.value().at(x, y)
        if self.inset:
            return self.inset.value().at(x, y).over(base)
        return base

    def _paints_nothing(self) -> Bool:
        if self.inset:
            return False
        if self.shader:
            return self.shader.value().tint.alpha == 0
        if self.gradient:
            return not self.gradient.value().gradient._visible()
        if self.image:
            return not self.image.value().fill._visible()
        return self.color.alpha == 0


def _shade_span[
    o: Origin[mut=True]
](s: Surface[o], off: Int, count: Int, paint: FillPaint, cover: Int = 255):
    """`fill_span` for a paint whose colour changes per pixel, each pixel's
    colour from its centre, its alpha scaled by a clip's `cover`: through
    `_shade_groups`, with the paint's gradient, image, shader, or solid
    colour placed for the run once here."""
    if paint.shader:
        _shade_shader(s, off, count, paint.shader.value(), paint, cover)
        return
    var index = off // 4
    var y = index // s.width
    var x0 = index - y * s.width
    var xc = Float64(x0) + 0.5
    var yc = Float64(y) + 0.5
    if paint.gradient:
        ref shader = paint.gradient.value()
        # Every group starts a multiple of four columns past the run's first
        # pixel, so the dither thresholds are read once for the run, in its
        # first group's column order.
        var d = SIMD[DType.int32, 4]()
        comptime for k in range(4):
            d[k] = _threshold(x0 + k, y)
        # The ramp's colours as bytes, four to an entry, in `Color`'s field
        # order, r, g, b, a.
        comptime assert size_of[Color]() == 4, "Color must be four bytes"
        var ramp = (
            shader.gradient._ramp[]
            .unsafe_ptr()
            .unsafe_bitcast[UInt8]()
            .unsafe_mut_cast[False]()
            .unsafe_origin_cast[ImmUntrackedOrigin]()
        )
        _shade_groups(
            s,
            off,
            count,
            _GradientRun(ramp, shader.mapping, xc, yc, _spread(d)),
            paint,
            cover,
        )
    elif paint.image:
        ref shade = paint.image.value()
        ref fill = shade.fill
        ref m = shade.mapping
        var px = (
            fill.image._pixels[]
            .unsafe_ptr()
            .unsafe_mut_cast[False]()
            .unsafe_origin_cast[ImmUntrackedOrigin]()
        )
        _shade_groups(
            s,
            off,
            count,
            _ImageRun(
                px,
                fill.image.width(),
                fill.image.height(),
                fill.cover,
                fill.tint,
                m.u[0] * xc + m.u[1] * yc + m.u[2],
                m.v[0] * xc + m.v[1] * yc + m.v[2],
                m.u[0],
                m.v[0],
            ),
            paint,
            cover,
        )
    else:
        var c = paint.color
        _shade_groups(
            s, off, count, _SolidRun(_lanes_of_colors(c, c, c, c)), paint, cover
        )


trait _LaneSource(ImplicitlyCopyable):
    """Where a run's colours come from, placed for the run: four pixels'
    colours as lanes (`_lanes.mojo`) for any group of four."""

    def lanes(self, i: Int) -> SIMD[DType.uint16, 16]:
        """The colours of the run's pixels `i` to `i + 3`."""
        ...


comptime _STEPS = SIMD[DType.float64, 4](0.0, 1.0, 2.0, 3.0)
"""Four pixels' offsets along a row from the first of them."""


@fieldwise_init
struct _GradientRun(_LaneSource):
    """A gradient placed for a run: its ramp, its mapping, the run's first
    pixel centre, and its dither thresholds, each pixel's in its four
    lanes."""

    var ramp: Pointer[UInt8, ImmUntrackedOrigin]
    var mapping: _DeviceMapping
    var xc: Float64
    var yc: Float64
    var thresholds: SIMD[DType.int32, 16]

    @always_inline
    def lanes(self, i: Int) -> SIMD[DType.uint16, 16]:
        return _gradient_lanes(
            self.ramp,
            self.mapping,
            self.xc + (_STEPS + Float64(i)),
            self.yc,
            self.thresholds,
        )


@fieldwise_init
struct _ImageRun(_LaneSource):
    """An image fill placed for a run: its pixels, and the texel coordinates
    at the run's first pixel centre and their step along the row."""

    var px: Pointer[UInt8, ImmUntrackedOrigin]
    var width: Int
    var height: Int
    var cover: Bool
    var tint: Color
    var u0: Float64
    var v0: Float64
    var du: Float64
    var dv: Float64

    @always_inline
    def lanes(self, i: Int) -> SIMD[DType.uint16, 16]:
        var at = _STEPS + Float64(i)
        return _image_lanes(
            self.px,
            self.width,
            self.height,
            self.cover,
            self.tint,
            self.u0 + self.du * at,
            self.v0 + self.dv * at,
        )


@fieldwise_init
struct _SolidRun(_LaneSource):
    """One colour, under an inset shadow, four times over."""

    var solid: SIMD[DType.uint16, 16]

    @always_inline
    def lanes(self, i: Int) -> SIMD[DType.uint16, 16]:
        return self.solid


@fieldwise_init
struct _ShaderRun(_LaneSource):
    """A chunk of a run a program's shader has shaded: its colours as RGBA
    bytes, room for whole groups of four."""

    var colors: Pointer[UInt8, MutUntrackedOrigin]

    @always_inline
    def lanes(self, i: Int) -> SIMD[DType.uint16, 16]:
        return self.colors.unsafe_load[width=16](offset=i * 4).cast[
            DType.uint16
        ]()


def _shade_shader[
    o: Origin[mut=True]
](
    s: Surface[o],
    off: Int,
    count: Int,
    shader: _PlacedShader,
    paint: FillPaint,
    cover: Int,
):
    """`_shade_span` for a paint with a shader: its colours asked for a chunk
    of the run at a time, each chunk drawn through `_shade_groups`."""
    var index = off // 4
    var y = index // s.width
    var x0 = index - y * s.width
    # Rounded up to a whole group, since `_shade_groups` reads whole groups.
    var room = (min(count, _SHADE_CHUNK) + 3) // 4 * 4
    var colors = List[UInt8](length=room * 4, fill=0)
    var out = colors.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin]()
    var done = 0
    while done < count:
        var n = min(count - done, _SHADE_CHUNK)
        shader.shade(x0 + done, y, n, out)
        _shade_groups(s, off + done * 4, n, _ShaderRun(out), paint, cover)
        done += n
    # Read through the untracked `out` alone, so kept alive by hand.
    _ = colors^


def _shade_groups[
    o: Origin[mut=True], S: _LaneSource
](s: Surface[o], off: Int, count: Int, source: S, paint: FillPaint, cover: Int):
    """`_shade_span`'s loop, four pixels at a time: their colours from
    `source`, the paint's inset shadow laid over them (`_InsetShade._lanes`,
    `_over_lanes`), and the four composited through `_composite_lanes`. A
    last group of fewer than four is worked out the same way, and its
    pixels go through `blend` one at a time. Each pixel gets the colour
    `FillPaint._at` gives it, bit for bit."""
    var index = off // 4
    var y = index // s.width
    var x0 = index - y * s.width
    var px = s.px
    var mode = s._blend_mode
    var full = SIMD[DType.uint16, 16](255)
    var inset = Bool(paint.inset)
    var i = 0
    while i < count:
        var bytes = source.lanes(i)
        if inset:
            bytes = _over_lanes(paint.inset.value()._lanes(x0 + i, y), bytes)
        var group = off + i * 4
        if i + 4 <= count:
            var a = _alpha_of(bytes)
            if cover < 255:
                a = a * UInt16(cover) // 255
            _composite_lanes(
                px, group, ALPHA_LANES.select(full, bytes), a, mode
            )
        else:
            for k in range(count - i):
                blend(s, group + k * 4, _kept(_pixel(bytes, k), cover))
        i += 4


@always_inline
def _gradient_lanes(
    ramp: Pointer[UInt8, _],
    mapping: _DeviceMapping,
    xs: SIMD[DType.float64, 4],
    yc: Float64,
    thresholds: SIMD[DType.int32, 16],
) -> SIMD[DType.uint16, 16]:
    """Four pixels' colours, at device positions `(xs[k], yc)`, as lanes:
    the colour `Gradient._sample` gives each, bit for bit, from the
    gradient's `ramp` as bytes.

    The four parameters come at once, through the same `_DeviceMapping.t`
    that works out one, and only a radial gradient pays a `sqrt`, four
    lanes at once. The ramp is read, interpolated, and dithered with the
    same fixed-point arithmetic as `_sample`, the dither by `thresholds`,
    each pixel's in its four lanes."""
    var t = mapping.t[4](xs, yc)
    var position = _ramp_position[4](t)
    var entry = min(
        position >> _FRACTION_BITS, SIMD[DType.int32, 4](_RAMP_SIZE - 2)
    )
    var fraction = _spread(position - (entry << _FRACTION_BITS))
    var e0 = Int(entry[0]) * 4
    var e1 = Int(entry[1]) * 4
    var e2 = Int(entry[2]) * 4
    var e3 = Int(entry[3]) * 4
    var lo = (
        ramp.unsafe_load[width=4](offset=e0)
        .join(ramp.unsafe_load[width=4](offset=e1))
        .join(
            ramp.unsafe_load[width=4](offset=e2).join(
                ramp.unsafe_load[width=4](offset=e3)
            )
        )
        .cast[DType.int32]()
    )
    var hi = (
        ramp.unsafe_load[width=4](offset=e0 + 4)
        .join(ramp.unsafe_load[width=4](offset=e1 + 4))
        .join(
            ramp.unsafe_load[width=4](offset=e2 + 4).join(
                ramp.unsafe_load[width=4](offset=e3 + 4)
            )
        )
        .cast[DType.int32]()
    )
    return _dithered[16](lo, hi, fraction, thresholds).cast[DType.uint16]()


@always_inline
def _over_lanes(
    top: SIMD[DType.uint16, 16], under: SIMD[DType.uint16, 16]
) -> SIMD[DType.uint16, 16]:
    """Four straight-alpha colours `top` composited over four `under`, each
    pixel as `Color.over` composites it, bit for bit."""
    var s = top.cast[DType.uint32]()
    var d = under.cast[DType.uint32]()
    var a = _alpha_of(s)
    var da = _alpha_of(d)
    var full = SIMD[DType.uint32, 16](255)
    var ia = full - a
    var out = ALPHA_LANES.select(full, (s * a + d * ia) // 255)
    if da.reduce_min() < 255:
        # Some of `under` is translucent: each side weighs by how much of it
        # shows, as `Color.over` does, and the sum is divided back out.
        var weight_top = a * 255
        var weight_under = da * ia
        var total = max(weight_top + weight_under, SIMD[DType.uint32, 16](1))
        var mixed = ALPHA_LANES.select(
            a + da * ia // 255,
            (s * weight_top + d * weight_under + total // 2) // total,
        )
        out = da.eq(full).select(out, mixed)
    out = a.eq(0).select(d, out)
    out = (a.eq(full) | da.eq(0)).select(s, out)
    return out.cast[DType.uint16]()


@always_inline
def fill_span[
    o: Origin[mut=True]
](s: Surface[o], off: Int, count: Int, paint: FillPaint):
    """`fill_span` for a `FillPaint`: the colour's own loop, or the
    per-pixel one of a gradient or an inset shadow, recorded or cut to the
    surface's window of rows as the colour's is."""
    if paint._per_pixel() and s._recording:
        if not paint._paints_nothing():
            var index = off // 4
            var row = index // s.width
            _record_run(s, row, index - row * s.width, count, GRADIENT_KEY)
        return
    var run = _within_window(s, off, count)
    var at = run[0]
    var n = run[1]
    if n <= 0:
        return
    if paint._per_pixel() and s._clip:
        _shade_span_clipped(s, at, n, paint)
        return
    if paint._per_pixel():
        _shade_span(s, at, n, paint)
    else:
        fill_span(s, at, n, paint.color)


@no_inline
def _shade_span_clipped[
    o: Origin[mut=True]
](s: Surface[o], off: Int, count: Int, paint: FillPaint):
    """A per-pixel `fill_span` on a clipped surface, cut once here so
    `_shade_span` need not test the clip per pixel."""
    var u = s._with_clip(None)
    var index = off // 4
    var row = index // s.width
    var x0 = index - row * s.width
    ref rows = s._clip.value()[]
    for k in range(rows.starts[row], rows.starts[row + 1]):
        var lo = max(x0, rows.spans[2 * k])
        var hi = min(x0 + count, rows.spans[2 * k + 1])
        if hi > lo:
            _shade_span(
                u,
                (row * s.width + lo) * 4,
                hi - lo,
                paint,
                rows.covers[k],
            )


def fill_all[o: Origin[mut=True]](s: Surface[o], c: Color):
    """Composite `c` over every pixel the surface's clip keeps, in its
    window of rows."""
    if s._clip:
        for row in range(s._row_lo, s._row_hi):
            fill_span(s, row * s.width * 4, s.width, c)
        return
    fill_span(s, s._row_lo * s.width * 4, (s._row_hi - s._row_lo) * s.width, c)


def fill_pixels[
    o: Origin[mut=True]
](s: Surface[o], x0: Int, y0: Int, x1: Int, y1: Int, c: FillPaint):
    """Fill the half-open device-space rect `[x0, x1) x [y0, y1)`, clipped.

    Clipped once for the whole rect, then one `fill_span` per row.
    """
    if c._paints_nothing():
        return
    var W = s.width
    var r0 = max(y0, s._row_lo)
    var r1 = min(y1, s._row_hi)
    var c0 = max(x0, 0)
    var c1 = min(x1, W)
    if c1 <= c0:
        return
    if not c._per_pixel():
        # Solid, decided once for the whole rect rather than per row.
        var color = c.color
        for row in range(r0, r1):
            fill_span(s, (row * W + c0) * 4, c1 - c0, color)
        return
    for row in range(r0, r1):
        fill_span(s, (row * W + c0) * 4, c1 - c0, c)


def fill_quad[
    o: Origin[mut=True]
](s: Surface[o], qx: Array[Float64, 4], qy: Array[Float64, 4], c: FillPaint):
    """Fill the convex device quad with corners `(qx[i], qy[i])`, in order
    around its edge, by pixel centre.

    Each row's covered run is the quad's span at the row's centre line,
    filled once through `fill_span`. Ties follow a half-open rule (a centre
    on the left or top edge is in, on the right or bottom edge out), so two
    quads sharing an edge never both paint a pixel on it, which is what
    lets a strip of them composite once under alpha. Each edge is
    interpolated from its lower end whichever way the quad walks it, so two
    quads sharing it compute bit-identical crossings.
    """
    var y_lo = min(min(qy[0], qy[1]), min(qy[2], qy[3]))
    var y_hi = max(max(qy[0], qy[1]), max(qy[2], qy[3]))
    var W = s.width
    # Rows whose centre `row + 0.5` lies in `[y_lo, y_hi)`.
    var r0 = max(Int(ceil(y_lo - 0.5)), s._row_lo)
    var r1 = min(Int(ceil(y_hi - 0.5)), s._row_hi)
    # Each edge from its lower end, with its slope worked out once rather
    # than divided out per row; `fill_convex` does exactly the same, so the
    # two agree to the bit on an edge they share.
    var ex = Array[Float64, 4](fill=0.0)
    var ey0 = Array[Float64, 4](fill=0.0)
    var ey1 = Array[Float64, 4](fill=0.0)
    var slope = Array[Float64, 4](fill=0.0)
    for i in range(4):
        var e = _edge(qx[i], qy[i], qx[(i + 1) % 4], qy[(i + 1) % 4])
        ex[i] = e[0]
        ey0[i] = e[1]
        ey1[i] = e[2]
        slope[i] = e[3]
    for row in range(r0, r1):
        var yc = Float64(row) + 0.5
        var lo = Float64.max
        var hi = -Float64.max
        for i in range(4):
            # Half-open in y, so a vertex on the centre line counts once
            # and a level edge not at all.
            if ey0[i] <= yc and yc < ey1[i]:
                var x = ex[i] + slope[i] * (yc - ey0[i])
                lo = min(lo, x)
                hi = max(hi, x)
        # Columns whose centre `col + 0.5` lies in `[lo, hi)`.
        var c0 = max(Int(ceil(lo - 0.5)), 0)
        var c1 = min(Int(ceil(hi - 0.5)), W)
        if c1 > c0:
            fill_span(s, (row * W + c0) * 4, c1 - c0, c)


@always_inline
def _edge(
    ax: Float64, ay: Float64, bx: Float64, by: Float64
) -> Tuple[Float64, Float64, Float64, Float64]:
    """An edge as `fill_quad` and `fill_convex` walk it: its lower end's
    x, the lower and upper y, and x per unit y (0 for a level edge, which no
    row centre crosses)."""
    if by < ay:
        return (bx, by, ay, (ax - bx) / (ay - by))
    if by == ay:
        return (ax, ay, by, 0.0)
    return (ax, ay, by, (bx - ax) / (by - ay))


def fill_convex[
    o: Origin[mut=True]
](s: Surface[o], corners: List[Point], c: FillPaint):
    """Fill the convex device polygon `corners`, in order around its edge,
    by pixel centre: `fill_quad` for any number of corners, with the same
    rules (each row's span at its centre line, half-open in x and y, each
    edge interpolated from its lower end), so a polygon and a quad sharing
    an edge compute the same crossings and composite it once.
    """
    var n = len(corners)
    if n < 3:
        return
    var y_lo = Float64.max
    var y_hi = -Float64.max
    for p in corners:
        y_lo = min(y_lo, p.y)
        y_hi = max(y_hi, p.y)
    var W = s.width
    var r0 = max(Int(ceil(y_lo - 0.5)), s._row_lo)
    var r1 = min(Int(ceil(y_hi - 0.5)), s._row_hi)
    var edges = List[Tuple[Float64, Float64, Float64, Float64]](capacity=n)
    for i in range(n):
        var a = corners[i]
        var b = corners[(i + 1) % n]
        edges.append(_edge(a.x, a.y, b.x, b.y))
    for row in range(r0, r1):
        var yc = Float64(row) + 0.5
        var lo = Float64.max
        var hi = -Float64.max
        for ref e in edges:
            if e[1] <= yc and yc < e[2]:
                var x = e[0] + e[3] * (yc - e[1])
                lo = min(lo, x)
                hi = max(hi, x)
        var c0 = max(Int(ceil(lo - 0.5)), 0)
        var c1 = min(Int(ceil(hi - 0.5)), W)
        if c1 > c0:
            fill_span(s, (row * W + c0) * 4, c1 - c0, c)


def fill_triangle[
    o: Origin[mut=True]
](
    s: Surface[o],
    x1: Float64,
    y1: Float64,
    x2: Float64,
    y2: Float64,
    x3: Float64,
    y3: Float64,
    c: FillPaint,
):
    """Fill a device-space triangle by scanline span.

    Vertices are sorted by y into a top-to-bottom chain; each integer row
    between them intersects the long edge (top to bottom vertex) and
    whichever short edge is active for that row (top-to-mid, then
    mid-to-bottom), giving one `fill_span` per row instead of a per-pixel
    three-edge sign test. The split at the mid vertex is exact (each row
    is produced by exactly one of the two sub-loops), so a horizontal top
    or bottom edge (mid vertex level with an end) degenerates cleanly by
    skipping the sub-loop whose edge has zero height, rather than dividing
    by zero. This is not bit-exact with the old per-pixel test: an edge
    pixel may land in a different column, which is why the gate for this
    change is `test_gpu_parity.mojo` and a dilation-bound comparison against
    the retired algorithm, not byte equality.
    """
    var W = s.width

    var ax = x1
    var ay = y1
    var bx = x2
    var by = y2
    var cx = x3
    var cy = y3
    if ay > by:
        var tx = ax
        var ty = ay
        ax = bx
        ay = by
        bx = tx
        by = ty
    if by > cy:
        var tx = bx
        var ty = by
        bx = cx
        by = cy
        cx = tx
        cy = ty
    if ay > by:
        var tx = ax
        var ty = ay
        ax = bx
        ay = by
        bx = tx
        by = ty

    if cy == ay:
        return  # Zero-height triangle: nothing to paint.

    var long_dy = cy - ay

    if by > ay:
        var r0 = max(Int(ceil(ay)), s._row_lo)
        var r1 = min(Int(floor(by)), s._row_hi - 1)
        var short_dy = by - ay
        for row in range(r0, r1 + 1):
            var t_long = (Float64(row) - ay) / long_dy
            var x_long = ax + (cx - ax) * t_long
            var t_short = (Float64(row) - ay) / short_dy
            var x_short = ax + (bx - ax) * t_short
            var lo_x = min(x_long, x_short)
            var hi_x = max(x_long, x_short)
            var col_lo = max(Int(ceil(lo_x)), 0)
            var col_hi = min(Int(floor(hi_x)), W - 1)
            if col_hi >= col_lo:
                fill_span(s, (row * W + col_lo) * 4, col_hi - col_lo + 1, c)

    if cy > by:
        var r0 = max(
            Int(floor(by)) + 1 if by > ay else Int(ceil(ay)), s._row_lo
        )
        var r1 = min(Int(floor(cy)), s._row_hi - 1)
        var short_dy = cy - by
        for row in range(r0, r1 + 1):
            var t_long = (Float64(row) - ay) / long_dy
            var x_long = ax + (cx - ax) * t_long
            var t_short = (Float64(row) - by) / short_dy
            var x_short = bx + (cx - bx) * t_short
            var lo_x = min(x_long, x_short)
            var hi_x = max(x_long, x_short)
            var col_lo = max(Int(ceil(lo_x)), 0)
            var col_hi = min(Int(floor(hi_x)), W - 1)
            if col_hi >= col_lo:
                fill_span(s, (row * W + col_lo) * 4, col_hi - col_lo + 1, c)


def _silhouette(tint: Color, alpha: UInt8) -> Color:
    """`tint` with its alpha scaled by a texel's, rounded like `blend`."""
    var a = (UInt32(tint.alpha) * UInt32(alpha) + 127) // 255
    return Color(tint.red, tint.green, tint.blue, UInt8(a))


@always_inline
def _faded(texel: UInt8, alpha: UInt8) -> UInt8:
    """A texel's alpha under an image's opacity `alpha`."""
    if alpha == 255:
        return texel
    return UInt8(Int(texel) * Int(alpha) // 255)


@always_inline
def _tinted(c: Color, tint: Color, recolored: Bool) -> Color:
    """`c` multiplied by `tint`: its colour channels only if `recolored`, its
    alpha always."""
    var r = c.red
    var g = c.green
    var b = c.blue
    if recolored:
        r = _multiplied(r, tint.red)
        g = _multiplied(g, tint.green)
        b = _multiplied(b, tint.blue)
    return Color(r, g, b, _faded(c.alpha, tint.alpha))


@always_inline
def _shaded_texels(
    bytes: SIMD[DType.uint8, 16],
    silhouette: Optional[Color],
    tint: Color,
    recolored: Bool,
) -> SIMD[DType.uint16, 16]:
    """Four texels as `_blit_image_mapped` paints a pixel wholly inside the
    image, as lanes: in the silhouette's colour (`_silhouette`), or
    multiplied by the tint (`_tinted`), each bit for bit."""
    var texels = bytes.cast[DType.uint32]()
    var alphas = _alpha_of(texels)
    if silhouette:
        var t = silhouette.value()
        var one = SIMD[DType.uint32, 4](
            UInt32(t.red), UInt32(t.green), UInt32(t.blue), 0
        )
        var colors = one.join(one).join(one.join(one))
        var a = (UInt32(t.alpha) * alphas + 127) // 255
        return ALPHA_LANES.select(a, colors).cast[DType.uint16]()
    var out = texels
    if recolored:
        var one = SIMD[DType.uint32, 4](
            UInt32(tint.red), UInt32(tint.green), UInt32(tint.blue), 255
        )
        out = (texels * one.join(one).join(one.join(one)) + 127) // 255
    if tint.alpha != 255:
        out = ALPHA_LANES.select(alphas * UInt32(tint.alpha) // 255, out)
    else:
        out = ALPHA_LANES.select(alphas, out)
    return out.cast[DType.uint16]()


def _averaged[
    so: Origin
](
    src: Pointer[UInt8, so],
    sw: Int,
    x_lo: Int,
    x_hi: Int,
    y_lo: Int,
    y_hi: Int,
) -> SIMD[DType.uint8, 4]:
    """The average of the texels in columns `x_lo..<x_hi` and rows
    `y_lo..<y_hi` of the `sw`-wide RGBA buffer at `src`, as RGBA bytes:
    what a device pixel covering them all shows. Each texel's colour counts
    by its alpha, so a transparent texel's colour, often black, never
    darkens an opaque neighbour; the alpha is the plain average.

    Each product is at most 65,025, and the rounding term `_averaged_in`
    adds before dividing at most 127.5 a texel, so up to 32,960 texels
    sum in `Int32` lanes, which convert to `Float64` in one instruction; a
    larger footprint sums in `UInt64` instead."""
    if (x_hi - x_lo) * (y_hi - y_lo) <= 32960:
        return _averaged_in[DType.int32](src, sw, x_lo, x_hi, y_lo, y_hi)
    return _averaged_in[DType.uint64](src, sw, x_lo, x_hi, y_lo, y_hi)


@always_inline
def _averaged_in[
    dtype: DType, so: Origin
](
    src: Pointer[UInt8, so],
    sw: Int,
    x_lo: Int,
    x_hi: Int,
    y_lo: Int,
    y_hi: Int,
) -> SIMD[DType.uint8, 4]:
    """`_averaged`, summing in `dtype` lanes, wide enough for the
    footprint.

    A texel's three products and its alpha add up in one vector, four
    texels of a row at a time, their products in 16 bits. The four
    divisions round to nearest as one `Float64` division, which is exact
    here: a quotient is at most 255, and one that isn't whole is at least
    `1 / a` short of the next whole number, far more than a `Float64`'s
    rounding step at 255."""
    var alpha_lane = SIMD[DType.bool, 16](fill=False)
    comptime for k in range(3, 16, 4):
        alpha_lane[k] = True
    var keep_alpha = SIMD[dtype, 4](0, 0, 0, 1)
    var sums = SIMD[dtype, 4](0)
    for y in range(y_lo, y_hi):
        var off = (y * sw + x_lo) * 4
        var x = x_lo
        var fours = SIMD[dtype, 16](0)
        while x + 4 <= x_hi:
            var bytes = src.unsafe_load[width=16](offset=off)
            # r, g, and b times the alpha, and the alpha times one.
            var weights = alpha_lane.select(
                SIMD[DType.uint16, 16](1), _alphas(bytes)
            )
            fours += (bytes.cast[DType.uint16]() * weights).cast[dtype]()
            off += 16
            x += 4
        sums += (
            fours.slice[4, offset=0]()
            + fours.slice[4, offset=4]()
            + fours.slice[4, offset=8]()
            + fours.slice[4, offset=12]()
        )
        while x < x_hi:
            var texel = src.unsafe_load[width=4](offset=off).cast[dtype]()
            sums += texel * keep_alpha.eq(1).select(
                keep_alpha, SIMD[dtype, 4](texel[3])
            )
            off += 4
            x += 1
    var a = sums[3]
    if a == 0:
        return SIMD[DType.uint8, 4](0)
    var n = Scalar[dtype]((x_hi - x_lo) * (y_hi - y_lo))
    var half = SIMD[dtype, 4](a // 2, a // 2, a // 2, n // 2)
    var by = SIMD[dtype, 4](a, a, a, n)
    var quotient = floor(
        (sums + half).cast[DType.float64]() / by.cast[DType.float64]()
    )
    return quotient.cast[DType.int32]().cast[DType.uint8]()


def _footprints(source: Int, device: Int) -> List[Int]:
    """For each of `device` pixels along one axis of an image `source`
    texels long, the texels it shows, as `lo, hi` pairs (`hi` exclusive).

    Drawn smaller than its size, a pixel covers the texels whose centres
    fall inside its footprint, `[i, i + 1) * source / device`: at least one,
    since the footprint is a texel or more long. Drawn at its size or
    larger, it shows the one texel its left edge lands on, as the
    nearest-neighbour walk does."""
    var spans = List[Int](capacity=device * 2)
    for i in range(device):
        if source > device:
            # ceil((2 * i * source - device) / (2 * device)), the first
            # texel whose centre, `t + 0.5`, is at or past the footprint's
            # start; the next pixel's first is this one's end.
            spans.append(-((device - 2 * i * source) // (2 * device)))
            spans.append(-((device - 2 * (i + 1) * source) // (2 * device)))
        else:
            var t = i * source // device
            spans.append(t)
            spans.append(t + 1)
    return spans^


def blit_image[
    o: Origin[mut=True], so: Origin
](
    s: Surface[o],
    src: Pointer[UInt8, so],
    sw: Int,
    sh: Int,
    x0: Int,
    y0: Int,
    dw: Int,
    dh: Int,
    silhouette: Optional[Color] = None,
    tint: Color = Color.WHITE,
):
    """Blit the `sw` x `sh` RGBA buffer at `src` into the device rect at
    `(x0, y0)` sized `dw` x `dh`; see `_blit_image`."""
    if s._clip:
        _blit_image[clipped=True](
            s, src, sw, sh, x0, y0, dw, dh, silhouette, tint
        )
    else:
        _blit_image[clipped=False](
            s, src, sw, sh, x0, y0, dw, dh, silhouette, tint
        )


struct _TexelPaint(Copyable, ImplicitlyCopyable, Movable):
    """How `_blit_image` paints a texel: tinted (`_tinted`), or as the
    image's silhouette in `silhouette`'s colour (`_silhouette`), composited
    by `mode`; four texels at a time through `_composite_lanes`, or one at a
    time through `blend`, with the same result."""

    var tint: Color
    var silhouette: Color
    var silhouetted: Bool
    var recolored: Bool
    var faded: Bool
    var mode: BlendMode
    var copies: Bool
    """Untinted, under `NORMAL`: four opaque texels are copied outright."""
    var tint_lanes: SIMD[DType.uint16, 16]
    var silhouette_lanes: SIMD[DType.uint16, 16]

    def __init__(
        out self,
        tint: Color,
        silhouette: Color,
        silhouetted: Bool,
        recolored: Bool,
        mode: BlendMode,
    ):
        self.tint = tint
        self.silhouette = silhouette
        self.silhouetted = silhouetted
        self.recolored = recolored
        self.faded = tint.alpha != 255
        self.mode = mode
        self.copies = (
            not silhouetted
            and not recolored
            and not self.faded
            and mode == BlendMode.NORMAL
        )
        self.tint_lanes = _lanes_of(tint)
        self.silhouette_lanes = _lanes_of(silhouette)

    @always_inline
    def composite[
        o: Origin[mut=True]
    ](self, s: Surface[o], off: Int, bytes: SIMD[DType.uint8, 16]):
        """Paint four RGBA texels into the four pixels at byte offset
        `off`, with no clip to test."""
        # Every byte but the alphas set, so OR-ing it into four texels
        # leaves all 255 only if all four are opaque.
        var colors_set = SIMD[DType.uint8, 16](255)
        comptime for k in range(3, 16, 4):
            colors_set[k] = 0
        if self.copies and (bytes | colors_set).reduce_and() == 255:
            s.px.unsafe_store[width=16](offset=off, val=bytes)
            return
        var a = _alphas(bytes)
        if a.reduce_or() == 0:
            return
        var rgb: SIMD[DType.uint16, 16]
        if self.silhouetted:
            # `_silhouette`, four at a time.
            rgb = self.silhouette_lanes
            a = (UInt16(self.silhouette.alpha) * a + 127) // 255
        else:
            # `_tinted`, four at a time.
            rgb = colors_set.eq(0).select(
                SIMD[DType.uint16, 16](255), bytes.cast[DType.uint16]()
            )
            if self.recolored:
                rgb = (rgb * self.tint_lanes + 127) // 255
            if self.faded:
                a = a * UInt16(self.tint.alpha) // 255
        _composite_lanes(s.px, off, rgb, a, self.mode)

    @always_inline
    def composite_one[
        o: Origin[mut=True], //, clipped: Bool
    ](self, s: Surface[o], off: Int, bytes: SIMD[DType.uint8, 4]):
        """Paint one RGBA texel into the pixel at byte offset `off`,
        through `blend`: under a clip, or at the end of a row."""
        var texel = Color(bytes[0], bytes[1], bytes[2], bytes[3])
        if texel.alpha == 0:
            return
        blend[clipped=clipped, windowed=False](
            s,
            off,
            _silhouette(
                self.silhouette, texel.alpha
            ) if self.silhouetted else _tinted(
                texel, self.tint, self.recolored
            ),
        )


def _blit_image[
    o: Origin[mut=True], so: Origin, //, clipped: Bool
](
    s: Surface[o],
    src: Pointer[UInt8, so],
    sw: Int,
    sh: Int,
    x0: Int,
    y0: Int,
    dw: Int,
    dh: Int,
    silhouette: Optional[Color],
    tint: Color,
):
    """Blit the `sw` x `sh` RGBA buffer at `src` into the device rect at
    `(x0, y0)` sized `dw` x `dh`, every texel multiplied by `tint` (the
    image's tint and opacity). A white tint leaves the colour channels
    untouched without multiplying them.

    With `silhouette`, paint the image's silhouette instead: that colour
    wherever the image is opaque, its alpha scaled by each texel's. That is
    an image's shadow; its colour already carries any tint and opacity, so
    `tint` is ignored.

    Takes a bare pixel view rather than an image type, for the same reason
    `Surface` is a plain value: nothing here needs to know where the pixels
    came from.

    Into an upright destination: a rotated, sheared, or mirrored one goes
    through `blit_image_mapped` instead. A 1:1 blit skips the source-index
    division rather than relying on it cancelling. Drawn larger than its
    size on both axes, each pixel takes one texel, nearest-neighbour. Drawn
    smaller on either, each pixel averages the texels it covers
    (`_footprints`, `_averaged`), so detail finer than a pixel blends rather
    than shimmering in and out as the image moves or scales.

    Destination rows and columns are clipped once against the surface up
    front, the way `fill_pixels` already clips, instead of testing `dx`/`dy`
    against the bounds on every pixel. The resampled path (`dw != sw` or
    `dh != sh`) also drops the per-column `col * sw // dw` division: `src_col`
    and `err` are a fixed-point walk of that same division (`err` holds
    `(col * sw) mod dw` and advances by `sw` each column, folding a `dw` back
    out (and bumping `src_col`) whenever it would overflow), so `src_col`
    equals `col * sw // dw` at every step without dividing there. One
    division seeds `src_col`/`err` at `col_lo`, since the clipped loop may not
    start at column 0.
    """
    var W = s.width
    var sp = src
    var one_to_one = dw == sw and dh == sh
    var silhouetted = Bool(silhouette)
    var t = silhouette.value() if silhouette else Color.WHITE
    var recolored = tint.red != 255 or tint.green != 255 or tint.blue != 255

    var row_lo = max(0, s._row_lo - y0)
    var row_hi = min(dh, s._row_hi - y0)
    var col_lo = max(0, -x0)
    var col_hi = min(dw, W - x0)
    if row_lo >= row_hi or col_lo >= col_hi:
        return

    # Drawn smaller than its size on either axis, a pixel averages the
    # texels it covers, rather than showing one and skipping the rest.
    var minified = dw < sw or dh < sh
    var columns = _footprints(sw, dw) if minified else List[Int]()
    var rows = _footprints(sh, dh) if minified else List[Int]()

    var paint = _TexelPaint(tint, t, silhouetted, recolored, s._blend_mode)
    var column_spans = columns.unsafe_ptr()
    var row_spans = rows.unsafe_ptr()
    for row in range(row_lo, row_hi):
        var dst_row_off = (y0 + row) * W * 4
        var src_row_off = row * sw * 4
        var y_lo = 0
        var y_hi = 0
        if minified:
            y_lo = row_spans[unsafe_offset=row * 2]
            y_hi = row_spans[unsafe_offset=row * 2 + 1]
        elif not one_to_one:
            src_row_off = (row * sh // dh) * sw * 4
        var src_col = col_lo * sw // dw
        var err = (col_lo * sw) % dw
        # Each pixel's texel, then the pixels composited four at a time
        # (`_TexelPaint.composite`), the row's last few, and every pixel
        # under a clip, one at a time. A 1:1 row reads its texels
        # straight; an enlarged one walks the nearest-neighbour columns; a
        # shrunk one averages each footprint. Each has a loop of its own,
        # so none tests the others' cases per pixel.
        var col = col_lo
        if one_to_one:
            comptime if not clipped:
                while col + 4 <= col_hi:
                    paint.composite(
                        s,
                        dst_row_off + (x0 + col) * 4,
                        sp.unsafe_load[width=16](offset=src_row_off + col * 4),
                    )
                    col += 4
            while col < col_hi:
                paint.composite_one[clipped](
                    s,
                    dst_row_off + (x0 + col) * 4,
                    sp.unsafe_load[width=4](offset=src_row_off + col * 4),
                )
                col += 1
        elif minified:
            comptime if not clipped:
                while col + 4 <= col_hi:
                    var texels = Array[SIMD[DType.uint8, 4], 4](fill=0)
                    comptime for k in range(4):
                        texels[k] = _averaged(
                            sp,
                            sw,
                            column_spans[unsafe_offset=(col + k) * 2],
                            column_spans[unsafe_offset=(col + k) * 2 + 1],
                            y_lo,
                            y_hi,
                        )
                    paint.composite(
                        s,
                        dst_row_off + (x0 + col) * 4,
                        texels[0]
                        .join(texels[1])
                        .join(texels[2].join(texels[3])),
                    )
                    col += 4
            while col < col_hi:
                paint.composite_one[clipped](
                    s,
                    dst_row_off + (x0 + col) * 4,
                    _averaged(
                        sp,
                        sw,
                        column_spans[unsafe_offset=col * 2],
                        column_spans[unsafe_offset=col * 2 + 1],
                        y_lo,
                        y_hi,
                    ),
                )
                col += 1
        else:
            comptime if not clipped:
                while col + 4 <= col_hi:
                    var texels = Array[SIMD[DType.uint8, 4], 4](fill=0)
                    comptime for k in range(4):
                        texels[k] = sp.unsafe_load[width=4](
                            offset=src_row_off + src_col * 4
                        )
                        err += sw
                        while err >= dw:
                            err -= dw
                            src_col += 1
                    paint.composite(
                        s,
                        dst_row_off + (x0 + col) * 4,
                        texels[0]
                        .join(texels[1])
                        .join(texels[2].join(texels[3])),
                    )
                    col += 4
            while col < col_hi:
                paint.composite_one[clipped](
                    s,
                    dst_row_off + (x0 + col) * 4,
                    sp.unsafe_load[width=4](offset=src_row_off + src_col * 4),
                )
                err += sw
                while err >= dw:
                    err -= dw
                    src_col += 1
                col += 1


@always_inline
def _footprint(at: Float64, reach: Float64, size: Int) -> Tuple[Int, Int]:
    """The texels, `lo` to `hi` exclusive, along one axis of an image `size`
    texels long whose centres fall within `reach` of `at`: the one under
    `at` when none do, as when the image is drawn larger than its size."""
    var lo = min(max(Int(ceil(at - reach - 0.5)), 0), size - 1)
    var hi = min(Int(ceil(at + reach - 0.5)), size)
    if hi <= lo:
        lo = min(max(Int(floor(at)), 0), size - 1)
        hi = lo + 1
    return (lo, hi)


def blit_image_mapped[
    o: Origin[mut=True], so: Origin
](
    s: Surface[o],
    src: Pointer[UInt8, so],
    sw: Int,
    sh: Int,
    mapping: ImageMapping,
    silhouette: Optional[Color] = None,
    tint: Color = Color.WHITE,
    grid: Int = 1,
):
    """Blit the `sw` x `sh` RGBA buffer at `src` through `mapping`, rotated,
    sheared, or mirrored as it says, its edges antialiased on a `grid` x
    `grid` sample grid per pixel; see `_blit_image_mapped`."""
    if s._clip:
        _blit_image_mapped[clipped=True](
            s, src, sw, sh, mapping, silhouette, tint, grid
        )
    else:
        _blit_image_mapped[clipped=False](
            s, src, sw, sh, mapping, silhouette, tint, grid
        )


def _blit_image_mapped[
    o: Origin[mut=True], so: Origin, //, clipped: Bool
](
    s: Surface[o],
    src: Pointer[UInt8, so],
    sw: Int,
    sh: Int,
    mapping: ImageMapping,
    silhouette: Optional[Color],
    tint: Color,
    grid: Int,
):
    """`_blit_image` for a destination that is not an upright rect: every
    device pixel in `mapping`'s bounds takes the texel its centre lands on,
    nearest-neighbour, or, where the image is drawn smaller than its size,
    the average of the texels its footprint covers, as the upright blit
    samples. The footprint averaged is the box `reach_u` by `reach_v` around
    the centre, the parallelogram's bounds. Tint and silhouette as there.

    A pixel whose footprint lies wholly inside the image is painted whole.
    One straddling the image's edge is covered by the share of its
    `grid` x `grid` sample centres that land inside, as a shape's edge is
    (`composite_coverage`), and takes the texel nearest its centre with its
    alpha scaled by that share. A grid of 1 is the centre alone: covered or
    not.

    The texel coordinate is affine in the device pixel, so it is evaluated
    once per row and stepped by a constant per column. So is the footprint:
    a pixel's square maps to a parallelogram reaching `reach_u` texels
    either side of its centre along `u`, `reach_v` along `v`.

    On a surface with no clip, four pixels at a time are composited
    through `_composite_lanes`.
    """
    var W = s.width
    var silhouetted = Bool(silhouette)
    var t = silhouette.value() if silhouette else Color.WHITE
    var recolored = tint.red != 255 or tint.green != 255 or tint.blue != 255
    var fw = Float64(sw)
    var fh = Float64(sh)
    var reach_u = (abs(mapping.u_dx) + abs(mapping.u_dy)) / 2.0
    var reach_v = (abs(mapping.v_dx) + abs(mapping.v_dy)) / 2.0
    # Drawn smaller than its size along either device axis, a pixel moves
    # more than a texel per step, and averages the texels in its footprint.
    # A turn alone keeps the step a texel long, so it keeps one texel.
    var minified = (
        mapping.u_dx * mapping.u_dx + mapping.v_dx * mapping.v_dx > 1.0 + 1e-9
        or mapping.u_dy * mapping.u_dy + mapping.v_dy * mapping.v_dy
        > 1.0 + 1e-9
    )
    var samples = grid * grid
    var step = 1.0 / Float64(grid)
    var first = step / 2.0 - 0.5

    var row_lo = max(mapping.y0, s._row_lo)
    var row_hi = min(mapping.y1, s._row_hi)
    var col_lo = max(mapping.x0, 0)
    var col_hi = min(mapping.x1, W)

    @always_inline
    def shade_at(u: Float64, v: Float64) {imm} -> Color:
        """The colour the pixel whose centre lands on `(u, v)` composites,
        transparent where it paints nothing."""
        var cover = 255
        if grid == 1 or not (
            u - reach_u >= 0.0
            and u + reach_u < fw
            and v - reach_v >= 0.0
            and v + reach_v < fh
        ):
            # On or outside the edge: count the samples inside.
            var inside = 0
            for j in range(grid):
                var oy = first + Float64(j) * step
                for i in range(grid):
                    var ox = first + Float64(i) * step
                    var su = u + mapping.u_dx * ox + mapping.u_dy * oy
                    var sv = v + mapping.v_dx * ox + mapping.v_dy * oy
                    if su >= 0.0 and su < fw and sv >= 0.0 and sv < fh:
                        inside += 1
            cover = inside * 255 // samples
        if cover == 0:
            return Color.TRANSPARENT
        var texel: Color
        if minified:
            var span_u = _footprint(u, reach_u, sw)
            var span_v = _footprint(v, reach_v, sh)
            var bytes = _averaged(
                src, sw, span_u[0], span_u[1], span_v[0], span_v[1]
            )
            texel = Color(bytes[0], bytes[1], bytes[2], bytes[3])
        else:
            var tu = min(max(Int(u), 0), sw - 1)
            var tv = min(max(Int(v), 0), sh - 1)
            var src_off = (tv * sw + tu) * 4
            texel = Color(
                src[unsafe_offset=src_off],
                src[unsafe_offset=src_off + 1],
                src[unsafe_offset=src_off + 2],
                src[unsafe_offset=src_off + 3],
            )
        if texel.alpha == 0:
            return Color.TRANSPARENT
        if silhouetted:
            return _silhouette(t, _faded(texel.alpha, UInt8(cover)))
        var faded = tint
        faded.alpha = _faded(tint.alpha, UInt8(cover))
        return _tinted(texel, faded, recolored)

    var dst = s.px
    var mode = s._blend_mode
    var full = SIMD[DType.uint16, 16](255)
    for row in range(row_lo, row_hi):
        var py = Float64(row) + 0.5
        var px = Float64(col_lo) + 0.5
        var u = mapping.u + mapping.u_dx * px + mapping.u_dy * py
        var v = mapping.v + mapping.v_dx * px + mapping.v_dy * py
        var dst_row_off = row * W * 4
        var col = col_lo
        comptime if not clipped:
            # Four pixels at a time, composited through `_composite_lanes`,
            # each as `blend` composites it. The texel coordinates step as
            # the loop below steps them, one column at a time, so each
            # pixel samples where it would there.
            while col + 4 <= col_hi:
                var us = SIMD[DType.float64, 4](u)
                var vs = SIMD[DType.float64, 4](v)
                comptime for k in range(1, 4):
                    us[k] = us[k - 1] + mapping.u_dx
                    vs[k] = vs[k - 1] + mapping.v_dx
                var outside = (
                    (us + reach_u).lt(0.0)
                    | (us - reach_u).ge(fw)
                    | (vs + reach_v).lt(0.0)
                    | (vs - reach_v).ge(fh)
                )
                var interior = (
                    (us - reach_u).ge(0.0)
                    & (us + reach_u).lt(fw)
                    & (vs - reach_v).ge(0.0)
                    & (vs + reach_v).lt(fh)
                )
                # A pixel whose footprint misses the image paints nothing,
                # so four of them are skipped outright.
                if not outside.reduce_and():
                    var lanes: SIMD[DType.uint16, 16]
                    if interior.reduce_and() and not minified:
                        # Wholly inside, each pixel takes the texel under
                        # its centre, four at once.
                        var tu = us.cast[DType.int64]()
                        var tv = vs.cast[DType.int64]()
                        var at = (tv * Int64(sw) + tu) * 4
                        lanes = _shaded_texels(
                            src.unsafe_load[width=4](offset=Int(at[0]))
                            .join(src.unsafe_load[width=4](offset=Int(at[1])))
                            .join(
                                src.unsafe_load[width=4](
                                    offset=Int(at[2])
                                ).join(
                                    src.unsafe_load[width=4](offset=Int(at[3]))
                                )
                            ),
                            silhouette,
                            tint,
                            recolored,
                        )
                    else:
                        lanes = _lanes_of_colors(
                            shade_at(us[0], vs[0]),
                            shade_at(us[1], vs[1]),
                            shade_at(us[2], vs[2]),
                            shade_at(us[3], vs[3]),
                        )
                    var a = _alpha_of(lanes)
                    if a.reduce_max() != 0:
                        _composite_lanes(
                            dst,
                            dst_row_off + col * 4,
                            ALPHA_LANES.select(full, lanes),
                            a,
                            mode,
                        )
                u = us[3] + mapping.u_dx
                v = vs[3] + mapping.v_dx
                col += 4
        while col < col_hi:
            var shade = shade_at(u, v)
            if shade.alpha != 0:
                blend[clipped=clipped, windowed=False](
                    s, dst_row_off + col * 4, shade
                )
            u += mapping.u_dx
            v += mapping.v_dx
            col += 1


def blit_alpha_mapped[
    o: Origin[mut=True], so: Origin
](
    s: Surface[o],
    src: Pointer[UInt8, so],
    width: Int,
    height: Int,
    mapping: ImageMapping,
    c: Color,
):
    """Composite the `width` x `height` 8-bit coverage mask at `src` through
    `mapping` in `c`: a glyph turned with its text; see
    `_blit_alpha_mapped`."""
    if s._clip:
        _blit_alpha_mapped[clipped=True](s, src, width, height, mapping, c)
    else:
        _blit_alpha_mapped[clipped=False](s, src, width, height, mapping, c)


@always_inline
def _mask_at[
    so: Origin
](src: Pointer[UInt8, so], width: Int, height: Int, x: Int, y: Int) -> Float64:
    """The mask's coverage at texel `(x, y)`, zero off it."""
    if x < 0 or y < 0 or x >= width or y >= height:
        return 0.0
    return Float64(src[unsafe_offset=y * width + x])


def _blit_alpha_mapped[
    o: Origin[mut=True], so: Origin, //, clipped: Bool
](
    s: Surface[o],
    src: Pointer[UInt8, so],
    width: Int,
    height: Int,
    mapping: ImageMapping,
    c: Color,
):
    """`_blit_alpha` for a mask that is not upright on the device: each
    pixel in `mapping`'s bounds reads the mask bilinearly at the texel
    coordinate of its centre, zero outside the mask, as the GPU atlas's
    linear filter does, so a turned glyph stays as smooth as an upright
    one, and its edge needs no antialiasing of its own.

    Texel `i`'s centre is at `i + 0.5`, hence the half texel taken off
    before interpolating.

    On a surface with no clip, four pixels at a time are composited
    through `_composite_lanes`.
    """
    var W = s.width
    var ca = Float64(c.alpha)
    var fw = Float64(width)
    var fh = Float64(height)

    var row_lo = max(mapping.y0, s._row_lo)
    var row_hi = min(mapping.y1, s._row_hi)
    var col_lo = max(mapping.x0, 0)
    var col_hi = min(mapping.x1, W)

    @always_inline
    def alpha_at(u: Float64, v: Float64) {imm} -> Int:
        """The alpha the pixel whose centre lands on `(u, v)` composites `c`
        with, 0 where it paints nothing."""
        if not (u > -1.0 and u < fw and v > -1.0 and v < fh):
            return 0
        var fu = floor(u)
        var fv = floor(v)
        var tx = Int(fu)
        var ty = Int(fv)
        var ax = u - fu
        var ay = v - fv
        var top = (
            _mask_at(src, width, height, tx, ty) * (1.0 - ax)
            + _mask_at(src, width, height, tx + 1, ty) * ax
        )
        var bottom = (
            _mask_at(src, width, height, tx, ty + 1) * (1.0 - ax)
            + _mask_at(src, width, height, tx + 1, ty + 1) * ax
        )
        var cov = top * (1.0 - ay) + bottom * ay
        return min(max(Int(cov * ca / 255.0 + 0.5), 0), 255)

    var dst = s.px
    var mode = s._blend_mode
    var src_lanes = _lanes_of(c)
    for row in range(row_lo, row_hi):
        var py = Float64(row) + 0.5
        var px = Float64(col_lo) + 0.5
        var u = mapping.u + mapping.u_dx * px + mapping.u_dy * py - 0.5
        var v = mapping.v + mapping.v_dx * px + mapping.v_dy * py - 0.5
        var dst_row_off = row * W * 4
        var col = col_lo
        comptime if not clipped:
            # Four pixels at a time, composited through `_composite_lanes`,
            # each as `blend` composites it. The texel coordinates step as
            # the loop below steps them, one column at a time, so each
            # pixel reads the mask where it would there.
            while col + 4 <= col_hi:
                var us = SIMD[DType.float64, 4](u)
                var vs = SIMD[DType.float64, 4](v)
                comptime for k in range(1, 4):
                    us[k] = us[k - 1] + mapping.u_dx
                    vs[k] = vs[k - 1] + mapping.v_dx
                var inside = us.gt(-1.0) & us.lt(fw) & vs.gt(-1.0) & vs.lt(fh)
                if inside.reduce_or():
                    # `alpha_at`'s sums, four lanes at once, in the same
                    # order, so each lane gets the alpha `alpha_at` gives.
                    var fu = floor(us)
                    var fv = floor(vs)
                    var ax = us - fu
                    var ay = vs - fv
                    var m00 = SIMD[DType.float64, 4]()
                    var m01 = SIMD[DType.float64, 4]()
                    var m10 = SIMD[DType.float64, 4]()
                    var m11 = SIMD[DType.float64, 4]()
                    comptime for k in range(4):
                        if inside[k]:
                            var tx = Int(fu[k])
                            var ty = Int(fv[k])
                            m00[k] = _mask_at(src, width, height, tx, ty)
                            m01[k] = _mask_at(src, width, height, tx + 1, ty)
                            m10[k] = _mask_at(src, width, height, tx, ty + 1)
                            m11[k] = _mask_at(
                                src, width, height, tx + 1, ty + 1
                            )
                    var top = m00 * (1.0 - ax) + m01 * ax
                    var bottom = m10 * (1.0 - ax) + m11 * ax
                    var cov = top * (1.0 - ay) + bottom * ay
                    var a = min(
                        max(
                            (cov * ca / 255.0 + 0.5).cast[DType.int64](),
                            SIMD[DType.int64, 4](0),
                        ),
                        SIMD[DType.int64, 4](255),
                    )
                    a = inside.select(a, SIMD[DType.int64, 4](0))
                    if a.reduce_max() != 0:
                        _composite_lanes(
                            dst,
                            dst_row_off + col * 4,
                            src_lanes,
                            _spread(a.cast[DType.uint16]()),
                            mode,
                        )
                u = us[3] + mapping.u_dx
                v = vs[3] + mapping.v_dx
                col += 4
        while col < col_hi:
            var a = alpha_at(u, v)
            if a > 0:
                blend[clipped=clipped, windowed=False](
                    s,
                    dst_row_off + col * 4,
                    Color(c.red, c.green, c.blue, UInt8(a)),
                )
            u += mapping.u_dx
            v += mapping.v_dx
            col += 1


def blit_glyph[
    o: Origin[mut=True]
](s: Surface[o], g: _GlyphInfo, x0: Int, y0: Int, c: Color):
    """Composite a glyph's coverage mask at `(x0, y0)` in `c`."""
    blit_alpha(s, g.pixels.unsafe_ptr(), g.width, g.height, x0, y0, c)


def blit_alpha[
    o: Origin[mut=True], so: Origin
](
    s: Surface[o],
    src: Pointer[UInt8, so],
    width: Int,
    height: Int,
    x0: Int,
    y0: Int,
    c: Color,
):
    """Composite the `width` x `height` 8-bit coverage mask at `src` at
    `(x0, y0)` in `c`; see `_blit_alpha`."""
    if s._clip:
        _blit_alpha[clipped=True](s, src, width, height, x0, y0, c)
    else:
        _blit_alpha[clipped=False](s, src, width, height, x0, y0, c)


def _blit_alpha[
    o: Origin[mut=True], so: Origin, //, clipped: Bool
](
    s: Surface[o],
    src: Pointer[UInt8, so],
    width: Int,
    height: Int,
    x0: Int,
    y0: Int,
    c: Color,
):
    """Composite the `width` x `height` 8-bit coverage mask at `src` at
    `(x0, y0)` in `c`: a glyph, or a blurred silhouette.

    Coverage scales the colour's alpha, so antialiasing and a translucent
    colour compose rather than one overriding the other.

    Rows and columns are clipped once against the surface up front, as
    `blit_image` does, instead of testing each pixel against the bounds.
    Coverage is still tested per pixel (a mask is genuinely scattered, not a
    run), so it keeps `blend` rather than moving to `fill_span`.
    """
    var W = s.width
    var ca = Int(c.alpha)
    var gp = src

    var row_lo = max(0, s._row_lo - y0)
    var row_hi = min(height, s._row_hi - y0)
    var col_lo = max(0, -x0)
    var col_hi = min(width, W - x0)
    if row_lo >= row_hi or col_lo >= col_hi:
        return

    var rgb = _lanes_of(c)
    for row in range(row_lo, row_hi):
        var dst_row_off = (y0 + row) * W * 4
        var src_row_off = row * width
        var col_mid = col_lo
        # Four pixels at a time, with no clip to test pixel by pixel:
        # `_composite_lanes` mixes each as `blend` would.
        comptime if not clipped:
            while col_mid + 4 <= col_hi:
                var cov = gp.unsafe_load[width=4](
                    offset=src_row_off + col_mid
                ).cast[DType.uint16]()
                if cov.reduce_or() != 0:
                    _composite_lanes(
                        s.px,
                        dst_row_off + (x0 + col_mid) * 4,
                        rgb,
                        _spread(cov * UInt16(ca) // 255),
                        s._blend_mode,
                    )
                col_mid += 4
        for col in range(col_mid, col_hi):
            var cov = Int(gp[unsafe_offset=src_row_off + col])
            if cov == 0:
                continue
            blend[clipped=clipped, windowed=False](
                s,
                dst_row_off + (x0 + col) * 4,
                Color(c.red, c.green, c.blue, UInt8(cov * ca // 255)),
            )
