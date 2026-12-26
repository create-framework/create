"""A planned frame drawn through SDL's GPU API: `GPURenderer`.

`FramePlanner` turns a frame's commands into segments: the pixels to upload, the
vertices, and the draws (`_frame_planner.mojo`). This file only carries them
out, through the functions in `_gpu.mojo`. Nothing here decides geometry, or
which commands share a draw call.

**A segment is a copy pass, then a render pass.** SDL allows no upload inside a
render pass, and clears a target only as one begins. A target keeps its pixels
from one pass to the next.

**Whatever can fail comes first.** A command buffer must be submitted once SDL
has given it out, so `_draw_segments` makes the textures, the pipelines, and the
room for the bytes before it asks for one.

**What the graphics card still reads is never written over.** The bytes for the
card go through one buffer (`staging`) and into two more, and each is *cycled*
as it is written: SDL swaps it for another when an earlier frame still needs it,
so no frame waits for the last. A released texture, likewise, is freed only once
the commands that sample it are done.
"""

from std.collections import Dict, Optional
from std.memory import unsafe_memcpy
from std.sys import CompilationTarget

from create._bytes import decode_base64

from ._clip import _Clip
from ._command import RenderCommand
from ._frame_plan import (
    ATLAS_TEXTURE,
    RAMP_TEXTURE,
    DrawState,
    Segment,
    StencilUse,
    TextureFormat,
    TextureUpload,
)
from ._frame_planner import (
    _IMAGE_SLOTS,
    FramePlanner,
    atlas_texture,
    ramp_texture,
)
from ._gpu import (
    GPU,
    SDL_GPU_BLENDFACTOR_DST_COLOR,
    SDL_GPU_BLENDFACTOR_ONE,
    SDL_GPU_BLENDFACTOR_ONE_MINUS_DST_COLOR,
    SDL_GPU_BLENDFACTOR_ONE_MINUS_SRC_ALPHA,
    SDL_GPU_BLENDFACTOR_SRC_ALPHA,
    SDL_GPU_BLENDOP_ADD,
    SDL_GPU_BLENDOP_REVERSE_SUBTRACT,
    SDL_GPU_BUFFERUSAGE_INDEX,
    SDL_GPU_BUFFERUSAGE_VERTEX,
    SDL_GPU_FILTER_LINEAR,
    SDL_GPU_FILTER_NEAREST,
    SDL_GPU_LOADOP_CLEAR,
    SDL_GPU_LOADOP_LOAD,
    SDL_GPU_SAMPLERADDRESSMODE_CLAMP_TO_EDGE,
    SDL_GPU_SHADERFORMAT_MSL,
    SDL_GPU_SHADERFORMAT_SPIRV,
    SDL_GPU_SHADERSTAGE_FRAGMENT,
    SDL_GPU_SHADERSTAGE_VERTEX,
    SDL_GPU_STOREOP_STORE,
    SDL_GPU_TEXTUREFORMAT_A8_UNORM,
    SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM,
    SDL_GPU_TEXTUREFORMAT_R8_UNORM,
    SDL_GPU_TEXTUREUSAGE_COLOR_TARGET,
    SDL_GPU_TEXTUREUSAGE_SAMPLER,
    SDL_GPU_TRANSFERBUFFERUSAGE_DOWNLOAD,
    SDL_GPU_TRANSFERBUFFERUSAGE_UPLOAD,
    SDL_GPU_VERTEXELEMENTFORMAT_FLOAT,
    SDL_GPU_VERTEXELEMENTFORMAT_FLOAT2,
    SDL_GPU_VERTEXELEMENTFORMAT_FLOAT4,
    SDL_GPU_VERTEXELEMENTFORMAT_UBYTE4_NORM,
    BufferBinding,
    BufferCreateInfo,
    BufferRegion,
    ColorTargetBlendState,
    ColorTargetDescription,
    ColorTargetInfo,
    FColor,
    GraphicsPipelineCreateInfo,
    SamplerCreateInfo,
    TextureCreateInfo,
    TextureRegion,
    TextureSamplerBinding,
    TextureTransferInfo,
    TransferBufferCreateInfo,
    TransferBufferLocation,
    VertexAttribute,
    VertexBufferDescription,
    _Address,
    zeroed,
)
from ._interned_image import _InternedImage
from ._shaders import (
    _FRAME_FRAGMENT_METAL,
    _FRAME_FRAGMENT_SPIRV,
    _FRAME_VERTEX_METAL,
    _FRAME_VERTEX_SPIRV,
)
from ._tessellate import _VERTEX_FLOATS
from ._text import TextRenderer
from create.color.blend_mode import BlendMode

