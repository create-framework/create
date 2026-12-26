comptime Number = NumberOf[.float64]
comptime Number32 = NumberOf[.float32]
"""A number given to one of Create's `Float32` types, such as the `x` and `y`
of a `Vector32`: a `Float32`, an `Int`, a `UInt8`, or a number written out,
such as `1.5`. It doesn't take a `Float64` variable: write `Float32(x)`, so
that where digits are dropped stays visible."""


struct NumberOf[dtype: DType](
    Copyable,
    Floatable,
    ImplicitlyCopyable,
    Movable,
    TrivialRegisterPassable,
    Writable,
):
    """A number given to Create: an `Int`, a `UInt8`, or a `Float64`.

    It is the type of Create's number parameters, such as a circle's
    `radius` or `lerp`'s `t`, so each of `12`, `1.5`, an `Int` variable, a
    `Float64` variable, and a colour's channel, such as `color.alpha`, can be
    passed where a number is asked for. A
    `Float64` parameter takes a literal such as `12`, but not an `Int`
    variable: `canvas.circle((x, 0), i * 5)` in a loop over `range` needs
    `Number`. A program passes a number and never names the type.

    Create takes numbers as `Number` and gives them back as `Float64`, so
    what comes out of the library, such as `canvas.width()` or a shape's
    `radius`, is a plain number to calculate with.

    Use it for a number parameter of your own, and `Float64(n)` to read it:

    ```mojo
    # A helper that draws a square of the given size:
    def square(mut canvas: Canvas, at: Point, size: Number):
        canvas.rectangle(at, size, size)
        print(Float64(size) * 2)
    ```

    A number that may be left out is an `OptionalNumber`.
    """

    var _value: Scalar[Self.dtype]

    @implicit
    def __init__(out self, value: Scalar[Self.dtype]):
        self._value = value

    @implicit
    def __init__(out self, value: FloatLiteral):
        self._value = Scalar[Self.dtype](value)

    @implicit
    def __init__(out self, value: Int):
        self._value = Scalar[Self.dtype](value)

    @implicit
    def __init__(out self, value: IntLiteral):
        self._value = Scalar[Self.dtype](value)

    @implicit
    def __init__(out self, value: UInt8):
        self._value = Scalar[Self.dtype](Int(value))

    def __float__(self) -> Float64:
        """The number, read with `Float64(n)`."""
        return Float64(self._value)

    def write_to(self, mut writer: Some[Writer]):
        writer.write(_name[Self.dtype]("Number"), "(", self._value, ")")


def _name[dtype: DType](name: StaticString) -> String:
    """The public name of `name`'s type in `dtype`: `Point` for `Float64`, and
    `Point32` for `Float32`."""
    return String(name, "32") if dtype == DType.float32 else String(name)
