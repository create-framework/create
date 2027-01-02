# Easing

```mojo
struct Easing
```

Which curve `ease` applies. A `Tween` stores one as a field.

A wrapped `Int` rather than a bare one so a stray number cannot be passed
where a curve is expected.

Other libraries often shorten two of the names: `QUADRATIC` is their
"quad", and `EXPONENTIAL` their "expo".

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `LINEAR = Easing(Int(0))`: No easing: the fraction passes through unchanged.
- `IN_QUADRATIC = Easing(Int(1))`
- `OUT_QUADRATIC = Easing(Int(2))`
- `IN_OUT_QUADRATIC = Easing(Int(3))`
- `IN_CUBIC = Easing(Int(4))`
- `OUT_CUBIC = Easing(Int(5))`
- `IN_OUT_CUBIC = Easing(Int(6))`
- `IN_SINE = Easing(Int(7))`
- `OUT_SINE = Easing(Int(8))`
- `IN_OUT_SINE = Easing(Int(9))`
- `IN_EXPONENTIAL = Easing(Int(10))`
- `OUT_EXPONENTIAL = Easing(Int(11))`
- `IN_OUT_EXPONENTIAL = Easing(Int(12))`
- `IN_BACK = Easing(Int(13))`
- `OUT_BACK = Easing(Int(14))`
- `IN_OUT_BACK = Easing(Int(15))`
- `IN_ELASTIC = Easing(Int(16))`
- `OUT_ELASTIC = Easing(Int(17))`
- `IN_OUT_ELASTIC = Easing(Int(18))`
- `IN_BOUNCE = Easing(Int(19))`
- `OUT_BOUNCE = Easing(Int(20))`
- `IN_OUT_BOUNCE = Easing(Int(21))`

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

The curve numbered `value`, from 0 to 21 in the order of the constants, such as to step through them all. Any other number stops the program.

## Methods

### `value`

```mojo
def value(self) -> Int
```

The curve's number, which `Easing(value)` turns back into it.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