comptime _FIRST_IMAGE_SAMPLER = 2
"""The fragment shader's sampler of image slot 0, after the atlas's and the
ramps'."""

comptime _LEAST_BYTES = 1 << 16
"""The size a buffer starts at, which a frame of a few hundred shapes fits."""

comptime _KEPT_STAGING = 1 << 26
"""The largest `staging` kept once its frame is submitted, 64 MB: room for a
shader over a whole 4K frame. A frame that loads many images at once may need
far more, which would otherwise stay taken for the rest of the run."""


@fieldwise_init
struct _Buffer(Copyable, Movable):
    """A buffer of the graphics card's, or for moving bytes to it, 0 and empty
    until something needs it."""

    var handle: _Address
    var size: Int

    def __init__(out self):
        self = Self(0, 0)


@fieldwise_init
struct _Pipeline(Copyable, Movable):
    """The pipeline that draws with a `DrawState`."""

    var state: DrawState
    var handle: _Address


@fieldwise_init
struct _Target(Copyable, Movable):
    """The texture every frame is drawn into, at the frame's size. It outlives
    the frame, so a frame drawn with the autoclear off starts from the last
    one's pixels, as the CPU backend's do."""

    var color: _Address
    var width: Int
    var height: Int


struct GPURenderer(Movable):
    """What draws planned frames through SDL's GPU API, and everything it takes:
    the device, the shaders, the pipelines, the textures, and the buffers.

    SDL's video subsystem must be running from before it is made until after it
    is destroyed.
    """

    var gpu: GPU
    var planner: FramePlanner
    """What says what to draw, and which texture holds what."""
    var vertex_shader: _Address
    var fragment_shader: _Address
    var pipelines: List[_Pipeline]
    """One for each state drawn with so far. There are few states, so they are
    looked through in turn."""
    var smooth: _Address
    """The sampler that reads bilinearly."""
    var nearest: _Address
    """The sampler that reads the nearest texel."""
    var textures: Dict[Int, TextureSamplerBinding]
    """Texture id to the texture, and the sampler that reads it: every texture
    there is."""
    var staging: _Buffer
    """Where the bytes for the graphics card are written, to be copied into its
    textures and buffers."""
    var vertices: _Buffer
    var indices: _Buffer
    """The vertices and the indices of the segments drawn together, one segment
    after another."""
    var target: Optional[_Target]
    """What the last frame was drawn into. None before the first."""

    def __init__(out self) raises:
        self.gpu = GPU()
        self.planner = FramePlanner(_largest_texture(self.gpu.name()))
        self.pipelines = List[_Pipeline]()
        self.textures = Dict[Int, TextureSamplerBinding]()
        self.staging = _Buffer()
        self.vertices = _Buffer()
        self.indices = _Buffer()
        self.target = None
        var format = SDL_GPU_SHADERFORMAT_SPIRV
        var vertex: List[UInt8]
        var fragment: List[UInt8]
        comptime if CompilationTarget.is_macos():
            format = SDL_GPU_SHADERFORMAT_MSL
            vertex = List[UInt8](StringSlice(_FRAME_VERTEX_METAL).as_bytes())
            fragment = List[UInt8](
                StringSlice(_FRAME_FRAGMENT_METAL).as_bytes()
            )
        else:
            vertex = decode_base64(_FRAME_VERTEX_SPIRV)
            fragment = decode_base64(_FRAME_FRAGMENT_SPIRV)
        self.vertex_shader = self.gpu.create_shader(
            vertex,
            format,
            SDL_GPU_SHADERSTAGE_VERTEX,
            samplers=0,
            uniform_buffers=1,
        )
        self.fragment_shader = self.gpu.create_shader(
            fragment,
            format,
            SDL_GPU_SHADERSTAGE_FRAGMENT,
            samplers=_FIRST_IMAGE_SAMPLER + _IMAGE_SLOTS,
            uniform_buffers=1,
        )
        self.smooth = _sampler(self.gpu, SDL_GPU_FILTER_LINEAR)
        self.nearest = _sampler(self.gpu, SDL_GPU_FILTER_NEAREST)
        var blank = Segment()
        blank.uploads.append(atlas_texture())
        blank.uploads.append(ramp_texture())
        var segments = List[Segment]()
        segments.append(blank^)
        self._draw_segments(segments)

    def __deinit__(deinit self):
        self.gpu.wait_for_idle()
        for ref pipeline in self.pipelines:
            self.gpu.release_pipeline(pipeline.handle)
        self.gpu.release_shader(self.vertex_shader)
        self.gpu.release_shader(self.fragment_shader)
        for ref entry in self.textures.items():
            self.gpu.release_texture(entry.value.texture)
        self.gpu.release_sampler(self.smooth)
        self.gpu.release_sampler(self.nearest)
        if self.target:
            self.gpu.release_texture(self.target.value().color)
        # SDL takes a 0, for a buffer never made, as nothing to release.
        self.gpu.release_buffer(self.vertices.handle)
        self.gpu.release_buffer(self.indices.handle)
        self.gpu.release_transfer_buffer(self.staging.handle)

    def render(
        mut self,
        cmds: List[RenderCommand],
        clips: List[_Clip],
        images: Dict[Int, _InternedImage],
        mut text: TextRenderer,
        width: Int,
        height: Int,
        scale: Float64,
    ) raises:
        """Draw `cmds` as a frame of `width` x `height` pixels, `scale` of them
        a screen unit, over what the last frame left. A frame of another size
        than the last starts transparent."""
        self._fit_target(width, height)
        self.planner.begin(width, height, scale, grid=1)
        if not self.planner.advance(cmds, clips, images, text):
            raise Error("GPURenderer can't draw a filter")
        var segments = self.planner.take_segments()
        self._draw_segments(segments)
        self.planner.reuse(segments^)
        for texture in self.planner.released:
            self.gpu.release_texture(self.textures.pop(texture).texture)
        self.planner.released.clear()

    def read_frame(self) raises -> List[UInt8]:
        """The last frame's pixels, as top-down RGBA bytes. Waits for the
        graphics card to finish drawing it."""
        if not self.target:
            raise Error("there is no frame to read")
        ref target = self.target.value()
        var size = target.width * target.height * 4
        var info = zeroed[TransferBufferCreateInfo]()
        info.usage = SDL_GPU_TRANSFERBUFFERUSAGE_DOWNLOAD
        info.size = UInt32(size)
        var buffer = self.gpu.create_transfer_buffer(info)
        var commands = self.gpu.acquire_commands()
        var copy_pass = self.gpu.begin_copy_pass(commands)
        self.gpu.download_from_texture(
            copy_pass,
            _region(target.color, 0, 0, target.width, target.height),
            _texels(buffer, 0, target.width, target.height),
        )
        self.gpu.end_copy_pass(copy_pass)
        self.gpu.submit_and_wait(commands)
        var out = List[UInt8](length=size, fill=0)
        unsafe_memcpy(
            dest=out.unsafe_ptr(),
            src=_bytes(self.gpu.map(buffer, cycle=False)),
            count=size,
        )
        self.gpu.unmap(buffer)
        self.gpu.release_transfer_buffer(buffer)
        return out^

    def _fit_target(mut self, width: Int, height: Int) raises:
        """Make `target` one of `width` x `height` pixels, transparent, unless
        it is that size already."""
        if self.target:
            ref last = self.target.value()
            if last.width == width and last.height == height:
                return
            self.gpu.release_texture(last.color)
            self.target = None
        var target = _Target(
            _texture(
                self.gpu,
                width,
                height,
                SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM,
                SDL_GPU_TEXTUREUSAGE_COLOR_TARGET
                | SDL_GPU_TEXTUREUSAGE_SAMPLER,
            ),
            width,
            height,
        )
        self.target = target.copy()
        var commands = self.gpu.acquire_commands()
        var transparent = _onto(target)
        transparent.load_op = SDL_GPU_LOADOP_CLEAR
        self.gpu.end_render_pass(
            self.gpu.begin_render_pass(commands, transparent)
        )
        self.gpu.submit(commands)

    # ------------------------------------------------------------- drawing

    def _draw_segments(mut self, segments: List[Segment]) raises:
        """Carry out `segments`, in order, onto `target`.

        Their bytes are laid out in `staging` with every segment's vertices
        first, then every segment's indices, and then the pixels of each
        upload, from a multiple of 4 on as `_after` says.
        """
        var vertex_bytes = 0
        var index_bytes = 0
        for i in range(len(segments)):
            ref segment = segments[i]
            vertex_bytes += len(segment.vertices) * 4
            index_bytes += len(segment.indices) * 4
        var size = vertex_bytes + index_bytes
        var pipelines = List[_Address]()
        for i in range(len(segments)):
            ref segment = segments[i]
            for k in range(len(segment.uploads)):
                ref upload = segment.uploads[k]
                size = _after(size, upload)
                if upload.creates:
                    self._create_texture(upload)
            for ref draw in segment.draws:
                pipelines.append(self._pipeline(draw.state))
        _fit_buffer(
            self.gpu, self.vertices, vertex_bytes, SDL_GPU_BUFFERUSAGE_VERTEX
        )
        _fit_buffer(
            self.gpu, self.indices, index_bytes, SDL_GPU_BUFFERUSAGE_INDEX
        )
        _fit_staging(self.gpu, self.staging, size)
        self._write(segments, vertex_bytes, index_bytes)

        var commands = self.gpu.acquire_commands()
        if vertex_bytes > 0:
            self._copy_geometry(commands, vertex_bytes, index_bytes)
        var pixels = vertex_bytes + index_bytes
        var first_vertex = 0
        var first_index = 0
        var first_pipeline = 0
        for i in range(len(segments)):
            ref segment = segments[i]
            if segment.uploads:
                var copy_pass = self.gpu.begin_copy_pass(commands)
                for k in range(len(segment.uploads)):
                    ref upload = segment.uploads[k]
                    self._copy_texels(copy_pass, upload, pixels)
                    pixels = _after(pixels, upload)
                self.gpu.end_copy_pass(copy_pass)
            if segment.draws or segment.clear_color:
                self._draw_segment(
                    commands,
                    segment,
                    first_vertex,
                    first_index,
                    pipelines,
                    first_pipeline,
                )
            first_vertex += len(segment.vertices) * 4
            first_index += len(segment.indices) * 4
            first_pipeline += len(segment.draws)
        self.gpu.submit(commands)
        if self.staging.size > _KEPT_STAGING:
            self.gpu.release_transfer_buffer(self.staging.handle)
            self.staging = _Buffer()

    def _write(
        self, segments: List[Segment], vertex_bytes: Int, index_bytes: Int
    ) raises:
        """Write the bytes of `segments` into `staging`."""
        var out = _bytes(self.gpu.map(self.staging.handle, cycle=True))
        var vertices = 0
        var indices = vertex_bytes
        var pixels = vertex_bytes + index_bytes
        for i in range(len(segments)):
            ref segment = segments[i]
            var size = len(segment.vertices) * 4
            unsafe_memcpy(
                dest=out.unsafe_offset(vertices),
                src=segment.vertices.unsafe_ptr().unsafe_bitcast[UInt8](),
                count=size,
            )
            vertices += size
            size = len(segment.indices) * 4
            unsafe_memcpy(
                dest=out.unsafe_offset(indices),
                src=segment.indices.unsafe_ptr().unsafe_bitcast[UInt8](),
                count=size,
            )
            indices += size
            for k in range(len(segment.uploads)):
                ref upload = segment.uploads[k]
                unsafe_memcpy(
                    dest=out.unsafe_offset(pixels),
                    src=upload.pixels[].unsafe_ptr(),
                    count=len(upload.pixels[]),
                )
                pixels = _after(pixels, upload)
        self.gpu.unmap(self.staging.handle)

    def _copy_geometry(
        self, commands: _Address, vertex_bytes: Int, index_bytes: Int
    ):
        """Copy the vertices and the indices from `staging` into the buffers
        they are drawn from."""
        var copy_pass = self.gpu.begin_copy_pass(commands)
        self.gpu.upload_to_buffer(
            copy_pass,
            TransferBufferLocation(self.staging.handle, 0),
            BufferRegion(self.vertices.handle, 0, UInt32(vertex_bytes)),
            cycle=True,
        )
        self.gpu.upload_to_buffer(
            copy_pass,
            TransferBufferLocation(self.staging.handle, UInt32(vertex_bytes)),
            BufferRegion(self.indices.handle, 0, UInt32(index_bytes)),
            cycle=True,
        )
        self.gpu.end_copy_pass(copy_pass)

    def _copy_texels(
        self, copy_pass: _Address, upload: TextureUpload, offset: Int
    ) raises:
        """Copy `upload`'s pixels, `offset` bytes into `staging`, into its
        texture. The texture isn't cycled: that would lose its other texels."""
        self.gpu.upload_to_texture(
            copy_pass,
            _texels(self.staging.handle, offset, upload.width, upload.height),
            _region(
                self.textures[upload.texture].texture,
                upload.x,
                upload.y,
                upload.width,
                upload.height,
            ),
            cycle=False,
        )

    def _draw_segment(
        self,
        commands: _Address,
        segment: Segment,
        first_vertex: Int,
        first_index: Int,
        pipelines: List[_Address],
        first_pipeline: Int,
    ) raises:
        """Clear `target` if `segment` does, and then carry out its draws, in
        one render pass. Its vertices and indices start `first_vertex` and
        `first_index` bytes into their buffers, and its draws' pipelines at
        `pipelines[first_pipeline]`."""
        ref target = self.target.value()
        var onto = _onto(target)
        if segment.clear_color:
            var color = segment.clear_color.value()
            onto.load_op = SDL_GPU_LOADOP_CLEAR
            onto.clear_color = FColor(
                Float32(Int(color.red)) / 255.0,
                Float32(Int(color.green)) / 255.0,
                Float32(Int(color.blue)) / 255.0,
                1.0,
            )
        var render_pass = self.gpu.begin_render_pass(commands, onto)
        if segment.draws:
            self.gpu.push_vertex_uniforms(
                commands,
                SIMD[DType.float32, 2](
                    Float32(target.width), Float32(target.height)
                ),
            )
            self.gpu.bind_vertex_buffer(
                render_pass,
                BufferBinding(self.vertices.handle, UInt32(first_vertex)),
            )
            self.gpu.bind_index_buffer(
                render_pass,
                BufferBinding(self.indices.handle, UInt32(first_index)),
            )
            self._bind_shared(render_pass)
        var bound = 0
        for i in range(len(segment.draws)):
            ref draw = segment.draws[i]
            var pipeline = pipelines[first_pipeline + i]
            if pipeline != bound:
                self.gpu.bind_pipeline(render_pass, pipeline)
                self.gpu.push_fragment_uniforms(
                    commands, Int32(1 if _premultiplies(draw.state) else 0)
                )
                bound = pipeline
            if draw.images:
                var images = List[TextureSamplerBinding](
                    capacity=len(draw.images)
                )
                for id in draw.images:
                    images.append(self.textures[id].copy())
                self.gpu.bind_fragment_samplers(
                    render_pass, _FIRST_IMAGE_SAMPLER, images
                )
            self.gpu.draw_indexed(
                render_pass, draw.first_index, draw.index_count
            )
        self.gpu.end_render_pass(render_pass)

    def _bind_shared(self, render_pass: _Address) raises:
        """Bind the atlas and the ramps, which every draw may sample. SDL wants
        a texture on every image slot too, read or not, so the ramps' is on
        each until a draw puts an image there."""
        var shared = List[TextureSamplerBinding]()
        shared.append(self.textures[ATLAS_TEXTURE].copy())
        for _ in range(1 + _IMAGE_SLOTS):
            shared.append(self.textures[RAMP_TEXTURE].copy())
        self.gpu.bind_fragment_samplers(render_pass, 0, shared)

    # ------------------------------------------------------------- making

    def _create_texture(mut self, upload: TextureUpload) raises:
        """Make the texture `upload` is to fill."""
        var format = SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM
        if upload.format == TextureFormat.ALPHA:
            format = SDL_GPU_TEXTUREFORMAT_A8_UNORM
        elif upload.format == TextureFormat.RED:
            format = SDL_GPU_TEXTUREFORMAT_R8_UNORM
        self.textures[upload.texture] = TextureSamplerBinding(
            _texture(
                self.gpu,
                upload.width,
                upload.height,
                format,
                SDL_GPU_TEXTUREUSAGE_SAMPLER,
            ),
            self.smooth if upload.smooth else self.nearest,
        )

    def _pipeline(mut self, state: DrawState) raises -> _Address:
        """The pipeline that draws with `state`, made on first use."""
        for ref pipeline in self.pipelines:
            if pipeline.state == state:
                return pipeline.handle
        if state.stencil != StencilUse.NONE:
            raise Error("GPURenderer can't draw with the stencil")
        var buffers = List[VertexBufferDescription]()
        buffers.append(
            VertexBufferDescription(0, UInt32(_VERTEX_FLOATS * 4), 0, 0)
        )
        # A vertex as `_tessellate.mojo` lays it out, by the inputs of
        # `shaders/frame.vert`. The colour's four bytes take one slot.
        var attributes = List[VertexAttribute]()
        for i, format, offset in [
            (0, SDL_GPU_VERTEXELEMENTFORMAT_FLOAT2, 0),
            (1, SDL_GPU_VERTEXELEMENTFORMAT_FLOAT2, 8),
            (2, SDL_GPU_VERTEXELEMENTFORMAT_UBYTE4_NORM, 16),
            (3, SDL_GPU_VERTEXELEMENTFORMAT_FLOAT, 20),
            (4, SDL_GPU_VERTEXELEMENTFORMAT_FLOAT4, 24),
        ]:
            attributes.append(
                VertexAttribute(UInt32(i), 0, format, UInt32(offset))
            )
        var targets = List[ColorTargetDescription]()
        targets.append(
            ColorTargetDescription(
                SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM, _blending(state)
            )
        )
        var info = zeroed[GraphicsPipelineCreateInfo]()
        info.vertex_shader = self.vertex_shader
        info.fragment_shader = self.fragment_shader
        info.vertex_input_state.vertex_buffer_descriptions = Int(
            buffers.unsafe_ptr()
        )
        info.vertex_input_state.num_vertex_buffers = UInt32(len(buffers))
        info.vertex_input_state.vertex_attributes = Int(attributes.unsafe_ptr())
        info.vertex_input_state.num_vertex_attributes = UInt32(len(attributes))
        # Off, it would need a feature the device wasn't asked for.
        info.rasterizer_state.enable_depth_clip = True
        info.target_info.color_target_descriptions = Int(targets.unsafe_ptr())
        info.target_info.num_color_targets = UInt32(len(targets))
        var handle = self.gpu.create_pipeline(info)
        _ = buffers^
        _ = attributes^
        _ = targets^
        self.pipelines.append(_Pipeline(state, handle))
        return handle


