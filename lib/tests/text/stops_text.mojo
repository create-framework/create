"""The calls in `text` that stop the program, one case each, run by
test_text_stops.mojo (see lib/tests/README.md)."""

from std.sys import argv

from create import *


def main() raises:
    var which = String(argv()[1])
    if which == "font-weight-low":
        print(FontWeight(99))
    elif which == "font-weight-high":
        print(FontWeight(901))
