"""SDL's GPU API: Vulkan on Linux and Metal on macOS.

The functions `drawing` uses, found once as a device is opened, and a struct for
each one SDL takes by address, field for field as `SDL_gpu.h` declares it.
`test_gpu_bindings.mojo` checks their layouts against C's.

`drawing` must not import the window (see lib/ARCHITECTURE.md), so this module
opens SDL itself. **SDL's video subsystem must be running
when `GPU()` is constructed**, though no window has to be open.

A device, a texture, a command buffer, and the like are pointers to types only
SDL knows, so they travel as `_Address`es, 0 for none.

**What SDL reads by address is on the heap,** never a local variable. An address
passed as a plain integer tells the compiler nothing about the read, so it may
leave out the writes to a local, and SDL then reads whatever was there before.
The methods of `GPU` copy each struct to the heap for their call (`_on_heap`).
An address inside a struct, such as a list of vertex attributes, is the caller's
to keep: in a `List`, since a bare `[a, b]` is an array on the stack, and alive
past the call, with `_ = attributes^` after it.
"""

from std.ffi import _DLHandle, _Global
from std.sys import CompilationTarget, size_of
from std.time import perf_counter_ns

from create._bytes import cstr
from create._library import load_library

comptime _Address = Int
"""A pointer SDL gives out or takes, 0 for `NULL`."""

# ---------------------------------------------------------------- constants

comptime SDL_GPU_SHADERFORMAT_SPIRV: UInt32 = 2
comptime SDL_GPU_SHADERFORMAT_MSL: UInt32 = 16
comptime SDL_GPU_TEXTUREFORMAT_A8_UNORM: UInt32 = 1
comptime SDL_GPU_TEXTUREFORMAT_R8_UNORM: UInt32 = 2
comptime SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM: UInt32 = 4
comptime SDL_GPU_TEXTUREFORMAT_D24_UNORM_S8_UINT: UInt32 = 61
comptime SDL_GPU_TEXTUREFORMAT_D32_FLOAT_S8_UINT: UInt32 = 62
comptime SDL_GPU_TEXTURETYPE_2D: UInt32 = 0
comptime SDL_GPU_TEXTUREUSAGE_SAMPLER: UInt32 = 1
comptime SDL_GPU_TEXTUREUSAGE_COLOR_TARGET: UInt32 = 2
comptime SDL_GPU_TEXTUREUSAGE_DEPTH_STENCIL_TARGET: UInt32 = 4
comptime SDL_GPU_TRANSFERBUFFERUSAGE_UPLOAD: UInt32 = 0
comptime SDL_GPU_TRANSFERBUFFERUSAGE_DOWNLOAD: UInt32 = 1
comptime SDL_GPU_SHADERSTAGE_VERTEX: UInt32 = 0
comptime SDL_GPU_SHADERSTAGE_FRAGMENT: UInt32 = 1
comptime SDL_GPU_INDEXELEMENTSIZE_32BIT: UInt32 = 1
comptime SDL_GPU_BUFFERUSAGE_VERTEX: UInt32 = 1
comptime SDL_GPU_BUFFERUSAGE_INDEX: UInt32 = 2
comptime SDL_GPU_VERTEXELEMENTFORMAT_FLOAT: UInt32 = 9
comptime SDL_GPU_VERTEXELEMENTFORMAT_FLOAT2: UInt32 = 10
comptime SDL_GPU_VERTEXELEMENTFORMAT_FLOAT4: UInt32 = 12
comptime SDL_GPU_VERTEXELEMENTFORMAT_UBYTE4_NORM: UInt32 = 20
comptime SDL_GPU_LOADOP_LOAD: UInt32 = 0
comptime SDL_GPU_LOADOP_CLEAR: UInt32 = 1
comptime SDL_GPU_LOADOP_DONT_CARE: UInt32 = 2
comptime SDL_GPU_STOREOP_STORE: UInt32 = 0
comptime SDL_GPU_STOREOP_DONT_CARE: UInt32 = 1
comptime SDL_GPU_STOREOP_RESOLVE_AND_STORE: UInt32 = 3
comptime SDL_GPU_FILTER_NEAREST: UInt32 = 0
comptime SDL_GPU_FILTER_LINEAR: UInt32 = 1
comptime SDL_GPU_SAMPLERADDRESSMODE_CLAMP_TO_EDGE: UInt32 = 2
comptime SDL_GPU_BLENDFACTOR_ONE: UInt32 = 2
comptime SDL_GPU_BLENDFACTOR_DST_COLOR: UInt32 = 5
comptime SDL_GPU_BLENDFACTOR_ONE_MINUS_DST_COLOR: UInt32 = 6
comptime SDL_GPU_BLENDFACTOR_SRC_ALPHA: UInt32 = 7
comptime SDL_GPU_BLENDFACTOR_ONE_MINUS_SRC_ALPHA: UInt32 = 8
comptime SDL_GPU_BLENDOP_ADD: UInt32 = 1
comptime SDL_GPU_BLENDOP_REVERSE_SUBTRACT: UInt32 = 3
comptime SDL_GPU_COMPAREOP_EQUAL: UInt32 = 3
comptime SDL_GPU_COMPAREOP_NOT_EQUAL: UInt32 = 6
comptime SDL_GPU_COMPAREOP_ALWAYS: UInt32 = 8
comptime SDL_GPU_STENCILOP_KEEP: UInt32 = 1
comptime SDL_GPU_STENCILOP_ZERO: UInt32 = 2
comptime SDL_GPU_STENCILOP_REPLACE: UInt32 = 3
comptime SDL_GPU_STENCILOP_INCREMENT_AND_CLAMP: UInt32 = 4
comptime SDL_GPU_STENCILOP_DECREMENT_AND_CLAMP: UInt32 = 5
comptime SDL_GPU_STENCILOP_INVERT: UInt32 = 6
comptime SDL_GPU_SWAPCHAINCOMPOSITION_SDR: UInt32 = 0
comptime SDL_GPU_PRESENTMODE_VSYNC: UInt32 = 0
comptime SDL_GPU_PRESENTMODE_IMMEDIATE: UInt32 = 1
comptime SDL_GPU_PRESENTMODE_MAILBOX: UInt32 = 2
comptime SDL_WINDOW_OCCLUDED: UInt64 = 0x0000000000000004
comptime SDL_WINDOW_MINIMIZED: UInt64 = 0x0000000000000040

