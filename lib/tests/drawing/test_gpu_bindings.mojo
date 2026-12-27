"""SDL's GPU API as `_gpu.mojo` binds it.

SDL reads the structs by address, so a field in the wrong place is not an error
but a wrong picture or a crash. Their sizes and offsets are checked against what
a C compiler gives for SDL 3.4.22's `SDL_gpu.h`, with no device needed. The rest
opens a device and skips without one.
"""
from create._bytes import decode_base64
from create.app._platform._sdl import SDL
from create.drawing._gpu import (
    GPU,
    SDL_GPU_SHADERFORMAT_MSL,
    SDL_GPU_SHADERFORMAT_SPIRV,
    SDL_GPU_SHADERSTAGE_FRAGMENT,
    SDL_GPU_SHADERSTAGE_VERTEX,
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
    SDL_WINDOW_MINIMIZED,
    SDL_WINDOW_OCCLUDED,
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
    GraphicsPipelineCreateInfo,
    GraphicsPipelineTargetInfo,
    MultisampleState,
    RasterizerState,
    SamplerCreateInfo,
    ShaderCreateInfo,
    StencilOpState,
    TextureCreateInfo,
    TextureRegion,
    TextureSamplerBinding,
    TextureTransferInfo,
    TransferBufferCreateInfo,
    TransferBufferLocation,
    VertexAttribute,
    VertexBufferDescription,
    VertexInputState,
    is_out_of_sight,
    sample_count,
    zeroed,
)
from create.drawing._shaders import (
    _FRAME_FRAGMENT_METAL,
    _FRAME_FRAGMENT_SPIRV,
    _FRAME_VERTEX_METAL,
    _FRAME_VERTEX_SPIRV,
)
from std.memory import unsafe_memcpy
from std.os import getenv, setenv, unsetenv
from std.reflection import reflect
from std.sys import CompilationTarget, size_of
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)


def _check[
    T: AnyType
](size: Int, offsets: List[Int], expected: List[Int]) raises:
    var name = String(reflect[T].name())
    assert_equal(size_of[T](), size, name + "'s size")
    assert_equal(len(offsets), len(expected), name + "'s fields")
    for i in range(len(expected)):
        assert_equal(offsets[i], expected[i], String(name, "'s field ", i))


def _check_shader_create_info() raises:
    var it = zeroed[ShaderCreateInfo]()
    var base = Int(Pointer(to=it))
    _check[ShaderCreateInfo](
        56,
        [
            Int(Pointer(to=it.code_size)) - base,
            Int(Pointer(to=it.code)) - base,
            Int(Pointer(to=it.entrypoint)) - base,
            Int(Pointer(to=it.format)) - base,
            Int(Pointer(to=it.stage)) - base,
            Int(Pointer(to=it.num_samplers)) - base,
            Int(Pointer(to=it.num_storage_textures)) - base,
            Int(Pointer(to=it.num_storage_buffers)) - base,
            Int(Pointer(to=it.num_uniform_buffers)) - base,
            Int(Pointer(to=it.props)) - base,
        ],
        [0, 8, 16, 24, 28, 32, 36, 40, 44, 48],
    )
    _ = it^


def _check_texture_create_info() raises:
    var it = zeroed[TextureCreateInfo]()
    var base = Int(Pointer(to=it))
    _check[TextureCreateInfo](
        36,
        [
            Int(Pointer(to=it.type)) - base,
            Int(Pointer(to=it.format)) - base,
            Int(Pointer(to=it.usage)) - base,
            Int(Pointer(to=it.width)) - base,
            Int(Pointer(to=it.height)) - base,
            Int(Pointer(to=it.layer_count_or_depth)) - base,
            Int(Pointer(to=it.num_levels)) - base,
            Int(Pointer(to=it.sample_count)) - base,
            Int(Pointer(to=it.props)) - base,
        ],
        [0, 4, 8, 12, 16, 20, 24, 28, 32],
    )
    _ = it^


