"""Wall-clock date and time, read from libc: the Mojo standard library has no
calendar API, only monotonic counters.

`clock_gettime(CLOCK_REALTIME)` fills a `timespec`
`{ time_t tv_sec; long tv_nsec; }` (two 8-byte fields on 64-bit Linux and
macOS), and `localtime_r` breaks a `time_t` into a `struct tm`, which
`mktime` turns back. Its first nine fields are 4-byte `int`s: `tm_sec`,
`tm_min`, `tm_hour`, `tm_mday`, `tm_mon` (0-based), `tm_year` (years since
1900), `tm_wday`, `tm_yday`, and `tm_isdst`. The rest of `struct tm` differs
by platform but is never larger than 64 bytes, so a 16-int buffer covers it.
"""

from std.ffi import external_call
from std.reflection import SourceLocation, call_location

from create._stop import _stop
from create.math import Number, floor, is_finite

comptime _CLOCK_REALTIME: Int32 = 0
comptime _TM_INTS = 16
comptime _TM_SECOND = 0
comptime _TM_MINUTE = 1
comptime _TM_HOUR = 2
comptime _TM_DAY = 3
comptime _TM_MONTH = 4
comptime _TM_YEAR = 5
comptime _TM_WEEKDAY = 6
comptime _TM_IS_DST = 8
comptime _MOST_SECONDS = 1e17
"""The most seconds from 1970, either way, `_from_unix` hands libc: about
three billion years, far past any year libc's calendar holds, and well
inside `Int64`."""

comptime _MOST_YEARS = 2e9
"""How far from year 0 `add` may reach: inside the `int` libc keeps a year
in."""