comptime _METAL_GIVES_UP = 900_000_000
"""The nanoseconds after which Metal has given up on finding a window something
to draw into: it does so after a second, a little less here for the clocks to
differ by."""


# ------------------------------------------------------------------ structs


@fieldwise_init
struct FColor(Copyable, Movable):
    """`SDL_FColor`: a colour, each channel from 0 to 1."""

    var r: Float32
    var g: Float32
    var b: Float32
    var a: Float32


@fieldwise_init
struct ShaderCreateInfo(Copyable, Movable):
    """`SDL_GPUShaderCreateInfo`: a compiled shader, and how many of each resource it takes.
    """

    var code_size: Int
    var code: _Address
    var entrypoint: _Address
    var format: UInt32
    var stage: UInt32
    var num_samplers: UInt32
    var num_storage_textures: UInt32
    var num_storage_buffers: UInt32
    var num_uniform_buffers: UInt32
    var props: UInt32


@fieldwise_init
struct TextureCreateInfo(Copyable, Movable):
    """`SDL_GPUTextureCreateInfo`: a new texture's size, format, and uses."""

    var type: UInt32
    var format: UInt32
    var usage: UInt32
    var width: UInt32
    var height: UInt32
    var layer_count_or_depth: UInt32
    var num_levels: UInt32
    var sample_count: UInt32
    var props: UInt32


@fieldwise_init
struct SamplerCreateInfo(Copyable, Movable):
    """`SDL_GPUSamplerCreateInfo`: how a texture is read."""

    var min_filter: UInt32
    var mag_filter: UInt32
    var mipmap_mode: UInt32
    var address_mode_u: UInt32
    var address_mode_v: UInt32
    var address_mode_w: UInt32
    var mip_lod_bias: Float32
    var max_anisotropy: Float32
    var compare_op: UInt32
    var min_lod: Float32
    var max_lod: Float32
    var enable_anisotropy: Bool
    var enable_compare: Bool
    var padding1: UInt8
    var padding2: UInt8
    var props: UInt32


@fieldwise_init
struct BufferCreateInfo(Copyable, Movable):
    """`SDL_GPUBufferCreateInfo`: a new vertex or index buffer."""

    var usage: UInt32
    var size: UInt32
    var props: UInt32


@fieldwise_init
struct TransferBufferCreateInfo(Copyable, Movable):
    """`SDL_GPUTransferBufferCreateInfo`: a new buffer for moving bytes to or from the graphics card.
    """

    var usage: UInt32
    var size: UInt32
    var props: UInt32


@fieldwise_init
struct TextureTransferInfo(Copyable, Movable):
    """`SDL_GPUTextureTransferInfo`: where a texture's pixels are in a transfer buffer.
    """

    var transfer_buffer: _Address
    var offset: UInt32
    var pixels_per_row: UInt32
    var rows_per_layer: UInt32


@fieldwise_init
struct TextureRegion(Copyable, Movable):
    """`SDL_GPUTextureRegion`: a part of a texture."""

    var texture: _Address
    var mip_level: UInt32
    var layer: UInt32
    var x: UInt32
    var y: UInt32
    var z: UInt32
    var w: UInt32
    var h: UInt32
    var d: UInt32


@fieldwise_init
struct TransferBufferLocation(Copyable, Movable):
    """`SDL_GPUTransferBufferLocation`: a place in a transfer buffer."""

    var transfer_buffer: _Address
    var offset: UInt32


@fieldwise_init
struct BufferRegion(Copyable, Movable):
    """`SDL_GPUBufferRegion`: a part of a buffer."""

    var buffer: _Address
    var offset: UInt32
    var size: UInt32


@fieldwise_init
struct VertexBufferDescription(Copyable, Movable):
    """`SDL_GPUVertexBufferDescription`: the size of a vertex in a buffer."""

    var slot: UInt32
    var pitch: UInt32
    var input_rate: UInt32
    var instance_step_rate: UInt32


@fieldwise_init
struct VertexAttribute(Copyable, Movable):
    """`SDL_GPUVertexAttribute`: where in a vertex a shader input is."""

    var location: UInt32
    var buffer_slot: UInt32
    var format: UInt32
    var offset: UInt32


@fieldwise_init
struct VertexInputState(Copyable, Movable):
    """`SDL_GPUVertexInputState`: a pipeline's vertices."""

    var vertex_buffer_descriptions: _Address
    var num_vertex_buffers: UInt32
    var vertex_attributes: _Address
    var num_vertex_attributes: UInt32


@fieldwise_init
struct RasterizerState(Copyable, Movable):
    """`SDL_GPURasterizerState`: how a pipeline fills its triangles."""

    var fill_mode: UInt32
    var cull_mode: UInt32
    var front_face: UInt32
    var depth_bias_constant_factor: Float32
    var depth_bias_clamp: Float32
    var depth_bias_slope_factor: Float32
    var enable_depth_bias: Bool
    var enable_depth_clip: Bool
    var padding1: UInt8
    var padding2: UInt8


