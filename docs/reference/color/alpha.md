# Alpha

```mojo
struct Alpha
```

How opaque a colour is, as a whole number from 0 (invisible) to 255 (opaque), or `None` where it may be left out. A number outside them is kept to the nearer of the two.

It is the type of the `alpha` a `Color` or `ColorRole` takes, so
`alpha=128`, an `Int` variable, and another colour's `alpha` all work. A
program passes a whole number and never names the type.

A fractional number doesn't compile, whether written out or in a variable:
an alpha of 0.5 is invisible, where half transparent was meant. For a
fraction from 0 to 1, use `with_opacity(0.5)`.

Use it for an alpha that a function of your own may be given:

```mojo
# A helper that draws a dot, opaque unless told otherwise:
def dot(mut canvas: Canvas, at: Point, alpha: Alpha = None):
    canvas.fill(Color.RED.with(alpha=alpha))
    canvas.circle(at, 10)
```

Implements `Boolable`, `Copyable`, `Deinitable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constructors

```mojo
@staticmethod
def __init__(out self, value: UInt8)
@staticmethod
def __init__(out self, value: Int)
@staticmethod
def __init__(out self, value: IntLiteral)
@staticmethod
def __init__(out self, none: None)
```

## Methods

### `value`

```mojo
def value(self) -> UInt8
```

The alpha. Only call it when one was given.

### `or_else`

```mojo
def or_else(self, default: UInt8) -> UInt8
```

The alpha, or `default` when none was given.

## Special methods

### `__bool__`

```mojo
def __bool__(self) -> Bool
```

Whether an alpha was given.
