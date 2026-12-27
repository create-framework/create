"""What SDL's GPU API doesn't say about a graphics card: how large a texture it
takes. Vulkan is asked on Linux, and macOS needs no asking.

SDL keeps its Vulkan instance to itself, so this makes one of its own, reads the
limit of the device SDL opened, and closes it again. SDL has the library open by
then, so `load_library` gives the copy SDL calls.
"""

from std.ffi import _DLHandle
from std.sys import CompilationTarget

from create._library import load_library

comptime _LEAST_LIMIT = 4096
"""The limit every Vulkan device has at least."""

comptime _METAL_LIMIT = 16384
"""The limit every Mac has at least."""

comptime _SUCCESS: Int32 = 0
comptime _INSTANCE_CREATE_INFO = 1
"""The `sType` of a `VkInstanceCreateInfo`."""
comptime _INSTANCE_CREATE_INFO_LENGTH = 8
"""The size of a `VkInstanceCreateInfo`, in `Int`s."""

comptime _PROPERTIES_LENGTH = 206
"""The size of a `VkPhysicalDeviceProperties`, in `UInt32`s."""
comptime _DEVICE_NAME = 5
"""Where its `deviceName` is, in `UInt32`s."""
comptime _MAX_IMAGE_DIMENSION_2D = 75
"""Where its `limits.maxImageDimension2D` is, in `UInt32`s."""


def largest_texture(device: String) -> Int:
    """The most texels a side of a texture on `device`, the name SDL gives the
    graphics card, may have. When Vulkan can't be asked, it is the least any
    card has."""
    comptime if CompilationTarget.is_macos():
        return _METAL_LIMIT
    try:
        return _limit_of(device)
    except:
        return _LEAST_LIMIT


def _limit_of(device: String) raises -> Int:
    var vulkan = load_library("libvulkan", 1)
    var info = List[Int](length=_INSTANCE_CREATE_INFO_LENGTH, fill=0)
    info[0] = _INSTANCE_CREATE_INFO
    var instance = List[Int](length=1, fill=0)
    if (
        vulkan.call["vkCreateInstance", Int32](
            info.unsafe_ptr(), Int(0), instance.unsafe_ptr()
        )
        != _SUCCESS
    ):
        raise Error("can't ask Vulkan about the graphics card")
    var limit = _limit_in(vulkan, instance[0], device)
    vulkan.call["vkDestroyInstance"](instance[0], Int(0))
    return limit


def _limit_in(vulkan: _DLHandle, instance: Int, device: String) -> Int:
    """The limit of the device of `instance` that is named `device`: the least
    of them, where two have the name."""
    var count = List[UInt32](length=1, fill=0)
    _ = vulkan.call["vkEnumeratePhysicalDevices", Int32](
        instance, count.unsafe_ptr(), Int(0)
    )
    var devices = List[Int](length=Int(count[0]), fill=0)
    _ = vulkan.call["vkEnumeratePhysicalDevices", Int32](
        instance, count.unsafe_ptr(), devices.unsafe_ptr()
    )
    var limit = 0
    for i in range(Int(count[0])):
        var properties = List[UInt32](length=_PROPERTIES_LENGTH, fill=0)
        vulkan.call["vkGetPhysicalDeviceProperties"](
            devices[i], properties.unsafe_ptr()
        )
        var name = String(
            unsafe_from_utf8_ptr=properties.unsafe_ptr()
            .unsafe_offset(_DEVICE_NAME)
            .unsafe_bitcast[UInt8]()
        )
        var its = Int(properties[_MAX_IMAGE_DIMENSION_2D])
        if name == device and (limit == 0 or its < limit):
            limit = its
        _ = properties^
    return max(limit, _LEAST_LIMIT)