@fieldwise_init
struct MultisampleState(Copyable, Movable):
    """`SDL_GPUMultisampleState`: a pipeline's samples a pixel."""

    var sample_count: UInt32
    var sample_mask: UInt32
    var enable_mask: Bool
    var enable_alpha_to_coverage: Bool
    var padding2: UInt8
    var padding3: UInt8


@fieldwise_init
struct StencilOpState(Copyable, Movable):
    """`SDL_GPUStencilOpState`: what a pipeline tests the stencil for, and what it does to it.
    """

    var fail_op: UInt32
    var pass_op: UInt32
    var depth_fail_op: UInt32
    var compare_op: UInt32


@fieldwise_init
struct DepthStencilState(Copyable, Movable):
    """`SDL_GPUDepthStencilState`: a pipeline's use of the depth and the stencil.
    """

    var compare_op: UInt32
    var back_stencil_state: StencilOpState
    var front_stencil_state: StencilOpState
    var compare_mask: UInt8
    var write_mask: UInt8
    var enable_depth_test: Bool
    var enable_depth_write: Bool
    var enable_stencil_test: Bool
    var padding1: UInt8
    var padding2: UInt8
    var padding3: UInt8


@fieldwise_init
struct ColorTargetBlendState(Copyable, Movable):
    """`SDL_GPUColorTargetBlendState`: how a pipeline's colours combine with the target's.
    """

    var src_color_blendfactor: UInt32
    var dst_color_blendfactor: UInt32
    var color_blend_op: UInt32
    var src_alpha_blendfactor: UInt32
    var dst_alpha_blendfactor: UInt32
    var alpha_blend_op: UInt32
    var color_write_mask: UInt8
    var enable_blend: Bool
    var enable_color_write_mask: Bool
    var padding1: UInt8
    var padding2: UInt8


@fieldwise_init
struct ColorTargetDescription(Copyable, Movable):
    """`SDL_GPUColorTargetDescription`: the format a pipeline draws to, and its blending.
    """

    var format: UInt32
    var blend_state: ColorTargetBlendState


@fieldwise_init
struct GraphicsPipelineTargetInfo(Copyable, Movable):
    """`SDL_GPUGraphicsPipelineTargetInfo`: what a pipeline draws to."""

    var color_target_descriptions: _Address
    var num_color_targets: UInt32
    var depth_stencil_format: UInt32
    var has_depth_stencil_target: Bool
    var padding1: UInt8
    var padding2: UInt8
    var padding3: UInt8


@fieldwise_init
struct GraphicsPipelineCreateInfo(Copyable, Movable):
    """`SDL_GPUGraphicsPipelineCreateInfo`: a new pipeline."""

    var vertex_shader: _Address
    var fragment_shader: _Address
    var vertex_input_state: VertexInputState
    var primitive_type: UInt32
    var rasterizer_state: RasterizerState
    var multisample_state: MultisampleState
    var depth_stencil_state: DepthStencilState
    var target_info: GraphicsPipelineTargetInfo
    var props: UInt32


@fieldwise_init
struct ColorTargetInfo(Copyable, Movable):
    """`SDL_GPUColorTargetInfo`: a render pass's colour target."""

    var texture: _Address
    var mip_level: UInt32
    var layer_or_depth_plane: UInt32
    var clear_color: FColor
    var load_op: UInt32
    var store_op: UInt32
    var resolve_texture: _Address
    var resolve_mip_level: UInt32
    var resolve_layer: UInt32
    var cycle: Bool
    var cycle_resolve_texture: Bool
    var padding1: UInt8
    var padding2: UInt8


@fieldwise_init
struct DepthStencilTargetInfo(Copyable, Movable):
    """`SDL_GPUDepthStencilTargetInfo`: a render pass's depth and stencil target.
    """

    var texture: _Address
    var clear_depth: Float32
    var load_op: UInt32
    var store_op: UInt32
    var stencil_load_op: UInt32
    var stencil_store_op: UInt32
    var cycle: Bool
    var clear_stencil: UInt8
    var mip_level: UInt8
    var layer: UInt8


@fieldwise_init
struct BlitRegion(Copyable, Movable):
    """`SDL_GPUBlitRegion`: a part of a texture to copy from or to."""

    var texture: _Address
    var mip_level: UInt32
    var layer_or_depth_plane: UInt32
    var x: UInt32
    var y: UInt32
    var w: UInt32
    var h: UInt32


@fieldwise_init
struct BlitInfo(Copyable, Movable):
    """`SDL_GPUBlitInfo`: a copy between textures, scaled when their sizes differ.
    """

    var source: BlitRegion
    var destination: BlitRegion
    var load_op: UInt32
    var clear_color: FColor
    var flip_mode: UInt32
    var filter: UInt32
    var cycle: Bool
    var padding1: UInt8
    var padding2: UInt8
    var padding3: UInt8


@fieldwise_init
struct BufferBinding(Copyable, Movable):
    """`SDL_GPUBufferBinding`: a buffer, from an offset on, to draw from."""

    var buffer: _Address
    var offset: UInt32


@fieldwise_init
struct TextureSamplerBinding(Copyable, Movable):
    """`SDL_GPUTextureSamplerBinding`: a texture, and how it is read."""

    var texture: _Address
    var sampler: _Address


def zeroed[T: Copyable]() -> T:
    """A `T` with every byte 0, for one of the structs above: what SDL takes
    as the default for a field left alone."""
    var bytes = List[UInt8](length=size_of[T](), fill=0)
    var value = bytes.unsafe_ptr().unsafe_bitcast[T]()[].copy()
    _ = bytes^
    return value^


def _on_heap[T: Copyable & Deinitable](value: T) -> List[T]:
    """`value` where SDL can read it by address, for as long as the list
    lives."""
    return List[T](length=1, fill=value)


