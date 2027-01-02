# Random

```mojo
struct Random
```

A seeded pseudo-random generator: `.float()`, `.int()`, `.bool()`, `.gaussian()`, `.direction()`, `.choice()`, and `.shuffle()`.

`Random()` seeds itself from the clock and `Random(seed)` takes one, which
is the difference that matters: a seeded generator replays the same
sequence every run, so a procedurally generated level or a particle burst
can be reproduced exactly while it is being tuned. `seed()` gives the seed
back, whichever it came from.

xoroshiro128++: fast and well-distributed, not cryptographic. Don't render
keys or tokens from it.

Implements `Deinitable`, `Movable`.

## Constructors

```mojo
@staticmethod
def __init__(out self)
```

```mojo
@staticmethod
def __init__(out self, seed: Int)
```

Started from `seed`, which can be any whole number: the same one always gives the same numbers in the same order.

## Methods

### `seed`

```mojo
def seed(self) -> Int
```

The seed it started from: `Random(random.seed())` gives the same numbers again from the first one. For a `Random()`, it is the one taken from the clock, to save or show.

### `float`

```mojo
def float(mut self) -> Float64
```

A number in `[0.0, 1.0)`: 1.0 itself is never returned.

```mojo
def float(mut self, low: Number, high: Number) -> Float64
```

A number in `[low, high)`. A `high` less than `low` stops the program.

### `int`

```mojo
def int(mut self, low: Int, high: Int) -> Int
```

A whole number in `[low, high)`: `high` is excluded, so `r.int(0, len(items))` indexes a list without going off the end. A `high` that isn't more than `low` leaves nothing to pick from, and stops the program.

### `gaussian`

```mojo
def gaussian(mut self) -> Float64
```

A number on a bell curve around 0, with a standard deviation of 1: about two in three fall between -1 and 1, and almost all between -3 and 3.

```mojo
def gaussian(mut self, mean: Number, deviation: Number) -> Float64
```

A number on a bell curve around `mean`: about two in three fall within `deviation` of it, and almost all within three times that. A `deviation` below 0 stops the program.

### `bool`

```mojo
def bool(mut self) -> Bool
```

A coin flip: `True` half the time.

```mojo
def bool(mut self, chance: Number) -> Bool
```

`True` with the given chance, from 0 (never) to 1 (always): `r.bool(0.1)` is `True` one time in ten. A `chance` outside 0 to 1 stops the program.

### `direction`

```mojo
def direction(mut self, magnitude: Number = 1) -> Vector
```

A vector of `magnitude` pointing anywhere, every direction equally likely: a spark's velocity, or a step for something that wanders. A `magnitude` below 0 stops the program.

### `choice`

```mojo
def choice[T: Copyable](mut self, items: List[T]) -> T
```

A copy of one of `items`, each equally likely. An empty `items` stops the program.

### `shuffle`

```mojo
def shuffle[T: Copyable](mut self, mut items: List[T])
```

Puts `items` in a random order, every order equally likely, as a dealer shuffles a deck of cards.
