from .number import NumberOf, _name
from std.collections import Optional


comptime OptionalNumber = OptionalNumberOf[.float64]
comptime OptionalNumber32 = OptionalNumberOf[.float32]
"""An `OptionalNumber` held in `Float32`: a `Float32`, an `Int`, a `UInt8`, or
a number written out, such as `1.5`, or `None`."""


struct OptionalNumberOf[dtype: DType](
    Boolable, Copyable, ImplicitlyCopyable, Movable, Writable
):
    """A number that may be left out: an `Int`, a `UInt8`, or a `Float64`, or
    `None`.

    It is the type of Create's number keywords, such as `stroke_thickness=`,
    `font_size=`, `blur=`, and `corner_radius=`, so each of `blur=12`,
    `blur=1.5`, `blur=n` with an `Int` or `Float64` variable, and
    `blur=None` works. A program passes a number and never names the type.

    `Optional[Float64]` can't take the place of it: an integer literal such
    as `12` doesn't become an `Optional[Float64]`, since that would take two
    conversions, to `Float64` and then to `Optional`, and Mojo makes only one.
    `OptionalNumber` takes each kind of number in one step.

    Use it for a number keyword of your own that is left out by default:

    ```mojo
    # A helper that draws a ring, 2 thick unless told otherwise:
    def ring(mut canvas: Canvas, at: Point, thickness: OptionalNumber = None):
        var width = thickness.or_else(2)
        with canvas.style(stroke=Color.BLACK, stroke_thickness=width):
            canvas.circle(at, 40)
    ```

    Read it as you would an `Optional`: it is true when a number was given,
    `value()` is the number, and `or_else(default)` is the number, or
    `default` when none was given.
    """

    var _value: Optional[Scalar[Self.dtype]]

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

    @implicit
    def __init__(out self, value: NumberOf[Self.dtype]):
        self._value = value._value

    @implicit
    def __init__(out self, value: Optional[Scalar[Self.dtype]]):
        self._value = value

    @implicit
    def __init__(out self, none: NoneType._mlir_type):
        self._value = None

    def __bool__(self) -> Bool:
        """Whether a number was given."""
        return Bool(self._value)

    def value(self) -> Scalar[Self.dtype]:
        """The number. Only call it when one was given."""
        return self._value.value()

    def or_else(self, default: NumberOf[Self.dtype]) -> Scalar[Self.dtype]:
        """The number, or `default` when none was given."""
        return self._value.or_else(default._value)

    def write_to[W: Writer](self, mut writer: W):
        if self._value:
            writer.write(
                _name[Self.dtype]("OptionalNumber"),
                "(",
                self._value.value(),
                ")",
            )
        else:
            writer.write(_name[Self.dtype]("OptionalNumber"), "(None)")
