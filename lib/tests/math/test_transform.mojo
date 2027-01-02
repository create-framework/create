from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_false,
    assert_true,
)
from std.math import nan
from create.math import PI
from create.math.point import Point
from create.math.vector import Vector
from create.math.transform import Transform
from create.math.matrix import Matrix


def assert_matrix_close(
    got: Matrix[3, 3], expected: Matrix[3, 3], atol: Float64 = 1e-9
) raises:
    for r in range(3):
        for c in range(3):
            assert_almost_equal(got[r, c], expected[r, c], atol=atol)


def assert_point_close(got: Point, expected: Point) raises:
    assert_almost_equal(got.x, expected.x, atol=1e-9)
    assert_almost_equal(got.y, expected.y, atol=1e-9)


def test_default_is_identity() raises:
    var t = Transform()
    assert_equal(Matrix[3, 3](t), Matrix[3, 3](1, 0, 0, 0, 1, 0, 0, 0, 1))
    assert_point_close(t.apply(Point(3, -4)), Point(3, -4))


def test_constructor_scales_then_rotates_then_translates() raises:
    var t = Transform(translation=Vector(3, 4), rotation=PI / 2, scale=2)
    # a quarter turn of a doubled grid: (x, y) to (-2y, 2x), then moved
    assert_matrix_close(
        Matrix[3, 3](t), Matrix[3, 3](0, -2, 3, 2, 0, 4, 0, 0, 1)
    )
    # (1, 0) scaled to (2, 0), turned to (0, 2), moved to (3, 6)
    assert_point_close(t.apply(Point(1, 0)), Point(3, 6))


def test_constructor_with_two_scales() raises:
    var t = Transform(
        translation=Vector(-1, 5), rotation=0.3, scale_x=2, scale_y=-0.5
    )
    var parts = (
        Transform(translation=Vector(-1, 5))
        @ Transform(rotation=0.3)
        @ Transform(scale_x=2, scale_y=-0.5)
    )
    assert_matrix_close(Matrix[3, 3](t), Matrix[3, 3](parts))
    # (1, 0) stretched to (2, 0); (0, 1) squashed and mirrored to (0, -0.5)
    var stretched = Transform(scale_x=2, scale_y=-0.5)
    assert_point_close(stretched.apply(Point(1, 0)), Point(2, 0))
    assert_point_close(stretched.apply(Point(0, 1)), Point(0.0, -0.5))


def test_one_scale_leaves_the_other_alone() raises:
    assert_equal(Transform(scale_x=-1).apply(Point(3, 4)), Point(-3, 4))
    assert_equal(Transform(scale_y=2).apply(Point(3, 4)), Point(3, 8))
    # Each multiplies `scale`.
    assert_equal(
        Transform(scale=2, scale_x=-1), Transform(scale_x=-2, scale_y=2)
    )


def test_about_keeps_its_point_in_place() raises:
    var pivot = Point(30, -20)
    var t = Transform(rotation=0.7, scale_x=2, scale_y=-0.5, about=pivot)
    assert_point_close(t.apply(pivot), pivot)
    var parts = (
        Transform(translation=Vector(pivot))
        @ Transform(rotation=0.7, scale_x=2, scale_y=-0.5)
        @ Transform(translation=-Vector(pivot))
    )
    assert_matrix_close(Matrix[3, 3](t), Matrix[3, 3](parts))
    # The translation comes after.
    var moved = Transform(rotation=0.7, translation=Vector(5, 6), about=pivot)
    assert_point_close(moved.apply(pivot), Point(35, -14))


def test_position_is_where_about_ends_up() raises:
    assert_equal(
        Transform(position=(3, 4), rotation=0.5, scale=2),
        Transform(translation=Vector(3, 4), rotation=0.5, scale=2),
    )
    var t = Transform(position=(3, 4), rotation=0.5, scale=2, about=(10, 20))
    assert_point_close(t.apply(Point(10, 20)), Point(3, 4))


def test_rotation_turns_counter_clockwise() raises:
    assert_point_close(
        Transform(rotation=PI / 2).apply(Point(1, 0)), Point(0, 1)
    )
    assert_point_close(Transform(rotation=PI).apply(Point(1, 0)), Point(-1, 0))


def test_compose_applies_right_first() raises:
    var move = Transform(translation=Vector(10, 0))
    var turn = Transform(rotation=PI / 2)
    # turn (1, 0) to (0, 1), then move it to (10, 1)
    assert_point_close((move @ turn).apply(Point(1, 0)), Point(10, 1))
    # move (1, 0) to (11, 0), then turn it to (0, 11)
    assert_point_close((turn @ move).apply(Point(1, 0)), Point(0, 11))


def test_compose_matches_matrix_product() raises:
    var a = Transform(translation=Vector(2, -3), rotation=1.1, scale=1.5)
    var b = Transform(
        translation=Vector(-7, 4), rotation=-0.4, scale_x=0.5, scale_y=3
    )
    assert_matrix_close(Matrix[3, 3](a @ b), Matrix[3, 3](a) @ Matrix[3, 3](b))


