"""A planned frame drawn through SDL's GPU API: `GPURenderer`.

`FramePlanner` turns a frame's commands into segments: the pixels to upload, the
vertices, and the draws (`_frame_planner.mojo`). This file only carries them
out, through the functions in `_gpu.mojo`. Nothing here decides geometry, or
which commands share a draw call.

**A segment is a copy pass, then a render pass.** SDL allows no upload inside a
render pass, and clears a target only as one begins. A target keeps its pixels
and its stencil from one pass to the next.

**An antialiased frame is drawn into a multisampled texture and resolved into a
single-sampled one,** as the last pass before anything reads it ends. Whatever
reads the frame reads the single-sampled one, antialiased or not.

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

from .antialiasing import Antialiasing
from ._clip import _Clip
from ._command import RenderCommand
from ._frame_plan import (
    ATLAS_TEXTURE,
    PAINTED,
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
    SDL_GPU_COMPAREOP_ALWAYS,
    SDL_GPU_COMPAREOP_EQUAL,
    SDL_GPU_COMPAREOP_NOT_EQUAL,
    SDL_GPU_FILTER_LINEAR,
    SDL_GPU_FILTER_NEAREST,
    SDL_GPU_LOADOP_CLEAR,
    SDL_GPU_LOADOP_DONT_CARE,
    SDL_GPU_LOADOP_LOAD,
    SDL_GPU_PRESENTMODE_IMMEDIATE,
    SDL_GPU_PRESENTMODE_MAILBOX,
    SDL_GPU_PRESENTMODE_VSYNC,
    SDL_GPU_SAMPLERADDRESSMODE_CLAMP_TO_EDGE,
    SDL_GPU_SHADERFORMAT_MSL,
    SDL_GPU_SHADERFORMAT_SPIRV,
    SDL_GPU_SHADERSTAGE_FRAGMENT,
    SDL_GPU_SHADERSTAGE_VERTEX,
    SDL_GPU_STENCILOP_DECREMENT_AND_CLAMP,
    SDL_GPU_STENCILOP_INCREMENT_AND_CLAMP,
    SDL_GPU_STENCILOP_INVERT,
    SDL_GPU_STENCILOP_KEEP,
    SDL_GPU_STENCILOP_REPLACE,
    SDL_GPU_STENCILOP_ZERO,
    SDL_GPU_STOREOP_DONT_CARE,
    SDL_GPU_STOREOP_RESOLVE_AND_STORE,
    SDL_GPU_STOREOP_STORE,
    SDL_GPU_TEXTUREFORMAT_A8_UNORM,
    SDL_GPU_TEXTUREFORMAT_D24_UNORM_S8_UINT,
    SDL_GPU_TEXTUREFORMAT_D32_FLOAT_S8_UINT,
    SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM,
    SDL_GPU_TEXTUREFORMAT_R8_UNORM,
    SDL_GPU_TEXTUREUSAGE_COLOR_TARGET,
    SDL_GPU_TEXTUREUSAGE_DEPTH_STENCIL_TARGET,
    SDL_GPU_TEXTUREUSAGE_SAMPLER,
    SDL_GPU_TRANSFERBUFFERUSAGE_DOWNLOAD,
    SDL_GPU_TRANSFERBUFFERUSAGE_UPLOAD,
    SDL_GPU_VERTEXELEMENTFORMAT_FLOAT,
    SDL_GPU_VERTEXELEMENTFORMAT_FLOAT2,
    SDL_GPU_VERTEXELEMENTFORMAT_FLOAT4,
    SDL_GPU_VERTEXELEMENTFORMAT_UBYTE4_NORM,
    BlitInfo,
    BlitRegion,
    BufferBinding,
    BufferCreateInfo,
    BufferRegion,
    ColorTargetBlendState,
    ColorTargetDescription,
    ColorTargetInfo,
    DepthStencilState,
    DepthStencilTargetInfo,
    FColor,
    GraphicsPipelineCreateInfo,
    SamplerCreateInfo,
    StencilOpState,
    TextureCreateInfo,
    TextureRegion,
    TextureSamplerBinding,
    TextureTransferInfo,
    TransferBufferCreateInfo,
    TransferBufferLocation,
    VertexAttribute,
    VertexBufferDescription,
    _Address,
    sample_count,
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
from ._vulkan import largest_texture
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

comptime _MOST_STAGING = 1 << 28
"""The most bytes of pixels that go through `staging` at once, 256 MB. SDL can't count past 4 GB in one buffer, and a frame's images
together may hold more than that."""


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
    """The pipeline that draws with a `DrawState` onto a target of `samples`
    samples a pixel."""

    var state: DrawState
    var samples: Int
    var handle: _Address


@fieldwise_init
struct _Texture(Copyable, Movable):
    """A texture that commands are drawn from."""

    var binding: TextureSamplerBinding
    """The texture, and the sampler that reads it."""
    var shape: SIMD[DType.uint32, 4]
    """Its width, its height, its format, and 0: another texture with the same
    can take its place."""


struct _Target(Copyable, Movable):
    """The textures every frame is drawn into, at the frame's size. They outlive
    the frame, so a frame drawn with the autoclear off starts from the last
    one's pixels, as the CPU backend's do."""

    var color: _Address
    """The frame, one sample a pixel: what everything reads."""
    var multisampled: _Address
    """What an antialiased frame is drawn into before it is resolved into
    `color`; 0 when there is one sample a pixel."""
    var stencil: _Address
    """Depth and stencil in one, at `samples`, for `canvas.clip`. No format is
    sure to hold a stencil alone."""
    var width: Int
    var height: Int
    var asked: Int
    """The samples a pixel the frame asked for."""
    var samples: Int
    """The samples a pixel it has: more or fewer where the graphics card has no
    such count, and fewer where it had no room for them."""

    def __init__(out self, width: Int, height: Int, asked: Int, samples: Int):
        self.color = 0
        self.multisampled = 0
        self.stencil = 0
        self.width = width
        self.height = height
        self.asked = asked
        self.samples = samples


struct GPURenderer(Movable):
    """What draws planned frames through SDL's GPU API, and everything it takes:
    the device, the shaders, the pipelines, the textures, and the buffers.

    SDL's video subsystem must be running from before it is made until after it
    is destroyed, and the window it shows frames in, if any, open until then.
    """

    var gpu: GPU
    var planner: FramePlanner
    """What says what to draw, and which texture holds what."""
    var vertex_shader: _Address
    var fragment_shader: _Address
    var pipelines: List[_Pipeline]
    """One for each state and sample count drawn with so far. There are few, so
    they are looked through in turn."""
    var largest_texture: Int
    """The most texels a side of a texture may have on this graphics card."""
    var stencil_format: UInt32
    var sample_counts: List[Int]
    """The samples a pixel the graphics card can draw with, fewest first."""
    var smooth: _Address
    """The sampler that reads bilinearly."""
    var nearest: _Address
    """The sampler that reads the nearest texel."""
    var textures: Dict[Int, _Texture]
    """Texture id to the texture: every one the planner may draw from."""
    var spare: Dict[SIMD[DType.uint32, 4], List[_Address]]
    """The textures the last frame was done with, by their `shape`. A frame that
    needs one of the same shape takes it rather than make another, which is
    slow: a shadow's mask is made afresh each frame, mostly at the size it had.
    One that no frame takes is released after the next."""
    var staging: _Buffer
    """Where the bytes for the graphics card are written, to be copied into its
    textures and buffers."""
    var most_staging: Int
    """The most bytes of pixels that go through `staging` at once,
    `_MOST_STAGING`. A test lowers it."""
    var vertices: _Buffer
    var indices: _Buffer
    """The vertices and the indices of the segments drawn together, one segment
    after another."""
    var target: Optional[_Target]
    """What the last frame was drawn into. None before the first."""
    var window: _Address
    """The `SDL_Window` that `present` shows frames in, or 0 for none."""
    var clears_stencil: Bool
    """Whether the next render pass clears the stencil: a frame's first, since
    the last frame's marks may be anywhere."""

    def __init__(out self) raises:
        self.gpu = GPU()
        self.largest_texture = largest_texture(self.gpu.name())
        self.planner = FramePlanner(self.largest_texture)
        self.pipelines = List[_Pipeline]()
        self.stencil_format = SDL_GPU_TEXTUREFORMAT_D32_FLOAT_S8_UINT
        if self.gpu.supports_format(
            SDL_GPU_TEXTUREFORMAT_D24_UNORM_S8_UINT,
            SDL_GPU_TEXTUREUSAGE_DEPTH_STENCIL_TARGET,
        ):
            self.stencil_format = SDL_GPU_TEXTUREFORMAT_D24_UNORM_S8_UINT
        self.sample_counts = [1]
        for samples in [2, 4, 8]:
            if self.gpu.supports_samples(
                SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM, samples
            ) and self.gpu.supports_samples(self.stencil_format, samples):
                self.sample_counts.append(samples)
        self.textures = Dict[Int, _Texture]()
        self.spare = Dict[SIMD[DType.uint32, 4], List[_Address]]()
        self.staging = _Buffer()
        self.most_staging = _MOST_STAGING
        self.vertices = _Buffer()
        self.indices = _Buffer()
        self.target = None
        self.window = 0
        self.clears_stencil = True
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
        if self.window != 0:
            self.gpu.release_window(self.window)
        for ref pipeline in self.pipelines:
            self.gpu.release_pipeline(pipeline.handle)
        self.gpu.release_shader(self.vertex_shader)
        self.gpu.release_shader(self.fragment_shader)
        for ref entry in self.textures.items():
            self.gpu.release_texture(entry.value.binding.texture)
        for ref entry in self.spare.items():
            for texture in entry.value:
                self.gpu.release_texture(texture)
        self.gpu.release_sampler(self.smooth)
        self.gpu.release_sampler(self.nearest)
        # SDL takes a 0, for what was never made, as nothing to release.
        if self.target:
            _release_target(self.gpu, self.target.value())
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
        antialiasing: Antialiasing = Antialiasing.OFF,
    ) raises:
        """Draw `cmds` as a frame of `width` x `height` pixels, `scale` of them
        a screen unit, multisampled as `antialiasing` says, over what the last
        frame left.

        A frame of another size or level than the last starts transparent: the
        last one's pixels are lost then, as a resized window's are on the CPU.
        The level may change from one frame to the next. Where the graphics card
        has no such sample count, the frame gets the next one up, or else the
        most there are.
        """
        self._fit_target(width, height, antialiasing)
        self.clears_stencil = True
        # The masks built on the CPU are antialiased as the CPU would draw
        # them, since multisampling doesn't reach a texture's contents.
        self.planner.begin(width, height, scale, antialiasing._cpu_grid())
        var finished = self.planner.advance(cmds, clips, images, text)
        self._draw_planned()
        while not finished:
            # A filter reads the frame, which waits for the graphics card to
            # draw everything before it.
            finished = self.planner.advance(
                cmds, clips, images, text, self.read_frame()
            )
            self._draw_planned()
        for ref entry in self.spare.items():
            for texture in entry.value:
                self.gpu.release_texture(texture)
        self.spare.clear()
        self._spare_textures()

    def prepare(
        mut self, width: Int, height: Int, antialiasing: Antialiasing
    ) raises:
        """Make what a frame of `width` x `height` pixels is drawn into ahead of
        the first `render`, which then uses it. Raises when the graphics card
        takes no frame of that size, or has no room for it at `antialiasing`, where `render` would settle for
        fewer samples, so a caller can find out before the program is built."""
        self._fit_target(width, height, antialiasing)
        ref target = self.target.value()
        if target.samples < _nearest_count(self.sample_counts, target.asked):
            raise Error("the graphics card has no room for the antialiasing")

    def show_in(mut self, window: _Address, waits: Bool = True) raises:
        """Make `present` show frames in `window`, an `SDL_Window`. Raises when
        the graphics card can't. `present` waits for the display if `waits`.
        Otherwise the caller waits for it before each `present`, and it raises
        too when the graphics card can only show frames by waiting itself."""
        self.gpu.claim_window(window)
        self.window = window
        # A frame that comes early takes the place of one that hasn't shown yet
        # (mailbox), or else shows at once (immediate).
        if (
            not waits
            and not self.gpu.set_present_mode(
                window, SDL_GPU_PRESENTMODE_MAILBOX
            )
            and not self.gpu.set_present_mode(
                window, SDL_GPU_PRESENTMODE_IMMEDIATE
            )
        ):
            raise Error(
                "the graphics card can't show frames without waiting for the"
                " display, which never ends while the window is out of sight"
            )

    def set_vsync(mut self, enabled: Bool) -> Bool:
        """Whether `present` waits for the display. False when the graphics
        card refused, and it goes on as it was."""
        if enabled:
            return self.gpu.set_present_mode(
                self.window, SDL_GPU_PRESENTMODE_VSYNC
            )
        # Without a wait, a frame may show partly over the last (immediate), or
        # replace one that hasn't shown yet (mailbox).
        return self.gpu.set_present_mode(
            self.window, SDL_GPU_PRESENTMODE_IMMEDIATE
        ) or self.gpu.set_present_mode(self.window, SDL_GPU_PRESENTMODE_MAILBOX)

    def present(mut self) raises -> Bool:
        """Show the last frame in the window, stretched over it when their sizes
        differ, and return whether the window took it. A minimised or hidden one
        may not. There is then no wait for the display, only for the graphics
        card, so that frames it hasn't drawn yet don't pile up."""
        if self.window == 0 or not self.target:
            raise Error("there is no window or no frame to show")
        var commands = self.gpu.acquire_commands()
        var shown = self.gpu.acquire_window_texture(commands, self.window)
        if shown[0] != 0:
            self._stretch_over(commands, shown[0], shown[1], shown[2])
        self.gpu.submit(commands)
        if shown[0] == 0:
            self.gpu.wait_for_idle()
        return shown[0] != 0

    def _stretch_over(
        self, commands: _Address, texture: _Address, width: Int, height: Int
    ):
        """Copy the last frame over all of `texture`, which is `width` x
        `height`."""
        ref target = self.target.value()
        var copy = zeroed[BlitInfo]()
        copy.source = _whole(target.color, target.width, target.height)
        copy.destination = _whole(texture, width, height)
        copy.load_op = SDL_GPU_LOADOP_DONT_CARE
        var stretched = width != target.width or height != target.height
        copy.filter = (
            SDL_GPU_FILTER_LINEAR if stretched else SDL_GPU_FILTER_NEAREST
        )
        self.gpu.blit_texture(commands, copy)

    def forget_images(mut self, ids: List[Int]) raises:
        """Let go of the textures of backend images the cache has dropped. Called
        between frames, when nothing is planned."""
        self.planner.forget_images(ids)
        self._spare_textures()

    def read_kept_frame(
        self, width: Int, height: Int
    ) raises -> Optional[List[UInt8]]:
        """The pixels the next `width` x `height` frame starts from with the
        autoclear off, as top-down RGBA bytes. `None` when the last frame had
        another size or there is none yet, since the next one then starts
        transparent."""
        if not self.target:
            return None
        ref target = self.target.value()
        if target.width != width or target.height != height:
            return None
        return self.read_frame()

    def read_frame(self) raises -> List[UInt8]:
        """The last frame's pixels, as top-down RGBA bytes. Waits for the
        graphics card to finish drawing it."""
        if not self.target:
            raise Error("there is no frame to read")
        ref target = self.target.value()
        var size = target.width * target.height * 4
        if size > Int(UInt32.MAX):
            raise Error("the frame is too large to read from the graphics card")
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

    def _fit_target(
        mut self, width: Int, height: Int, antialiasing: Antialiasing
    ) raises:
        """Make `target` one of `width` x `height` pixels multisampled as
        `antialiasing` says, transparent, unless it was made for the same.

        The window can grow, or the antialiasing be raised, past what the
        graphics card has memory for while the program runs. The target then
        gets the next fewer samples there are, down to one, and this raises only
        when even that doesn't fit, or when a side is longer than the graphics
        card takes, which SDL doesn't check."""
        if max(width, height) > self.largest_texture:
            raise Error(
                "the graphics card can't draw a frame of ",
                width,
                " x ",
                height,
                " pixels: it takes at most ",
                self.largest_texture,
                " a side",
            )
        var asked = max(antialiasing._gpu_samples(), 1)
        if self.target:
            ref last = self.target.value()
            if (
                last.width == width
                and last.height == height
                and last.asked == asked
            ):
                return
            _release_target(self.gpu, last)
            self.target = None
        var samples = _nearest_count(self.sample_counts, asked)
        while not self.target:
            # What was released takes up memory until the graphics card is done
            # with it.
            self.gpu.wait_for_idle()
            try:
                self.target = self._make_target(width, height, asked, samples)
            except e:
                if samples == 1:
                    raise e^
                samples = _next_fewer(self.sample_counts, samples)
        var commands = self.gpu.acquire_commands()
        var onto = _onto(self.target.value(), resolves=True)
        onto.load_op = SDL_GPU_LOADOP_CLEAR
        self.gpu.end_render_pass(self.gpu.begin_render_pass(commands, onto))
        self.gpu.submit(commands)

    def _make_target(
        self, width: Int, height: Int, asked: Int, samples: Int
    ) raises -> _Target:
        var out = _Target(width, height, asked, samples)
        try:
            out.color = _texture(
                self.gpu,
                width,
                height,
                SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM,
                SDL_GPU_TEXTUREUSAGE_COLOR_TARGET
                | SDL_GPU_TEXTUREUSAGE_SAMPLER,
            )
            if samples > 1:
                out.multisampled = _texture(
                    self.gpu,
                    width,
                    height,
                    SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM,
                    SDL_GPU_TEXTUREUSAGE_COLOR_TARGET,
                    samples,
                )
            out.stencil = _texture(
                self.gpu,
                width,
                height,
                self.stencil_format,
                SDL_GPU_TEXTUREUSAGE_DEPTH_STENCIL_TARGET,
                samples,
            )
        except e:
            _release_target(self.gpu, out)
            raise e^
        return out^

    # ------------------------------------------------------------- drawing

    def _draw_planned(mut self) raises:
        """Carry out the segments planned so far."""
        var segments = self.planner.take_segments()
        self._draw_segments(segments)
        self.planner.reuse(segments^)

    def _spare_textures(mut self) raises:
        """Set the textures the planner is done with aside for the next
        frame."""
        for id in self.planner.released:
            var texture = self.textures.pop(id)
            self.spare.setdefault(texture.shape, List[_Address]()).append(
                texture.binding.texture
            )
        self.planner.released.clear()

    def _draw_segments(mut self, segments: List[Segment]) raises:
        """Carry out `segments`, in order, onto `target`, and resolve it.

        Their bytes are laid out in `staging` with every segment's vertices
        first, then every segment's indices, and then the pixels of each
        upload, from a multiple of 4 on as `_after` says. Uploads that take
        more than `most_staging` go ahead of their segment's draws instead,
        a part at a time (`_upload_in_parts`), and each segment is then drawn on
        its own, since an upload may replace what the segment before drew from.
        """
        var texels = 0
        var last_pass = -1
        for i in range(len(segments)):
            ref segment = segments[i]
            for k in range(len(segment.uploads)):
                texels = _after(texels, segment.uploads[k])
            if segment.draws or segment.clear_color:
                last_pass = i
        if texels <= self.most_staging:
            self._draw_range(segments, 0, len(segments), last_pass, True)
            return
        for i in range(len(segments)):
            self._upload_in_parts(segments[i])
            self._draw_range(segments, i, i + 1, last_pass, False)

    def _upload_in_parts(mut self, segment: Segment) raises:
        """Fill `segment`'s textures, waiting for the graphics card after each
        `most_staging` bytes at most, so that no more than that is taken from
        memory at once."""
        for k in range(len(segment.uploads)):
            ref upload = segment.uploads[k]
            if upload.creates:
                self._create_texture(upload)
            var row = len(upload.pixels[]) // upload.height
            var most = max(self.most_staging // row, 1)
            for first in range(0, upload.height, most):
                var rows = min(most, upload.height - first)
                _fit_staging(self.gpu, self.staging, rows * row)
                unsafe_memcpy(
                    dest=_bytes(self.gpu.map(self.staging.handle, cycle=True)),
                    src=upload.pixels[].unsafe_ptr().unsafe_offset(first * row),
                    count=rows * row,
                )
                self.gpu.unmap(self.staging.handle)
                var commands = self.gpu.acquire_commands()
                var copy_pass = self.gpu.begin_copy_pass(commands)
                self._copy_texels(copy_pass, upload, 0, first, rows)
                self.gpu.end_copy_pass(copy_pass)
                self.gpu.submit_and_wait(commands)

    def _draw_range(
        mut self,
        segments: List[Segment],
        start: Int,
        end: Int,
        last_pass: Int,
        uploads: Bool,
    ) raises:
        """Carry out `segments` from `start` up to `end` in one submission,
        without their uploads unless `uploads`. The target is resolved after
        segment `last_pass`."""
        var vertex_bytes = 0
        var index_bytes = 0
        for i in range(start, end):
            ref segment = segments[i]
            vertex_bytes += len(segment.vertices) * 4
            index_bytes += len(segment.indices) * 4
        var size = vertex_bytes + index_bytes
        var pipelines = List[_Address]()
        for i in range(start, end):
            ref segment = segments[i]
            if uploads:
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
        self._write(segments, start, end, vertex_bytes, index_bytes, uploads)

        var commands = self.gpu.acquire_commands()
        if vertex_bytes > 0:
            self._copy_geometry(commands, vertex_bytes, index_bytes)
        var pixels = vertex_bytes + index_bytes
        var first_vertex = 0
        var first_index = 0
        var first_pipeline = 0
        for i in range(start, end):
            ref segment = segments[i]
            if uploads and segment.uploads:
                var copy_pass = self.gpu.begin_copy_pass(commands)
                for k in range(len(segment.uploads)):
                    ref upload = segment.uploads[k]
                    self._copy_texels(
                        copy_pass, upload, pixels, 0, upload.height
                    )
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
                    resolves=i == last_pass,
                )
                self.clears_stencil = False
            first_vertex += len(segment.vertices) * 4
            first_index += len(segment.indices) * 4
            first_pipeline += len(segment.draws)
        self.gpu.submit(commands)
        if self.staging.size > _KEPT_STAGING:
            self.gpu.release_transfer_buffer(self.staging.handle)
            self.staging = _Buffer()

    def _write(
        self,
        segments: List[Segment],
        start: Int,
        end: Int,
        vertex_bytes: Int,
        index_bytes: Int,
        uploads: Bool,
    ) raises:
        """Write the bytes of `segments` from `start` up to `end` into
        `staging`, without their uploads' unless `uploads`."""
        var out = _bytes(self.gpu.map(self.staging.handle, cycle=True))
        var vertices = 0
        var indices = vertex_bytes
        var pixels = vertex_bytes + index_bytes
        for i in range(start, end):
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
            if not uploads:
                continue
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
        self,
        copy_pass: _Address,
        upload: TextureUpload,
        offset: Int,
        first: Int,
        rows: Int,
    ) raises:
        """Copy `rows` rows of `upload`'s pixels from row `first` on, `offset`
        bytes into `staging`, into its texture. The first rows of one that
        `upload` fills cycle it: the graphics card may still be drawing the last
        frame from it. Cycling any other time would lose the texels there."""
        self.gpu.upload_to_texture(
            copy_pass,
            _texels(self.staging.handle, offset, upload.width, rows),
            _region(
                self.textures[upload.texture].binding.texture,
                upload.x,
                upload.y + first,
                upload.width,
                rows,
            ),
            cycle=upload.creates and first == 0,
        )

    def _draw_segment(
        self,
        commands: _Address,
        segment: Segment,
        first_vertex: Int,
        first_index: Int,
        pipelines: List[_Address],
        first_pipeline: Int,
        resolves: Bool,
    ) raises:
        """Clear `target` if `segment` does, and then carry out its draws, in
        one render pass. Its vertices and indices start `first_vertex` and
        `first_index` bytes into their buffers, and its draws' pipelines at
        `pipelines[first_pipeline]`. Resolves the target after them if
        `resolves`."""
        ref target = self.target.value()
        var onto = _onto(target, resolves)
        if segment.clear_color:
            var color = segment.clear_color.value()
            onto.load_op = SDL_GPU_LOADOP_CLEAR
            onto.clear_color = FColor(
                Float32(Int(color.red)) / 255.0,
                Float32(Int(color.green)) / 255.0,
                Float32(Int(color.blue)) / 255.0,
                1.0,
            )
        var stencil = zeroed[DepthStencilTargetInfo]()
        stencil.texture = target.stencil
        stencil.load_op = SDL_GPU_LOADOP_DONT_CARE
        stencil.store_op = SDL_GPU_STOREOP_DONT_CARE
        stencil.stencil_load_op = (
            SDL_GPU_LOADOP_CLEAR if self.clears_stencil else SDL_GPU_LOADOP_LOAD
        )
        stencil.stencil_store_op = SDL_GPU_STOREOP_STORE
        var render_pass = self.gpu.begin_render_pass(commands, onto, stencil^)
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
        var premultiplies = Optional[Bool]()
        var reference = 0
        for i in range(len(segment.draws)):
            ref draw = segment.draws[i]
            var pipeline = pipelines[first_pipeline + i]
            if pipeline != bound:
                self.gpu.bind_pipeline(render_pass, pipeline)
                bound = pipeline
                # The shader keeps the last value pushed, whatever the pipeline.
                var wanted = _premultiplies(draw.state)
                if not premultiplies or premultiplies.value() != wanted:
                    self.gpu.push_fragment_uniforms(
                        commands, Int32(1 if wanted else 0)
                    )
                    premultiplies = wanted
            # A render pass starts with a reference of 0.
            if draw.reference != reference:
                self.gpu.set_stencil_reference(render_pass, draw.reference)
                reference = draw.reference
            if draw.images:
                var images = List[TextureSamplerBinding](
                    capacity=len(draw.images)
                )
                for id in draw.images:
                    images.append(self.textures[id].binding.copy())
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
        shared.append(self.textures[ATLAS_TEXTURE].binding.copy())
        for _ in range(1 + _IMAGE_SLOTS):
            shared.append(self.textures[RAMP_TEXTURE].binding.copy())
        self.gpu.bind_fragment_samplers(render_pass, 0, shared)

    # ------------------------------------------------------------- making

    def _create_texture(mut self, upload: TextureUpload) raises:
        """Make the texture `upload` is to fill, or take a spare one."""
        var format = SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM
        if upload.format == TextureFormat.ALPHA:
            format = SDL_GPU_TEXTUREFORMAT_A8_UNORM
        elif upload.format == TextureFormat.RED:
            format = SDL_GPU_TEXTUREFORMAT_R8_UNORM
        var shape = SIMD[DType.uint32, 4](
            UInt32(upload.width), UInt32(upload.height), format, 0
        )
        var texture: _Address
        if shape in self.spare and self.spare[shape]:
            texture = self.spare[shape].pop()
        else:
            texture = _texture(
                self.gpu,
                upload.width,
                upload.height,
                format,
                SDL_GPU_TEXTUREUSAGE_SAMPLER,
            )
        self.textures[upload.texture] = _Texture(
            TextureSamplerBinding(
                texture, self.smooth if upload.smooth else self.nearest
            ),
            shape,
        )

    def _pipeline(mut self, state: DrawState) raises -> _Address:
        """The pipeline that draws with `state` onto `target`, made on first
        use."""
        var samples = self.target.value().samples
        for ref pipeline in self.pipelines:
            if pipeline.state == state and pipeline.samples == samples:
                return pipeline.handle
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
        info.multisample_state.sample_count = sample_count(samples)
        info.depth_stencil_state = _stencil(state.stencil)
        info.target_info.depth_stencil_format = self.stencil_format
        info.target_info.has_depth_stencil_target = True
        info.target_info.color_target_descriptions = Int(targets.unsafe_ptr())
        info.target_info.num_color_targets = UInt32(len(targets))
        var handle = self.gpu.create_pipeline(info)
        _ = buffers^
        _ = attributes^
        _ = targets^
        self.pipelines.append(_Pipeline(state, samples, handle))
        return handle


