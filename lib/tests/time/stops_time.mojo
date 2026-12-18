"""The calls in `time` that stop the program, one case each, run by
test_time_stops.mojo (see lib/tests/README.md)."""

from std.sys import argv

from create import *


def main() raises:
    var which = String(argv()[1])
    if which == "days-in-month":
        _ = DateTime.days_in_month(2026, 13)
