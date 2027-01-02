"""The calls in `geometry` that stop the program, one case each, run by
test_geometry_stops.mojo (see lib/tests/README.md)."""

from std.sys import argv

from create import *


def main() raises:
    var which = String(argv()[1])
    if which == "align-low":
        print(Align(-1))
    elif which == "align-high":
        print(Align(9))
    elif which == "fill-rule-low":
        print(FillRule(-1))
    elif which == "fill-rule-high":
        print(FillRule(2))
