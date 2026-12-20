from std.testing import TestSuite, assert_equal, assert_true

from create.image._blur import blur_reach, box_widths


def test_box_widths_are_odd_and_sum_to_the_variance() raises -> None:
    for sigma in [0.8, 2.0, 4.0, 7.5, 20.0]:
        var w = box_widths(sigma)
        var variance = 0.0
        for i in range(3):
            assert_equal(w[i] % 2, 1)
            variance += Float64(w[i] * w[i] - 1) / 12.0
        # Kovesi's mix lands within one width step of sigma^2.
        assert_true(abs(variance - sigma * sigma) <= sigma + 1.0)


def test_the_reach_is_the_sum_of_the_box_radii() raises -> None:
    assert_equal(blur_reach(0.0), 0)
    for sigma in [0.8, 2.0, 4.0, 7.5]:
        var w = box_widths(sigma)
        var radii = (w[0] - 1) // 2 + (w[1] - 1) // 2 + (w[2] - 1) // 2
        assert_equal(blur_reach(sigma), radii)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