def _check_sampler_create_info() raises:
    var it = zeroed[SamplerCreateInfo]()
    var base = Int(Pointer(to=it))
    _check[SamplerCreateInfo](
        52,
        [
            Int(Pointer(to=it.min_filter)) - base,
            Int(Pointer(to=it.mag_filter)) - base,
            Int(Pointer(to=it.mipmap_mode)) - base,
            Int(Pointer(to=it.address_mode_u)) - base,
            Int(Pointer(to=it.address_mode_v)) - base,
            Int(Pointer(to=it.address_mode_w)) - base,
            Int(Pointer(to=it.mip_lod_bias)) - base,
            Int(Pointer(to=it.max_anisotropy)) - base,
            Int(Pointer(to=it.compare_op)) - base,
            Int(Pointer(to=it.min_lod)) - base,
            Int(Pointer(to=it.max_lod)) - base,
            Int(Pointer(to=it.enable_anisotropy)) - base,
            Int(Pointer(to=it.enable_compare)) - base,
            Int(Pointer(to=it.padding1)) - base,
            Int(Pointer(to=it.padding2)) - base,
            Int(Pointer(to=it.props)) - base,
        ],
        [0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 45, 46, 47, 48],
    )
    _ = it^


def _check_buffer_create_info() raises:
    var it = zeroed[BufferCreateInfo]()
    var base = Int(Pointer(to=it))
    _check[BufferCreateInfo](
        12,
        [
            Int(Pointer(to=it.usage)) - base,
            Int(Pointer(to=it.size)) - base,
            Int(Pointer(to=it.props)) - base,
        ],
        [0, 4, 8],
    )
    _ = it^


def _check_transfer_buffer_create_info() raises:
    var it = zeroed[TransferBufferCreateInfo]()
    var base = Int(Pointer(to=it))
    _check[TransferBufferCreateInfo](
        12,
        [
            Int(Pointer(to=it.usage)) - base,
            Int(Pointer(to=it.size)) - base,
            Int(Pointer(to=it.props)) - base,
        ],
        [0, 4, 8],
    )
    _ = it^


def _check_texture_transfer_info() raises:
    var it = zeroed[TextureTransferInfo]()
    var base = Int(Pointer(to=it))
    _check[TextureTransferInfo](
        24,
        [
            Int(Pointer(to=it.transfer_buffer)) - base,
            Int(Pointer(to=it.offset)) - base,
            Int(Pointer(to=it.pixels_per_row)) - base,
            Int(Pointer(to=it.rows_per_layer)) - base,
        ],
        [0, 8, 12, 16],
    )
    _ = it^


def _check_texture_region() raises:
    var it = zeroed[TextureRegion]()
    var base = Int(Pointer(to=it))
    _check[TextureRegion](
        40,
        [
            Int(Pointer(to=it.texture)) - base,
            Int(Pointer(to=it.mip_level)) - base,
            Int(Pointer(to=it.layer)) - base,
            Int(Pointer(to=it.x)) - base,
            Int(Pointer(to=it.y)) - base,
            Int(Pointer(to=it.z)) - base,
            Int(Pointer(to=it.w)) - base,
            Int(Pointer(to=it.h)) - base,
            Int(Pointer(to=it.d)) - base,
        ],
        [0, 8, 12, 16, 20, 24, 28, 32, 36],
    )
    _ = it^


def _check_transfer_buffer_location() raises:
    var it = zeroed[TransferBufferLocation]()
    var base = Int(Pointer(to=it))
    _check[TransferBufferLocation](
        16,
        [
            Int(Pointer(to=it.transfer_buffer)) - base,
            Int(Pointer(to=it.offset)) - base,
        ],
        [0, 8],
    )
    _ = it^


def _check_buffer_region() raises:
    var it = zeroed[BufferRegion]()
    var base = Int(Pointer(to=it))
    _check[BufferRegion](
        16,
        [
            Int(Pointer(to=it.buffer)) - base,
            Int(Pointer(to=it.offset)) - base,
            Int(Pointer(to=it.size)) - base,
        ],
        [0, 8, 12],
    )
    _ = it^