def _largest_texture(device: String) -> Int:
    """The most texels a side of a texture on `device` may have. SDL has no way
    to ask, and doesn't refuse a larger one, so this is what every card Create
    runs on has: a Raspberry Pi's V3D has less than the rest."""
    return 4096 if "v3d" in device.lower() else 16384


def _premultiplies(state: DrawState) -> Bool:
    """Whether the shader multiplies its colours by their alpha for `state`, as
    `_blending` expects of every mode but `NORMAL`."""
    return not state.replaces and state.blend_mode != BlendMode.NORMAL


def _blending(state: DrawState) -> ColorTargetBlendState:
    """How `state`'s colours combine with the frame's.

    `NORMAL` blends straight alpha. The other modes can't be written against it
    (`MULTIPLY` needs `s * a * d`, `SCREEN` needs `s * a * (1 - d)`), so the
    shader premultiplies for them, and each becomes one equation matching
    `blend_mode._blend_lanes`:

    | Mode | Colour |
    |---|---|
    | `ADD` | `s*a + d` |
    | `SUBTRACT` | `d - s*a` |
    | `MULTIPLY` | `s*a * d + d * (1 - a)` |
    | `SCREEN` | `s*a * (1 - d) + d` |

    Alpha is `a + d.a * (1 - a)` for every mode, source-over as on the CPU, so
    an opaque frame stays opaque.
    """
    var out = zeroed[ColorTargetBlendState]()
    if state.replaces:
        return out^
    out.enable_blend = True
    out.color_blend_op = SDL_GPU_BLENDOP_ADD
    out.alpha_blend_op = SDL_GPU_BLENDOP_ADD
    out.src_alpha_blendfactor = SDL_GPU_BLENDFACTOR_ONE
    out.dst_alpha_blendfactor = SDL_GPU_BLENDFACTOR_ONE_MINUS_SRC_ALPHA
    var mode = state.blend_mode
    if mode == BlendMode.NORMAL:
        out.src_color_blendfactor = SDL_GPU_BLENDFACTOR_SRC_ALPHA
        out.dst_color_blendfactor = SDL_GPU_BLENDFACTOR_ONE_MINUS_SRC_ALPHA
        return out^
    out.src_color_blendfactor = SDL_GPU_BLENDFACTOR_ONE
    out.dst_color_blendfactor = SDL_GPU_BLENDFACTOR_ONE
    if mode == BlendMode.SUBTRACT:
        out.color_blend_op = SDL_GPU_BLENDOP_REVERSE_SUBTRACT
    elif mode == BlendMode.MULTIPLY:
        out.src_color_blendfactor = SDL_GPU_BLENDFACTOR_DST_COLOR
        out.dst_color_blendfactor = SDL_GPU_BLENDFACTOR_ONE_MINUS_SRC_ALPHA
    elif mode == BlendMode.SCREEN:
        out.src_color_blendfactor = SDL_GPU_BLENDFACTOR_ONE_MINUS_DST_COLOR
    return out^