# ---------------------------------------------------- entry-point signatures

comptime _GetError = def() thin abi("C") -> _Address
comptime _GetDeviceProperties = def(_Address) thin abi("C") -> UInt32
comptime _GetStringProperty = def(UInt32, _Address, _Address) thin abi(
    "C"
) -> _Address
comptime _Create = def(_Address, _Address) thin abi("C") -> _Address
comptime _Pair = def(_Address, _Address) thin abi("C") -> None
comptime _SupportsFormat = def(_Address, UInt32, UInt32, UInt32) thin abi(
    "C"
) -> Bool
comptime _SupportsSampleCount = def(_Address, UInt32, UInt32) thin abi(
    "C"
) -> Bool
comptime _Map = def(_Address, _Address, Bool) thin abi("C") -> _Address
comptime _Give = def(_Address) thin abi("C") -> _Address
comptime _Finish = def(_Address) thin abi("C") -> Bool
comptime _WaitForFences = def(_Address, Bool, _Address, UInt32) thin abi(
    "C"
) -> Bool
comptime _ClaimWindow = def(_Address, _Address) thin abi("C") -> Bool
comptime _SupportsPresentMode = def(_Address, _Address, UInt32) thin abi(
    "C"
) -> Bool
comptime _GetWindowFlags = def(_Address) thin abi("C") -> UInt64
comptime _SetSwapchainParameters = def(
    _Address, _Address, UInt32, UInt32
) thin abi("C") -> Bool
comptime _AcquireWindowTexture = def(
    _Address, _Address, _Address, _Address, _Address
) thin abi("C") -> Bool
comptime _End = def(_Address) thin abi("C") -> None
comptime _UploadToTexture = def(_Address, _Address, _Address, Bool) thin abi(
    "C"
) -> None
comptime _UploadToBuffer = def(_Address, _Address, _Address, Bool) thin abi(
    "C"
) -> None
comptime _DownloadFromTexture = def(_Address, _Address, _Address) thin abi(
    "C"
) -> None
comptime _BeginRenderPass = def(_Address, _Address, UInt32, _Address) thin abi(
    "C"
) -> _Address
comptime _SetStencilReference = def(_Address, UInt8) thin abi("C") -> None
comptime _BindSlots = def(_Address, UInt32, _Address, UInt32) thin abi(
    "C"
) -> None
comptime _BindIndexBuffer = def(_Address, _Address, UInt32) thin abi(
    "C"
) -> None
comptime _DrawIndexed = def(
    _Address, UInt32, UInt32, UInt32, Int32, UInt32
) thin abi("C") -> None


def _bind[T: TrivialRegisterPassable](lib: _DLHandle, name: String) raises -> T:
    """The SDL function `name`, as its C signature `T`."""
    if not lib.check_symbol(name):
        raise Error("SDL has no " + name + ": Create needs SDL 3.4.22 or later")
    return lib.get_function[T](name)


def is_software_renderer(renderer: String) -> Bool:
    """Whether `renderer`, a graphics device's name, is a driver that draws on
    the CPU. A layer over another driver, such as Mesa's zink, puts that
    driver's name inside its own, so the names are looked for anywhere."""
    var name = renderer.lower()
    var software: List[String] = [
        "llvmpipe",  # Mesa's, on a Linux machine without a graphics card
        "softpipe",  # Mesa's older one
        "software rasterizer",  # Mesa's oldest
        "swiftshader",  # Google's
        "microsoft basic render driver",  # WSL's, without a graphics card
        "apple software renderer",
    ]
    for known in software:
        if known in name:
            return True
    return False