def _check_vertex_buffer_description() raises:
    var it = zeroed[VertexBufferDescription]()
    var base = Int(Pointer(to=it))
    _check[VertexBufferDescription](
        16,
        [
            Int(Pointer(to=it.slot)) - base,
            Int(Pointer(to=it.pitch)) - base,
            Int(Pointer(to=it.input_rate)) - base,
            Int(Pointer(to=it.instance_step_rate)) - base,
        ],
        [0, 4, 8, 12],
    )
    _ = it^


def _check_vertex_attribute() raises:
    var it = zeroed[VertexAttribute]()
    var base = Int(Pointer(to=it))
    _check[VertexAttribute](
        16,
        [
            Int(Pointer(to=it.location)) - base,
            Int(Pointer(to=it.buffer_slot)) - base,
            Int(Pointer(to=it.format)) - base,
            Int(Pointer(to=it.offset)) - base,
        ],
        [0, 4, 8, 12],
    )
    _ = it^


def _check_vertex_input_state() raises:
    var it = zeroed[VertexInputState]()
    var base = Int(Pointer(to=it))
    _check[VertexInputState](
        32,
        [
            Int(Pointer(to=it.vertex_buffer_descriptions)) - base,
            Int(Pointer(to=it.num_vertex_buffers)) - base,
            Int(Pointer(to=it.vertex_attributes)) - base,
            Int(Pointer(to=it.num_vertex_attributes)) - base,
        ],
        [0, 8, 16, 24],
    )
    _ = it^


def _check_rasterizer_state() raises:
    var it = zeroed[RasterizerState]()
    var base = Int(Pointer(to=it))
    _check[RasterizerState](
        28,
        [
            Int(Pointer(to=it.fill_mode)) - base,
            Int(Pointer(to=it.cull_mode)) - base,
            Int(Pointer(to=it.front_face)) - base,
            Int(Pointer(to=it.depth_bias_constant_factor)) - base,
            Int(Pointer(to=it.depth_bias_clamp)) - base,
            Int(Pointer(to=it.depth_bias_slope_factor)) - base,
            Int(Pointer(to=it.enable_depth_bias)) - base,
            Int(Pointer(to=it.enable_depth_clip)) - base,
            Int(Pointer(to=it.padding1)) - base,
            Int(Pointer(to=it.padding2)) - base,
        ],
        [0, 4, 8, 12, 16, 20, 24, 25, 26, 27],
    )
    _ = it^


def _check_multisample_state() raises:
    var it = zeroed[MultisampleState]()
    var base = Int(Pointer(to=it))
    _check[MultisampleState](
        12,
        [
            Int(Pointer(to=it.sample_count)) - base,
            Int(Pointer(to=it.sample_mask)) - base,
            Int(Pointer(to=it.enable_mask)) - base,
            Int(Pointer(to=it.enable_alpha_to_coverage)) - base,
            Int(Pointer(to=it.padding2)) - base,
            Int(Pointer(to=it.padding3)) - base,
        ],
        [0, 4, 8, 9, 10, 11],
    )
    _ = it^


def _check_stencil_op_state() raises:
    var it = zeroed[StencilOpState]()
    var base = Int(Pointer(to=it))
    _check[StencilOpState](
        16,
        [
            Int(Pointer(to=it.fail_op)) - base,
            Int(Pointer(to=it.pass_op)) - base,
            Int(Pointer(to=it.depth_fail_op)) - base,
            Int(Pointer(to=it.compare_op)) - base,
        ],
        [0, 4, 8, 12],
    )
    _ = it^


def _check_depth_stencil_state() raises:
    var it = zeroed[DepthStencilState]()
    var base = Int(Pointer(to=it))
    _check[DepthStencilState](
        44,
        [
            Int(Pointer(to=it.compare_op)) - base,
            Int(Pointer(to=it.back_stencil_state)) - base,
            Int(Pointer(to=it.front_stencil_state)) - base,
            Int(Pointer(to=it.compare_mask)) - base,
            Int(Pointer(to=it.write_mask)) - base,
            Int(Pointer(to=it.enable_depth_test)) - base,
            Int(Pointer(to=it.enable_depth_write)) - base,
            Int(Pointer(to=it.enable_stencil_test)) - base,
            Int(Pointer(to=it.padding1)) - base,
            Int(Pointer(to=it.padding2)) - base,
            Int(Pointer(to=it.padding3)) - base,
        ],
        [0, 4, 20, 36, 37, 38, 39, 40, 41, 42, 43],
    )
    _ = it^


