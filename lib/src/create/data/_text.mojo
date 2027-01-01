"""Numbers and bools as the text a file holds, read and written, such as a
table's cell or an XML attribute, which both keep their values as text."""

from std.math import isfinite


def _text_float(text: String) raises -> Float64:
    """`text` as a number. Raises only the rule it breaks, so the caller puts
    what holds the text before it, and the place after it, once a read fails:
    a read that succeeds builds no message."""
    try:
        return atof(text.strip())
    except:
        raise Error('must hold a number, got "', text, '"')


def _text_int(text: String) raises -> Int:
    """`text` as a whole number; raises as `_text_float` does.

    Digits alone are read exactly, all 64 bits. A whole number written as a
    float, as `set` writes `3.0`, is read as one.
    """
    try:
        return Int(String(text.strip()))
    except:
        pass
    var number: Float64
    try:
        number = atof(text.strip())
    except:
        raise Error('must hold a whole number, got "', text, '"')
    if not _is_whole(number):
        raise Error('must hold a whole number, got "', text, '"')
    if not _fits_int(number):
        raise Error('must hold a number that fits in an Int, got "', text, '"')
    return Int(number)


def _is_whole(number: Float64) -> Bool:
    """Whether `number` has no fractional part. NaN and the infinities aren't
    whole."""
    return isfinite(number) and number == number.__floor__()


def _fits_int(number: Float64) -> Bool:
    """Whether a whole `number` is in an `Int`'s range. Both ends are exact as
    floats, and only the lower one fits."""
    comptime limit = Float64(9.223372036854775808e18)
    return -limit <= number < limit


def _text_bool(text: String) raises -> Bool:
    """`text` as a bool: `true` or `1`, `false` or `0`, in any case;
    raises as `_text_float` does."""
    var folded = String(text.strip()).lower()
    if folded == "true" or folded == "1":
        return True
    if folded == "false" or folded == "0":
        return False
    raise Error('must hold true or false, got "', text, '"')


def _bool_text(value: Bool) -> String:
    return "true" if value else "false"


def _widen(number: Float32) -> Float64:
    """`number` as the `Float64` whose digits it prints: 0.1, not
    0.10000000149011612. It reads back as the same `Float32`."""
    try:
        return atof(String(number))
    except:
        return Float64(number)


def _place(source: String, line: Int = 0, column: Int = 0) -> String:
    """The end of an error message that says where a value was read:
    `: source:line:column`. What is 0 is left out, and all of it for a value
    the program made, which has no `source`."""
    if source.byte_length() == 0:
        return ""
    var place = String(": ", source)
    if line > 0:
        place += String(":", line)
        if column > 0:
            place += String(":", column)
    return place^
