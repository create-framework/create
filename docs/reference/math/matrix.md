# Matrix

```mojo
struct Matrix[rows: Int, cols: Int]
```

A grid of numbers, `rows` by `cols`, sized when the program is compiled: for linear algebra, such as solving equations or working in more dimensions than two.

A 2D transform, moving, turning, or scaling a drawing, is a `Transform`,
not a `Matrix`. `Matrix[3, 3](transform)` gives a transform's full grid,
and `Transform(matrix)` converts a 3 by 3 one back.

`Matrix[2, 2](1, 2, 3, 4)` takes the numbers row by row. `m[row, column]`
reads or changes one, counting from 0; a row or a column the matrix
doesn't have stops the program. `a + b`, `a - b`, and
`2 * m` work on each number in turn, and `a @ b` multiplies two matrices.
`m.transpose()` swaps rows and columns, `identity[N]()` is the N by N
matrix that changes nothing when multiplied, and `inverse(m)` the one
that undoes `m`, when `m.is_invertible()`.

Implements `Copyable`, `Deinitable`, `Equatable`, `ImplicitlyCopyable`, `Movable`, `Writable`.

## Fields

- `data: Array[Float64, (rows * cols)]`

## Constructors

```mojo
@staticmethod
def __init__(out self)
```

All zeros.

```mojo
@staticmethod
def __init__(out self, *values: Number)
```

The entries, row by row: `Matrix[2, 2](1.0, 2.0, 3.0, 4.0)` has `1.0, 2.0` on top. Any other number of values than `rows * cols` stops the program.

```mojo
@staticmethod
def __init__(out self, transform: Transform)
```

The full 3 by 3 matrix of `transform`, its bottom row `0 0 1`. Only a `Matrix[3, 3]` can be built this way.

```mojo
@staticmethod
def __init__(out self, *, copy: Self)
```

## Methods

### `transpose`

```mojo
def transpose(self) -> Matrix[cols, rows]
```

Rows and columns swapped, as a new matrix.

### `is_invertible`

```mojo
def is_invertible(self) -> Bool
```

Whether `inverse` can undo this matrix. `False` for one that squashes some direction to nothing, as when one row is the sum of two others, for one that isn't square, and for one holding NaN or infinity.

Judged as closely as `Float64` allows: a matrix so nearly flat that
its inverse would be all rounding error counts as flat.

## Special methods

### `__getitem__`

```mojo
def __getitem__(self, r: Int, c: Int) -> Float64
```

### `__setitem__`

```mojo
def __setitem__(mut self, r: Int, c: Int, val: Number)
```

### `__eq__`

```mojo
def __eq__(self, other: Self) -> Bool
```

### `__ne__`

```mojo
def __ne__(self, other: Self) -> Bool
```

### `__add__`

```mojo
def __add__(self, other: Self) -> Self
```

Each entry added to the one in the same place.

### `__sub__`

```mojo
def __sub__(self, other: Self) -> Self
```

Each entry of `other` taken from the one in the same place.

### `__mul__`

```mojo
def __mul__(self, s: Number) -> Self
```

Every entry multiplied by the number `s`. `a @ b` multiplies two matrices.

### `__matmul__`

```mojo
def __matmul__[P: Int](self, rhs: Matrix[cols, P]) -> Matrix[rows, P]
```

### `__rmul__`

```mojo
def __rmul__(self, s: Number) -> Self
```

`s * m`, the same as `m * s`.

### `__iadd__`

```mojo
def __iadd__(mut self, other: Self)
```

### `__isub__`

```mojo
def __isub__(mut self, other: Self)
```

### `__imul__`

```mojo
def __imul__(mut self, s: Number)
```
