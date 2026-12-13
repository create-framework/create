"""The calls in `geometry` that stop the program; the cases are in
stops_geometry.mojo."""

from std.testing import TestSuite

from _stops import assert_stops

comptime _NEEDS_OUTLINE = (
    ": needs an outline to add to: begin one with Shape(start) or begin_at,"
    " got an empty shape"
)


def test_shape_line_to_needs_an_outline() raises:
    assert_stops(
        "stops_geometry.mojo",
        "line-to-empty",
        String("Shape.line_to", _NEEDS_OUTLINE),
    )


def test_shape_quadratic_to_needs_an_outline() raises:
    assert_stops(
        "stops_geometry.mojo",
        "quadratic-to-empty",
        String("Shape.quadratic_to", _NEEDS_OUTLINE),
    )


def test_shape_bezier_to_needs_an_outline() raises:
    assert_stops(
        "stops_geometry.mojo",
        "bezier-to-empty",
        String("Shape.bezier_to", _NEEDS_OUTLINE),
    )


def test_shape_arc_to_needs_an_outline() raises:
    assert_stops(
        "stops_geometry.mojo",
        "arc-to-empty",
        String("Shape.arc_to", _NEEDS_OUTLINE),
    )


def test_shape_lines_to_needs_an_outline() raises:
    assert_stops(
        "stops_geometry.mojo",
        "lines-to-empty",
        String("Shape.lines_to", _NEEDS_OUTLINE),
    )


def test_shape_beziers_to_needs_an_outline() raises:
    assert_stops(
        "stops_geometry.mojo",
        "beziers-to-empty",
        String("Shape.beziers_to", _NEEDS_OUTLINE),
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
