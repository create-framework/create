from create.math.number import NumberOf


@always_inline
def _refuse_fraction[refused: Bool]():
    """Refuse to compile a call that gives an alpha as a fractional number."""
    comptime assert not refused, (
        "alpha is a whole number from 0 to 255: for a fraction from 0 to 1,"
        " use with_opacity, as in `color.with_opacity(0.5)`"
    )


struct Alpha(Boolable, Copyable, ImplicitlyCopyable, Movable, Writable):
    """How opaque a colour is, as a whole number from 0 (invisible) to 255
    (opaque), or `None` where it may be left out. A number outside them is
    kept to the nearer of the two.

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
    """

    # Refused as the program compiles, since a check as it runs couldn't tell
    # the mistake from a fade passing through 0.5 on its way to 255.

    var _value: Optional[UInt8]

    @implicit
    def __init__(out self, value: UInt8):
        self._value = value

    @implicit
    def __init__(out self, value: Int):
        self._value = UInt8(min(max(value, 0), 255))

    @implicit
    def __init__(out self, value: IntLiteral):
        self = Self(Int(value))

    @implicit
    def __init__(out self, none: NoneType._mlir_type):
        self._value = None

    # Each of these takes a parameter, so that it is checked only where a
    # program calls it, and is left out of the reference.
    @doc_hidden
    @implicit
    def __init__[_refused: Bool = True](out self, value: FloatLiteral):
        _refuse_fraction[_refused]()
        self._value = None

    @doc_hidden
    @implicit
    def __init__[dtype: DType, //](out self, value: Scalar[dtype]):
        _refuse_fraction[dtype.is_floating_point()]()
        self._value = UInt8(min(max(Int(value), 0), 255))

    @doc_hidden
    @implicit
    def __init__[
        dtype: DType, //, _refused: Bool = True
    ](out self, value: NumberOf[dtype]):
        _refuse_fraction[_refused]()
        self._value = None

    def __bool__(self) -> Bool:
        """Whether an alpha was given."""
        return Bool(self._value)

    def value(self) -> UInt8:
        """The alpha. Only call it when one was given."""
        return self._value.value()

    def or_else(self, default: UInt8) -> UInt8:
        """The alpha, or `default` when none was given."""
        return self._value.or_else(default)

    def write_to(self, mut writer: Some[Writer]):
        if self:
            writer.write("Alpha(", self.value(), ")")
        else:
            writer.write("Alpha(None)")