def _nearest_count(counts: List[Int], asked: Int) -> Int:
    """The fewest samples a pixel in `counts`, which start at 1 and rise, that
    are at least `asked`, or else the most there are."""
    for count in counts:
        if count >= asked:
            return count
    return counts[len(counts) - 1]


def _next_fewer(counts: List[Int], samples: Int) -> Int:
    """The most samples a pixel in `counts`, which start at 1 and rise, that are
    fewer than `samples`, or 1."""
    var fewer = 1
    for count in counts:
        if count < samples:
            fewer = count
    return fewer


def _release_target(gpu: GPU, target: _Target):
    gpu.release_texture(target.color)
    gpu.release_texture(target.multisampled)
    gpu.release_texture(target.stencil)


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
    # Its zeros write no channel.
    out.enable_color_write_mask = not state.stencil.paints()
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


def _stencil(use: StencilUse) -> DepthStencilState:
    """What `use` tests the stencil for and writes into it. The reference is
    each draw's own."""
    var out = zeroed[DepthStencilState]()
    if use == StencilUse.NONE:
        return out^
    var test = SDL_GPU_COMPAREOP_EQUAL
    var passed = SDL_GPU_STENCILOP_KEEP
    if use == StencilUse.RAISE:
        passed = SDL_GPU_STENCILOP_INCREMENT_AND_CLAMP
    elif use == StencilUse.LOWER:
        passed = SDL_GPU_STENCILOP_DECREMENT_AND_CLAMP
    elif use == StencilUse.TAG:
        test = SDL_GPU_COMPAREOP_NOT_EQUAL
        passed = SDL_GPU_STENCILOP_REPLACE
    elif use == StencilUse.PAINT_ONCE:
        passed = SDL_GPU_STENCILOP_INVERT
    elif use == StencilUse.CLEAR or use == StencilUse.CLEAR_MARKS:
        test = SDL_GPU_COMPAREOP_ALWAYS
        passed = SDL_GPU_STENCILOP_ZERO
    var marks = use == StencilUse.PAINT_ONCE or use == StencilUse.CLEAR_MARKS
    var both = StencilOpState(
        SDL_GPU_STENCILOP_KEEP, passed, SDL_GPU_STENCILOP_KEEP, test
    )
    out.enable_stencil_test = True
    out.compare_mask = 0xFF
    out.write_mask = PAINTED if marks else 0xFF
    out.front_stencil_state = both.copy()
    out.back_stencil_state = both^
    return out^


