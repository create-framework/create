"""The calls in `math` that stop the program; the cases are in
stops_math.mojo."""

from std.testing import TestSuite

from _stops import assert_stops


def test_random_int_needs_high_above_low() raises:
    assert_stops(
        "stops_math.mojo",
        "int-reversed",
        "Random.int: high must be more than low, got low=5, high=2",
    )
    assert_stops(
        "stops_math.mojo",
        "int-empty",
        "Random.int: high must be more than low, got low=5, high=5",
    )


def test_random_float_needs_high_at_least_low() raises:
    assert_stops(
        "stops_math.mojo",
        "float-reversed",
        "Random.float: high must be at least low, got low=1.0, high=0.0",
    )


def test_random_choice_needs_an_item() raises:
    assert_stops(
        "stops_math.mojo",
        "choice-empty",
        "Random.choice: items must not be empty",
    )


def test_noise_needs_a_field() raises:
    assert_stops(
        "stops_math.mojo",
        "noise-octaves",
        "Noise: octaves must be 1 or more, got 0",
    )
    assert_stops(
        "stops_math.mojo",
        "noise-falloff",
        "Noise: falloff must be finite and more than 0, got -0.5",
    )
    assert_stops(
        "stops_math.mojo",
        "noise-feature-size",
        "Noise: feature_size must be finite and more than 0, got 0.0",
    )


def test_noise_needs_finite_settings() raises:
    assert_stops(
        "stops_math.mojo",
        "noise-infinite-falloff",
        "Noise: falloff must be finite and more than 0, got inf",
    )
    assert_stops(
        "stops_math.mojo",
        "noise-infinite-feature-size",
        "Noise: feature_size must be finite and more than 0, got inf",
    )


def test_random_bool_needs_a_chance_from_0_to_1() raises:
    assert_stops(
        "stops_math.mojo",
        "bool-above",
        "Random.bool: chance must be from 0 to 1, got 50.0",
    )
    assert_stops(
        "stops_math.mojo",
        "bool-below",
        "Random.bool: chance must be from 0 to 1, got -0.5",
    )
    assert_stops(
        "stops_math.mojo",
        "bool-nan",
        "Random.bool: chance must be from 0 to 1, got nan",
    )


def test_random_gaussian_needs_a_deviation_of_0_or_more() raises:
    assert_stops(
        "stops_math.mojo",
        "gaussian-negative",
        "Random.gaussian: deviation must be 0 or more, got -1.0",
    )
    assert_stops(
        "stops_math.mojo",
        "gaussian-nan",
        "Random.gaussian: deviation must be 0 or more, got nan",
    )


def test_a_magnitude_must_be_0_or_more() raises:
    assert_stops(
        "stops_math.mojo",
        "direction-negative",
        "Random.direction: magnitude must be 0 or more, got -2.0",
    )
    assert_stops(
        "stops_math.mojo",
        "with-magnitude-negative",
        "Vector.with_magnitude: magnitude must be 0 or more, got -2.0",
    )


def test_matrix_needs_every_value() raises:
    assert_stops(
        "stops_math.mojo",
        "matrix-count",
        "Matrix: a 2 by 2 matrix takes 4 values, got 2",
    )


def test_matrix_needs_an_entry_it_has() raises:
    assert_stops(
        "stops_math.mojo",
        "matrix-read-row",
        "Matrix.__getitem__: row must be from 0 to 1, got 2",
    )
    assert_stops(
        "stops_math.mojo",
        "matrix-read-column",
        "Matrix.__getitem__: column must be from 0 to 2, got 3",
    )
    assert_stops(
        "stops_math.mojo",
        "matrix-write-column",
        "Matrix.__setitem__: column must be from 0 to 2, got 3",
    )
    assert_stops(
        "stops_math.mojo",
        "matrix-write-negative",
        "Matrix.__setitem__: column must be from 0 to 2, got -1",
    )


def test_vector_limit_needs_a_cap_of_0_or_more() raises:
    assert_stops(
        "stops_math.mojo",
        "vector-limit",
        "Vector.limit: max_magnitude must be 0 or more, got -1.0",
    )


def test_move_towards_needs_a_step_of_0_or_more() raises:
    assert_stops(
        "stops_math.mojo",
        "vector-move-towards",
        "Vector.move_towards: distance must be 0 or more, got -1.0",
    )
    assert_stops(
        "stops_math.mojo",
        "point-move-towards",
        "Point.move_towards: distance must be 0 or more, got -1.0",
    )
    assert_stops(
        "stops_math.mojo",
        "move-towards",
        "move_towards: amount must be 0 or more, got -1.0",
    )
    assert_stops(
        "stops_math.mojo",
        "move-towards-32",
        "move_towards: amount must be 0 or more, got -1.0",
    )


def test_transform_needs_an_affine_matrix() raises:
    assert_stops(
        "stops_math.mojo",
        "transform-perspective",
        "Transform: the matrix's bottom row must be 0 0 1, got 0.0 1.0 1.0",
    )


def test_a_nan_that_would_be_kept_stops() raises:
    assert_stops(
        "stops_math.mojo",
        "noise-nan-falloff",
        "Noise: falloff must be finite and more than 0, got nan",
    )
    assert_stops(
        "stops_math.mojo",
        "noise-nan-feature-size",
        "Noise: feature_size must be finite and more than 0, got nan",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
