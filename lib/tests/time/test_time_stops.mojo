"""The calls in `time` that stop the program; the cases are in
stops_time.mojo."""

from std.testing import TestSuite

from _stops import assert_stops


def test_days_in_month_needs_a_month() raises:
    assert_stops(
        "stops_time.mojo",
        "days-in-month",
        "DateTime.days_in_month: month must be from 1 to 12, got 13",
    )


def test_weekday_needs_a_month() raises:
    assert_stops(
        "stops_time.mojo",
        "weekday-month",
        "DateTime.weekday: month must be from 1 to 12, got 0",
    )


def test_day_of_year_needs_a_day_the_month_has() raises:
    assert_stops(
        "stops_time.mojo",
        "day-of-year-day",
        (
            "DateTime.day_of_year: day must be from 1 to 28 in month 2 of 2026,"
            " got 29"
        ),
    )


def test_time_of_day_needs_each_part_in_range() raises:
    assert_stops(
        "stops_time.mojo",
        "time-of-day-hour",
        "DateTime.time_of_day: hour must be from 0 to 23, got 24",
    )
    assert_stops(
        "stops_time.mojo",
        "time-of-day-minute",
        "DateTime.time_of_day: minute must be from 0 to 59, got 60",
    )
    assert_stops(
        "stops_time.mojo",
        "time-of-day-second",
        "DateTime.time_of_day: second must be from 0 to 60, got -1",
    )
    assert_stops(
        "stops_time.mojo",
        "time-of-day-millisecond",
        "DateTime.time_of_day: millisecond must be from 0 to 999, got 1000",
    )


def test_format_needs_codes_it_knows() raises:
    assert_stops(
        "stops_time.mojo",
        "format-code",
        'DateTime.format: pattern has no code %Q, got "%H:%Q"',
    )
    assert_stops(
        "stops_time.mojo",
        "format-lone-percent",
        'DateTime.format: pattern must not end in a lone "%", got "100%"',
    )


def test_format_needs_every_field_in_range() raises:
    assert_stops(
        "stops_time.mojo",
        "format-month",
        "DateTime.format: month must be from 1 to 12, got 13",
    )
    assert_stops(
        "stops_time.mojo",
        "format-second",
        "DateTime.format: second must be from 0 to 60, got 61",
    )


def test_from_timestamp_needs_a_finite_number() raises:
    assert_stops(
        "stops_time.mojo",
        "from-timestamp-nan",
        "DateTime.from_timestamp: seconds must be a finite number, got nan",
    )


def test_from_timestamp_needs_a_date_the_calendar_holds() raises:
    assert_stops(
        "stops_time.mojo",
        "from-timestamp-far",
        (
            "DateTime.from_timestamp: seconds must give a date the system's"
            " calendar can hold, got 1e+30"
        ),
    )
    assert_stops(
        "stops_time.mojo",
        "from-timestamp-year",
        (
            "DateTime.from_timestamp: seconds must give a date the system's"
            " calendar can hold, got 9e+16"
        ),
    )


def test_timestamp_needs_every_field_in_range() raises:
    assert_stops(
        "stops_time.mojo",
        "timestamp-day",
        (
            "DateTime.timestamp: day must be from 1 to 30 in month 4 of 2026,"
            " got 31"
        ),
    )
    assert_stops(
        "stops_time.mojo",
        "timestamp-minute",
        "DateTime.timestamp: minute must be from 0 to 59, got -5",
    )


def test_timestamp_needs_a_year_the_calendar_holds() raises:
    assert_stops(
        "stops_time.mojo",
        "timestamp-year",
        (
            "DateTime.timestamp: year must be one the system's calendar can"
            " hold, got 4294969196"
        ),
    )


def test_request_frame_needs_a_finite_delay() raises:
    assert_stops(
        "stops_time.mojo",
        "request-frame-negative",
        "Time.request_frame: delay must be finite and 0 or more, got -1.0",
    )
    assert_stops(
        "stops_time.mojo",
        "request-frame-infinite",
        "Time.request_frame: delay must be finite and 0 or more, got inf",
    )


def test_every_needs_an_interval_and_a_start() raises:
    assert_stops(
        "stops_time.mojo",
        "every-zero",
        "Time.every: seconds must be more than 0, got 0.0",
    )
    assert_stops(
        "stops_time.mojo",
        "every-since",
        "Time.every: since must be a finite number, got nan",
    )


def test_add_needs_every_field_in_range() raises:
    assert_stops(
        "stops_time.mojo",
        "add-day",
        "DateTime.add: day must be from 1 to 28 in month 2 of 2026, got 29",
    )
    assert_stops(
        "stops_time.mojo",
        "add-hour",
        "DateTime.add: hour must be from 0 to 23, got 24",
    )


def test_add_needs_a_date_the_calendar_holds() raises:
    assert_stops(
        "stops_time.mojo",
        "add-far",
        (
            "DateTime.add: the result must be a date the system's calendar can"
            " hold, got years=0, months=0, days=9223372036854775807,"
            " hours=0.0, minutes=0.0, seconds=0.0"
        ),
    )
    assert_stops(
        "stops_time.mojo",
        "add-nan",
        (
            "DateTime.add: the result must be a date the system's calendar can"
            " hold, got years=0, months=0, days=0, hours=nan, minutes=0.0,"
            " seconds=0.0"
        ),
    )


def test_days_until_needs_two_dates() raises:
    assert_stops(
        "stops_time.mojo",
        "days-until-this",
        (
            "DateTime.days_until: day must be from 1 to 28 in month 2 of 2026,"
            " got 29"
        ),
    )
    assert_stops(
        "stops_time.mojo",
        "days-until-other",
        "DateTime.days_until: month must be from 1 to 12, got 13",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