def _check_color_target_blend_state() raises:
    var it = zeroed[ColorTargetBlendState]()
    var base = Int(Pointer(to=it))
    _check[ColorTargetBlendState](
        32,
        [
            Int(Pointer(to=it.src_color_blendfactor)) - base,
            Int(Pointer(to=it.dst_color_blendfactor)) - base,
            Int(Pointer(to=it.color_blend_op)) - base,
            Int(Pointer(to=it.src_alpha_blendfactor)) - base,
            Int(Pointer(to=it.dst_alpha_blendfactor)) - base,
            Int(Pointer(to=it.alpha_blend_op)) - base,
            Int(Pointer(to=it.color_write_mask)) - base,
            Int(Pointer(to=it.enable_blend)) - base,
            Int(Pointer(to=it.enable_color_write_mask)) - base,
            Int(Pointer(to=it.padding1)) - base,
            Int(Pointer(to=it.padding2)) - base,
        ],
        [0, 4, 8, 12, 16, 20, 24, 25, 26, 27, 28],
    )
    _ = it^


def _check_color_target_description() raises:
    var it = zeroed[ColorTargetDescription]()
    var base = Int(Pointer(to=it))
    _check[ColorTargetDescription](
        36,
        [
            Int(Pointer(to=it.format)) - base,
            Int(Pointer(to=it.blend_state)) - base,
        ],
        [0, 4],
    )
    _ = it^


def _check_graphics_pipeline_target_info() raises:
    var it = zeroed[GraphicsPipelineTargetInfo]()
    var base = Int(Pointer(to=it))
    _check[GraphicsPipelineTargetInfo](
        24,
        [
            Int(Pointer(to=it.color_target_descriptions)) - base,
            Int(Pointer(to=it.num_color_targets)) - base,
            Int(Pointer(to=it.depth_stencil_format)) - base,
            Int(Pointer(to=it.has_depth_stencil_target)) - base,
            Int(Pointer(to=it.padding1)) - base,
            Int(Pointer(to=it.padding2)) - base,
            Int(Pointer(to=it.padding3)) - base,
        ],
        [0, 8, 12, 16, 17, 18, 19],
    )
    _ = it^


def _check_graphics_pipeline_create_info() raises:
    var it = zeroed[GraphicsPipelineCreateInfo]()
    var base = Int(Pointer(to=it))
    _check[GraphicsPipelineCreateInfo](
        168,
        [
            Int(Pointer(to=it.vertex_shader)) - base,
            Int(Pointer(to=it.fragment_shader)) - base,
            Int(Pointer(to=it.vertex_input_state)) - base,
            Int(Pointer(to=it.primitive_type)) - base,
            Int(Pointer(to=it.rasterizer_state)) - base,
            Int(Pointer(to=it.multisample_state)) - base,
            Int(Pointer(to=it.depth_stencil_state)) - base,
            Int(Pointer(to=it.target_info)) - base,
            Int(Pointer(to=it.props)) - base,
        ],
        [0, 8, 16, 48, 52, 80, 92, 136, 160],
    )
    _ = it^