def test_apply_matches_the_matrix() raises:
    var t = Transform(translation=Vector(2, -3), rotation=1.1, scale=1.5)
    var m = Matrix[3, 3](t)
    var p = t.apply(Point(4, 5))
    assert_almost_equal(p.x, m[0, 0] * 4 + m[0, 1] * 5 + m[0, 2], atol=1e-9)
    assert_almost_equal(p.y, m[1, 0] * 4 + m[1, 1] * 5 + m[1, 2], atol=1e-9)
    var v = t.apply(Vector(4, 5))
    assert_almost_equal(v.x, m[0, 0] * 4 + m[0, 1] * 5, atol=1e-9)
    assert_almost_equal(v.y, m[1, 0] * 4 + m[1, 1] * 5, atol=1e-9)


def test_apply_agrees_on_the_difference_of_two_points() raises:
    # mapping two points and subtracting is mapping their difference
    var t = Transform(
        translation=Vector(-7, 2), rotation=0.6, scale_x=1.5, scale_y=0.5
    )
    var a = Point(1, 2)
    var b = Point(-3.0, 0.5)
    var mapped = t.apply(a) - t.apply(b)
    var direct = t.apply(a - b)
    assert_almost_equal(mapped.x, direct.x, atol=1e-9)
    assert_almost_equal(mapped.y, direct.y, atol=1e-9)


def test_apply_vector_ignores_translation() raises:
    var t = Transform(translation=Vector(100, 100))
    var v = t.apply(Vector(1, 2))
    assert_equal(v, Vector(1, 2))


def test_inverse_undoes() raises:
    var t = Transform(
        translation=Vector(5, -2), rotation=0.7, scale_x=3, scale_y=-0.25
    )
    assert_matrix_close(
        Matrix[3, 3](t.inverse() @ t), Matrix[3, 3](Transform())
    )
    assert_matrix_close(
        Matrix[3, 3](t @ t.inverse()), Matrix[3, 3](Transform())
    )
    var p = Point(12, -8)
    assert_point_close(t.inverse().apply(t.apply(p)), p)


def test_parts_read_back() raises:
    var t = Transform(
        translation=Vector(5, -2), rotation=-2.5, scale_x=3, scale_y=-0.25
    )
    assert_equal(t.translation(), Vector(5, -2))
    assert_almost_equal(t.rotation(), -2.5, atol=1e-12)
    assert_almost_equal(t.scale_x(), 3, atol=1e-12)
    assert_almost_equal(t.scale_y(), -0.25, atol=1e-12)
    assert_equal(Transform().rotation(), 0)
    assert_equal(Transform().scale_x(), 1)
    assert_equal(Transform().scale_y(), 1)


def test_parts_rebuild_a_mirrored_or_flat_transform() raises:
    for t in [
        Transform(scale_x=-1),
        Transform(scale=-2, rotation=1),
        Transform(rotation=1, scale_x=0, scale_y=2),
        Transform(rotation=1, scale_x=2, scale_y=0),
        Transform(scale=0),
    ]:
        var rebuilt = Transform(
            translation=t.translation(),
            rotation=t.rotation(),
            scale_x=t.scale_x(),
            scale_y=t.scale_y(),
        )
        assert_matrix_close(Matrix[3, 3](rebuilt), Matrix[3, 3](t))


def test_is_invertible() raises:
    assert_true(Transform().is_invertible())
    assert_true(Transform(scale_x=-1e-9, rotation=1).is_invertible())
    assert_true(Transform(scale=1e-100).is_invertible())
    assert_false(Transform(scale=0).is_invertible())
    assert_false(Transform(scale_y=0, rotation=0.3).is_invertible())
    assert_false(Transform(scale=nan[DType.float64]()).is_invertible())


def test_a_flat_combination_is_not_invertible() raises:
    # Rounding can leave the determinant of these just beside 0.
    for i in range(1, 200):
        var turn = Transform(rotation=Float64(i) * 0.37, scale=1.3)
        var flat = turn @ Transform(scale_y=0) @ turn @ turn
        assert_false(flat.is_invertible(), String(i))
    # Rows three times each other, but for rounding in their small entries.
    var nearly = Matrix[3, 3](1, 1e-6, 0, 3, 3.0000000003e-6, 0, 0, 0, 1)
    assert_false(Transform(nearly).is_invertible())


def test_from_matrix_round_trips() raises:
    var m = Matrix[3, 3](1, 2, 3, 4, 5, 6, 0, 0, 1)
    assert_equal(Matrix[3, 3](Transform(m)), m)


def test_equality() raises:
    assert_equal(Transform(scale=2), Transform(scale_x=2, scale_y=2))
    assert_true(Transform(scale=2) != Transform(scale=3))


def test_prints_as_source() raises:
    assert_equal(
        String(Transform(translation=Vector(3, 4))),
        "Transform(" + String(Matrix[3, 3](1, 0, 3, 0, 1, 4, 0, 0, 1)) + ")",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