struct DateTime(
    Comparable, Copyable, Equatable, ImplicitlyCopyable, Movable, Writable
):
    """A calendar date and local time of day, read all at once.

    `DateTime.now()` takes one reading, so its fields always agree with each
    other: reading hour and minute from separate clock calls can straddle a
    rollover and report 13:59 at 12:59:59.999. Unlike `app.time`, this is
    the computer's clock, not the run's: it doesn't start at zero, and a
    headless run sees the real date.
    """

    comptime SUNDAY = 0
    """What `weekday()` gives on a Sunday."""
    comptime MONDAY = 1
    """What `weekday()` gives on a Monday."""
    comptime TUESDAY = 2
    """What `weekday()` gives on a Tuesday."""
    comptime WEDNESDAY = 3
    """What `weekday()` gives on a Wednesday."""
    comptime THURSDAY = 4
    """What `weekday()` gives on a Thursday."""
    comptime FRIDAY = 5
    """What `weekday()` gives on a Friday."""
    comptime SATURDAY = 6
    """What `weekday()` gives on a Saturday."""

    var year: Int
    """The full year, such as 2026."""

    var month: Int
    """1 (January) to 12 (December)."""

    var day: Int
    """Day of the month, from 1."""

    var hour: Int
    """0 to 23."""

    var minute: Int
    """0 to 59."""

    var second: Int
    """0 to 59, or 60 during a leap second."""

    var millisecond: Int
    """0 to 999, for motion smoother than whole seconds."""

    def __init__(
        out self,
        year: Int,
        month: Int,
        day: Int,
        hour: Int = 0,
        minute: Int = 0,
        second: Int = 0,
        millisecond: Int = 0,
    ):
        """A date and time of day, at midnight unless given a time:
        `DateTime(2027, 1, 1)` is the start of 2027.

        The fields are kept as given. The calls that read the calendar from
        them, such as `weekday()`, stop the program on a field outside its
        range.
        """
        self.year = year
        self.month = month
        self.day = day
        self.hour = hour
        self.minute = minute
        self.second = second
        self.millisecond = millisecond

    def `with`(
        self,
        *,
        year: Optional[Int] = None,
        month: Optional[Int] = None,
        day: Optional[Int] = None,
        hour: Optional[Int] = None,
        minute: Optional[Int] = None,
        second: Optional[Int] = None,
        millisecond: Optional[Int] = None,
    ) -> DateTime:
        """This date and time with the fields named changed, and the rest
        kept.

        `now.with(hour=0, minute=0, second=0, millisecond=0)` is the
        midnight that started today. The fields are kept as given, as the
        constructor keeps them, so a new month or year can leave a day it
        doesn't have, such as 29 February in 2027. To move a date, use
        `add`, which always gives a real one.
        """
        return DateTime(
            year.or_else(self.year),
            month.or_else(self.month),
            day.or_else(self.day),
            hour.or_else(self.hour),
            minute.or_else(self.minute),
            second.or_else(self.second),
            millisecond.or_else(self.millisecond),
        )

    @always_inline
    def add(
        self,
        *,
        years: Int = 0,
        months: Int = 0,
        days: Int = 0,
        hours: Number = 0,
        minutes: Number = 0,
        seconds: Number = 0,
    ) -> Self:
        """The date and time this much later, or earlier for amounts below
        0.

        ```mojo
        # In `update`:
        var now = DateTime.now()
        var tomorrow = now.add(days=1)
        var last_month = now.add(months=-1)
        var alarm = now.add(hours=1.5)
        ```

        The years and months are added first, then the days, then the rest.

        - **Years, months, and days move the date** and keep the time of day.
          A day the new month doesn't have becomes its last: a month after
          31 January is 28 February, or 29 February in a leap year.
        - **Hours, minutes, and seconds are time that passes,** to the
          millisecond, and can be fractions. They carry into the date, and
          count the hour that is skipped or repeated on a night the clocks
          change, so `hours=24` can give another time of day than `days=1`.

        A field outside its range, an amount that isn't finite, or a result
        too far from 1970 for the system's calendar stops the program.
        """
        self._check_date("DateTime.add", call_location())
        self._check_time("DateTime.add", call_location())
        var time = (
            Float64(hours) * 3600 + Float64(minutes) * 60 + Float64(seconds)
        )
        var result = self._add(years, months, days, time)
        if not result:
            _stop(
                "DateTime.add",
                String(
                    (
                        "the result must be a date the system's calendar can"
                        " hold, got years="
                    ),
                    years,
                    ", months=",
                    months,
                    ", days=",
                    days,
                    ", hours=",
                    Float64(hours),
                    ", minutes=",
                    Float64(minutes),
                    ", seconds=",
                    Float64(seconds),
                ),
                call_location(),
            )
        return result.take()

    def _add(
        self, years: Int, months: Int, days: Int, seconds: Float64
    ) -> Optional[DateTime]:
        """`add()`, for fields already checked, with its hours, minutes, and
        seconds as `seconds`, or `None` where the result is too far away."""
        # How far the amounts could reach, as a `Float64`, which can't
        # overflow as the sums below could.
        var reach = (
            abs(Float64(self.year))
            + abs(Float64(years))
            + abs(Float64(months)) / 12
            + abs(Float64(days)) / 365
            + abs(seconds) / (365 * 86400)
        )
        if not reach <= _MOST_YEARS:  # NaN included
            return None
        var month = (self.year + years) * 12 + self.month - 1 + months
        var year = month // 12
        month = month % 12 + 1
        var day = min(self.day, _days_in_month(year, month))
        if days != 0:
            year, month, day = _date_of_day(
                _day_number(year, month, day) + days
            )
        var date = self.with(year=year, month=month, day=day)
        if seconds == 0.0:
            return date
        var start = date._unix_seconds()
        if not start:
            return None
        return _from_unix(
            Float64(start.value()) + Float64(self.millisecond) / 1000 + seconds
        )

    @always_inline
    def days_until(self, other: DateTime) -> Int:
        """How many days after this date `other` is: 0 on the same date, 1
        when `other` is tomorrow, and below 0 when it is in the past.

        It counts dates, whatever the times of day, so late on 31 December
        is 1 day until 1 January. For the time between two moments, subtract
        their `timestamp()`s. A month that isn't from 1 to 12, or a day the
        month doesn't have, in either date stops the program.
        """
        self._check_date("DateTime.days_until", call_location())
        other._check_date("DateTime.days_until", call_location())
        return _day_number(other.year, other.month, other.day) - _day_number(
            self.year, self.month, self.day
        )

    @staticmethod
    def now() -> DateTime:
        """The current local date and time, in the system's time zone."""
        var timespec = Array[Int64, 2](fill=0)
        _ = external_call["clock_gettime", Int32](
            _CLOCK_REALTIME, timespec.unsafe_ptr()
        )
        return _local(timespec[0], Int(timespec[1]) // 1_000_000).value()

    @staticmethod
    @always_inline
    def from_timestamp(seconds: Number) -> Self:
        """The local date and time `seconds` after the start of 1970 in UTC,
        the Unix time `timestamp()` gives: what reads a saved timestamp
        back.

        A fraction of a second is kept as milliseconds. A NaN or infinite
        `seconds`, or one so far from 1970 that the system's calendar can't
        give its date, stops the program.
        """
        var value = Float64(seconds)
        if not is_finite(value):
            _stop(
                "DateTime.from_timestamp",
                String("seconds must be a finite number, got ", value),
                call_location(),
            )
        var local = _from_unix(value)
        if not local:
            _stop(
                "DateTime.from_timestamp",
                String(
                    (
                        "seconds must give a date the system's calendar can"
                        " hold, got "
                    ),
                    value,
                ),
                call_location(),
            )
        return local.take()

    @always_inline
    def timestamp(self) -> Float64:
        """This local date and time as Unix time: the seconds since the start
        of 1970 in UTC, milliseconds included.

        It is one number that sorts and subtracts as the moments do, so it
        is what to keep in a save file: `DateTime.from_timestamp` reads it
        back. `target.timestamp() - now.timestamp()` is the seconds left
        until `target`, for a countdown; `days_until` counts the days. On the night the clocks change, a
        time the clocks skip is taken as the time an hour later, and a time
        they repeat as either of the two. A field outside its range, or a
        year too far from 1970 for the system's calendar, stops the program.

        It is exact to the millisecond for more than 200,000 years either
        side of 1970. Further away, a `Float64` can't hold every moment, so
        the timestamp is rounded to one it can.
        """
        self._check_date("DateTime.timestamp", call_location())
        self._check_time("DateTime.timestamp", call_location())
        var seconds = self._unix_seconds()
        if not seconds:
            _stop(
                "DateTime.timestamp",
                String(
                    "year must be one the system's calendar can hold, got ",
                    self.year,
                ),
                call_location(),
            )
        return Float64(seconds.value()) + Float64(self.millisecond) / 1000

    def _unix_seconds(self) -> Optional[Int64]:
        """The whole seconds of `timestamp()`, for fields already checked, or
        `None` where libc can't hold the date, such as a year too large for
        its `int`."""
        var years = self.year - 1900
        if years != Int(Int32(years)):
            return None
        var tm = Array[Int32, _TM_INTS](fill=0)
        tm[_TM_YEAR] = Int32(years)
        tm[_TM_MONTH] = Int32(self.month - 1)
        tm[_TM_DAY] = Int32(self.day)
        tm[_TM_HOUR] = Int32(self.hour)
        tm[_TM_MINUTE] = Int32(self.minute)
        tm[_TM_SECOND] = Int32(self.second)
        tm[_TM_IS_DST] = -1  # whether summer time applies is mktime's to say
        # -1 is both mktime's failure and a real time, a second before 1970.
        # Only a success fills in the weekday.
        tm[_TM_WEEKDAY] = -1
        var seconds = external_call["mktime", Int64](tm.unsafe_ptr())
        if tm[_TM_WEEKDAY] == -1:
            return None
        return seconds

    @always_inline
    def weekday(self) -> Int:
        """The day of the week, from `DateTime.SUNDAY` (0) to
        `DateTime.SATURDAY` (6).

        ```mojo
        # In `update`:
        var day = DateTime.now().weekday()
        if day == DateTime.SATURDAY or day == DateTime.SUNDAY:
            canvas.text("Weekend!", (0, 0))
        ```

        A month that isn't from 1 to 12, or a day the month doesn't have,
        stops the program.
        """
        self._check_date("DateTime.weekday", call_location())
        return self._weekday()

    @always_inline
    def day_of_year(self) -> Int:
        """Which day of its year this is, from 1 (1 January) to 365, or 366
        on 31 December of a leap year.

        It changes once a day, so it makes a daily seed:
        `Random(now.year * 1000 + now.day_of_year())` gives every player the
        same puzzle today, and a new one tomorrow. A month that isn't from 1
        to 12, or a day the month doesn't have, stops the program.
        """
        self._check_date("DateTime.day_of_year", call_location())
        return self._day_of_year()

    def _weekday(self) -> Int:
        """`weekday()`, for a date already checked."""
        # Sakamoto's method: January and February count as months of the
        # year before, so a leap day falls at the end of a year.
        var offsets: List[Int] = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4]
        var y = self.year - 1 if self.month < 3 else self.year
        return (
            y
            + y // 4
            - y // 100
            + y // 400
            + offsets[self.month - 1]
            + self.day
        ) % 7

    def _day_of_year(self) -> Int:
        """`day_of_year()`, for a date already checked."""
        var day = self.day
        for month in range(1, self.month):
            day += _days_in_month(self.year, month)
        return day

    @always_inline
    def time_of_day(self) -> Float64:
        """The seconds since midnight, milliseconds included: from 0 to just
        under 86,400.

        It moves smoothly, so it can drive a clock's hands or a sky that
        follows the real day. `time_of_day() / 3600` is the hour as a
        fraction, such as 14.5 at half past two in the afternoon. An hour,
        minute, second, or millisecond outside its range stops the program.
        """
        self._check_time("DateTime.time_of_day", call_location())
        return (
            Float64(self.hour * 3600 + self.minute * 60 + self.second)
            + Float64(self.millisecond) / 1000
        )

    @always_inline
    def format(self, pattern: String) -> String:
        """This date and time as text, laid out by `pattern`.

        Each code in `pattern` is replaced by a part of the date or time,
        using the codes of C's `strftime`, and everything else is kept as it
        is:

        | Code | Gives | Such as |
        |---|---|---|
        | `%Y` | The year | `2026` |
        | `%y` | The year's last two digits | `26` |
        | `%m` | The month, two digits | `09` |
        | `%B`, `%b` | The month's name, in full or short | `September`, `Sep` |
        | `%d` | The day of the month, two digits | `05` |
        | `%A`, `%a` | The weekday's name, in full or short | `Saturday`, `Sat` |
        | `%j` | The day of the year, three digits | `248` |
        | `%H` | The hour from 0 to 23, two digits | `14` |
        | `%I` | The hour from 1 to 12, two digits | `02` |
        | `%p` | `AM` or `PM` | `PM` |
        | `%M` | The minute, two digits | `07` |
        | `%S` | The second, two digits | `09` |
        | `%F` | The date, as `%Y-%m-%d` | `2026-09-05` |
        | `%T` | The time, as `%H:%M:%S` | `14:07:09` |
        | `%%` | A `%` | `%` |

        A `-` after the `%` leaves out the padding, as in `%-d` for `5` and
        `%-I` for `2`:

        ```mojo
        # In `update`:
        var now = DateTime.now()
        canvas.text(now.format("%H:%M:%S"), (0, 40))  # 14:07:09
        canvas.text(now.format("%A %-d %B %Y"), (0, 0))  # Saturday 5 September 2026
        ```

        The names are English, as `month_names()` and `weekday_names()`
        give them. A code not in the table, or a field outside its range,
        stops the program.
        """
        self._check_date("DateTime.format", call_location())
        self._check_time("DateTime.format", call_location())
        var text = String()
        var after_percent = False
        var unpadded = False
        for piece in pattern.codepoint_slices():
            if not after_percent:
                if piece == "%":
                    after_percent = True
                else:
                    text += piece
                continue
            if piece == "-" and not unpadded:
                unpadded = True
                continue
            var width = 0 if unpadded else 2
            if piece == "Y":
                text += String(self.year)
            elif piece == "y":
                text += _padded(self.year % 100, width)
            elif piece == "m":
                text += _padded(self.month, width)
            elif piece == "B":
                text += DateTime.month_names()[self.month - 1]
            elif piece == "b":
                text += DateTime.month_names(short=True)[self.month - 1]
            elif piece == "d":
                text += _padded(self.day, width)
            elif piece == "A":
                text += DateTime.weekday_names()[self._weekday()]
            elif piece == "a":
                text += DateTime.weekday_names(short=True)[self._weekday()]
            elif piece == "j":
                text += _padded(self._day_of_year(), 0 if unpadded else 3)
            elif piece == "H":
                text += _padded(self.hour, width)
            elif piece == "I":
                text += _padded((self.hour + 11) % 12 + 1, width)
            elif piece == "p":
                text += "AM" if self.hour < 12 else "PM"
            elif piece == "M":
                text += _padded(self.minute, width)
            elif piece == "S":
                text += _padded(self.second, width)
            elif piece == "F":
                text += String(
                    self.year,
                    "-",
                    _padded(self.month, 2),
                    "-",
                    _padded(self.day, 2),
                )
            elif piece == "T":
                text += String(
                    _padded(self.hour, 2),
                    ":",
                    _padded(self.minute, 2),
                    ":",
                    _padded(self.second, 2),
                )
            elif piece == "%" and not unpadded:
                text += "%"
            else:
                _stop(
                    "DateTime.format",
                    String(
                        "pattern has no code %",
                        "-" if unpadded else "",
                        piece,
                        ', got "',
                        pattern,
                        '"',
                    ),
                    call_location(),
                )
            after_percent = False
            unpadded = False
        if after_percent:
            _stop(
                "DateTime.format",
                String(
                    'pattern must not end in a lone "%", got "', pattern, '"'
                ),
                call_location(),
            )
        return text^

    @staticmethod
    def month_names(*, short: Bool = False) -> List[String]:
        """The months' names in English, from January to December, or from
        Jan to Dec with `short=True`.

        `DateTime.month_names()[now.month - 1]` is this month's name, and
        `Dropdown(DateTime.month_names(), rect)` lets the player pick one.
        """
        if short:
            return [
                "Jan",
                "Feb",
                "Mar",
                "Apr",
                "May",
                "Jun",
                "Jul",
                "Aug",
                "Sep",
                "Oct",
                "Nov",
                "Dec",
            ]
        return [
            "January",
            "February",
            "March",
            "April",
            "May",
            "June",
            "July",
            "August",
            "September",
            "October",
            "November",
            "December",
        ]

    @staticmethod
    def weekday_names(*, short: Bool = False) -> List[String]:
        """The weekdays' names in English, from Sunday to Saturday, or from
        Sun to Sat with `short=True`.

        They start on Sunday, as `weekday()` counts, so
        `DateTime.weekday_names()[now.weekday()]` is today's name. A
        calendar whose weeks start on Monday takes them from index 1, and
        Sunday last.
        """
        if short:
            return ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        return [
            "Sunday",
            "Monday",
            "Tuesday",
            "Wednesday",
            "Thursday",
            "Friday",
            "Saturday",
        ]

    @staticmethod
    def is_leap_year(year: Int) -> Bool:
        """Whether `year` has 366 days, with a 29 February.

        A year divisible by 4 is a leap year, except a century year, which
        is one only when divisible by 400: 2028 and 2000 are leap years, and
        2026 and 1900 aren't.
        """
        return year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)

    @staticmethod
    @always_inline
    def days_in_month(year: Int, month: Int) -> Int:
        """How many days `month` of `year` has, from 28 to 31.

        February has 29 in a leap year and 28 otherwise. With the weekday of
        the 1st, it is what a calendar's grid needs:
        `DateTime.days_in_month(now.year, now.month)` is how many squares
        this month fills. A month that isn't from 1 to 12 stops the program.
        """
        _check_month("DateTime.days_in_month", month, call_location())
        return _days_in_month(year, month)

    def _check_date(self, subject: StaticString, at: SourceLocation):
        """Stop the program, naming `subject`, unless the month is from 1 to
        12 and the day one the month has."""
        _check_month(subject, self.month, at)
        var days = _days_in_month(self.year, self.month)
        if self.day < 1 or self.day > days:
            _stop(
                subject,
                String(
                    "day must be from 1 to ",
                    days,
                    " in month ",
                    self.month,
                    " of ",
                    self.year,
                    ", got ",
                    self.day,
                ),
                at,
            )

    def _check_time(self, subject: StaticString, at: SourceLocation):
        """Stop the program, naming `subject`, unless the hour, minute,
        second, and millisecond are each in their range."""
        if self.hour < 0 or self.hour > 23:
            _stop(
                subject,
                String("hour must be from 0 to 23, got ", self.hour),
                at,
            )
        if self.minute < 0 or self.minute > 59:
            _stop(
                subject,
                String("minute must be from 0 to 59, got ", self.minute),
                at,
            )
        if self.second < 0 or self.second > 60:
            _stop(
                subject,
                String("second must be from 0 to 60, got ", self.second),
                at,
            )
        if self.millisecond < 0 or self.millisecond > 999:
            _stop(
                subject,
                String(
                    "millisecond must be from 0 to 999, got ", self.millisecond
                ),
                at,
            )

    def __eq__(self, other: Self) -> Bool:
        """Whether the two show the same date and time, to the millisecond.

        A `DateTime` doesn't keep the time zone's offset, so two moments an
        hour apart, one from each pass through the hour the clocks repeat
        when summer time ends, can be equal.
        """
        return self._fields() == other._fields()

    def __lt__(self, other: Self) -> Bool:
        """Whether this comes before `other`: `now >= deadline` once the
        deadline has passed.

        Compares the date and time as the clock shows them, from the year
        down to the millisecond. A `DateTime` doesn't keep the time zone's
        offset, so in the hour the clocks repeat when summer time ends, a
        reading from the second pass can come before one from the first. A
        `DateTime` built by hand with a field outside its range, such as an
        hour of 25, compares by its fields rather than by the moment it
        would roll over to.
        """
        return self._fields() < other._fields()

    def _fields(
        self,
    ) -> Tuple[Int, Int, Int, Int, Int, Int, Int]:
        """The fields, from the year to the millisecond, to compare."""
        return (
            self.year,
            self.month,
            self.day,
            self.hour,
            self.minute,
            self.second,
            self.millisecond,
        )

    def write_to[W: Writer](self, mut writer: W):
        writer.write(
            "DateTime(year=",
            self.year,
            ", month=",
            self.month,
            ", day=",
            self.day,
            ", hour=",
            self.hour,
            ", minute=",
            self.minute,
            ", second=",
            self.second,
            ", millisecond=",
            self.millisecond,
            ")",
        )


