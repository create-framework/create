"""A frame's commands as a plan of what the GPU draws: `FramePlanner`.

The planner reads a frame's commands and makes `Segment`s of them, each with its
uploads, its vertices, and its draws (`_frame_plan.mojo`). It calls no graphics
API: `GPURenderer` carries the segments out. Where a triangle goes is decided in
`_tessellate.mojo`; what is decided here is which triangles share a draw call,
and what is in the textures they sample.

**One batch spans as many commands as it can.** The vertices accumulate across
commands, and `_flush` makes a draw of them only when something makes a shared
draw call impossible: more distinct image textures than there are image slots
(`_IMAGE_SLOTS`; a blurred image shadow's mask counts: it is a texture of its
own), a change of `DrawState` (the blending and the stencil are per draw call),
and the end of a segment. Solids, glyphs, and images share a batch because they
sample different things: the atlas has a place of its own and images go on
slots, each vertex naming its slot, so text rendered over an image (the obvious
way to write a HUD) costs no break. That is the whole point of baking the
transform per vertex rather than passing it as a uniform: a per-command uniform
would force a draw call per command and there would be no batching to speak of.

**A segment's uploads all come before its draws.** A new texture, or a glyph or
a ramp put where nothing is read yet, can therefore go in at any point. A
segment ends only when the glyph atlas or the ramp texture starts over, since
what is planned reads the texels about to be replaced, when a filter needs the
frame's pixels, and at the end of the frame.

**A clip is the stencil buffer.** Each command carries the id of the innermost
`canvas.clip` it was rendered under; when that changes, `_apply_clip` redraws
the stencil from the clip's chain of regions, each through the same fill
emitters a render call of that shape uses. A clip change therefore costs a flush
plus one draw call per level of its chain: a few per frame for a typical
program, never per command.

**Clearing follows the CPU replay.** `_raster.fill_all` *composites* (a
`background` with `a < 255` blends over what was already rendered), so only an
opaque clear that nothing has been drawn before becomes the segment's own. Any
other is a full-frame quad in the batch, which blends, and an `a == 0` one
renders nothing at all.
"""

from std.collections import Dict, Optional
from std.math import ceil, floor
from std.memory import ArcPointer, unsafe_memcpy
from std.sys import stderr

from create.math.transform import Transform

from ._command import (
    CirclePayload,
    ClearPayload,
    FilterPayload,
    ImagePayload,
    LetterboxPayload,
    RectPayload,
    TextPayload,
    RenderCommand,
    covers_pixels,
)
from ._frame_plan import (
    ATLAS_TEXTURE,
    FIRST_TEXTURE,
    PAINTED,
    RAMP_TEXTURE,
    Draw,
    DrawState,
    Segment,
    StencilUse,
    TextureFormat,
    TextureUpload,
)
from create.image._blur import blur_reach
from ._blur import (
    PlacedMask,
    ShadowPart,
    blur_image_alpha,
    shadow_mask_key,
)
from ._shadow_cache import ShadowCache
from ._bounds import clip_boxes, meets, shadow_box, shape_box
from ._clip import _Clip
from ._lower import (
    is_lowered,
    is_plain_triangle,
    strokes_over_itself,
    shape_pieces,
    shape_shadow_mask,
)
from ._inset import inset_layer, inset_uncovered, interior_pieces
from ._pieces import Pieces
from ._pixel_box import PixelBox
from ._surface import PlacedSurface
from ._image_mapping import mask_mapping, upright, upright_rect
from ._interned_image import _InternedImage
from ._tessellate import (
    MODE_SILHOUETTE,
    MODE_TEXTURE,
    VertexBuffer,
    _MODE,
    _VERTEX_FLOATS,
    _SHAPE,
    _shade_fill,
    emit_blurred_shadow,
    emit_circle,
    emit_fill,
    emit_glyph,
    emit_inset_shadow,
    emit_letterbox,
    emit_masked_pieces,
    emit_pieces,
    emit_plain_triangle,
    emit_rect,
    emit_silhouette_mask,
    emit_image,
    emit_mapped_glyph,
)
from ._raster import _PlacedShader
from ._shade import placed_shader, shade_rect, shade_rect_on_gpu
from create.image._source import _Source
from create.math._transform32 import _Transform32
from ._stroke import aligned_stroke, stroke_offset
from ._shadow import (
    blurs_analytically,
    casts_inset_shadow,
    casts_outer_shadow,
    image_shadow_mask,
    insets_analytically,
    shadow_blur_px,
    shadow_command,
    shadow_transform,
)
from ._text import PlacedGlyph, TextRenderer
from ._texture_size import shrunk, texture_size
from ._transform import glyph_transform, pixel_scale, text_upright
from create.color.blend_mode import BlendMode
from create.color.color import Color
from create.drawing.gradient import Gradient, _RAMP_SIZE

comptime _EMPTY_BOX = SIMD[DType.float32, 4](
    Float32.max, Float32.max, -Float32.max, -Float32.max
)
"""A box around nothing, which growing by another box makes that box."""
comptime _IMAGE_SLOTS = 12
"""Image textures one batch can sample, each on a slot of its own.
Every graphics card gives the fragment shader at least 16 samplers: these, the
atlas's, and the ramps' take 14 of them."""
comptime _RAMP_ROWS = 256
"""Gradient ramps the ramp texture holds at once, one per row. A frame with
more distinct gradients than this starts a segment and the texture over, so it
still renders, at a draw call per refill."""

comptime _GPU_SHADED_PIXELS = 16 * 16
"""The fewest pixels a shader's rectangle has to be shaded on the graphics card.
Copying to and from the card takes 20 to 40 microseconds however small the
rectangle. For a cheap shader, the CPU is quicker than that up to about 50 by 50
pixels, but only by those microseconds. For a heavy one it is much slower
already at 16 by 16: 570 microseconds for 240 sines and cosines a pixel. A
shader's cost isn't known before it runs, so this favours the heavy one."""

comptime ATLAS_SIZE = 1024
"""The glyph atlas is square and fixed: a resize would have to re-pack and
re-upload every glyph mid-frame. A glyph too large for it is drawn from a
texture of its own (`FramePlanner._large_glyph`)."""

comptime _LARGE_GLYPH_LIMIT = 32
"""Glyphs too large for the atlas kept as textures before they are dropped
whole. Each takes a megabyte or more, so far fewer than the glyphs an atlas
holds, but more than a line of text that large shows at once."""

comptime _ATLAS_PAD = 1
"""Texels of blank left between packed glyphs, and before the first one.

A linear filter samples a neighbourhood, so without a gutter a glyph's edge would
pick up the one packed beside it. The leading pad, above the first shelf as
well as left of every glyph, keeps texel (0, 0) (the white texel) out of
the allocator's reach, and gives every glyph a blank texel all round, which
a turned glyph's quad reaches half into (`emit_mapped_glyph`)."""

