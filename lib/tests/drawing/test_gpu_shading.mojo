# Running a pixel function on the graphics card. With no card that runs Mojo, as
# in CI, these check that it says so and leaves the pixels alone, so nothing here
# skips.
from std.testing import TestSuite, assert_equal, assert_false

from create.drawing._gpu_shading import has_device, shade


@fieldwise_init
struct _Settings(ImplicitlyCopyable, Movable):
    var scale: Float32
    var offset: UInt32


def _scaled(settings: Int, placement: Int, source: Int, i: Int) -> UInt32:
    var s = Pointer[_Settings, ImmUntrackedOrigin](
        unsafe_from_address=settings
    )[]
    var start = Pointer[Int, ImmUntrackedOrigin](
        unsafe_from_address=placement
    )[]
    return UInt32(Float32(start + i) * s.scale) + s.offset


def _started(settings: Int, placement: Int, source: Int, i: Int) -> UInt32:
    """Reads no settings."""
    var start = Pointer[Int, ImmUntrackedOrigin](
        unsafe_from_address=placement
    )[]
    return UInt32(start + i)


def _check_scaled(count: Int) raises:
    var settings = _Settings(0.5, 9)
    var start = 100
    var pixels = List[UInt32](length=count, fill=1234)
    var shaded = shade[_scaled](
        Int(Pointer(to=settings)),
        8,
        Int(Pointer(to=start)),
        8,
        0,
        0,
        count,
        Int(pixels.unsafe_ptr()),
    )
    # Read through their addresses alone, which don't keep them alive.
    _ = settings
    _ = start
    assert_equal(shaded, has_device())
    for i in [0, 1, count // 2, count - 2, count - 1]:
        var expected = UInt32((100 + i) // 2 + 9) if shaded else UInt32(1234)
        assert_equal(pixels[i], expected, String("pixel ", i, " of ", count))


def test_each_pixel_is_calculated_from_what_it_is_given() raises -> None:
    # Not a whole number of the blocks the card works in.
    _check_scaled(1001)


def test_a_larger_and_then_a_smaller_rectangle() raises -> None:
    _check_scaled(300)
    _check_scaled(70_001)
    _check_scaled(257)


def test_no_settings_at_all() raises -> None:
    var start = 5
    var pixels = List[UInt32](length=600, fill=1234)
    var shaded = shade[_started](
        0, 0, Int(Pointer(to=start)), 8, 0, 0, 600, Int(pixels.unsafe_ptr())
    )
    _ = start
    assert_equal(shaded, has_device())
    assert_equal(pixels[599], UInt32(604) if shaded else UInt32(1234))


def _doubled(settings: Int, placement: Int, source: Int, i: Int) -> UInt32:
    return (
        Pointer[UInt32, ImmUntrackedOrigin](unsafe_from_address=source)[
            unsafe_offset=i
        ]
        * 2
    )


def _check_doubled(count: Int) raises:
    var source = List[UInt32](length=count, fill=0)
    for i in range(count):
        source[i] = UInt32(i + count)
    var start = 0
    var pixels = List[UInt32](length=count, fill=1234)
    var shaded = shade[_doubled](
        0,
        0,
        Int(Pointer(to=start)),
        8,
        Int(source.unsafe_ptr()),
        count * 4,
        count,
        Int(pixels.unsafe_ptr()),
    )
    # Read through their addresses alone, which don't keep them alive.
    _ = start
    _ = source^
    assert_equal(shaded, has_device())
    for i in [0, 1, count // 2, count - 1]:
        var expected = UInt32((i + count) * 2) if shaded else UInt32(1234)
        assert_equal(pixels[i], expected, String("pixel ", i, " of ", count))


def test_a_source_of_another_size_each_time() raises -> None:
    _check_doubled(300)
    _check_doubled(70_001)
    _check_doubled(257)


def test_nothing_to_shade() raises -> None:
    assert_false(shade[_started](0, 0, 0, 0, 0, 0, 0, 0))


def main() raises:
    if not has_device():
        print("No graphics card runs Mojo here: checked the fallback only.")
    TestSuite.discover_tests[__functions_in_module()]().run()
