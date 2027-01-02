from .number import Number
from std.math import abs, isfinite, min, max

from .transform import Transform
from create._stop import _stop
from std.reflection import SourceLocation, call_location

# The most multiply-adds `@` unrolls: a 4 by 4 product.
comptime _UNROLL_LIMIT = 64


struct Matrix[rows: Int, cols: Int](
    Copyable, Equatable, ImplicitlyCopyable, Movable, Writable
):
    """A grid of numbers, `rows` by `cols`, sized when the program is
    compiled: for linear algebra, such as solving equations or working in
    more dimensions than two.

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
    """

    var data: Array[Float64, Self.rows * Self.cols]

    def __init__(out self):
        """All zeros."""
        self.data = Array[Float64, Self.rows * Self.cols](fill=0.0)

    @always_inline
    def __init__(out self, *values: Number):
        """The entries, row by row: `Matrix[2, 2](1.0, 2.0, 3.0, 4.0)` has
        `1.0, 2.0` on top. Any other number of values than `rows * cols`
        stops the program."""
        if len(values) != Self.rows * Self.cols:
            _stop(
                "Matrix",
                String(
                    "a ",
                    Self.rows,
                    " by ",
                    Self.cols,
                    " matrix takes ",
                    Self.rows * Self.cols,
                    " values, got ",
                    len(values),
                ),
                call_location(),
            )
        self.data = Array[Float64, Self.rows * Self.cols](fill=0.0)
        for i in range(min(len(values), Self.rows * Self.cols)):
            self.data[i] = Float64(values[i])

    def __init__(out self, transform: Transform):
        """The full 3 by 3 matrix of `transform`, its bottom row `0 0 1`.
        Only a `Matrix[3, 3]` can be built this way."""
        comptime assert (
            Self.rows == 3 and Self.cols == 3
        ), "Matrix: only a Matrix[3, 3] converts from a Transform"
        self = Self(
            transform._xx,
            transform._xy,
            transform._x0,
            transform._yx,
            transform._yy,
            transform._y0,
            0.0,
            0.0,
            1.0,
        )

    def __init__(out self, *, copy: Self):
        self.data = Array[Float64, Self.rows * Self.cols](copy=copy.data)

    @always_inline
    def __getitem__(self, r: Int, c: Int) -> Float64:
        _check_entry[Self.rows, Self.cols](
            "Matrix.__getitem__", r, c, call_location()
        )
        return self._entry(r, c)

    @always_inline
    def __setitem__(mut self, r: Int, c: Int, val: Number):
        _check_entry[Self.rows, Self.cols](
            "Matrix.__setitem__", r, c, call_location()
        )
        self._entry(r, c) = Float64(val)

    @always_inline
    def _entry(ref self, r: Int, c: Int) -> ref[self.data] Float64:
        """The entry at `r`, `c`, which the caller knows the matrix has."""
        return self.data[r * Self.cols + c]

    def __add__(self, other: Self) -> Self:
        """Each entry added to the one in the same place."""
        var result = self
        result += other
        return result

    def __sub__(self, other: Self) -> Self:
        """Each entry of `other` taken from the one in the same place."""
        var result = self
        result -= other
        return result

    def __mul__(self, s: Number) -> Self:
        """Every entry multiplied by the number `s`. `a @ b` multiplies two
        matrices."""
        var result = self
        result *= s
        return result

    def __rmul__(self, s: Number) -> Self:
        """`s * m`, the same as `m * s`."""
        return self * s

    def __iadd__(mut self, other: Self):
        for i in range(Self.rows * Self.cols):
            self.data[i] += other.data[i]

    def __isub__(mut self, other: Self):
        for i in range(Self.rows * Self.cols):
            self.data[i] -= other.data[i]

    def __imul__(mut self, s: Number):
        var factor = Float64(s)
        for i in range(Self.rows * Self.cols):
            self.data[i] *= factor

    def __matmul__[
        P: Int
    ](self, rhs: Matrix[Self.cols, P]) -> Matrix[Self.rows, P]:
        var result = Matrix[Self.rows, P]()
        # Unrolled when small enough, which is most of the time: a loop costs
        # several times the arithmetic of a 3 by 3 product. A large product
        # keeps the loop, so it doesn't compile into thousands of lines.
        comptime if Self.rows * P * Self.cols <= _UNROLL_LIMIT:
            comptime for r in range(Self.rows):
                comptime for p in range(P):
                    var s = 0.0
                    comptime for k in range(Self.cols):
                        s += self._entry(r, k) * rhs._entry(k, p)
                    result._entry(r, p) = s
        else:
            for r in range(Self.rows):
                for p in range(P):
                    var s = 0.0
                    for k in range(Self.cols):
                        s += self._entry(r, k) * rhs._entry(k, p)
                    result._entry(r, p) = s
        return result^

    def transpose(self) -> Matrix[Self.cols, Self.rows]:
        """Rows and columns swapped, as a new matrix."""
        var result = Matrix[Self.cols, Self.rows]()
        for r in range(Self.rows):
            for c in range(Self.cols):
                result._entry(c, r) = self._entry(r, c)
        return result^

    def is_invertible(self) -> Bool:
        """Whether `inverse` can undo this matrix. `False` for one that
        squashes some direction to nothing, as when one row is the sum of two
        others, for one that isn't square, and for one holding NaN or
        infinity.

        Judged as closely as `Float64` allows: a matrix so nearly flat that
        its inverse would be all rounding error counts as flat."""
        comptime if Self.rows != Self.cols:
            return False
        for i in range(Self.rows * Self.cols):
            if not isfinite(self.data[i]):
                return False
        var m = self
        # Each row is scaled so that its largest entry is 1, which changes
        # whether `m` is flat no more than choosing other units would. What is
        # left of a pivot can then be compared with 1.
        for r in range(Self.rows):
            var largest = 0.0
            for c in range(Self.cols):
                largest = max(largest, abs(m._entry(r, c)))
            if largest == 0.0:
                return False
            for c in range(Self.cols):
                m._entry(r, c) /= largest
        # Gaussian elimination with partial pivoting: a flat matrix runs out
        # of pivots, but for what rounding leaves.
        comptime negligible = 1e-13
        for col in range(Self.cols):
            var pivot_row = col
            for r in range(col + 1, Self.rows):
                if abs(m._entry(r, col)) > abs(m._entry(pivot_row, col)):
                    pivot_row = r
            if abs(m._entry(pivot_row, col)) <= negligible:
                return False
            for c in range(col, Self.cols):
                var moved = m._entry(col, c)
                m._entry(col, c) = m._entry(pivot_row, c)
                m._entry(pivot_row, c) = moved
            for r in range(col + 1, Self.rows):
                var factor = m._entry(r, col) / m._entry(col, col)
                for c in range(col, Self.cols):
                    m._entry(r, c) -= factor * m._entry(col, c)
        return True

    def __eq__(self, other: Self) -> Bool:
        for i in range(Self.rows * Self.cols):
            if self.data[i] != other.data[i]:
                return False
        return True

    def __ne__(self, other: Self) -> Bool:
        return not (self == other)

    def write_to[W: Writer](self, mut writer: W):
        # One row per line, each column padded to its widest entry, so the
        # printed call reads as the matrix it builds.
        var widths = List[Int](length=Self.cols, fill=0)
        for i in range(Self.rows * Self.cols):
            var c = i % Self.cols
            widths[c] = max(widths[c], String(self.data[i]).byte_length())
        writer.write("Matrix[", Self.rows, ", ", Self.cols, "](\n")
        for r in range(Self.rows):
            writer.write("    ")
            for c in range(Self.cols):
                var entry = String(self._entry(r, c))
                if c > 0:
                    writer.write(" ")
                writer.write(
                    " " * (widths[c] - entry.byte_length()), entry, ","
                )
            writer.write("\n")
        writer.write(")")