comptime _FIRST_SHELF_Y = 2 * _ATLAS_PAD
"""Where the first shelf starts: below row 0, which holds the white texel,
and below a gutter row of its own, so a turned glyph's quad reaching half
a texel past its corner reads blank rather than the white texel."""


struct _AtlasRect(ImplicitlyCopyable, Movable):
    """Where one glyph's mask sits in the atlas, in texels."""

    var x: Int
    var y: Int
    var w: Int
    var h: Int

    def __init__(out self, x: Int, y: Int, w: Int, h: Int):
        self.x = x
        self.y = y
        self.w = w
        self.h = h


def _blank_atlas() -> List[UInt8]:
    """The atlas's texels with no glyph packed: blank but for the opaque one
    at `(0, 0)`."""
    var texels = List[UInt8](length=ATLAS_SIZE * ATLAS_SIZE, fill=0)
    texels[0] = 255
    return texels^


def _fits_atlas(g: PlacedGlyph) -> Bool:
    """Whether an empty atlas has room for `g`."""
    return (
        g.width + 2 * _ATLAS_PAD <= ATLAS_SIZE
        and _FIRST_SHELF_Y + g.height + _ATLAS_PAD <= ATLAS_SIZE
    )


def atlas_texture() -> TextureUpload:
    """A single-channel coverage atlas, blank, to make before the first
    frame.

    `FramePlanner._pack` fills it a glyph at a time; making it whole up front
    is what lets those uploads replace a part of it and what makes a sampler
    safe to read before any text is rendered. Texel (0, 0) is left opaque and
    outside the allocator's reach, so a `MODE_MASK` quad can sample "full
    coverage" without a glyph.
    """
    return TextureUpload.create(
        ATLAS_TEXTURE,
        ATLAS_SIZE,
        ATLAS_SIZE,
        ArcPointer(_blank_atlas()),
        TextureFormat.RED,
        smooth=True,
    )


def ramp_texture() -> TextureUpload:
    """The gradient ramp texture, blank, to make before the first frame.

    Filtered linearly along a row, which is the CPU's read between two ramp
    entries; a row is sampled at its centre, so its neighbours never bleed
    in.
    """
    return TextureUpload.create(
        RAMP_TEXTURE,
        _RAMP_SIZE,
        _RAMP_ROWS,
        ArcPointer(List[UInt8](length=_RAMP_SIZE * _RAMP_ROWS * 4, fill=0)),
        TextureFormat.RGBA,
        smooth=True,
    )


