"""Numbers and bools as the text a file holds, read and written, such as a
table's cell or an XML attribute, which both keep their values as text."""

from std.math import isfinite


def _text_float(text: String, what: String) raises -> Float64:
    """`text` as a number; raises naming `what`, such as `column "hp"`,
    if it holds none."""
    try:
        return atof(text.strip())
    except:
        raise Error(what, ' must hold a number, got "', text, '"')


def _text_int(text: String, what: String) raises -> Int:
    """`text` as a whole number; raises naming `what` if it holds none.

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
        raise Error(what, ' must hold a whole number, got "', text, '"')
    if not _is_whole(number):
        raise Error(what, ' must hold a whole number, got "', text, '"')
    if not _fits_int(number):
        raise Error(
            what, ' must hold a number that fits in an Int, got "', text, '"'
        )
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


def _text_bool(text: String, what: String) raises -> Bool:
    """`text` as a bool: `true` or `1`, `false` or `0`, in any case;
    raises naming `what` if it is neither."""
    var folded = String(text.strip()).lower()
    if folded == "true" or folded == "1":
        return True
    if folded == "false" or folded == "0":
        return False
    raise Error(what, ' must hold true or false, got "', text, '"')


def _bool_text(value: Bool) -> String:
    return "true" if value else "false"
