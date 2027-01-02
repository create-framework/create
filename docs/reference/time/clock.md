# Clock

```mojo
struct Clock
```

The run's scaled time or its real time, for a playhead to keep time by.

- `SCALED`, the default: `app.time.elapsed`, which
  `app.time.set_scale` slows and `app.time.pause()` pauses. What the
  program's own motion moves by, so animation and motion stay in step.
- `REAL`: `app.time.real_elapsed`, which ignores both. For what must
  keep moving while the program's time stands still, like a pause menu.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `SCALED = Clock(Int(0))`
- `REAL = Clock(Int(1))`

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

The clock numbered `value`, from 0 to 1 in the order of the constants, such as to step through them all. Any other number stops the program.

## Methods

### `value`

```mojo
def value(self) -> Int
```

The clock's number, which `Clock(value)` turns back into it.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
