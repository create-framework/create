from std.testing import TestSuite, assert_almost_equal, assert_equal

from create.math._transform32 import _Transform32
from create.math.point import Point, Point32
from create.math.transform import Transform
from create.math.vector import Vector


def test_the_default_changes_nothing() raises -> None:
    assert_equal(_Transform32().apply(Point32(3, -4)), Point32(3, -4))


def test_it_moves_points_as_its_transform_does() raises -> None:
    var transform = Transform(
        translation=Vector(30, -12), rotation=0.7, scale_x=2, scale_y=-0.5
    )
    var rounded = _Transform32(transform)
    for x in [-900.5, 0.0, 0.5, 1919.5]:
        for y in [-3.0, 0.0, 1079.5]:
            var got = rounded.apply(Point32(Float32(x), Float32(y)))
            var expected = transform.apply(Point(x, y))
            assert_almost_equal(Float64(got.x), expected.x, atol=1e-3)
            assert_almost_equal(Float64(got.y), expected.y, atol=1e-3)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
