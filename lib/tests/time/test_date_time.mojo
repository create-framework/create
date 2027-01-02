from std.testing import TestSuite, assert_equal, assert_false, assert_true
from create.time.date_time import DateTime, _date_of_day, _day_number


def test_now_reads_a_plausible_calendar() raises -> None:
    # A wrong struct tm offset or a missing 1900/1 correction lands outside
    # these ranges, so they catch layout bugs without pinning the date.
    var now = DateTime.now()
    assert_true(now.year >= 2026)
    assert_true(1 <= now.month <= 12)
    assert_true(1 <= now.day <= 31)
    assert_true(0 <= now.hour <= 23)
    assert_true(0 <= now.minute <= 59)
    assert_true(0 <= now.second <= 60)
    assert_true(0 <= now.millisecond <= 999)


def test_prints_in_keyword_form() raises -> None:
    var d = DateTime(
        year=2026,
        month=9,
        day=29,
        hour=14,
        minute=5,
        second=30,
        millisecond=250,
    )
    assert_equal(
        String(d),
        (
            "DateTime(year=2026, month=9, day=29, hour=14, minute=5,"
            " second=30, millisecond=250)"
        ),
    )


def test_a_leap_year_is_every_fourth_but_most_centuries() raises -> None:
    assert_true(DateTime.is_leap_year(2028))
    assert_true(DateTime.is_leap_year(2000))
    assert_false(DateTime.is_leap_year(2026))
    assert_false(DateTime.is_leap_year(1900))


