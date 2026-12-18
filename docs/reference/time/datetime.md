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

Implements `Copyable`, `Deinitable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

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

### `now`

```mojo
@staticmethod
def now() -> Self
```

The current local date and time, in the system's time zone.

## Methods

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
