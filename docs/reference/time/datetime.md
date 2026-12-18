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