def _onto(target: _Target) -> ColorTargetInfo:
    """A render pass's drawing onto `target`, over the pixels it holds, which
    it keeps."""
    var out = zeroed[ColorTargetInfo]()
    out.texture = target.color
    out.load_op = SDL_GPU_LOADOP_LOAD
    out.store_op = SDL_GPU_STOREOP_STORE
    return out^


def _sampler(gpu: GPU, filter: UInt32) raises -> _Address:
    """A sampler that reads by `filter`, and no further than a texture's
    edges."""
    var info = zeroed[SamplerCreateInfo]()
    info.min_filter = filter
    info.mag_filter = filter
    info.address_mode_u = SDL_GPU_SAMPLERADDRESSMODE_CLAMP_TO_EDGE
    info.address_mode_v = SDL_GPU_SAMPLERADDRESSMODE_CLAMP_TO_EDGE
    info.address_mode_w = SDL_GPU_SAMPLERADDRESSMODE_CLAMP_TO_EDGE
    return gpu.create_sampler(info)


def _texture(
    gpu: GPU, width: Int, height: Int, format: UInt32, usage: UInt32
) raises -> _Address:
    """A new texture, whose texels hold nothing defined yet."""
    var info = zeroed[TextureCreateInfo]()
    info.format = format
    info.usage = usage
    info.width = UInt32(width)
    info.height = UInt32(height)
    info.layer_count_or_depth = 1
    info.num_levels = 1
    return gpu.create_texture(info)


