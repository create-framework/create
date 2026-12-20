"""Internal: reading the numbers, flags, and words SVG writes in its
attributes, which every part of reading an SVG shares."""


def _is_space(byte: UInt8) -> Bool:
    return (
        byte == UInt8(ord(" "))
        or byte == UInt8(ord("\t"))
        or byte == UInt8(ord("\n"))
        or byte == UInt8(ord("\r"))
        or byte == UInt8(ord("\x0c"))
    )


def _is_digit(byte: UInt8) -> Bool:
    return byte >= UInt8(ord("0")) and byte <= UInt8(ord("9"))


def _is_letter(byte: UInt8) -> Bool:
    var lower = byte | 0x20
    return lower >= UInt8(ord("a")) and lower <= UInt8(ord("z"))


struct _Scanner(Movable):
    """A position in an attribute's text, read a token at a time. SVG
    separates numbers by spaces, at most one comma, or nothing at all where
    the next number starts with a sign or a point (`1-2`, `1.5.5`)."""

    var bytes: List[UInt8]
    var position: Int
    var what: String
    """What the text is, such as `path data`, for the error messages."""

    def __init__(out self, text: String, what: String):
        self.bytes = List[UInt8](text.as_bytes())
        self.position = 0
        self.what = what

    def fail(self, message: String) -> Error:
        """An error naming the text and where the scanner stands in it."""
        return Error(
            "bad ",
            self.what,
            ": ",
            message,
            " at character ",
            self.position + 1,
            " of '",
            String(StringSlice(unsafe_from_utf8=Span(self.bytes))),
            "'",
        )

    def at_end(self) -> Bool:
        return self.position >= len(self.bytes)

    def peek(self) -> UInt8:
        return self.bytes[self.position]

    def skip_spaces(mut self):
        while not self.at_end() and _is_space(self.peek()):
            self.position += 1

    def skip_separator(mut self):
        """Move past spaces, at most one comma, and the spaces after it."""
        self.skip_spaces()
        if not self.at_end() and self.peek() == UInt8(ord(",")):
            self.position += 1
            self.skip_spaces()

    def at_number(self) -> Bool:
        """Whether a number starts here."""
        if self.at_end():
            return False
        var c = self.peek()
        return (
            _is_digit(c)
            or c == UInt8(ord("-"))
            or c == UInt8(ord("+"))
            or c == UInt8(ord("."))
        )

    def number(mut self) raises -> Float64:
        """The number here, then the separator after it."""
        if not self.at_number():
            raise self.fail("expected a number")
        var text = String()
        var c = self.peek()
        if c == UInt8(ord("-")) or c == UInt8(ord("+")):
            if c == UInt8(ord("-")):
                text += "-"
            self.position += 1
        var digits = 0
        var significant = 0
        while not self.at_end() and _is_digit(self.peek()):
            self._digit(text, significant)
            digits += 1
        if not self.at_end() and self.peek() == UInt8(ord(".")):
            text += "."
            self.position += 1
            while not self.at_end() and _is_digit(self.peek()):
                # A float holds 17 digits: past them, a fraction's digits
                # change nothing, and `atof` would refuse a long mantissa.
                if significant < 17:
                    self._digit(text, significant)
                else:
                    self.position += 1
                digits += 1
        if digits == 0:
            raise self.fail("expected a number")
        if not self.at_end() and (self.peek() | 0x20) == UInt8(ord("e")):
            # An `e` starts an exponent only when digits follow, so `1em`
            # is the number 1 and the unit `em`.
            var after = self.position + 1
            if after < len(self.bytes) and (
                self.bytes[after] == UInt8(ord("-"))
                or self.bytes[after] == UInt8(ord("+"))
            ):
                after += 1
            if after < len(self.bytes) and _is_digit(self.bytes[after]):
                text += "e"
                self.position += 1
                if self.peek() == UInt8(ord("-")):
                    text += "-"
                if not _is_digit(self.peek()):
                    self.position += 1
                while not self.at_end() and _is_digit(self.peek()):
                    text += String(chr(Int(self.peek())))
                    self.position += 1
        var value = atof(text)
        self.skip_separator()
        return value

    def _digit(mut self, mut text: String, mut significant: Int):
        var c = self.peek()
        if significant > 0 or c != UInt8(ord("0")):
            significant += 1
        text += String(chr(Int(c)))
        self.position += 1

    def flag(mut self) raises -> Bool:
        """An arc's flag, `0` or `1`, which needs no separator after it,
        then the separator after it."""
        if self.at_end():
            raise self.fail("expected a flag, 0 or 1")
        var c = self.peek()
        if c != UInt8(ord("0")) and c != UInt8(ord("1")):
            raise self.fail("expected a flag, 0 or 1")
        self.position += 1
        self.skip_separator()
        return c == UInt8(ord("1"))

    def word(mut self) -> String:
        """The letters, digits, and hyphens here, such as a unit or a
        function's name; empty if there are none."""
        var start = self.position
        while not self.at_end() and (
            _is_letter(self.peek())
            or _is_digit(self.peek())
            or self.peek() == UInt8(ord("-"))
        ):
            self.position += 1
        return String(
            StringSlice(
                unsafe_from_utf8=Span(self.bytes)[start : self.position]
            )
        )

    def expect(mut self, byte: StaticString) raises:
        """Move past `byte` after any spaces, or raise."""
        self.skip_spaces()
        if self.at_end() or self.peek() != byte.as_bytes()[0]:
            raise self.fail(String("expected '", byte, "'"))
        self.position += 1
        self.skip_spaces()