def _check_color_target_info() raises:
    var it = zeroed[ColorTargetInfo]()
    var base = Int(Pointer(to=it))
    _check[ColorTargetInfo](
        64,
        [
            Int(Pointer(to=it.texture)) - base,
            Int(Pointer(to=it.mip_level)) - base,
            Int(Pointer(to=it.layer_or_depth_plane)) - base,
            Int(Pointer(to=it.clear_color)) - base,
            Int(Pointer(to=it.load_op)) - base,
            Int(Pointer(to=it.store_op)) - base,
            Int(Pointer(to=it.resolve_texture)) - base,
            Int(Pointer(to=it.resolve_mip_level)) - base,
            Int(Pointer(to=it.resolve_layer)) - base,
            Int(Pointer(to=it.cycle)) - base,
            Int(Pointer(to=it.cycle_resolve_texture)) - base,
            Int(Pointer(to=it.padding1)) - base,
            Int(Pointer(to=it.padding2)) - base,
        ],
        [0, 8, 12, 16, 32, 36, 40, 48, 52, 56, 57, 58, 59],
    )
    _ = it^


def _check_depth_stencil_target_info() raises:
    var it = zeroed[DepthStencilTargetInfo]()
    var base = Int(Pointer(to=it))
    _check[DepthStencilTargetInfo](
        32,
        [
            Int(Pointer(to=it.texture)) - base,
            Int(Pointer(to=it.clear_depth)) - base,
            Int(Pointer(to=it.load_op)) - base,
            Int(Pointer(to=it.store_op)) - base,
            Int(Pointer(to=it.stencil_load_op)) - base,
            Int(Pointer(to=it.stencil_store_op)) - base,
            Int(Pointer(to=it.cycle)) - base,
            Int(Pointer(to=it.clear_stencil)) - base,
            Int(Pointer(to=it.mip_level)) - base,
            Int(Pointer(to=it.layer)) - base,
        ],
        [0, 8, 12, 16, 20, 24, 28, 29, 30, 31],
    )
    _ = it^


def _check_blit_region() raises:
    var it = zeroed[BlitRegion]()
    var base = Int(Pointer(to=it))
    _check[BlitRegion](
        32,
        [
            Int(Pointer(to=it.texture)) - base,
            Int(Pointer(to=it.mip_level)) - base,
            Int(Pointer(to=it.layer_or_depth_plane)) - base,
            Int(Pointer(to=it.x)) - base,
            Int(Pointer(to=it.y)) - base,
            Int(Pointer(to=it.w)) - base,
            Int(Pointer(to=it.h)) - base,
        ],
        [0, 8, 12, 16, 20, 24, 28],
    )
    _ = it^


def _check_blit_info() raises:
    var it = zeroed[BlitInfo]()
    var base = Int(Pointer(to=it))
    _check[BlitInfo](
        96,
        [
            Int(Pointer(to=it.source)) - base,
            Int(Pointer(to=it.destination)) - base,
            Int(Pointer(to=it.load_op)) - base,
            Int(Pointer(to=it.clear_color)) - base,
            Int(Pointer(to=it.flip_mode)) - base,
            Int(Pointer(to=it.filter)) - base,
            Int(Pointer(to=it.cycle)) - base,
            Int(Pointer(to=it.padding1)) - base,
            Int(Pointer(to=it.padding2)) - base,
            Int(Pointer(to=it.padding3)) - base,
        ],
        [0, 32, 64, 68, 84, 88, 92, 93, 94, 95],
    )
    _ = it^


def _check_buffer_binding() raises:
    var it = zeroed[BufferBinding]()
    var base = Int(Pointer(to=it))
    _check[BufferBinding](
        16,
        [Int(Pointer(to=it.buffer)) - base, Int(Pointer(to=it.offset)) - base],
        [0, 8],
    )
    _ = it^


def _check_texture_sampler_binding() raises:
    var it = zeroed[TextureSamplerBinding]()
    var base = Int(Pointer(to=it))
    _check[TextureSamplerBinding](
        16,
        [
            Int(Pointer(to=it.texture)) - base,
            Int(Pointer(to=it.sampler)) - base,
        ],
        [0, 8],
    )
    _ = it^