def _room_for(needed: Int) raises -> Int:
    """The size of a new buffer to hold `needed` bytes: a power of two, so a
    frame that grows a little each time rarely needs another."""
    var size = _LEAST_BYTES
    while size < needed:
        size *= 2
    if size > Int(UInt32.MAX):
        raise Error("the frame has more to upload than the graphics card takes")
    return size


def _fit_buffer(
    gpu: GPU, mut buffer: _Buffer, needed: Int, usage: UInt32
) raises:
    """Make `buffer` one that holds `needed` bytes, unless it does already."""
    if buffer.size >= needed:
        return
    var info = zeroed[BufferCreateInfo]()
    info.usage = usage
    info.size = UInt32(_room_for(needed))
    var made = gpu.create_buffer(info)
    gpu.release_buffer(buffer.handle)
    buffer = _Buffer(made, Int(info.size))


def _fit_staging(gpu: GPU, mut staging: _Buffer, needed: Int) raises:
    """Make `staging` one that holds `needed` bytes, unless it does already."""
    if staging.handle != 0 and staging.size >= needed:
        return
    var info = zeroed[TransferBufferCreateInfo]()
    info.usage = SDL_GPU_TRANSFERBUFFERUSAGE_UPLOAD
    info.size = UInt32(_room_for(needed))
    var made = gpu.create_transfer_buffer(info)
    gpu.release_transfer_buffer(staging.handle)
    staging = _Buffer(made, Int(info.size))