def _onto(target: _Target, resolves: Bool) -> ColorTargetInfo:
    """A render pass's drawing onto `target`, over the pixels it holds, which
    it keeps. A multisampled one is resolved as the pass ends if `resolves`."""
    var out = zeroed[ColorTargetInfo]()
    out.texture = target.color
    out.load_op = SDL_GPU_LOADOP_LOAD
    out.store_op = SDL_GPU_STOREOP_STORE
    if target.multisampled != 0:
        out.texture = target.multisampled
        if resolves:
            out.store_op = SDL_GPU_STOREOP_RESOLVE_AND_STORE
            out.resolve_texture = target.color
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
    gpu: GPU,
    width: Int,
    height: Int,
    format: UInt32,
    usage: UInt32,
    samples: Int = 1,
) raises -> _Address:
    """A new texture, whose texels hold nothing defined yet."""
    var info = zeroed[TextureCreateInfo]()
    info.format = format
    info.usage = usage
    info.width = UInt32(width)
    info.height = UInt32(height)
    info.layer_count_or_depth = 1
    info.num_levels = 1
    info.sample_count = sample_count(samples)
    return gpu.create_texture(info)


def _room_for(needed: Int) raises -> Int:
    """The size of a new buffer to hold `needed` bytes: a power of two, so a
    frame that grows a little each time rarely needs another, or the largest
    there is."""
    if needed > Int(UInt32.MAX):
        raise Error("the frame has more to upload than the graphics card takes")
    var size = _LEAST_BYTES
    while size < needed:
        size *= 2
    return min(size, Int(UInt32.MAX))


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


def _whole(texture: _Address, width: Int, height: Int) -> BlitRegion:
    """All `width` x `height` texels of `texture`."""
    return BlitRegion(texture, 0, 0, 0, 0, UInt32(width), UInt32(height))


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
