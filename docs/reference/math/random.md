# Random

```mojo
struct Random
```

A seeded pseudo-random generator: `.float()`, `.int()`, `.bool()`, `.gaussian()`.

`Random()` seeds itself from the clock and `Random(seed)` takes one, which
is the difference that matters: a seeded generator replays the same
sequence every run, so a procedurally generated level or a particle burst
can be reproduced exactly while it is being tuned.

xoroshiro128++: fast and well-distributed, not cryptographic. Don't render
keys or tokens from it.

Implements `Deinitable`, `Movable`.

## Constructors

```mojo
@staticmethod
def __init__(out self)
@staticmethod
def __init__(out self, seed: UInt64)
```

## Methods

### `float`

```mojo
def float(mut self) -> Float64
```

A number in `[0.0, 1.0)`: 1.0 itself is never returned.

```mojo
def float(mut self, low: Number, high: Number) -> Float64
```

A number in `[low, high)`.

### `int`

```mojo
def int(mut self, low: Int, high: Int) -> Int
```

A whole number in `[low, high)`: `high` is excluded, so `r.int(0, len(items))` indexes a list without going off the end.

### `gaussian`

```mojo
def gaussian(mut self) -> Float64
```

A number on a bell curve around 0, with a standard deviation of 1: about two in three fall between -1 and 1, and almost all between -3 and 3.

```mojo
def gaussian(mut self, mean: Number, deviation: Number) -> Float64
```

A number on a bell curve around `mean`: about two in three fall within `deviation` of it, and almost all within three times that.

### `bool`

```mojo
def bool(mut self) -> Bool
```

A coin flip: `True` half the time.