struct FramePlanner(Movable):
    """What turns a frame's commands into segments, and knows what every
    texture holds.

    A frame is `begin`, then `advance` until it returns `True`. After each
    `advance` the caller takes the segments (`take_segments`), carries them
    out in order, and hands them back (`reuse`). Once the frame is finished it
    deletes the textures in `released`.
    """

    var state: DrawState
    """How the vertices accumulated now are to be drawn."""
    var reference: Int
    """What `state`'s use of the stencil compares with."""
    var glyphs: Dict[Int, _AtlasRect]
    """Glyph cache key to its rect in the atlas. Keyed by `TextRenderer`'s own
    key, so a size or weight that misses there misses here too and the two
    caches cannot disagree about what a key means."""
    var shelf_x: Int
    var shelf_y: Int
    var shelf_h: Int
    """The shelf allocator's cursor: glyphs fill a row left to right, then a
    new row starts below the tallest glyph of the last one. Nothing is ever
    freed: the atlas is reset whole or not at all."""
    var atlas_generation: Int
    """The `TextRenderer.atlas_generation` these rects were packed against."""
    var large_glyphs: Dict[Int, Int]
    """Glyph cache key to texture id, for the glyphs too large for the
    atlas, each with a blank texel all round as the atlas's have."""
    var textures: Dict[Int, Int]
    """Backend image id to texture id. The image's id is already the interning
    key on `Resources.images`, so an image rendered a thousand times is one entry
    and one upload; the pixels are read from the `_InternedImage` only the first
    time."""
    var shadow_textures: ShadowCache[Int]
    """Blurred image silhouettes as texture ids, cached like the CPU's
    `CpuReplay.shadow_masks`. Each is a texture of its own on
    an image slot, where a hard shadow samples the image's own texture."""
    var released: List[Int]
    """The ids of textures no later frame samples: those dropped from the
    caches above, and those used for one frame only, such as a blurred
    curve's shadow, whose mask has no stable key to cache by. What carries the
    plan out deletes them once the frame's last segment has drawn, since any
    draw until then may sample them."""
    var next_texture: Int
    """The id the next new texture gets."""
    var ramp_rows: Dict[Int, List[Int]]
    """`Gradient._stops_key` to the rows holding ramps of that key: usually
    one; more only on a hash collision, told apart by `ramp_gradients`."""
    var ramp_gradients: List[Gradient]
    """The gradient whose ramp each row holds, in row order. Kept across
    frames, so a gradient built once in `__init__` uploads once."""
    var batch_images: List[Int]
    """The texture ids the batch so far samples, in slot order: at most
    `_IMAGE_SLOTS`. Each batch fills its slots afresh, so a slot holds only
    until the next flush."""
    var vertices: VertexBuffer
    """The segment's triangles so far."""
    var first_vertex: Int
    var first_index: Int
    """Where the batch's vertices and indices start in `vertices`: those
    before belong to the segment's earlier draws."""
    var segment: Segment
    """The segment being planned: its uploads and draws. It gets its vertices
    as it ends."""
    var segments: List[Segment]
    """The segments planned since `take_segments`, in order."""
    var next_command: Int
    """The command `advance` goes on from."""
    var drawn: Bool
    """Whether the frame has a draw yet, after which a clear can't be a
    segment's own."""
    var width: Int
    var height: Int
    """The frame's size in pixels."""
    var scale: Float64
    """Pixels a screen unit of the frame."""
    var clip: Int
    """The clip id the stencil holds and tests now, or 0 with the test
    off. Reset to 0 at the end of every frame, since the next frame's
    ids name different clips."""
    var clip_boxes: List[PixelBox]
    """A box round the pixels each clip of the frame keeps, in id order
    (`_bounds.clip_boxes`)."""
    var visible: PixelBox
    """The pixels the command being planned can be seen on: the frame's, or
    those of its clip's box."""
    var clip_depth: Int
    """How many levels of clips the stencil holds for `clip`: the value a
    pixel inside it holds, 0 with no clip."""
    var tag: Int
    """The stencil value the last stroke `_once` drew without a clip marked
    its samples with, 1 to 255; 0 when the stencil may hold anything else,
    such as a clip's levels or the last frame's tags, so the next such
    stroke clears it first."""
    var stencil_box: SIMD[DType.float32, 4]
    """The device pixels, as `(x0, y0, x1, y1)`, the stencil may hold
    anything but 0 in: what was drawn into it since its last clear, which
    clears only this box. Empty at the start of a frame, which starts with
    the whole stencil clear."""
    var grid: Int
    """The samples along each axis of a pixel a mask built on the CPU is
    antialiased with: the CPU's at the frame's antialiasing level."""
    var shades_on_gpu: Bool
    """Whether to shade a fill or a background on the graphics card, when it is
    large enough. The loop turns it on, and the planner turns it off once there
    turns out to be no card to use, or the card can't run a shader."""

    def __init__(out self, max_texture_size: Int = Int.max):
        """A planner with nothing in its textures, which `atlas_texture` and
        `ramp_texture` make. `max_texture_size` is the most texels a side of
        a texture may have."""
        self.state = DrawState()
        self.reference = 0
        self.glyphs = Dict[Int, _AtlasRect]()
        self.shelf_x = _ATLAS_PAD
        self.shelf_y = _FIRST_SHELF_Y
        self.shelf_h = 1
        self.atlas_generation = 0
        self.large_glyphs = Dict[Int, Int]()
        self.textures = Dict[Int, Int]()
        self.shadow_textures = ShadowCache[Int]()
        self.released = List[Int]()
        self.next_texture = FIRST_TEXTURE
        self.ramp_rows = Dict[Int, List[Int]]()
        self.ramp_gradients = List[Gradient]()
        self.batch_images = List[Int](capacity=_IMAGE_SLOTS)
        self.vertices = VertexBuffer()
        self.vertices.max_texture_size = max_texture_size
        self.first_vertex = 0
        self.first_index = 0
        self.segment = Segment()
        self.segments = List[Segment]()
        self.next_command = 0
        self.drawn = False
        self.width = 0
        self.height = 0
        self.scale = 1.0
        self.clip = 0
        self.clip_boxes = List[PixelBox]()
        self.visible = PixelBox(0, 0, 0, 0)
        self.clip_depth = 0
        self.tag = 0
        self.stencil_box = _EMPTY_BOX
        self.grid = 1
        self.shades_on_gpu = False

    def begin(mut self, width: Int, height: Int, scale: Float64, grid: Int):
        """Start a frame of `width` x `height` pixels, `scale` of them a
        screen unit, whose stencil is all 0. A mask built on the CPU is
        antialiased with `grid` samples along each axis of a pixel."""
        self.width = width
        self.height = height
        self.scale = scale
        self.grid = grid
        self.shadow_textures.begin_frame()
        self.next_command = 0
        self.drawn = False
        self.tag = 0
        self.stencil_box = _EMPTY_BOX
        self.visible = self._surface()

    def advance(
        mut self,
        cmds: List[RenderCommand],
        clips: List[_Clip],
        images: Dict[Int, _InternedImage],
        mut text: TextRenderer,
        var frame: Optional[List[UInt8]] = None,
    ) raises -> Bool:
        """Plan the frame's commands `cmds` on from where the last call
        stopped, and return whether the frame is finished.

        It stops early, returning `False`, at a filter, which reads what is
        drawn before it: call it again with the frame's pixels in `frame`, as
        top-down RGBA bytes, once the segments so far have drawn.

        What can't be seen, off the frame or outside the box of its clip, is
        left out before anything is built or uploaded for it."""
        if self.next_command == 0:
            self.clip_boxes = clip_boxes(
                clips, Transform(), self.scale, self._surface()
            )
        while self.next_command < len(cmds):
            ref c = cmds[self.next_command]
            self.visible = self._surface()
            if c.clip != 0:
                self.visible = self.clip_boxes[c.clip - 1]
            # A command that covers nothing under its transform, or whose
            # clip keeps nothing, is skipped before anything is set or
            # aligned for it, as `CpuReplay` skips it.
            if not covers_pixels(c) or self.visible.is_empty():
                self.next_command += 1
                continue
            if c.clip != self.clip:
                self._apply_clip(c.clip, clips, images, text)
            # A clear is always `NORMAL`, which `_clear` sets if it draws.
            if not c.payload.isa[ClearPayload]():
                self._blend_mode(c.paint.blend_mode)
            if c.payload.isa[FilterPayload]():
                if not frame:
                    self._end_segment()
                    return False
                self._filter(c, frame.take())
                self.next_command += 1
                continue
            # Aligned once, before its shadows, so they see the same shape.
            var offset = stroke_offset(c, c.transform, self.scale)
            if offset > 0.0:
                self._command(aligned_stroke(c, offset), images, text)
            else:
                self._command(c, images, text)
            self.next_command += 1
        self.visible = self._surface()
        self._apply_clip(0, clips, images, text)
        self._end_segment()
        return True

    def _surface(self) -> PixelBox:
        """The frame's pixels."""
        return PixelBox(0, 0, self.width, self.height)

    def take_segments(mut self) -> List[Segment]:
        """The segments planned since the last call, to be carried out in
        order."""
        var taken = List[Segment]()
        swap(taken, self.segments)
        return taken^

    def reuse(mut self, var segments: List[Segment]):
        """Take back `segments`, carried out, for the memory of their
        vertices: the next segment's then allocate nothing in a steady
        frame."""
        if segments and len(self.vertices.data) == 0:
            swap(self.vertices.data, segments[0].vertices)
            swap(self.vertices.indices, segments[0].indices)
            self.vertices.clear()

    def forget_images(mut self, ids: List[Int]) raises:
        """Release the textures of backend images the cache has dropped.
        Called between frames, when nothing is planned."""
        for id in ids:
            if id in self.textures:
                self.released.append(self.textures.pop(id))

    def _command(
        mut self,
        c: RenderCommand,
        images: Dict[Int, _InternedImage],
        mut text: TextRenderer,
    ) raises:
        """Emit one command with its shadows, its stroke already aligned. The
        blend state and clip are already set. The command and its outer shadow
        are each checked against `visible` before anything is built for
        them."""
        # The shadow shares the command's blend mode, so it joins the
        # same batch; an image's samples the image's own texture.
        if casts_outer_shadow(c):
            var sh = shadow_command(c, self.scale)
            var blur = shadow_blur_px(c, sh.transform, self.scale)
            var box = shadow_box(sh, sh.transform, self.scale, blur)
            if not meets(box, self.visible):
                pass
            elif blur == 0:
                self._one(sh, images, text)
            elif blurs_analytically(sh):
                emit_blurred_shadow(self.vertices, sh, self.scale)
            elif c.payload.isa[TextPayload]():
                self._text(sh, text, blur)
            elif c.payload.isa[ImagePayload]():
                self._image_shadow(sh, images, blur)
            elif is_lowered(sh):
                self._mask_shadow(
                    shape_shadow_mask(
                        sh, sh.transform, self.scale, blur, self.visible
                    ),
                    c.paint.shadow_color,
                )
        if not meets(shape_box(c, c.transform, self.scale), self.visible):
            return
        # Text and images are drawn with their inset shadow mixed in, as the
        # CPU builds them, in place of the command; see `_inset.mojo`.
        var inset = casts_inset_shadow(c)
        if inset and (
            c.payload.isa[TextPayload]() or c.payload.isa[ImagePayload]()
        ):
            self._layer(
                inset_layer(
                    c,
                    c.transform,
                    shadow_transform(c, self.scale),
                    self.scale,
                    self.grid,
                    self.visible,
                    text,
                    images,
                )
            )
            return
        self._one(c, images, text)
        # Over the command, inside it, sample by sample: a rectangle's or a
        # circle's as solid-mode geometry, which batches with anything, and
        # every other kind's as its interior again, through the CPU's mask
        # of what the silhouette leaves uncovered.
        if inset:
            if insets_analytically(c):
                emit_inset_shadow(self.vertices, c, self.scale)
                return
            var uncovered = inset_uncovered(
                c,
                c.transform,
                shadow_transform(c, self.scale),
                self.scale,
                self.grid,
                self.visible,
            )
            if uncovered:
                ref placed = uncovered.value()
                var texels = List[UInt8]()
                swap(texels, placed.mask.pixels)
                var slot = self._frame_texture(
                    texels^,
                    placed.mask.width,
                    placed.mask.height,
                    TextureFormat.ALPHA,
                )
                emit_masked_pieces(
                    self.vertices,
                    interior_pieces(c, c.transform, self.scale, self.visible),
                    c.paint.shadow_color,
                    Float64(placed.x),
                    Float64(placed.y),
                    Float64(placed.mask.width),
                    Float64(placed.mask.height),
                    slot,
                )

    def _one(
        mut self,
        c: RenderCommand,
        images: Dict[Int, _InternedImage],
        mut text: TextRenderer,
    ) raises:
        """Emit one command's geometry. The blend state is already set."""
        # Text, images, and lines carry the style's shader but have no fill.
        if c.paint._fill_shader() and (
            c.is_region() or c.payload.isa[ClearPayload]()
        ):
            self._shader_fill(c, images, text)
            return
        # A fill gradient's ramp row, or a fill image's slot, is looked up
        # before its command emits anything: claiming either can flush the
        # batch.
        if c.payload.isa[ClearPayload]():
            if c.paint.fill_source:
                # Before the slot is claimed: changing the mode can flush,
                # and the new batch wouldn't hold the slot.
                self._blend_mode(BlendMode.NORMAL)
                var row = self._fill_slot(c, images)
                self._clear_shaded(c, row)
            else:
                self._clear(c.paint.fill_color, c.clip != 0)
        elif c.payload.isa[RectPayload]() and not c.paint._stroke_dashed():
            var row = self._fill_slot(c, images)
            emit_rect(self.vertices, c, self.scale, row)
        elif c.payload.isa[CirclePayload]() and not c.paint._stroke_dashed():
            var row = self._fill_slot(c, images)
            emit_circle(self.vertices, c, self.scale, row)
        elif is_plain_triangle(c):
            var row = self._fill_slot(c, images)
            emit_plain_triangle(self.vertices, c, row)
        elif is_lowered(c):
            var pieces = shape_pieces(
                c, c.transform, self.scale, within=self.visible
            )
            if strokes_over_itself(c):
                self._once(c, pieces, images)
            else:
                self._pieces(c, pieces, images)
        elif c.payload.isa[ImagePayload]():
            self._image(c, images)
        elif c.payload.isa[TextPayload]():
            self._text(c, text)
        elif c.payload.isa[LetterboxPayload]():
            # Bars are solid, but they must land over whatever texture is
            # bound, so no rebind here: `MODE_SOLID` never samples.
            emit_letterbox(self.vertices, c, self.width, self.height)

    def _shader_fill(
        mut self,
        c: RenderCommand,
        images: Dict[Int, _InternedImage],
        mut text: TextRenderer,
    ) raises:
        """A region or a clear whose fill is a program's shader, which the
        renderer's own pipelines can't run: its fill emitted as a white one,
        inset to its stroke's inner edge as any fill is, the shader's colours
        for the fill's device box uploaded as a texture for this frame, and the
        fill's vertices turned to sample it (`MODE_TEXTURE`), one texel a
        device pixel. Its stroke follows, drawn as usual around the fill."""
        if c.paint._fill_visible():
            var fill = c.copy()
            fill.paint.fill_source = None
            fill.paint.fill_color = Color.WHITE
            # The texture goes on a slot the batch doesn't sample yet, and
            # binding it must not flush the fill's vertices before they are
            # turned: so a slot is freed now, if none is, before they exist.
            if len(self.batch_images) == _IMAGE_SLOTS:
                self._flush()
            var first = self.vertices.count()
            if c.payload.isa[ClearPayload]():
                self._blend_mode(BlendMode.NORMAL)
                var w = Float64(self.width)
                var h = Float64(self.height)
                self.vertices.quad(0.0, 0.0, w, 0.0, w, h, 0.0, h, Color.WHITE)
            else:
                emit_fill(self.vertices, fill, self.scale)
            self._shade_vertices(c, first)
        if c.payload.isa[ClearPayload]():
            return
        var rest = c.copy()
        rest.paint.fill_enabled = False
        rest.paint.fill_source = None
        self._one(rest, images, text)

    def _filter(mut self, c: RenderCommand, var pixels: List[UInt8]) raises:
        """A filter, given the frame's `pixels` so far as its shader's
        source: the shader's colours for the pixels it can be seen on
        (`visible`) uploaded as a texture for this frame, and drawn over them
        as one quad with blending off, so each pixel the clip keeps is
        replaced rather than composited over."""
        var box = self.visible
        var placed = placed_shader(c, c.transform)
        placed.source = _Source(
            pixels.unsafe_ptr().unsafe_origin_cast[MutUntrackedOrigin](),
            self.width,
            self.height,
            _Transform32(c.transform),
        )
        var rgba = self._shaded(
            placed, box.x0, box.y0, box.width(), box.height()
        )
        _ = pixels^
        var before = self.state
        self._draw_with(before.replacing(), self.reference)
        var slot = self._frame_texture(
            rgba^, box.width(), box.height(), TextureFormat.RGBA
        )
        emit_silhouette_mask(
            self.vertices,
            Float64(box.x0),
            Float64(box.y0),
            Float64(box.width()),
            Float64(box.height()),
            Color.WHITE,
            MODE_TEXTURE,
            slot,
        )
        self._draw_with(before, self.reference)

    def _shaded(
        mut self,
        shader: _PlacedShader,
        x: Int,
        y: Int,
        width: Int,
        height: Int,
    ) raises -> List[UInt8]:
        """The pixels `shade_rect` gives, shaded on the graphics card where it
        may be and is worth it. The first shader the card can't run is
        reported, and from then on every one runs on the CPU: a kernel that
        failed would fail again each frame."""
        if self.shades_on_gpu and width * height >= _GPU_SHADED_PIXELS:
            try:
                var shaded = shade_rect_on_gpu(shader, x, y, width, height)
                if shaded:
                    return shaded.take()
            except e:
                print(
                    (
                        "create: a shader can't run on the graphics card, so"
                        " shaders run on the CPU:"
                    ),
                    e,
                    file=stderr,
                )
            self.shades_on_gpu = False
        return shade_rect(shader, x, y, width, height)

    def _shade_vertices(mut self, c: RenderCommand, first: Int) raises:
        """Turn the white fill vertices from `first` on into ones sampling
        `c`'s shader, shaded over the part of the device box they cover that
        can be seen (`visible`)."""
        var count = self.vertices.count()
        if count <= first:
            return
        var batch = self.first_index
        var lo_x = Float64.max
        var lo_y = Float64.max
        var hi_x = -Float64.max
        var hi_y = -Float64.max
        for i in range(first, count):
            var at = i * _VERTEX_FLOATS
            var x = Float64(self.vertices.data[at])
            var y = Float64(self.vertices.data[at + 1])
            lo_x = min(lo_x, x)
            hi_x = max(hi_x, x)
            lo_y = min(lo_y, y)
            hi_y = max(hi_y, y)
        # Within the frame first, so the ends are numbers an `Int` holds.
        var box = PixelBox(
            Int(max(floor(lo_x), 0.0)),
            Int(max(floor(lo_y), 0.0)),
            Int(min(ceil(hi_x), Float64(self.width))),
            Int(min(ceil(hi_y), Float64(self.height))),
        ).clipped(self.visible)
        if box.is_empty():
            # Off the framebuffer, or all of it clipped away: the white
            # vertices draw nothing there.
            return
        var x0 = box.x0
        var y0 = box.y0
        var w = box.width()
        var h = box.height()
        var rgba = self._shaded(placed_shader(c, c.transform), x0, y0, w, h)
        var slot = self._frame_texture(rgba^, w, h, TextureFormat.RGBA)
        debug_assert(
            self.first_index == batch,
            "binding a shader fill's texture flushed its vertices",
        )
        for i in range(first, count):
            var at = i * _VERTEX_FLOATS
            var x = Float64(self.vertices.data[at])
            var y = Float64(self.vertices.data[at + 1])
            self.vertices.data[at + 2] = Float32((x - Float64(x0)) / Float64(w))
            self.vertices.data[at + 3] = Float32((y - Float64(y0)) / Float64(h))
            self.vertices.data[at + _MODE] = MODE_TEXTURE
            self.vertices.data[at + _SHAPE] = Float32(slot)

    def _apply_clip(
        mut self,
        id: Int,
        clips: List[_Clip],
        images: Dict[Int, _InternedImage],
        mut text: TextRenderer,
    ) raises:
        """Make the stencil hold clip `id` and test every later draw
        against it.

        The stencil counts levels: the chain is drawn outermost first, level
        `d` raising exactly the pixels at `d - 1` its region covers, so a
        pixel ends at the chain's depth only if every level kept it. An
        inverted level raises everything at `d - 1`, then lowers its region
        again. Nothing is painted throughout; each region is drawn by `_one`,
        so its pixels are the ones the shape would paint.
        """
        self.clip = id
        self.clip_depth = 0
        self.tag = 0
        if id == 0:
            self._draw_with(self.state.using(StencilUse.NONE), 0)
            return
        var chain = List[Int]()
        var at = id
        while at != 0:
            chain.append(at)
            at = clips[at - 1].parent
        self._clear_stencil()
        for depth in range(1, len(chain) + 1):
            ref level = clips[chain[len(chain) - depth] - 1]
            self._draw_with(self.state.using(StencilUse.RAISE), depth - 1)
            if level.invert:
                # Its box is its parent's, which holds every pixel at
                # `depth - 1`.
                ref box = self.clip_boxes[chain[len(chain) - depth] - 1]
                var x0 = Float64(box.x0)
                var y0 = Float64(box.y0)
                var x1 = Float64(box.x1)
                var y1 = Float64(box.y1)
                self.vertices.quad(x0, y0, x1, y0, x1, y1, x0, y1, Color.WHITE)
                self._draw_with(self.state.using(StencilUse.LOWER), depth)
            # A region whose transform can't be undone covers nothing, as
            # `CpuReplay._one` skips it for the CPU's clip rows.
            if covers_pixels(level.region):
                self._one(level.region, images, text)
        self.clip_depth = len(chain)
        self._draw_with(self.state.using(StencilUse.INSIDE), self.clip_depth)

    def _pieces(
        mut self,
        c: RenderCommand,
        pieces: Pieces,
        images: Dict[Int, _InternedImage],
    ) raises:
        """Emit `c`'s pieces, claiming its fill's slot only for a fill there
        is. The batch's state is already set: a change would flush, and the
        slot would no longer hold."""
        var row = self._fill_slot(c, images) if pieces.has_fill() else -1
        emit_pieces(self.vertices, c, pieces, row)

    def _once(
        mut self,
        c: RenderCommand,
        pieces: Pieces,
        images: Dict[Int, _InternedImage],
    ) raises:
        """Emit `c`'s pieces so that each sample is painted once, however
        they overlap: a stroke that overlaps itself (`strokes_over_itself`).

        The stencil's top bit marks what the command has painted: drawn in
        a batch of its own, a piece paints only samples inside the clip and
        not yet marked, and marks them. The marks are cleared after, leaving
        the clip's levels in the low bits as they were.

        Without a clip, the stencil holds nothing else, so each such stroke
        marks its samples with a value of its own instead (`tag`), and
        paints only samples that don't hold it yet. The marks then need no
        clearing after each stroke, which cost a clear of the whole
        stencil: only once every 255 strokes, when the values run out.
        """
        var before = self.state
        if self.clip == 0:
            if self.tag == 0 or self.tag == 255:
                self._clear_stencil()
                self.tag = 0
            self.tag += 1
            self._draw_with(before.using(StencilUse.TAG), self.tag)
            self._pieces(c, pieces, images)
            self._draw_with(before, 0)
            return
        debug_assert(
            self.clip_depth < PAINTED,
            "the clip is nested too deeply to leave the stencil's top bit",
            " free",
        )
        self._draw_with(before.using(StencilUse.PAINT_ONCE), self.clip_depth)
        self._pieces(c, pieces, images)
        # The batch holds this command's vertices alone: the state is new.
        self._clear_stencil_in(
            self.vertices.bounds(self.first_vertex), StencilUse.CLEAR_MARKS
        )
        self._draw_with(before, self.clip_depth)

    def _clear_stencil(mut self):
        """Clear the stencil wherever it may hold anything (`stencil_box`),
        and note that it holds nothing."""
        # What is batched may write into it, and grows the box once drawn.
        self._flush()
        self._clear_stencil_in(self.stencil_box, StencilUse.CLEAR)
        self.stencil_box = _EMPTY_BOX

    def _clear_stencil_in(
        mut self, box: SIMD[DType.float32, 4], use: StencilUse
    ):
        """Clear what `use` clears of the stencil over the device pixels
        `(x0, y0, x1, y1)` `box` touches, and a pixel round them, leaving
        `state` with that use. A clear of the whole stencil, at a clip change
        or a stroke that overlaps itself, measured as a fifth of a frame of
        many small clips."""
        if box[0] > box[2] or box[1] > box[3]:
            return
        var x0 = max(floor(box[0]) - 1, 0)
        var y0 = max(floor(box[1]) - 1, 0)
        var x1 = min(ceil(box[2]) + 1, Float32(self.width))
        var y1 = min(ceil(box[3]) + 1, Float32(self.height))
        if x0 >= x1 or y0 >= y1:
            return
        self._draw_with(self.state.using(use), 0)
        var left = Float64(x0)
        var top = Float64(y0)
        var right = Float64(x1)
        var bottom = Float64(y1)
        self.vertices.quad(
            left, top, right, top, right, bottom, left, bottom, Color.WHITE
        )

    def _clear(mut self, color: Color, clipped: Bool):
        """A `ClearPayload`, composited the way the CPU replay composites it.

        Only an opaque clear with nothing drawn before it can be the
        segment's own (`Segment.clear_color`), which wipes what is there and
        ignores the stencil test. After anything is drawn, or under a clip,
        it is a quad like a translucent one."""
        if color.alpha == 0:
            return
        if (
            color.alpha == 255
            and not clipped
            and not self.drawn
            and self.vertices.index_count() == 0
        ):
            self.segment.clear_color = color
            return
        self._blend_mode(BlendMode.NORMAL)
        var w = Float64(self.width)
        var h = Float64(self.height)
        self.vertices.quad(0.0, 0.0, w, 0.0, w, h, 0.0, h, color)

    def _clear_shaded(mut self, c: RenderCommand, row: Int):
        """A gradient or image `ClearPayload`: one framebuffer-sized quad,
        shaded like a gradient or image fill, `row` the fill's slot
        (`_fill_slot`), claimed with the blend mode already `NORMAL`. Never the
        segment's own clear, which takes one colour, but an
        opaque gradient composited over the frame replaces it all the same,
        and it batches with what is around it."""
        var w = Float64(self.width)
        var h = Float64(self.height)
        var first = self.vertices.count()
        self.vertices.quad(0.0, 0.0, w, 0.0, w, h, 0.0, h, Color.TRANSPARENT)
        _shade_fill(self.vertices, first, c, row)

    def _fill_slot(
        mut self, c: RenderCommand, images: Dict[Int, _InternedImage]
    ) raises -> Int:
        """Where `c`'s fill gradient or image is held for the shader: the
        ramp texture row of a gradient (`_ramp_row`), the image slot of an
        image (`_bind`); -1 when `c` fills with neither, or with nothing
        visible. Either can flush the batch, and an image's slot holds only
        until the next flush, so claim it with the batch's state already
        set."""
        var fill_image = c.paint._fill_image()
        if fill_image:
            var id = fill_image.value().id
            if not c.paint._fill_visible() or id not in images:
                return -1
            return self._bind(self._texture(id, images))
        return self._ramp_row(c)

    def _ramp_row(mut self, c: RenderCommand) raises -> Int:
        """The ramp texture row holding `c`'s fill gradient's ramp, uploading
        it on first sight; -1 when `c` fills with no gradient."""
        var fill_gradient = c.paint._fill_gradient()
        if not fill_gradient or not c.paint._fill_visible():
            return -1
        ref gradient = fill_gradient.value()
        var key = gradient._stops_key()
        if key in self.ramp_rows:
            for row in self.ramp_rows[key]:
                if self.ramp_gradients[row]._same_stops(gradient):
                    return row
        if len(self.ramp_gradients) == _RAMP_ROWS:
            # Full: what is planned still reads the old rows, so it is drawn
            # before any is overwritten.
            self._end_segment()
            self.ramp_rows.clear()
            self.ramp_gradients.clear()
        var row = len(self.ramp_gradients)
        self.ramp_gradients.append(gradient)
        if key not in self.ramp_rows:
            self.ramp_rows[key] = List[Int]()
        self.ramp_rows[key].append(row)
        var texels = List[UInt8](capacity=_RAMP_SIZE * 4)
        for ref color in gradient._ramp[]:
            texels.append(color.red)
            texels.append(color.green)
            texels.append(color.blue)
            texels.append(color.alpha)
        self.segment.uploads.append(
            TextureUpload.replace(
                RAMP_TEXTURE,
                0,
                row,
                _RAMP_SIZE,
                1,
                texels^,
                TextureFormat.RGBA,
            )
        )
        return row

    def _text(
        mut self,
        c: RenderCommand,
        mut text: TextRenderer,
        blur: Int = 0,
    ) raises:
        """A `TextPayload`, laid out by the same function the CPU replay uses.

        A blurred shadow's glyphs are just other keys to `layout`, packed into
        the same atlas beside the sharp ones, so they cost no draw call.
        """
        ref text_style = c.payload[TextPayload].style[]
        if text_style.text_color.alpha == 0:
            return
        if text.atlas_generation != self.atlas_generation:
            # The renderer handed its font slots out afresh, so the packed
            # masks may belong to a face a key no longer names: start over,
            # once what is planned has drawn from them.
            self._end_segment()
            self._reset_atlas()
            self._drop_large_glyphs()
            self.atlas_generation = text.atlas_generation
        var m = c.transform
        var sf = pixel_scale(m, self.scale)
        # Upright, only the anchor is mapped and the layout happens in pixel
        # space; otherwise the upright layout around the origin is mapped
        # corner by corner, as the CPU replay maps it.
        var upright = text_upright(m)
        ref anchor = c.payload[TextPayload].position
        var glyphs = glyph_transform(m, anchor.x, anchor.y, sf)
        var p = m._apply_xy(anchor.x, anchor.y)
        if not upright:
            p = (0.0, 0.0)
        var placed = text.layout(
            c.payload[TextPayload].text,
            p[0],
            p[1],
            text_style,
            sf,
            blur,
            c.payload[TextPayload].wrap_pixels(sf),
        )
        if len(placed) == 0:
            return
        comptime inv = 1.0 / Float64(ATLAS_SIZE)
        for ref g in placed:
            # A glyph no one sees is neither packed nor uploaded.
            var box = PixelBox(g.x, g.y, g.x + g.width, g.y + g.height)
            if not upright:
                var to = mask_mapping(glyphs, g.x, g.y, g.width, g.height)
                box = PixelBox(to.x0, to.y0, to.x1, to.y1)
            if box.clipped(self.visible).is_empty():
                continue
            if not _fits_atlas(g):
                self._large_glyph(
                    g, text, glyphs, upright, text_style.text_color
                )
                continue
            var r = self._pack(g, text)
            var u0 = Float64(r.x) * inv
            var v0 = Float64(r.y) * inv
            var u1 = Float64(r.x + r.w) * inv
            var v1 = Float64(r.y + r.h) * inv
            if upright:
                emit_glyph(
                    self.vertices,
                    Float64(g.x),
                    Float64(g.y),
                    Float64(g.width),
                    Float64(g.height),
                    u0,
                    v0,
                    u1,
                    v1,
                    text_style.text_color,
                )
            else:
                # Half a texel into the gutter all round: the CPU's bilinear
                # read reaches as far, and the gutter's centre is blank.
                comptime half = 0.5 * inv
                emit_mapped_glyph(
                    self.vertices,
                    glyphs,
                    Float64(g.x) - 0.5,
                    Float64(g.y) - 0.5,
                    Float64(g.width) + 1.0,
                    Float64(g.height) + 1.0,
                    u0 - half,
                    v0 - half,
                    u1 + half,
                    v1 + half,
                    text_style.text_color,
                )

    def _fits(self, g: PlacedGlyph) -> Bool:
        """Whether `g` fits in the atlas's free space, on the current shelf
        or a new one below it."""
        var y = self.shelf_y
        if self.shelf_x + g.width + _ATLAS_PAD > ATLAS_SIZE:
            y += self.shelf_h + _ATLAS_PAD
        return y + g.height + _ATLAS_PAD <= ATLAS_SIZE

    def _reset_atlas(mut self):
        """Empty the atlas: every texel blank again but the opaque one at
        `(0, 0)`, so a glyph packed where an old one was keeps the blank
        gutter its bilinear reads rely on, and no glyph packed."""
        self.glyphs.clear()
        self.shelf_x = _ATLAS_PAD
        self.shelf_y = _FIRST_SHELF_Y
        self.shelf_h = 1
        self.segment.uploads.append(
            TextureUpload.replace(
                ATLAS_TEXTURE,
                0,
                0,
                ATLAS_SIZE,
                ATLAS_SIZE,
                _blank_atlas(),
                TextureFormat.RED,
            )
        )

    def _pack(
        mut self, g: PlacedGlyph, mut text: TextRenderer
    ) raises -> _AtlasRect:
        """The rect in the atlas of a glyph that fits it (`_fits_atlas`),
        uploading its mask on first sight."""
        if g.key in self.glyphs:
            return self.glyphs[g.key]
        if not self._fits(g):
            # Full: what is planned is drawn from the glyphs packed so far, and
            # the atlas starts over, keeping what is still in use by packing
            # it again. A
            # blurred text shadow fills it fastest, since every blur gives
            # every glyph a mask of its own.
            self._end_segment()
            self._reset_atlas()
        if self.shelf_x + g.width + _ATLAS_PAD > ATLAS_SIZE:
            self.shelf_x = _ATLAS_PAD
            self.shelf_y += self.shelf_h + _ATLAS_PAD
            self.shelf_h = 1
        var rect = _AtlasRect(self.shelf_x, self.shelf_y, g.width, g.height)
        self.shelf_x += g.width + _ATLAS_PAD
        self.shelf_h = max(self.shelf_h, g.height)

        self.segment.uploads.append(
            TextureUpload.replace(
                ATLAS_TEXTURE,
                rect.x,
                rect.y,
                rect.w,
                rect.h,
                text.glyph_mask(g.key).copy(),
                TextureFormat.RED,
            )
        )
        self.glyphs[g.key] = rect
        return rect

    def _large_glyph(
        mut self,
        g: PlacedGlyph,
        mut text: TextRenderer,
        glyphs: Transform,
        upright: Bool,
        color: Color,
    ) raises:
        """Draw a glyph too large for the atlas from a texture of its own,
        uploaded on first sight. `glyphs` maps the glyph's rect onto the
        device unless the text is `upright`."""
        # A blank texel all round, as in the atlas, so a turned glyph's
        # bilinear reads fade out at its edges.
        var width = g.width + 2
        var height = g.height + 2
        if g.key not in self.large_glyphs:
            if len(self.large_glyphs) >= _LARGE_GLYPH_LIMIT:
                self._drop_large_glyphs()
            ref mask = text.glyph_mask(g.key)
            var padded = List[UInt8](length=width * height, fill=0)
            for row in range(g.height):
                unsafe_memcpy(
                    dest=padded.unsafe_ptr().unsafe_offset(
                        (row + 1) * width + 1
                    ),
                    src=mask.unsafe_ptr().unsafe_offset(row * g.width),
                    count=g.width,
                )
            self.large_glyphs[g.key] = self._new_texture(
                width,
                height,
                ArcPointer(padded^),
                TextureFormat.ALPHA,
                smooth=True,
            )
        var slot = self._bind(self.large_glyphs[g.key])
        if upright:
            emit_silhouette_mask(
                self.vertices,
                Float64(g.x - 1),
                Float64(g.y - 1),
                Float64(width),
                Float64(height),
                color,
                slot=slot,
                whole=True,
            )
            return
        # Half a texel into the blank all round, as `_text` draws one from
        # the atlas.
        var u = 0.5 / Float64(width)
        var v = 0.5 / Float64(height)
        emit_mapped_glyph(
            self.vertices,
            glyphs,
            Float64(g.x) - 0.5,
            Float64(g.y) - 0.5,
            Float64(g.width) + 1.0,
            Float64(g.height) + 1.0,
            u,
            v,
            1.0 - u,
            1.0 - v,
            color,
            MODE_SILHOUETTE,
            slot,
        )

    def _drop_large_glyphs(mut self):
        """Forget every large glyph's texture, for what carries the plan
        out to delete."""
        for ref entry in self.large_glyphs.items():
            self.released.append(entry.value)
        self.large_glyphs.clear()

    def _image(
        mut self,
        c: RenderCommand,
        images: Dict[Int, _InternedImage],
    ) raises:
        var id = c.payload[ImagePayload].image
        if id not in images:
            return
        var slot = self._bind(self._texture(id, images))
        emit_image(self.vertices, c, self.scale, slot=slot)

    def _image_shadow(
        mut self,
        c: RenderCommand,
        images: Dict[Int, _InternedImage],
        blur: Int,
    ) raises:
        """The silhouette command `c` blurred by `blur` device pixels: the CPU
        replay's mask, uploaded once and drawn where the CPU blits it, or,
        under a transform that turns the image, built for it this frame, as a
        Bézier's is."""
        ref image = c.payload[ImagePayload]
        if image.image not in images:
            return
        if not upright(c.transform):
            self._mask_shadow(
                image_shadow_mask(
                    c,
                    c.transform,
                    images[image.image].pixels[].unsafe_ptr(),
                    blur,
                    self.visible,
                ),
                c.paint.fill_color,
            )
            return
        var r = upright_rect(
            c.transform, image.center.x, image.center.y, image.w, image.h
        )
        var needed = ShadowPart.needed(r, self.visible, blur)
        if needed.box.is_empty():
            return
        var sigma = Float64(blur) / 2.0
        var key = shadow_mask_key(
            image.image, r.width, r.height, blur, image.scaling
        )
        var shadow = self.shadow_textures.find(key, needed)
        if not shadow:
            ref img = images[image.image]
            var part = ShadowPart.around(r, self._surface(), blur)
            var mask = blur_image_alpha(
                img.pixels[].unsafe_ptr(),
                img.width,
                img.height,
                part,
                sigma,
                image.scaling,
            )
            # Texels land one-to-one on device pixels, so nearest sampling
            # reads each exactly, as `blit_alpha` does.
            var width = mask.width
            var height = mask.height
            var texels = List[UInt8]()
            swap(texels, mask.pixels)
            var texture = self._new_texture(
                width,
                height,
                ArcPointer(texels^),
                TextureFormat.ALPHA,
                smooth=False,
            )
            self.released.extend(self.shadow_textures.add(key, part, texture))
            shadow = self.shadow_textures.find(key, needed)
        var slot = self._bind(shadow.value().mask)
        var reach = blur_reach(sigma)
        var box = shadow.value().part.box.moved(r.x, r.y).grown(reach, reach)
        emit_silhouette_mask(
            self.vertices,
            Float64(box.x0),
            Float64(box.y0),
            Float64(box.width()),
            Float64(box.height()),
            c.paint.fill_color,
            slot=slot,
        )

    def _mask_shadow(mut self, var placed: PlacedMask, color: Color):
        """A shadow built as a mask: a blurred curve's, sector's, or
        polygon's. The CPU replay's mask, uploaded for this frame only and
        drawn as one quad where the CPU blits it."""
        ref mask = placed.mask
        if mask.width == 0 or mask.height == 0:
            return
        var texels = List[UInt8]()
        swap(texels, mask.pixels)
        var slot = self._frame_texture(
            texels^, mask.width, mask.height, TextureFormat.ALPHA
        )
        emit_silhouette_mask(
            self.vertices,
            Float64(placed.x),
            Float64(placed.y),
            Float64(mask.width),
            Float64(mask.height),
            color,
            slot=slot,
        )

    def _layer(mut self, var layer: PlacedSurface):
        """A command drawn on the CPU with its inset shadow mixed in,
        uploaded for this frame only and drawn one texel a pixel where the
        CPU blits it."""
        ref pixels = layer.pixels
        if pixels.width == 0 or pixels.height == 0:
            return
        var texels = List[UInt8]()
        swap(texels, pixels.data)
        var slot = self._frame_texture(
            texels^, pixels.width, pixels.height, TextureFormat.RGBA
        )
        emit_silhouette_mask(
            self.vertices,
            Float64(layer.x),
            Float64(layer.y),
            Float64(pixels.width),
            Float64(pixels.height),
            Color.WHITE,
            MODE_TEXTURE,
            slot,
        )

    def _texture(
        mut self, id: Int, images: Dict[Int, _InternedImage]
    ) raises -> Int:
        """The texture for a backend image id, uploaded on first use."""
        if id in self.textures:
            return self.textures[id]
        ref img = images[id]
        var texture = self._new_texture(
            img.width,
            img.height,
            img.pixels,
            TextureFormat.RGBA,
            smooth=True,
        )
        self.textures[id] = texture
        return texture

    def _frame_texture(
        mut self,
        var texels: List[UInt8],
        width: Int,
        height: Int,
        format: TextureFormat,
    ) -> Int:
        """The `width` x `height` pixels `texels` as a texture on an image
        slot for this frame only, and that slot. Texels land one-to-one on
        device pixels, so nearest sampling reads each exactly."""
        var texture = self._new_texture(
            width, height, ArcPointer(texels^), format, smooth=False
        )
        self.released.append(texture)
        return self._bind(texture)

    def _new_texture(
        mut self,
        width: Int,
        height: Int,
        var pixels: ArcPointer[List[UInt8]],
        format: TextureFormat,
        smooth: Bool,
    ) -> Int:
        """The id of a new texture of the `width` x `height` pixels `pixels`,
        for `_bind` to put on an image slot.

        Pixels wider or taller than the graphics card's largest texture are
        shrunk to it (`_texture_size.mojo`)."""
        var limit = self.vertices.max_texture_size
        var held_width = texture_size(width, limit)
        var held_height = texture_size(height, limit)
        if held_width < width or held_height < height:
            pixels = ArcPointer(
                shrunk(
                    pixels[].unsafe_ptr(),
                    width,
                    height,
                    format.channels(),
                    held_width,
                    held_height,
                )
            )
        var texture = self.next_texture
        self.next_texture += 1
        self.segment.uploads.append(
            TextureUpload.create(
                texture, held_width, held_height, pixels^, format, smooth
            )
        )
        return texture

    def _bind(mut self, texture: Int) -> Int:
        """The image slot texture `texture` is on in this batch, giving it one
        if it is on none, and flushing first only if the batch samples a
        texture on every slot. The slot holds until the next flush."""
        for k in range(len(self.batch_images)):
            if self.batch_images[k] == texture:
                return k
        if len(self.batch_images) == _IMAGE_SLOTS:
            self._flush()
        self.batch_images.append(texture)
        return len(self.batch_images) - 1

    def _blend_mode(mut self, mode: BlendMode):
        """Blend the vertices that follow by `mode`."""
        self._draw_with(self.state.blended(mode), self.reference)

    def _draw_with(mut self, state: DrawState, reference: Int):
        """Draw the vertices that follow with `state` and `reference`,
        flushing first if either changes: they apply to a whole draw call."""
        if state == self.state and reference == self.reference:
            return
        self._flush()
        self.state = state
        self.reference = reference

    def _flush(mut self):
        """Make a draw of the vertices accumulated since the last one, if
        there are any, and start a batch."""
        var count = self.vertices.index_count() - self.first_index
        if count > 0:
            if self.state.stencil.leaves_values():
                var box = self.vertices.bounds(self.first_vertex)
                self.stencil_box = SIMD[DType.float32, 4](
                    min(self.stencil_box[0], box[0]),
                    min(self.stencil_box[1], box[1]),
                    max(self.stencil_box[2], box[2]),
                    max(self.stencil_box[3], box[3]),
                )
            self.segment.draws.append(
                Draw(
                    self.first_index,
                    count,
                    self.state,
                    self.reference,
                    self.batch_images.copy(),
                )
            )
            self.drawn = True
        self.first_vertex = self.vertices.count()
        self.first_index = self.vertices.index_count()
        # Slots may be claimed with nothing emitted for them.
        self.batch_images.clear()

    def _end_segment(mut self):
        """End the segment, unless it is empty, so that what is planned from
        here on is carried out after everything planned so far."""
        self._flush()
        if (
            not self.segment.uploads
            and not self.segment.clear_color
            and not self.segment.draws
        ):
            return
        var ended = Segment()
        swap(ended, self.segment)
        swap(ended.vertices, self.vertices.data)
        swap(ended.indices, self.vertices.indices)
        self.segments.append(ended^)
        self.first_vertex = 0
        self.first_index = 0
