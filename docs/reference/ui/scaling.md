# Scaling

```mojo
struct Scaling
```

How a `Picture` sizes its image in its rectangle when the two have different shapes, such as a wide logo in a square.

- `FIT` scales the image evenly until it fits, so all of it shows at its
  own proportions, and the rectangle's leftover on one side stays empty.
  A picture is fitted unless told otherwise.
- `COVER` scales the image evenly until it covers the whole rectangle,
  and cuts off what reaches past the rectangle's edges.
- `STRETCH` scales the width and the height each on its own to fill the
  rectangle exactly, so a rectangle of another shape than the image's
  squashes or stretches it.
- `OFF` draws the image at its own size, one unit for each of its
  pixels, and cuts off what reaches past the rectangle's edges.

```mojo
# In `__init__`, with a `photo: Image`:
var avatar = Picture(photo, Rectangle((0, 0), 64, 64), scaling=Scaling.COVER)
```

Under `FIT`, `COVER`, and `OFF` the image keeps its proportions, and the
picture's `alignment` says where in the rectangle it goes. How a
program's whole design fits the window is a different choice, an
`Autoscale`.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Constants

- `FIT = Scaling(Int(0))`
- `COVER = Scaling(Int(1))`
- `STRETCH = Scaling(Int(2))`
- `OFF = Scaling(Int(3))`

## Constructors

```mojo
@staticmethod
def __init__(out self, value: Int)
```

The scaling numbered `value`, from 0 to 3 in the order of the constants, such as to step through them all. Any other number stops the program.

## Methods

### `value`

```mojo
def value(self) -> Int
```

The scaling's number, which `Scaling(value)` turns back into it.

## Special methods

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```