struct GPU(Movable):
    """A graphics device opened through SDL, and the functions that draw with
    it.

    What a device makes is released through it, and the device is closed as
    this is destroyed: release everything first.
    """

    var _lib: _DLHandle
    """SDL, kept alive for the life of the table."""
    var device: _Address
    """The `SDL_GPUDevice`."""
    var _get_error: _GetError
    var _get_device_properties: _GetDeviceProperties
    var _get_string_property: _GetStringProperty
    var _create_shader: _Create
    var _create_pipeline: _Create
    var _create_sampler: _Create
    var _create_texture: _Create
    var _create_buffer: _Create
    var _create_transfer_buffer: _Create
    var _release_shader: _Pair
    var _release_pipeline: _Pair
    var _release_sampler: _Pair
    var _release_texture: _Pair
    var _release_buffer: _Pair
    var _release_transfer_buffer: _Pair
    var _supports_format: _SupportsFormat
    var _supports_sample_count: _SupportsSampleCount
    var _map: _Map
    var _unmap: _Pair
    var _acquire_commands: _Give
    var _submit: _Finish
    var _submit_with_fence: _Give
    var _wait_for_fences: _WaitForFences
    var _release_fence: _Pair
    var _wait_for_idle: _Finish
    var _claim_window: _ClaimWindow
    var _release_window: _Pair
    var _supports_present_mode: _SupportsPresentMode
    var _set_swapchain_parameters: _SetSwapchainParameters
    var _get_window_flags: _GetWindowFlags
    var _wait_for_window: _ClaimWindow
    var _acquire_window_texture: _AcquireWindowTexture
    var begin_copy_pass: _Give
    var end_copy_pass: _End
    var _upload_to_texture: _UploadToTexture
    var _upload_to_buffer: _UploadToBuffer
    var _download_from_texture: _DownloadFromTexture
    var _blit_texture: _Pair
    var _begin_render_pass: _BeginRenderPass
    var end_render_pass: _End
    var bind_pipeline: _Pair
    var _set_stencil_reference: _SetStencilReference
    var _bind_vertex_buffers: _BindSlots
    var _bind_index_buffer: _BindIndexBuffer
    var _bind_fragment_samplers: _BindSlots
    var _push_vertex_uniforms: _BindSlots
    var _push_fragment_uniforms: _BindSlots
    var _draw_indexed: _DrawIndexed

    def __init__(out self) raises:
        """Open the graphics card, or a driver that draws on the CPU when
        there is none (`is_software_renderer` tells them apart by `name`).
        Raises when there is neither. SDL's video subsystem must be
        running."""
        var lib = load_library("libSDL3", 0)
        self._get_error = _bind[_GetError](lib, "SDL_GetError")
        self._get_device_properties = _bind[_GetDeviceProperties](
            lib, "SDL_GetGPUDeviceProperties"
        )
        self._get_string_property = _bind[_GetStringProperty](
            lib, "SDL_GetStringProperty"
        )
        self._create_shader = _bind[_Create](lib, "SDL_CreateGPUShader")
        self._create_pipeline = _bind[_Create](
            lib, "SDL_CreateGPUGraphicsPipeline"
        )
        self._create_sampler = _bind[_Create](lib, "SDL_CreateGPUSampler")
        self._create_texture = _bind[_Create](lib, "SDL_CreateGPUTexture")
        self._create_buffer = _bind[_Create](lib, "SDL_CreateGPUBuffer")
        self._create_transfer_buffer = _bind[_Create](
            lib, "SDL_CreateGPUTransferBuffer"
        )
        self._release_shader = _bind[_Pair](lib, "SDL_ReleaseGPUShader")
        self._release_pipeline = _bind[_Pair](
            lib, "SDL_ReleaseGPUGraphicsPipeline"
        )
        self._release_sampler = _bind[_Pair](lib, "SDL_ReleaseGPUSampler")
        self._release_texture = _bind[_Pair](lib, "SDL_ReleaseGPUTexture")
        self._release_buffer = _bind[_Pair](lib, "SDL_ReleaseGPUBuffer")
        self._release_transfer_buffer = _bind[_Pair](
            lib, "SDL_ReleaseGPUTransferBuffer"
        )
        self._supports_format = _bind[_SupportsFormat](
            lib, "SDL_GPUTextureSupportsFormat"
        )
        self._supports_sample_count = _bind[_SupportsSampleCount](
            lib, "SDL_GPUTextureSupportsSampleCount"
        )
        self._map = _bind[_Map](lib, "SDL_MapGPUTransferBuffer")
        self._unmap = _bind[_Pair](lib, "SDL_UnmapGPUTransferBuffer")
        self._acquire_commands = _bind[_Give](
            lib, "SDL_AcquireGPUCommandBuffer"
        )
        self._submit = _bind[_Finish](lib, "SDL_SubmitGPUCommandBuffer")
        self._submit_with_fence = _bind[_Give](
            lib, "SDL_SubmitGPUCommandBufferAndAcquireFence"
        )
        self._wait_for_fences = _bind[_WaitForFences](
            lib, "SDL_WaitForGPUFences"
        )
        self._release_fence = _bind[_Pair](lib, "SDL_ReleaseGPUFence")
        self._wait_for_idle = _bind[_Finish](lib, "SDL_WaitForGPUIdle")
        self._claim_window = _bind[_ClaimWindow](
            lib, "SDL_ClaimWindowForGPUDevice"
        )
        self._release_window = _bind[_Pair](
            lib, "SDL_ReleaseWindowFromGPUDevice"
        )
        self._supports_present_mode = _bind[_SupportsPresentMode](
            lib, "SDL_WindowSupportsGPUPresentMode"
        )
        self._set_swapchain_parameters = _bind[_SetSwapchainParameters](
            lib, "SDL_SetGPUSwapchainParameters"
        )
        self._get_window_flags = _bind[_GetWindowFlags](
            lib, "SDL_GetWindowFlags"
        )
        self._wait_for_window = _bind[_ClaimWindow](
            lib, "SDL_WaitForGPUSwapchain"
        )
        self._acquire_window_texture = _bind[_AcquireWindowTexture](
            lib, "SDL_WaitAndAcquireGPUSwapchainTexture"
        )
        self.begin_copy_pass = _bind[_Give](lib, "SDL_BeginGPUCopyPass")
        self.end_copy_pass = _bind[_End](lib, "SDL_EndGPUCopyPass")
        self._upload_to_texture = _bind[_UploadToTexture](
            lib, "SDL_UploadToGPUTexture"
        )
        self._upload_to_buffer = _bind[_UploadToBuffer](
            lib, "SDL_UploadToGPUBuffer"
        )
        self._download_from_texture = _bind[_DownloadFromTexture](
            lib, "SDL_DownloadFromGPUTexture"
        )
        self._blit_texture = _bind[_Pair](lib, "SDL_BlitGPUTexture")
        self._begin_render_pass = _bind[_BeginRenderPass](
            lib, "SDL_BeginGPURenderPass"
        )
        self.end_render_pass = _bind[_End](lib, "SDL_EndGPURenderPass")
        self.bind_pipeline = _bind[_Pair](lib, "SDL_BindGPUGraphicsPipeline")
        self._set_stencil_reference = _bind[_SetStencilReference](
            lib, "SDL_SetGPUStencilReference"
        )
        self._bind_vertex_buffers = _bind[_BindSlots](
            lib, "SDL_BindGPUVertexBuffers"
        )
        self._bind_index_buffer = _bind[_BindIndexBuffer](
            lib, "SDL_BindGPUIndexBuffer"
        )
        self._bind_fragment_samplers = _bind[_BindSlots](
            lib, "SDL_BindGPUFragmentSamplers"
        )
        self._push_vertex_uniforms = _bind[_BindSlots](
            lib, "SDL_PushGPUVertexUniformData"
        )
        self._push_fragment_uniforms = _bind[_BindSlots](
            lib, "SDL_PushGPUFragmentUniformData"
        )
        self._draw_indexed = _bind[_DrawIndexed](
            lib, "SDL_DrawGPUIndexedPrimitives"
        )
        # PROTOTYPE: every `GPU` alive shares one device, the last to go
        # closing it: windows on devices of their own crash on teardown.
        ref shared = _SHARED.get_or_create_ptr()[]
        if shared.count == 0:
            shared.device = _open_device(lib)
        self.device = shared.device
        if self.device != 0:
            shared.count += 1
        self._lib = lib^
        if self.device == 0:
            raise Error(_no_device(self.error()))

    def __deinit__(deinit self):
        # SDL drops what the device still has to do, so nothing waits here.
        try:
            ref shared = _SHARED.get_or_create_ptr()[]
            if self.device != 0:
                shared.count -= 1
                if shared.count == 0:
                    self._lib.call["SDL_DestroyGPUDevice"](self.device)
        except:
            pass  # unreachable: `__init__` made the global

    def error(self) -> String:
        """SDL's account of the last call that failed."""
        return _string_at(self._get_error())

    def name(self) -> String:
        """What draws, such as the graphics card's name."""
        var properties = self._get_device_properties(self.device)
        var key = cstr("SDL.gpu.device.name")
        var none = cstr("")
        var name = _string_at(
            self._get_string_property(
                properties, Int(key.unsafe_ptr()), Int(none.unsafe_ptr())
            )
        )
        _ = key^
        _ = none^
        return name

    def _made(self, handle: _Address, what: StaticString) raises -> _Address:
        """`handle`, unless SDL couldn't make it."""
        if handle == 0:
            raise Error(
                "the graphics card can't make a ", what, ": ", self.error()
            )
        return handle

    # ------------------------------------------------------------- making

    def create_shader(
        self,
        code: List[UInt8],
        format: UInt32,
        stage: UInt32,
        samplers: Int,
        uniform_buffers: Int,
    ) raises -> _Address:
        """A shader from `code`, SPIR-V or Metal source as `format` says,
        with no NUL at the end of either."""
        # spirv-cross names a Metal shader's entry point `main0`, since
        # Metal keeps `main` for itself.
        var entry = cstr(
            "main0" if format == SDL_GPU_SHADERFORMAT_MSL else "main"
        )
        # SDL is told the length without the NUL, but may read source as a C
        # string.
        var ended = code.copy()
        ended.append(0)
        var info = zeroed[ShaderCreateInfo]()
        info.code_size = len(code)
        info.code = Int(ended.unsafe_ptr())
        info.entrypoint = Int(entry.unsafe_ptr())
        info.format = format
        info.stage = stage
        info.num_samplers = UInt32(samplers)
        info.num_uniform_buffers = UInt32(uniform_buffers)
        var info_held = _on_heap(info)
        var shader = self._create_shader(
            self.device, Int(info_held.unsafe_ptr())
        )
        _ = info_held^
        _ = ended^
        _ = entry^
        return self._made(shader, "shader")

    def create_pipeline(
        self, info: GraphicsPipelineCreateInfo
    ) raises -> _Address:
        var info_held = _on_heap(info)
        var made = self._create_pipeline(
            self.device, Int(info_held.unsafe_ptr())
        )
        _ = info_held^
        return self._made(made, "pipeline")

    def create_sampler(self, info: SamplerCreateInfo) raises -> _Address:
        var info_held = _on_heap(info)
        var made = self._create_sampler(
            self.device, Int(info_held.unsafe_ptr())
        )
        _ = info_held^
        return self._made(made, "sampler")

    def create_texture(self, info: TextureCreateInfo) raises -> _Address:
        var info_held = _on_heap(info)
        var made = self._create_texture(
            self.device, Int(info_held.unsafe_ptr())
        )
        _ = info_held^
        return self._made(made, "texture")

    def create_buffer(self, info: BufferCreateInfo) raises -> _Address:
        var info_held = _on_heap(info)
        var made = self._create_buffer(self.device, Int(info_held.unsafe_ptr()))
        _ = info_held^
        return self._made(made, "buffer")

    def create_transfer_buffer(
        self, info: TransferBufferCreateInfo
    ) raises -> _Address:
        var info_held = _on_heap(info)
        var made = self._create_transfer_buffer(
            self.device, Int(info_held.unsafe_ptr())
        )
        _ = info_held^
        return self._made(made, "transfer buffer")

    def release_shader(self, shader: _Address):
        self._release_shader(self.device, shader)

    def release_pipeline(self, pipeline: _Address):
        self._release_pipeline(self.device, pipeline)

    def release_sampler(self, sampler: _Address):
        self._release_sampler(self.device, sampler)

    def release_texture(self, texture: _Address):
        self._release_texture(self.device, texture)

    def release_buffer(self, buffer: _Address):
        self._release_buffer(self.device, buffer)

    def release_transfer_buffer(self, transfer_buffer: _Address):
        self._release_transfer_buffer(self.device, transfer_buffer)

    def release_fence(self, fence: _Address):
        self._release_fence(self.device, fence)

    def supports_format(self, format: UInt32, usage: UInt32) -> Bool:
        """Whether a flat texture may have `format` and be used as `usage`."""
        return self._supports_format(
            self.device, format, SDL_GPU_TEXTURETYPE_2D, usage
        )

    def supports_samples(self, format: UInt32, samples: Int) -> Bool:
        """Whether a target of `format` may have `samples` samples a pixel: 1,
        2, 4, or 8."""
        return self._supports_sample_count(
            self.device, format, sample_count(samples)
        )

    # ------------------------------------------------------------- moving bytes

    def map(self, transfer_buffer: _Address, cycle: Bool) raises -> _Address:
        """The address of `transfer_buffer`'s bytes, until `unmap`. With
        `cycle`, a buffer the graphics card is still reading is swapped for
        another rather than written over."""
        return self._made(
            self._map(self.device, transfer_buffer, cycle), "transfer mapping"
        )

    def unmap(self, transfer_buffer: _Address):
        self._unmap(self.device, transfer_buffer)

    def upload_to_texture(
        self,
        copy_pass: _Address,
        source: TextureTransferInfo,
        destination: TextureRegion,
        cycle: Bool,
    ):
        var source_held = _on_heap(source)
        var destination_held = _on_heap(destination)
        self._upload_to_texture(
            copy_pass,
            Int(source_held.unsafe_ptr()),
            Int(destination_held.unsafe_ptr()),
            cycle,
        )
        _ = source_held^
        _ = destination_held^

    def upload_to_buffer(
        self,
        copy_pass: _Address,
        source: TransferBufferLocation,
        destination: BufferRegion,
        cycle: Bool,
    ):
        var source_held = _on_heap(source)
        var destination_held = _on_heap(destination)
        self._upload_to_buffer(
            copy_pass,
            Int(source_held.unsafe_ptr()),
            Int(destination_held.unsafe_ptr()),
            cycle,
        )
        _ = source_held^
        _ = destination_held^

    def download_from_texture(
        self,
        copy_pass: _Address,
        source: TextureRegion,
        destination: TextureTransferInfo,
    ):
        """Copy a texture's pixels into a transfer buffer, whose bytes are
        there once the commands' fence has passed (`submit_and_wait`)."""
        var source_held = _on_heap(source)
        var destination_held = _on_heap(destination)
        self._download_from_texture(
            copy_pass,
            Int(source_held.unsafe_ptr()),
            Int(destination_held.unsafe_ptr()),
        )
        _ = source_held^
        _ = destination_held^

    def blit_texture(self, commands: _Address, info: BlitInfo):
        var info_held = _on_heap(info)
        self._blit_texture(commands, Int(info_held.unsafe_ptr()))
        _ = info_held^

    # ------------------------------------------------------------- commands

    def acquire_commands(self) raises -> _Address:
        """A command buffer, which must be submitted."""
        return self._made(self._acquire_commands(self.device), "command buffer")

    def submit(self, commands: _Address) raises:
        if not self._submit(commands):
            raise Error(self._refused())

    def submit_and_wait(self, commands: _Address) raises:
        """Submit `commands`, and return once the graphics card has carried
        them out."""
        var fence = self._submit_with_fence(commands)
        if fence == 0:
            raise Error(self._refused())
        var fences = _on_heap(fence)
        var waited = self._wait_for_fences(
            self.device, True, Int(fences.unsafe_ptr()), 1
        )
        _ = fences^
        self.release_fence(fence)
        if not waited:
            raise Error(self._refused())

    def wait_for_idle(self):
        """Return once the graphics card has carried out everything
        submitted."""
        _ = self._wait_for_idle(self.device)

    def _refused(self) -> String:
        return "the graphics card can't carry out the frame: " + self.error()

    # ------------------------------------------------------------- windows

    def claim_window(self, window: _Address) raises:
        """Make the device draw what `window`, an `SDL_Window`, shows, until
        `release_window`. Raises when it can't."""
        if not self._claim_window(self.device, window):
            raise Error(
                "the graphics card can't show frames in the window: "
                + self.error()
            )

    def release_window(self, window: _Address):
        self._release_window(self.device, window)

    def set_present_mode(self, window: _Address, mode: UInt32) -> Bool:
        """Show frames in `window` by `mode`. False when the device can't, and
        the mode is whatever it was."""
        return self._supports_present_mode(
            self.device, window, mode
        ) and self._set_swapchain_parameters(
            self.device, window, SDL_GPU_SWAPCHAINCOMPOSITION_SDR, mode
        )

    def acquire_window_texture(
        self, commands: _Address, window: _Address
    ) raises -> Tuple[_Address, Int, Int]:
        """The texture that `window` shows next, once `commands` is submitted,
        with its width and height. It waits until the window can take another
        frame. The texture is 0 when the window takes none now, such as while it
        is minimised or hidden; `commands` must be submitted either way.

        On macOS, SDL gives out a texture even when Metal had nothing to draw
        into, and drawing to that one shows nothing. Metal has nothing while the
        window is out of sight, so SDL isn't asked then. Otherwise Metal waits
        for a second before it gives up, and the wait is what tells."""
        comptime if CompilationTarget.is_macos():
            if is_out_of_sight(self._get_window_flags(window)):
                return (0, 0, 0)
            # Left to the call below, the wait for the frames the graphics card
            # is still drawing would count as Metal's.
            if not self._wait_for_window(self.device, window):
                var reason = self._refused()
                _ = self._submit(commands)
                raise Error(reason)
        var start = Int(perf_counter_ns())
        var texture = List[_Address](length=1, fill=0)
        var size = List[UInt32](length=2, fill=0)
        var acquired = self._acquire_window_texture(
            commands,
            window,
            Int(texture.unsafe_ptr()),
            Int(size.unsafe_ptr()),
            Int(size.unsafe_ptr()) + 4,
        )
        if not acquired:
            var reason = self._refused()
            _ = self._submit(commands)
            raise Error(reason)
        comptime if CompilationTarget.is_macos():
            if Int(perf_counter_ns()) - start >= _METAL_GIVES_UP:
                return (0, 0, 0)
        return (texture[0], Int(size[0]), Int(size[1]))

    # ------------------------------------------------------------- drawing

    def begin_render_pass(
        self,
        commands: _Address,
        color: ColorTargetInfo,
        depth_stencil: Optional[DepthStencilTargetInfo] = None,
    ) -> _Address:
        """A render pass onto `color`, and `depth_stencil` when given."""
        var color_held = _on_heap(color)
        var depth_stencil_held = List[DepthStencilTargetInfo]()
        var address = 0
        if depth_stencil:
            depth_stencil_held.append(depth_stencil.value().copy())
            address = Int(depth_stencil_held.unsafe_ptr())
        var render_pass = self._begin_render_pass(
            commands, Int(color_held.unsafe_ptr()), 1, address
        )
        _ = color_held^
        _ = depth_stencil_held^
        return render_pass

    def set_stencil_reference(self, render_pass: _Address, reference: Int):
        self._set_stencil_reference(render_pass, UInt8(reference))

    def bind_vertex_buffer(self, render_pass: _Address, binding: BufferBinding):
        """Draw from `binding`'s vertices, slot 0's."""
        var binding_held = _on_heap(binding)
        self._bind_vertex_buffers(
            render_pass, 0, Int(binding_held.unsafe_ptr()), 1
        )
        _ = binding_held^

    def bind_index_buffer(self, render_pass: _Address, binding: BufferBinding):
        """Draw by `binding`'s indices, 32 bits each."""
        var binding_held = _on_heap(binding)
        self._bind_index_buffer(
            render_pass,
            Int(binding_held.unsafe_ptr()),
            SDL_GPU_INDEXELEMENTSIZE_32BIT,
        )
        _ = binding_held^

    def bind_fragment_samplers(
        self,
        render_pass: _Address,
        first: Int,
        bindings: List[TextureSamplerBinding],
    ):
        """Put `bindings` on the fragment shader's textures from `first`
        on."""
        self._bind_fragment_samplers(
            render_pass,
            UInt32(first),
            Int(bindings.unsafe_ptr()),
            UInt32(len(bindings)),
        )

    def push_vertex_uniforms[
        T: Copyable & Deinitable
    ](self, commands: _Address, value: T):
        """Set the vertex shader's uniform block to `value`, for the draws
        that follow."""
        var value_held = _on_heap(value)
        self._push_vertex_uniforms(
            commands, 0, Int(value_held.unsafe_ptr()), UInt32(size_of[T]())
        )
        _ = value_held^

    def push_fragment_uniforms[
        T: Copyable & Deinitable
    ](self, commands: _Address, value: T):
        """Set the fragment shader's uniform block to `value`, for the draws
        that follow."""
        var value_held = _on_heap(value)
        self._push_fragment_uniforms(
            commands, 0, Int(value_held.unsafe_ptr()), UInt32(size_of[T]())
        )
        _ = value_held^

    def draw_indexed(self, render_pass: _Address, first: Int, count: Int):
        """Draw the triangles of `count` indices from `first` on."""
        self._draw_indexed(render_pass, UInt32(count), 1, UInt32(first), 0, 0)


