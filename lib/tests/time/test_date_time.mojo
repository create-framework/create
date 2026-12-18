from std.testing import TestSuite, assert_equal, assert_false, assert_true
from create.time.date_time import DateTime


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


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