def _days_in_month(year: Int, month: Int) -> Int:
    """How many days `month`, from 1 to 12, of `year` has."""
    if month == 2:
        return 29 if DateTime.is_leap_year(year) else 28
    if month == 4 or month == 6 or month == 9 or month == 11:
        return 30
    return 31


def _day_number(year: Int, month: Int, day: Int) -> Int:
    """The days from 1 January 1970 to a date, below 0 before it."""
    # Years are counted from March, so a leap day falls at the end of one,
    # and the months' lengths follow one formula. The calendar repeats every
    # 400 years, which are 146,097 days.
    var y = year - 1 if month < 3 else year
    var cycle = y // 400
    var year_of_cycle = y % 400
    var day_of_year = (153 * ((month + 9) % 12) + 2) // 5 + day - 1
    return (
        cycle * 146_097
        + year_of_cycle * 365
        + year_of_cycle // 4
        - year_of_cycle // 100
        + day_of_year
        - 719_468  # from 1 March of year 0 to 1970
    )


def _date_of_day(number: Int) -> Tuple[Int, Int, Int]:
    """The year, month, and day of a `_day_number`."""
    var days = number + 719_468
    var cycle = days // 146_097
    var day_of_cycle = days % 146_097
    var year_of_cycle = (
        day_of_cycle
        - day_of_cycle // 1460
        + day_of_cycle // 36_524
        - day_of_cycle // 146_096
    ) // 365
    var day_of_year = day_of_cycle - (
        year_of_cycle * 365 + year_of_cycle // 4 - year_of_cycle // 100
    )
    var from_march = (5 * day_of_year + 2) // 153
    var day = day_of_year - (153 * from_march + 2) // 5 + 1
    var month = from_march + 3 if from_march < 10 else from_march - 9
    var year = cycle * 400 + year_of_cycle + (1 if month < 3 else 0)
    return (year, month, day)