def is_out_of_sight(window_flags: UInt64) -> Bool:
    """Whether a window with these `SDL_WindowFlags` is minimised, or wholly
    covered or on another workspace."""
    return (window_flags & (SDL_WINDOW_MINIMIZED | SDL_WINDOW_OCCLUDED)) != 0


def sample_count(samples: Int) -> UInt32:
    """`SDL_GPUSampleCount` for `samples` samples a pixel: 1, 2, 4, or 8."""
    var count: UInt32 = 0
    while (1 << Int(count)) < samples:
        count += 1
    return count


struct _SharedDevice(Movable):
    var device: _Address
    var count: Int

    def __init__(out self):
        self.device = 0
        self.count = 0


def _new_shared_device() -> _SharedDevice:
    return _SharedDevice()


comptime _SHARED = _Global["create_gpu_device", _new_shared_device]


def _open_device(lib: _DLHandle) -> _Address:
    """The graphics card, or 0 when SDL finds none it can use."""
    var properties = lib.call["SDL_CreateProperties", UInt32]()
    var set: List[Tuple[String, Bool]] = [
        ("SDL.gpu.device.create.shaders.spirv", True),
        ("SDL.gpu.device.create.shaders.msl", True),
        # Both are on unless turned off: Vulkan's validation layers, and a line
        # about the graphics card in the program's output.
        ("SDL.gpu.device.create.debugmode", False),
        ("SDL.gpu.device.create.verbose", False),
        # Nothing here uses these, and SDL refuses a card without the ones that
        # are asked for.
        ("SDL.gpu.device.create.feature.clip_distance", False),
        ("SDL.gpu.device.create.feature.depth_clamping", False),
        ("SDL.gpu.device.create.feature.indirect_draw_first_instance", False),
        ("SDL.gpu.device.create.feature.anisotropy", False),
    ]
    for ref property in set:
        var name = cstr(property[0])
        _ = lib.call["SDL_SetBooleanProperty", Bool](
            properties, name.unsafe_ptr(), property[1]
        )
        _ = name^
    var device = lib.call["SDL_CreateGPUDeviceWithProperties", _Address](
        properties
    )
    lib.call["SDL_DestroyProperties"](properties)
    return device


def _no_device(reason: String) -> String:
    """What to say when there is no graphics device, and SDL's `reason`."""
    var message = String("no graphics card Create can draw with (", reason, ")")
    comptime if CompilationTarget.is_linux():
        message += (
            ". It needs a Vulkan driver: install mesa-vulkan-drivers, or your"
            " graphics card's own"
        )
    return message + ". RenderBackend.CPU draws without one"


def _string_at(address: _Address) -> String:
    """A copy of the C string at `address`, empty for none."""
    if address == 0:
        return ""
    return String(
        unsafe_from_utf8_ptr=Pointer[UInt8, MutUntrackedOrigin](
            unsafe_from_address=address
        )
    )
