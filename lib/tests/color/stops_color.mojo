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
    elif which == "blend-mode":
        print(BlendMode(5))
    elif which == "blend-mode-negative":
        print(BlendMode(-1))
    elif which == "color-role":
        print(ColorRole(31))
    elif which == "color-role-negative":
        print(ColorRole(-1))
