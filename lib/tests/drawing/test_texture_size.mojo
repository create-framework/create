# Fitting pixels into the largest texture a graphics card takes: what each
# texel is the average of. How the GPU draws the result is in
# test_gpu_batching.mojo.

from std.testing import TestSuite, assert_equal

from create.drawing._texture_size import shrunk, texture_size


def test_only_a_side_over_the_limit_is_shortened() raises -> None:
    assert_equal(texture_size(100, 64), 64)
    assert_equal(texture_size(64, 64), 64)
    assert_equal(texture_size(10, 64), 10)


def test_a_mask_is_averaged() raises -> None:
    var mask: List[UInt8] = [0, 100, 200, 200, 100, 200, 0, 0]
    var out = shrunk(mask.unsafe_ptr(), 4, 2, 1, 2, 1)
    assert_equal(len(out), 2)
    assert_equal(out[0], 100)
    assert_equal(out[1], 100)


def test_an_uneven_ratio_uses_every_pixel_once() raises -> None:
    var mask: List[UInt8] = [10, 20, 40, 60, 80]
    var out = shrunk(mask.unsafe_ptr(), 5, 1, 1, 2, 1)
    # the first two, then the last three
    assert_equal(out[0], 15)
    assert_equal(out[1], 60)


def test_a_transparent_pixel_adds_no_colour() raises -> None:
    var rgba: List[UInt8] = [200, 100, 50, 255, 0, 255, 0, 0]
    var out = shrunk(rgba.unsafe_ptr(), 2, 1, 4, 1, 1)
    assert_equal(out[0], 200)
    assert_equal(out[1], 100)
    assert_equal(out[2], 50)
    assert_equal(out[3], 128)


def test_transparent_pixels_stay_transparent() raises -> None:
    var rgba: List[UInt8] = [9, 9, 9, 0, 9, 9, 9, 0]
    var out = shrunk(rgba.unsafe_ptr(), 2, 1, 4, 1, 1)
    for i in range(4):
        assert_equal(out[i], 0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
