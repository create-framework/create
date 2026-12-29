"""Numbers and bools as the text a file holds, read and written, such as a
table's cell or an XML attribute, which both keep their values as text."""


def _text_float(text: String, what: String) raises -> Float64:
    """`text` as a number; raises naming `what`, such as `column "hp"`,
    if it holds none."""
    try:
        return atof(text.strip())
    except:
        raise Error(what, ' must hold a number, got "', text, '"')


def _text_int(text: String, what: String) raises -> Int:
    """`text` as a whole number; raises naming `what` if it holds none."""
    try:
        return Int(String(text.strip()))
    except:
        raise Error(what, ' must hold a whole number, got "', text, '"')


def _text_bool(text: String, what: String) raises -> Bool:
    """`text` as a bool: `true` or `1`, `false` or `0`, in any case;
    raises naming `what` if it is neither."""
    var folded = String(text.strip()).lower()
    if folded == "true" or folded == "1":
        return True
    if folded == "false" or folded == "0":
        return False
    raise Error(what, ' must hold true or false, got "', text, '"')


def _float_text(value: Float64) -> String:
    """`value` as text that reads back as exactly `value`.

    `String(value)` is that, except from 2 ** 53 up, where it can give a
    number exactly halfway between `value` and the next float, which reads
    back as the other one. Floats are further apart there than numbers of 17
    digits, so the next such number towards `value` reads back as `value`.
    """
    var text = String(value)
    # An infinite value is left as it is, and so is NaN, which fails both.
    if not (9007199254740992.0 <= abs(value) <= Float64.MAX_FINITE):
        return text
    try:
        if atof(text) == value:
            return text
        # Halfway: `text` is digits, a point, digits, and an exponent.
        var parts = String(abs(value)).split("e")
        var mantissa = String(parts[0])
        var point = mantissa.find(".")
        var digits = mantissa.replace(".", "")
        var whole = point if point >= 0 else digits.byte_length()
        var exponent = Int(String(parts[1])) + whole - 17
        digits += "0" * (17 - digits.byte_length())
        for step in [-1, 1]:
            var number = String(Int(digits) + step)
            var candidate = String(
                "-" if value < 0 else "",
                number[byte=0:1],
                ".",
                number[byte=1:],
                "e+",
                exponent + number.byte_length() - 1,
            )
            if atof(candidate) == value:
                return candidate
    except:
        pass
    return text


def _bool_text(value: Bool) -> String:
    return "true" if value else "false"
