"""The calls in `geometry` that stop the program; the cases are in
stops_geometry.mojo."""

from std.testing import TestSuite

from _stops import assert_stops

comptime _NEEDS_OUTLINE = (
    ": needs an outline to add to: begin one with Path(start) or begin_at,"
    " got an empty path"
)


def test_path_line_to_needs_an_outline() raises:
    assert_stops(
        "stops_geometry.mojo",
        "line-to-empty",
        String("Path.line_to", _NEEDS_OUTLINE),
    )


def test_path_quadratic_to_needs_an_outline() raises:
    assert_stops(
        "stops_geometry.mojo",
        "quadratic-to-empty",
        String("Path.quadratic_to", _NEEDS_OUTLINE),
    )


def test_path_bezier_to_needs_an_outline() raises:
    assert_stops(
        "stops_geometry.mojo",
        "bezier-to-empty",
        String("Path.bezier_to", _NEEDS_OUTLINE),
    )


def test_path_arc_to_needs_an_outline() raises:
    assert_stops(
        "stops_geometry.mojo",
        "arc-to-empty",
        String("Path.arc_to", _NEEDS_OUTLINE),
    )


def test_path_lines_to_needs_an_outline() raises:
    assert_stops(
        "stops_geometry.mojo",
        "lines-to-empty",
        String("Path.lines_to", _NEEDS_OUTLINE),
    )


def test_path_beziers_to_needs_an_outline() raises:
    assert_stops(
        "stops_geometry.mojo",
        "beziers-to-empty",
        String("Path.beziers_to", _NEEDS_OUTLINE),
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