def _after(offset: Int, upload: TextureUpload) -> Int:
    """Where the bytes after `upload`'s pixels go in `staging`, when those start
    at `offset`. A multiple of 4, since pixels must start at a multiple of a
    texel's size, which is 4 bytes at most."""
    return (offset + len(upload.pixels[]) + 3) // 4 * 4


def _region(
    texture: _Address, x: Int, y: Int, width: Int, height: Int
) -> TextureRegion:
    """The `width` x `height` texels of `texture` from `(x, y)` on."""
    var out = zeroed[TextureRegion]()
    out.texture = texture
    out.x = UInt32(x)
    out.y = UInt32(y)
    out.w = UInt32(width)
    out.h = UInt32(height)
    out.d = 1
    return out^


def _texels(
    buffer: _Address, offset: Int, width: Int, height: Int
) -> TextureTransferInfo:
    """`width` x `height` texels, `offset` bytes into a transfer buffer, with no
    gap between their rows."""
    return TextureTransferInfo(
        buffer, UInt32(offset), UInt32(width), UInt32(height)
    )


def _bytes(address: _Address) -> Pointer[UInt8, MutUntrackedOrigin]:
    """The bytes of a mapped transfer buffer."""
    return Pointer[UInt8, MutUntrackedOrigin](unsafe_from_address=address)