@always_inline
def _check_entry[
    rows: Int, cols: Int
](subject: StaticString, r: Int, c: Int, at: SourceLocation):
    """Stop the program unless a `rows` by `cols` matrix has an entry at `r`,
    `c`."""
    if r < 0 or r >= rows:
        _stop_index(subject, "row", rows, r, at)
    if c < 0 or c >= cols:
        _stop_index(subject, "column", cols, c, at)


@no_inline
def _stop_index(
    subject: StaticString,
    axis: StaticString,
    count: Int,
    index: Int,
    at: SourceLocation,
):
    """Stop over a row or column out of range. Kept out of line, so each entry
    a program reads or changes compiles no message of its own."""
    _stop(
        subject,
        String(axis, " must be from 0 to ", count - 1, ", got ", index),
        at,
    )


def identity[N: Int]() -> Matrix[N, N]:
    """The N by N matrix that changes nothing when multiplied by: ones along
    its diagonal, zeros everywhere else."""
    var m = Matrix[N, N]()
    comptime for i in range(N):
        m._entry(i, i) = 1.0
    return m^


def inverse[N: Int](m: Matrix[N, N]) -> Matrix[N, N]:
    """The matrix that undoes `m`: `inverse(m) @ m` is the identity.

    Found by Gauss-Jordan elimination with partial pivoting. A singular
    matrix, one that squashes some direction to nothing, has no inverse, and
    the result holds meaningless numbers rather than raising an error.
    `m.is_invertible()` tells the two apart.
    """
    var aug = Matrix[N, N * 2]()
    for r in range(N):
        for c in range(N):
            aug._entry(r, c) = m._entry(r, c)
        aug._entry(r, N + r) = 1.0

    for col in range(N):
        var max_val = abs(aug._entry(col, col))
        var max_row = col
        for r in range(col + 1, N):
            var v = abs(aug._entry(r, col))
            if v > max_val:
                max_val = v
                max_row = r

        for c in range(N * 2):
            var tmp = aug._entry(col, c)
            aug._entry(col, c) = aug._entry(max_row, c)
            aug._entry(max_row, c) = tmp

        var pivot = aug._entry(col, col)
        for c in range(N * 2):
            aug._entry(col, c) /= pivot

        for r in range(N):
            if r != col:
                var factor = aug._entry(r, col)
                for c in range(N * 2):
                    aug._entry(r, c) -= factor * aug._entry(col, c)

    var result = Matrix[N, N]()
    for r in range(N):
        for c in range(N):
            result._entry(r, c) = aug._entry(r, N + c)
    return result^
