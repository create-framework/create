# A kernel that crashes the graphics card, in a file of its own since the card
# is of no use to the process afterwards. With no card that runs Mojo, as in CI,
# this checks the fallback.
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from create.drawing._gpu_shading import PixelBody, has_device, shade


def _reads_a_bad_address(
    settings: Int, placement: Int, source: Int, i: Int
) -> UInt32:
    return Pointer[UInt32, ImmUntrackedOrigin](unsafe_from_address=8 + i * 4)[]


def _index(settings: Int, placement: Int, source: Int, i: Int) -> UInt32:
    return UInt32(i)


def _shade[body: PixelBody](mut pixels: List[UInt32]) raises -> Bool:
    var placement = UInt32(0)
    var shaded = shade[body](
        0,
        0,
        Int(Pointer(to=placement)),
        4,
        0,
        0,
        len(pixels),
        Int(pixels.unsafe_ptr()),
    )
    _ = placement  # read through its address alone, which doesn't keep it
    return shaded


def test_a_crash_leaves_no_device() raises -> None:
    var pixels = List[UInt32](length=1000, fill=1234)
    var had_device = has_device()
    assert_equal(_shade[_index](pixels), had_device)
    if not had_device:
        return
    var message = String()
    try:
        _ = _shade[_reads_a_bad_address](pixels)
    except e:
        message = String(e)
    if not message:
        print("This card reads any address: checked nothing more.")
        return
    assert_true("until the program is started again" in message, message)
    assert_false(has_device())
    # Told once, and from then on there is no card to use.
    assert_false(_shade[_index](pixels))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
