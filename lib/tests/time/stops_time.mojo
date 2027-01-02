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
    elif which == "from-timestamp-nan":
        _ = DateTime.from_timestamp(Float64(0.0) / 0.0)
    elif which == "from-timestamp-far":
        _ = DateTime.from_timestamp(1e30)
    elif which == "from-timestamp-year":
        _ = DateTime.from_timestamp(9e16)  # year 2.85 billion, past an int
    elif which == "timestamp-day":
        _ = DateTime(2026, 4, 31).timestamp()
    elif which == "timestamp-minute":
        _ = DateTime(2026, 4, 30, 0, -5).timestamp()
    elif which == "timestamp-year":
        # Past an `int`: cut down to one, it would read as 1900.
        _ = DateTime(1900 + 2**32, 1, 1).timestamp()
    elif which == "format-code":
        _ = DateTime(2026, 1, 1, 0, 0, 0, 0).format("%H:%Q")
    elif which == "format-lone-percent":
        _ = DateTime(2026, 1, 1, 0, 0, 0, 0).format("100%")
    elif which == "format-month":
        _ = DateTime(2026, 13, 1, 0, 0, 0, 0).format("%B")
    elif which == "format-second":
        _ = DateTime(2026, 1, 1, 0, 0, 61, 0).format("%S")
    elif which == "time-of-day-hour":
        _ = DateTime(2026, 1, 1, 24, 0, 0, 0).time_of_day()
    elif which == "time-of-day-minute":
        _ = DateTime(2026, 1, 1, 0, 60, 0, 0).time_of_day()
    elif which == "time-of-day-second":
        _ = DateTime(2026, 1, 1, 0, 0, -1, 0).time_of_day()
    elif which == "time-of-day-millisecond":
        _ = DateTime(2026, 1, 1, 0, 0, 0, 1000).time_of_day()
    elif which == "request-frame-negative":
        var time = Time()
        time.request_frame(delay=-1)
    elif which == "request-frame-infinite":
        var time = Time()
        time.request_frame(delay=Float64(1.0) / 0.0)
    elif which == "every-zero":
        _ = Time().every(0)
    elif which == "every-since":
        _ = Time().every(1, since=Float64(0.0) / 0.0)
    elif which == "add-day":
        _ = DateTime(2026, 2, 29).add(days=1)
    elif which == "add-hour":
        _ = DateTime(2026, 1, 1, 24).add(days=1)
    elif which == "add-far":
        _ = DateTime(2026, 1, 1).add(days=Int.max)
    elif which == "add-nan":
        _ = DateTime(2026, 1, 1).add(hours=Float64(0.0) / 0.0)
    elif which == "days-until-this":
        _ = DateTime(2026, 2, 29).days_until(DateTime(2026, 3, 1))
    elif which == "days-until-other":
        _ = DateTime(2026, 3, 1).days_until(DateTime(2026, 13, 1))
