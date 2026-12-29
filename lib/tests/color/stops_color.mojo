"""The calls in `color` that stop the program, one case each, run by
test_color_stops.mojo (see lib/tests/README.md)."""

from std.sys import argv

from create import *


def main() raises:
    var which = String(argv()[1])
    if which == "hex-alpha":
        _ = Color.hex(0x336699FF)
    elif which == "hex-negative":
        _ = Color.hex(-1)
