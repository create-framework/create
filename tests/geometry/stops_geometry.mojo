"""The calls in `geometry` that stop the program, one case each, run by
test_geometry_stops.mojo (see tests/README.md)."""

from std.sys import argv

from create import *


def main() raises:
    var which = String(argv()[1])
    var empty = Shape()
    if which == "line-to-empty":
        _ = empty.line_to((1, 0))
    elif which == "quadratic-to-empty":
        _ = empty.quadratic_to((1, 1), (2, 0))
    elif which == "bezier-to-empty":
        _ = empty.bezier_to((1, 1), (2, 1), (3, 0))
    elif which == "arc-to-empty":
        _ = empty.arc_to((0, 0), 1)
    elif which == "lines-to-empty":
        _ = empty.lines_to([Point(1, 0)])
    elif which == "beziers-to-empty":
        _ = empty.beziers_to([Bezier((0, 0), (1, 1), (2, 1), (3, 0))])
