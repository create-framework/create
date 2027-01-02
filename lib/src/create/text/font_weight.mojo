"""`FontWeight`: a stroke weight, for `canvas.font_weight`."""

from std.reflection import call_location

from create._stop import _stop


struct FontWeight(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """A stroke weight, for `canvas.font_weight`.

    Design-space values on the packaged variable faces, so they interpolate
    rather than selecting a file: any number from 100 to 900 is valid, and the
    constants are CSS's names for each hundred. `FontWeight(450)` names one in
    between.

    A wrapped number rather than a bare `Int`, like `WindowMode`, so a stray
    number (a font size, say) cannot be passed where a weight is expected.
    """

    var _value: Int

    comptime THIN = FontWeight(100)
    comptime EXTRA_LIGHT = FontWeight(200)
    comptime LIGHT = FontWeight(300)
    comptime REGULAR = FontWeight(400)
    comptime MEDIUM = FontWeight(500)
    comptime SEMI_BOLD = FontWeight(600)
    comptime BOLD = FontWeight(700)
    comptime EXTRA_BOLD = FontWeight(800)
    comptime BLACK = FontWeight(900)

    @always_inline
    def __init__(out self, value: Int):
        """The weight numbered `value`, from 100 to 900. Any other number
        stops the program."""
        if not (100 <= value <= 900):
            _stop(
                "FontWeight",
                String("value must be from 100 to 900, got ", value),
                call_location(),
            )
        self._value = value

    def value(self) -> Int:
        """The weight's number, which `FontWeight(value)` turns back into it."""
        return self._value

    def __eq__(self, other: FontWeight) -> Bool:
        return self._value == other._value

    def __ne__(self, other: FontWeight) -> Bool:
        return self._value != other._value

    def write_to[W: Writer](self, mut writer: W):
        comptime names = [
            (FontWeight.THIN, StaticString("THIN")),
            (FontWeight.EXTRA_LIGHT, StaticString("EXTRA_LIGHT")),
            (FontWeight.LIGHT, StaticString("LIGHT")),
            (FontWeight.REGULAR, StaticString("REGULAR")),
            (FontWeight.MEDIUM, StaticString("MEDIUM")),
            (FontWeight.SEMI_BOLD, StaticString("SEMI_BOLD")),
            (FontWeight.BOLD, StaticString("BOLD")),
            (FontWeight.EXTRA_BOLD, StaticString("EXTRA_BOLD")),
            (FontWeight.BLACK, StaticString("BLACK")),
        ]
        comptime for i in range(len(names)):
            comptime entry = names[i]
            if self == entry[0]:
                writer.write("FontWeight.", entry[1])
                return
        writer.write("FontWeight(", self._value, ")")
