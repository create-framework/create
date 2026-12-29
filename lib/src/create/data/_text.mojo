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


def _bool_text(value: Bool) -> String:
    return "true" if value else "false"