def test_the_structs_are_laid_out_as_c_lays_them_out() raises -> None:
    _check_shader_create_info()
    _check_texture_create_info()
    _check_sampler_create_info()
    _check_buffer_create_info()
    _check_transfer_buffer_create_info()
    _check_texture_transfer_info()
    _check_texture_region()
    _check_transfer_buffer_location()
    _check_buffer_region()
    _check_vertex_buffer_description()
    _check_vertex_attribute()
    _check_vertex_input_state()
    _check_rasterizer_state()
    _check_multisample_state()
    _check_stencil_op_state()
    _check_depth_stencil_state()
    _check_color_target_blend_state()
    _check_color_target_description()
    _check_graphics_pipeline_target_info()
    _check_graphics_pipeline_create_info()
    _check_color_target_info()
    _check_depth_stencil_target_info()
    _check_blit_region()
    _check_blit_info()
    _check_buffer_binding()
    _check_texture_sampler_binding()


def test_a_covered_or_minimised_window_is_out_of_sight() raises -> None:
    # A resizable window with the keyboard's focus, as SDL's flags give it.
    comptime shown: UInt64 = 0x20 | 0x200
    assert_false(is_out_of_sight(shown))
    assert_true(is_out_of_sight(shown | SDL_WINDOW_OCCLUDED))
    assert_true(is_out_of_sight(shown | SDL_WINDOW_MINIMIZED))


def test_a_sample_count_is_sdls() raises -> None:
    assert_equal(sample_count(1), 0)
    assert_equal(sample_count(2), 1)
    assert_equal(sample_count(4), 2)
    assert_equal(sample_count(8), 3)


def _describes_itself(gpu: GPU) raises:
    assert_true(gpu.name() != "", "the device has no name")
    # What the renderer draws with.
    for format in [
        SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM,
        SDL_GPU_TEXTUREFORMAT_R8_UNORM,
        SDL_GPU_TEXTUREFORMAT_A8_UNORM,
    ]:
        assert_true(
            gpu.supports_format(format, SDL_GPU_TEXTUREUSAGE_SAMPLER),
            String("sampling format ", format),
        )
    assert_true(
        gpu.supports_format(
            SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM,
            SDL_GPU_TEXTUREUSAGE_COLOR_TARGET | SDL_GPU_TEXTUREUSAGE_SAMPLER,
        ),
        "drawing into a texture",
    )
    assert_true(
        gpu.supports_format(
            SDL_GPU_TEXTUREFORMAT_D24_UNORM_S8_UINT,
            SDL_GPU_TEXTUREUSAGE_DEPTH_STENCIL_TARGET,
        )
        or gpu.supports_format(
            SDL_GPU_TEXTUREFORMAT_D32_FLOAT_S8_UINT,
            SDL_GPU_TEXTUREUSAGE_DEPTH_STENCIL_TARGET,
        ),
        "a stencil",
    )
    assert_true(
        gpu.supports_samples(SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM, 1),
        "one sample a pixel",
    )


def _a_texture_reads_back_as_uploaded(gpu: GPU) raises:
    comptime width = 5
    comptime height = 3
    comptime size = width * height * 4
    var pixels = List[UInt8]()
    for i in range(size):
        pixels.append(UInt8(i * 4 + 1))

    var texture_info = zeroed[TextureCreateInfo]()
    texture_info.format = SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM
    texture_info.usage = SDL_GPU_TEXTUREUSAGE_SAMPLER
    texture_info.width = width
    texture_info.height = height
    texture_info.layer_count_or_depth = 1
    texture_info.num_levels = 1
    var texture = gpu.create_texture(texture_info)
    var buffer_info = zeroed[TransferBufferCreateInfo]()
    buffer_info.size = size
    buffer_info.usage = SDL_GPU_TRANSFERBUFFERUSAGE_UPLOAD
    var up = gpu.create_transfer_buffer(buffer_info)
    buffer_info.usage = SDL_GPU_TRANSFERBUFFERUSAGE_DOWNLOAD
    var down = gpu.create_transfer_buffer(buffer_info)

    var mapped = Pointer[UInt8, MutUntrackedOrigin](
        unsafe_from_address=gpu.map(up, cycle=False)
    )
    unsafe_memcpy(dest=mapped, src=pixels.unsafe_ptr(), count=size)
    gpu.unmap(up)

    var region = zeroed[TextureRegion]()
    region.texture = texture
    region.w = width
    region.h = height
    region.d = 1
    var place = zeroed[TextureTransferInfo]()
    var commands = gpu.acquire_commands()
    var copy_pass = gpu.begin_copy_pass(commands)
    place.transfer_buffer = up
    gpu.upload_to_texture(copy_pass, place, region, cycle=False)
    place.transfer_buffer = down
    gpu.download_from_texture(copy_pass, region, place)
    gpu.end_copy_pass(copy_pass)
    gpu.submit_and_wait(commands)

    mapped = Pointer[UInt8, MutUntrackedOrigin](
        unsafe_from_address=gpu.map(down, cycle=False)
    )
    var back = List[UInt8](length=size, fill=0)
    unsafe_memcpy(dest=back.unsafe_ptr(), src=mapped, count=size)
    gpu.unmap(down)
    for i in range(size):
        assert_equal(back[i], pixels[i], String("byte ", i))
    gpu.release_transfer_buffer(up)
    gpu.release_transfer_buffer(down)
    gpu.release_texture(texture)


