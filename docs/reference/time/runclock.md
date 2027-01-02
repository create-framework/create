# RunClock

```mojo
struct RunClock
```

One of the run's two clocks: its scaled time or its real time.

An `Animator` or `Tween` is given one to keep time by, and `now()` reads
it.

- `SCALED`, the default: `app.time.elapsed()`, which
  `app.time.set_scale` slows and `app.time.pause()` pauses. What the
  program's own motion moves by, so animation and motion stay in step.
- `REAL`: `app.time.real_elapsed()`, which ignores both. For what must
  keep moving while the program's time stands still, like a pause menu.

It is the run's own clock, counted from the start of the run. For the
date and the time of day, use `DateTime.now()`.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `SCALED = RunClock(Int(0))`
- `REAL = RunClock(Int(1))`

## Fields

- `value: Int`

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

## Methods

### `now`

```mojo
def now(self) -> Float64
```

This clock's time in the current frame, in seconds since the run started.

`RunClock.SCALED.now()` is `app.time.elapsed()`, and
`RunClock.REAL.now()` is `app.time.real_elapsed()`. Neither needs the
`App`, so a part of a program that isn't handed one can tell how long
ago something happened. It reads the same for the whole of a frame,
and 0 before a run starts.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
