# DateTime

```mojo
struct DateTime
```

A calendar date and local time of day, read all at once.

`DateTime.now()` takes one reading, so its fields always agree with each
other: reading hour and minute from separate clock calls can straddle a
rollover and report 13:59 at 12:59:59.999. Unlike `app.time`, this is
the computer's clock, not the run's: it doesn't start at zero, and a
headless run sees the real date.

Implements `Comparable`, `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `SUNDAY = 0`: What `weekday()` gives on a Sunday.
- `MONDAY = 1`: What `weekday()` gives on a Monday.
- `TUESDAY = 2`: What `weekday()` gives on a Tuesday.
- `WEDNESDAY = 3`: What `weekday()` gives on a Wednesday.
- `THURSDAY = 4`: What `weekday()` gives on a Thursday.
- `FRIDAY = 5`: What `weekday()` gives on a Friday.
- `SATURDAY = 6`: What `weekday()` gives on a Saturday.

## Fields

- `year: Int`: The full year, such as 2026.
- `month: Int`: 1 (January) to 12 (December).
- `day: Int`: Day of the month, from 1.
- `hour: Int`: 0 to 23.
- `minute: Int`: 0 to 59.
- `second: Int`: 0 to 59, or 60 during a leap second.
- `millisecond: Int`: 0 to 999, for motion smoother than whole seconds.

## Constructors

```mojo
@staticmethod
def __init__(
    out self,
    year: Int,
    month: Int,
    day: Int,
    hour: Int = Int(0),
    minute: Int = Int(0),
    second: Int = Int(0),
    millisecond: Int = Int(0),
)
```

A date and time of day, at midnight unless given a time: `DateTime(2027, 1, 1)` is the start of 2027.

The fields are kept as given. The calls that read the calendar from
them, such as `weekday()`, stop the program on a field outside its
range.

### `now`

```mojo
@staticmethod
def now() -> Self
```

The current local date and time, in the system's time zone.

### `from_timestamp`

```mojo
@staticmethod
def from_timestamp(seconds: Number) -> Self
```

The local date and time `seconds` after the start of 1970 in UTC, the Unix time `timestamp()` gives: what reads a saved timestamp back.

A fraction of a second is kept as milliseconds. A NaN or infinite
`seconds`, or one so far from 1970 that the system's calendar can't
give its date, stops the program.

## Methods

### `with`

```mojo
def with(
    self,
    *,
    year: Optional[Int] = None,
    month: Optional[Int] = None,
    day: Optional[Int] = None,
    hour: Optional[Int] = None,
    minute: Optional[Int] = None,
    second: Optional[Int] = None,
    millisecond: Optional[Int] = None,
) -> Self
```

This date and time with the fields named changed, and the rest kept.

`now.with(hour=0, minute=0, second=0, millisecond=0)` is the
midnight that started today. The fields are kept as given, as the
constructor keeps them, so a new month or year can leave a day it
doesn't have, such as 29 February in 2027. To move a date, use
`add`, which always gives a real one.

### `add`

```mojo
def add(
    self,
    *,
    years: Int = Int(0),
    months: Int = Int(0),
    days: Int = Int(0),
    hours: Number = 0,
    minutes: Number = 0,
    seconds: Number = 0,
) -> Self
```

The date and time this much later, or earlier for amounts below 0.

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

### `days_until`

```mojo
def days_until(self, other: Self) -> Int
```

How many days after this date `other` is: 0 on the same date, 1 when `other` is tomorrow, and below 0 when it is in the past.

It counts dates, whatever the times of day, so late on 31 December
is 1 day until 1 January. For the time between two moments, subtract
their `timestamp()`s. A month that isn't from 1 to 12, or a day the
month doesn't have, in either date stops the program.

### `timestamp`

```mojo
def timestamp(self) -> Float64
```

This local date and time as Unix time: the seconds since the start of 1970 in UTC, milliseconds included.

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

### `weekday`

```mojo
def weekday(self) -> Int
```

The day of the week, from `DateTime.SUNDAY` (0) to `DateTime.SATURDAY` (6).

```mojo
# In `update`:
var day = DateTime.now().weekday()
if day == DateTime.SATURDAY or day == DateTime.SUNDAY:
    canvas.text("Weekend!", (0, 0))
```

A month that isn't from 1 to 12, or a day the month doesn't have,
stops the program.

### `day_of_year`

```mojo
def day_of_year(self) -> Int
```

Which day of its year this is, from 1 (1 January) to 365, or 366 on 31 December of a leap year.

It changes once a day, so it makes a daily seed:
`Random(now.year * 1000 + now.day_of_year())` gives every player the
same puzzle today, and a new one tomorrow. A month that isn't from 1
to 12, or a day the month doesn't have, stops the program.

### `time_of_day`

```mojo
def time_of_day(self) -> Float64
```

The seconds since midnight, milliseconds included: from 0 to just under 86,400.

It moves smoothly, so it can drive a clock's hands or a sky that
follows the real day. `time_of_day() / 3600` is the hour as a
fraction, such as 14.5 at half past two in the afternoon. An hour,
minute, second, or millisecond outside its range stops the program.

### `format`

```mojo
def format(self, pattern: String) -> String
```

This date and time as text, laid out by `pattern`.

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

### `month_names`

```mojo
@staticmethod
def month_names(*, short: Bool = False) -> List[String]
```

The months' names in English, from January to December, or from Jan to Dec with `short=True`.

`DateTime.month_names()[now.month - 1]` is this month's name, and
`Dropdown(DateTime.month_names(), rect)` lets the player pick one.

### `weekday_names`

```mojo
@staticmethod
def weekday_names(*, short: Bool = False) -> List[String]
```

The weekdays' names in English, from Sunday to Saturday, or from Sun to Sat with `short=True`.

They start on Sunday, as `weekday()` counts, so
`DateTime.weekday_names()[now.weekday()]` is today's name. A
calendar whose weeks start on Monday takes them from index 1, and
Sunday last.

### `is_leap_year`

```mojo
@staticmethod
def is_leap_year(year: Int) -> Bool
```

Whether `year` has 366 days, with a 29 February.

A year divisible by 4 is a leap year, except a century year, which
is one only when divisible by 400: 2028 and 2000 are leap years, and
2026 and 1900 aren't.

### `days_in_month`

```mojo
@staticmethod
def days_in_month(year: Int, month: Int) -> Int
```

How many days `month` of `year` has, from 28 to 31.

February has 29 in a leap year and 28 otherwise. With the weekday of
the 1st, it is what a calendar's grid needs:
`DateTime.days_in_month(now.year, now.month)` is how many squares
this month fills. A month that isn't from 1 to 12 stops the program.

## Special methods

### `__lt__`

```mojo
def __lt__(self, other: Self) -> Bool
```

Whether this comes before `other`: `now >= deadline` once the deadline has passed.

Compares the date and time as the clock shows them, from the year
down to the millisecond. A `DateTime` doesn't keep the time zone's
offset, so in the hour the clocks repeat when summer time ends, a
reading from the second pass can come before one from the first. A
`DateTime` built by hand with a field outside its range, such as an
hour of 25, compares by its fields rather than by the moment it
would roll over to.

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

Whether the two show the same date and time, to the millisecond.

A `DateTime` doesn't keep the time zone's offset, so two moments an
hour apart, one from each pass through the hour the clocks repeat
when summer time ends, can be equal.