def _check_month(subject: StaticString, month: Int, at: SourceLocation):
    """Stop the program, naming `subject`, unless `month` is from 1 to 12."""
    if month < 1 or month > 12:
        _stop(subject, String("month must be from 1 to 12, got ", month), at)


def _padded(value: Int, width: Int) -> String:
    """`value` written with zeros in front, to at least `width` digits."""
    return String(value).ascii_rjust(width, "0")


def _from_unix(seconds: Float64) -> Optional[DateTime]:
    """The local date and time `seconds` of Unix time give, to the
    millisecond, or `None` where libc can't hold the date."""
    # Rounded, since a fraction such as 0.376 is stored a hair under.
    var whole = floor(seconds)
    var millisecond = Int(round((seconds - whole) * 1000))
    if millisecond == 1000:
        whole += 1
        millisecond = 0
    # Past `_MOST_SECONDS`, the year is too large for libc's calendar, and
    # the conversion to `Int64` could overflow.
    if abs(whole) > _MOST_SECONDS:
        return None
    return _local(Int64(whole), millisecond)


def _local(seconds: Int64, millisecond: Int) -> Optional[DateTime]:
    """The local date and time `seconds` of Unix time give, with
    `millisecond`, or `None` where libc can't break them into a date, such
    as a year too large for its `int`."""
    var time = Array[Int64, 1](fill=seconds)
    var tm = Array[Int32, _TM_INTS](fill=0)
    var result = external_call["localtime_r", Int](
        time.unsafe_ptr(), tm.unsafe_ptr()
    )
    if result == 0:
        return None
    return DateTime(
        year=Int(tm[_TM_YEAR]) + 1900,
        month=Int(tm[_TM_MONTH]) + 1,
        day=Int(tm[_TM_DAY]),
        hour=Int(tm[_TM_HOUR]),
        minute=Int(tm[_TM_MINUTE]),
        second=Int(tm[_TM_SECOND]),
        millisecond=millisecond,
    )
