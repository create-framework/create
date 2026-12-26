"""The GPU backend's shaders as they are compiled into the library.

Whether they match the GLSL in `drawing/shaders/` takes a shader compiler to
tell, so CI checks that by generating them again. Here is only what a truncated
or mangled literal would break.
"""
from create._bytes import decode_base64
from create.drawing._shaders import (
    _FRAME_FRAGMENT_METAL,
    _FRAME_FRAGMENT_SPIRV,
    _FRAME_VERTEX_METAL,
    _FRAME_VERTEX_SPIRV,
)
from std.testing import TestSuite, assert_equal, assert_true

comptime _HEADER_BYTES = 20
"""A SPIR-V module's header: five words."""


def _assert_spirv(literal: StringSlice, name: String) raises:
    var bytes = decode_base64(literal)
    assert_true(len(bytes) > _HEADER_BYTES, name + ": no instructions")
    assert_equal(len(bytes) % 4, 0, name + ": not whole words")
    # The magic number, 0x07230203, low byte first.
    var magic: List[UInt8] = [0x03, 0x02, 0x23, 0x07]
    for i in range(4):
        assert_equal(bytes[i], magic[i], String(name, ": magic byte ", i))


def test_the_spirv_is_whole() raises -> None:
    _assert_spirv(_FRAME_VERTEX_SPIRV, "the vertex shader")
    _assert_spirv(_FRAME_FRAGMENT_SPIRV, "the fragment shader")


def test_the_metal_source_has_its_entry_point() raises -> None:
    assert_true("vertex main0_out main0(" in _FRAME_VERTEX_METAL)
    assert_true("fragment main0_out main0(" in _FRAME_FRAGMENT_METAL)


def test_the_metal_source_takes_every_texture() raises -> None:
    # The atlas, the ramps, and the twelve image slots, in that order: SDL
    # gives each the index it is bound with.
    var names: List[String] = ["u_atlas", "u_ramp"]
    for k in range(12):
        names.append(String("u_image_", k))
    for i in range(len(names)):
        var texture = String(names[i], " [[texture(", i, ")]]")
        var sampler = String(names[i], "Smplr [[sampler(", i, ")]]")
        assert_true(texture in _FRAME_FRAGMENT_METAL, texture)
        assert_true(sampler in _FRAME_FRAGMENT_METAL, sampler)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
