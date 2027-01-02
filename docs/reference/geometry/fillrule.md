# FillRule

```mojo
struct FillRule
```

How a `Shape` decides what its outlines enclose, where they overlap or cross: which places are inside and which are holes.

Both rules count how many times the outlines wind round a point, each
one running counter-clockwise adding one and each running clockwise
taking one away.

| Rule | Inside where the count is |
|---|---|
| `EVEN_ODD` | Odd: an outline inside another is a hole, whichever way each runs (the default) |
| `NONZERO` | Anything but 0: an outline inside another is a hole only when it runs the other way |

Under `EVEN_ODD` a ring is two circles, one inside the other, and a
five-pointed star drawn as one crossing outline has a hole in its
middle. Under `NONZERO` the star is solid, as a `Polygon` always is,
and a ring needs its inner circle to run the other way.

It is part of the `Shape`, not of the style, so `shape.contains` agrees
with what `canvas.draw(shape)` fills. A type of its own, so a bare
number never passes for one.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `EVEN_ODD = FillRule(Int(0))`
- `NONZERO = FillRule(Int(1))`

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

The rule numbered `value`, from 0 to 1 in the order of the constants, such as to step through them all. Any other number stops the program.

## Methods

### `value`

```mojo
def value(self) -> Int
```

The rule's number, which `FillRule(value)` turns back into it.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
