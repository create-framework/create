"""The calls in `time` that stop the program, one case each, run by
test_time_stops.mojo (see lib/tests/README.md)."""

from std.sys import argv

from create import *


def main() raises:
    var which = String(argv()[1])
    if which == "days-in-month":
        _ = DateTime.days_in_month(2026, 13)
    elif which == "weekday-month":
        _ = DateTime(2026, 0, 1, 0, 0, 0, 0).weekday()
    elif which == "day-of-year-day":
        _ = DateTime(2026, 2, 29, 0, 0, 0, 0).day_of_year()
    elif which == "time-of-day-hour":
        _ = DateTime(2026, 1, 1, 24, 0, 0, 0).time_of_day()
    elif which == "time-of-day-minute":
        _ = DateTime(2026, 1, 1, 0, 60, 0, 0).time_of_day()
    elif which == "time-of-day-second":
        _ = DateTime(2026, 1, 1, 0, 0, -1, 0).time_of_day()
    elif which == "time-of-day-millisecond":
        _ = DateTime(2026, 1, 1, 0, 0, 0, 1000).time_of_day()