def _the_device_takes_the_shaders(gpu: GPU) raises:
    var format = SDL_GPU_SHADERFORMAT_SPIRV
    var vertex = decode_base64(_FRAME_VERTEX_SPIRV)
    var fragment = decode_base64(_FRAME_FRAGMENT_SPIRV)
    comptime if CompilationTarget.is_macos():
        format = SDL_GPU_SHADERFORMAT_MSL
        vertex = List[UInt8](StringSlice(_FRAME_VERTEX_METAL).as_bytes())
        fragment = List[UInt8](StringSlice(_FRAME_FRAGMENT_METAL).as_bytes())
    var first = gpu.create_shader(
        vertex,
        format,
        SDL_GPU_SHADERSTAGE_VERTEX,
        samplers=0,
        uniform_buffers=1,
    )
    var second = gpu.create_shader(
        fragment,
        format,
        SDL_GPU_SHADERSTAGE_FRAGMENT,
        samplers=14,
        uniform_buffers=1,
    )
    gpu.release_shader(first)
    gpu.release_shader(second)


def _what_sdl_cannot_make_raises(gpu: GPU) raises:
    # Handed SDL's 0 rather than asking for a texture it can't make: SDL
    # doesn't check what it is asked for, and a driver may crash on it.
    with assert_raises(contains="the graphics card can't make a texture"):
        _ = gpu._made(0, "texture")
    assert_equal(gpu._made(1, "texture"), 1)


def test_no_driver_says_what_to_install() raises -> None:
    comptime if CompilationTarget.is_macos():
        # Metal is part of macOS, so there is always a driver.
        return
    var sdl = SDL()
    try:
        sdl.init_subsystems(offscreen=True)
    except e:
        print("SKIP — no video:", e)
        return
    var kept = getenv("VK_DRIVER_FILES")
    # The Vulkan loader then looks for drivers nowhere else.
    _ = setenv("VK_DRIVER_FILES", "/nonexistent.json")
    var message: String
    try:
        var gpu = GPU()
        message = "opened " + gpu.name()
    except e:
        message = String(e)
    if kept:
        _ = setenv("VK_DRIVER_FILES", kept)
    else:
        _ = unsetenv("VK_DRIVER_FILES")
    sdl.quit_subsystems()
    assert_true("mesa-vulkan-drivers" in message, message)
    assert_true("RenderBackend.CPU" in message, message)


def test_a_device() raises -> None:
    var sdl = SDL()
    try:
        sdl.init_subsystems(offscreen=True)
    except e:
        print("SKIP — no video:", e)
        return
    try:
        var gpu = GPU()
        _describes_itself(gpu)
        _a_texture_reads_back_as_uploaded(gpu)
        _the_device_takes_the_shaders(gpu)
        _what_sdl_cannot_make_raises(gpu)
        _ = gpu^
    except e:
        sdl.quit_subsystems()
        if "no graphics card" not in String(e):
            raise e^
        print("SKIP — no GPU device:", e)
        return
    sdl.quit_subsystems()


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