def test_days_in_month_follow_the_calendar() raises -> None:
    var days: List[Int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    for month in range(1, 13):
        assert_equal(DateTime.days_in_month(2026, month), days[month - 1])
    assert_equal(DateTime.days_in_month(2028, 2), 29)
    assert_equal(DateTime.days_in_month(1900, 2), 28)


def _date(year: Int, month: Int, day: Int) -> DateTime:
    return DateTime(
        year=year,
        month=month,
        day=day,
        hour=0,
        minute=0,
        second=0,
        millisecond=0,
    )


def test_weekday_counts_from_sunday() raises -> None:
    assert_equal(_date(2026, 12, 18).weekday(), DateTime.FRIDAY)
    assert_equal(_date(2000, 1, 1).weekday(), DateTime.SATURDAY)
    assert_equal(_date(2024, 2, 29).weekday(), DateTime.THURSDAY)
    assert_equal(_date(2027, 1, 3).weekday(), DateTime.SUNDAY)


def test_day_of_year_runs_from_1_to_the_last_day() raises -> None:
    assert_equal(_date(2026, 1, 1).day_of_year(), 1)
    assert_equal(_date(2026, 3, 1).day_of_year(), 60)
    assert_equal(_date(2028, 3, 1).day_of_year(), 61)
    assert_equal(_date(2026, 12, 31).day_of_year(), 365)
    assert_equal(_date(2028, 12, 31).day_of_year(), 366)


def test_time_of_day_counts_seconds_since_midnight() raises -> None:
    assert_equal(_date(2026, 1, 1).time_of_day(), 0.0)
    var d = DateTime(
        year=2026,
        month=9,
        day=29,
        hour=14,
        minute=30,
        second=15,
        millisecond=250,
    )
    assert_equal(d.time_of_day(), 14 * 3600 + 30 * 60 + 15.25)


def test_the_names_start_with_january_and_sunday() raises -> None:
    assert_equal(len(DateTime.month_names()), 12)
    assert_equal(DateTime.month_names()[8], "September")
    assert_equal(DateTime.month_names(short=True)[8], "Sep")
    assert_equal(len(DateTime.weekday_names()), 7)
    assert_equal(DateTime.weekday_names()[DateTime.SUNDAY], "Sunday")
    assert_equal(DateTime.weekday_names(short=True)[DateTime.FRIDAY], "Fri")


def _afternoon() -> DateTime:
    return DateTime(
        year=2026,
        month=9,
        day=5,
        hour=14,
        minute=7,
        second=9,
        millisecond=0,
    )


def test_format_replaces_each_code() raises -> None:
    var d = _afternoon()
    assert_equal(d.format("%H:%M:%S"), "14:07:09")
    assert_equal(d.format("%A %d %B %Y"), "Saturday 05 September 2026")
    assert_equal(d.format("%a %b %y, day %j"), "Sat Sep 26, day 248")
    assert_equal(d.format("%I:%M %p"), "02:07 PM")
    assert_equal(d.format("%F %T"), "2026-09-05 14:07:09")
    assert_equal(d.format("100%% at %m/%d"), "100% at 09/05")
    assert_equal(d.format("no codes"), "no codes")


def test_a_dash_leaves_out_the_padding() raises -> None:
    var d = _afternoon()
    assert_equal(d.format("%-d %B, %-I %p"), "5 September, 2 PM")
    assert_equal(d.format("%-m/%-d %-H:%-M:%-S"), "9/5 14:7:9")
    assert_equal(_date(2026, 1, 9).format("%-j %j"), "9 009")


def test_twelve_hour_clock_runs_from_12_to_11() raises -> None:
    assert_equal(_date(2026, 1, 1).format("%I %p"), "12 AM")
    var noon = DateTime(
        year=2026,
        month=1,
        day=1,
        hour=12,
        minute=0,
        second=0,
        millisecond=0,
    )
    assert_equal(noon.format("%I %p"), "12 PM")


def test_a_date_alone_is_midnight() raises -> None:
    var d = DateTime(2027, 1, 1)
    assert_equal(d.hour, 0)
    assert_equal(d.minute, 0)
    assert_equal(d.second, 0)
    assert_equal(d.millisecond, 0)
    assert_equal(DateTime(2027, 1, 1, 9, 30).minute, 30)


def test_with_changes_only_what_it_names() raises -> None:
    var d = _afternoon()
    var midnight = d.with(hour=0, minute=0, second=0)
    assert_equal(String(midnight), String(DateTime(2026, 9, 5)))
    assert_equal(d.with(year=2027).year, 2027)
    assert_equal(d.with(year=2027).day, 5)
    assert_equal(d.hour, 14)


def test_a_timestamp_reads_back_as_the_same_moment() raises -> None:
    var d = DateTime(2026, 9, 5, 14, 7, 9, 250)
    assert_equal(String(DateTime.from_timestamp(d.timestamp())), String(d))
    var now = DateTime.now()
    assert_equal(String(DateTime.from_timestamp(now.timestamp())), String(now))


def test_timestamps_count_seconds() raises -> None:
    # January, when no clocks change.
    var day = (
        DateTime(2027, 1, 13).timestamp() - DateTime(2027, 1, 12).timestamp()
    )
    assert_equal(day, 86400.0)
    var later = DateTime(2027, 1, 12, 0, 0, 1, 500).timestamp()
    assert_equal(later - DateTime(2027, 1, 12).timestamp(), 1.5)


def test_a_timestamp_can_be_a_second_before_1970() raises -> None:
    # -1 is also what libc gives for a date it can't hold.
    var d = DateTime.from_timestamp(-1)
    assert_equal(d.timestamp(), -1.0)


def test_a_timestamp_holds_a_year_far_away() raises -> None:
    # Its seconds are below 2**53, so a `Float64` holds them exactly in any
    # time zone.
    var d = DateTime(200_000_000, 6, 1)
    assert_equal(String(DateTime.from_timestamp(d.timestamp())), String(d))


def test_a_timestamp_keeps_its_fraction_as_milliseconds() raises -> None:
    var start = DateTime(2027, 1, 12).timestamp()
    var d = DateTime.from_timestamp(start + 2.75)
    assert_equal(d.second, 2)
    assert_equal(d.millisecond, 750)
    for millisecond in range(1000):
        var back = DateTime.from_timestamp(start + Float64(millisecond) / 1000)
        assert_equal(back.millisecond, millisecond)
    assert_equal(DateTime.from_timestamp(start + 0.9996).second, 1)


def test_dates_compare_as_their_moments() raises -> None:
    var d = _afternoon()
    assert_true(d == _afternoon())
    assert_true(d != d.with(millisecond=1))
    assert_true(d < d.with(millisecond=1))
    assert_true(d.with(month=8, day=31) < d)
    assert_true(d.with(year=2027, month=1) > d)
    assert_true(d <= d and d >= d)
    assert_false(d < d)


def test_add_moves_the_date_and_keeps_the_time() raises -> None:
    var d = _afternoon()
    assert_true(d.add() == d)
    assert_true(d.add(days=30) == d.with(month=10, day=5))
    assert_true(d.add(days=-5) == d.with(month=8, day=31))
    assert_true(d.add(months=4) == d.with(year=2027, month=1))
    assert_true(d.add(months=-9) == d.with(year=2025, month=12))
    assert_true(d.add(years=-1, months=12, days=1) == d.with(day=6))


def test_add_ends_in_a_day_the_month_has() raises -> None:
    assert_true(_date(2026, 1, 31).add(months=1) == _date(2026, 2, 28))
    assert_true(_date(2028, 1, 31).add(months=1) == _date(2028, 2, 29))
    assert_true(_date(2028, 2, 29).add(years=1) == _date(2029, 2, 28))
    assert_true(_date(2028, 2, 29).add(years=4) == _date(2032, 2, 29))
    # The months come before the days.
    assert_true(_date(2026, 1, 31).add(months=1, days=1) == _date(2026, 3, 1))


def test_add_carries_time_into_the_date() raises -> None:
    # January, when no clocks change.
    var d = DateTime(2027, 1, 12, 23, 30, 0, 900)
    assert_true(d.add(hours=1) == DateTime(2027, 1, 13, 0, 30, 0, 900))
    assert_true(d.add(minutes=-30.5) == DateTime(2027, 1, 12, 22, 59, 30, 900))
    assert_true(d.add(seconds=0.1) == DateTime(2027, 1, 12, 23, 30, 1))
    assert_true(d.add(days=1, hours=0.5) == DateTime(2027, 1, 14, 0, 0, 0, 900))


def test_added_hours_are_time_that_passes() raises -> None:
    # On every day of a year, so on the days the clocks change too, in any
    # time zone that changes them.
    for day in range(365):
        var noon = DateTime(2027, 1, 1, 12).add(days=day)
        var later = noon.add(hours=24)
        assert_equal(later.timestamp() - noon.timestamp(), 86400.0)


def test_days_until_counts_dates() raises -> None:
    var evening = DateTime(2026, 12, 31, 23, 59)
    assert_equal(evening.days_until(_date(2027, 1, 1)), 1)
    assert_equal(evening.days_until(_date(2026, 12, 31)), 0)
    assert_equal(_date(2027, 1, 1).days_until(evening), -1)
    assert_equal(_date(2028, 1, 1).days_until(_date(2029, 1, 1)), 366)


def test_a_day_number_reads_back_as_its_date() raises -> None:
    assert_equal(_day_number(1970, 1, 1), 0)
    assert_equal(_day_number(2000, 3, 1), 11017)
    # Every day of 900 years, across years below 0 and a 400-year cycle.
    var number = _day_number(-450, 1, 1)
    for year in range(-450, 450):
        for month in range(1, 13):
            for day in range(1, DateTime.days_in_month(year, month) + 1):
                var date = _date_of_day(number)
                assert_true(date == (year, month, day))
                number += 1
    assert_equal(number, _day_number(450, 1, 1))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
