"""`TextValue`: a value that a table or an XML document keeps as text."""

from std.utils import Variant

from ._text import _bool_text, _text_bool, _text_float, _text_int, _widen


struct TextValue(Copyable, ImplicitlyCopyable, Movable, Writable):
    """A value for a table's cell or an XML attribute: a string, a number, or
    `True` or `False`.

    Tables and XML keep every value as text. Their methods take a `TextValue`
    so that each of a `String`, an `Int`, a `UInt8`, a `Float64`, a `Float32`,
    and a `Bool` can be passed as it is, and be mixed in one call. A program
    passes the value and never names the type:

    ```mojo
    scores.add_row("Ada", 120, True)
    row.set("speed", 2.5)
    var index = scores.find_row_index("score", 120)
    ```

    Prints as the text that is kept: a number as Mojo prints it, and a bool as
    `true` or `false`.
    """

    var _value: Variant[String, Int, Float64, Bool]

    @implicit
    def __init__(out self, var value: String):
        """A string, kept as it is."""
        self._value = value^

    @implicit
    def __init__(out self, value: StringLiteral):
        """A string written out, such as `"Ada"`."""
        self._value = String(value)

    @implicit
    def __init__(out self, value: Int):
        """A whole number."""
        self._value = value

    @implicit
    def __init__(out self, value: IntLiteral):
        """A whole number written out, such as `12`."""
        self._value = Int(value)

    @implicit
    def __init__(out self, value: UInt8):
        """A whole number from 0 to 255, such as a colour's channel."""
        self._value = Int(value)

    @implicit
    def __init__(out self, value: Float64):
        """A number."""
        self._value = value

    @implicit
    def __init__(out self, value: FloatLiteral):
        """A number written out, such as `1.5`."""
        self._value = Float64(value)

    @implicit
    def __init__(out self, value: Float32):
        """A number, kept with the digits a `Float32` prints: `0.1` rather
        than `0.10000000149011612`."""
        self._value = _widen(value)

    @implicit
    def __init__(out self, value: Bool):
        """A bool, kept as `true` or `false`."""
        self._value = value

    def write_to(self, mut writer: Some[Writer]):
        if self._value.isa[String]():
            writer.write(self._value[String])
        elif self._value.isa[Int]():
            writer.write(self._value[Int])
        elif self._value.isa[Float64]():
            writer.write(self._value[Float64])
        else:
            writer.write(_bool_text(self._value[Bool]))

    def _matches(self, text: String) -> Bool:
        """Whether `text` holds this value: the same text for a string, and
        text that reads as the same number or bool otherwise, so 120 matches
        `120` and `120.0`."""
        if self._value.isa[String]():
            return text == self._value[String]
        try:
            if self._value.isa[Int]():
                return _text_int(text) == self._value[Int]
            if self._value.isa[Float64]():
                return _text_float(text) == self._value[Float64]
            return _text_bool(text) == self._value[Bool]
        except:
            return False
