"""Internal: names as a settings file holds them and as a screen shows them,
shared by the keys, the buttons, and the axes."""


def _numbered(name: String, prefix: String) -> Optional[Int]:
    """The number in `name` after `prefix`, such as the 135 of `KEY_135`: how a
    key or a button without a constant is named. `None` for anything else."""
    if not name.startswith(prefix):
        return None
    var digits = String(name[byte = prefix.byte_length() :])
    if digits.byte_length() == 0 or digits.byte_length() > 4:
        return None
    var number = 0
    for byte in digits.as_bytes():
        if not ord("0") <= Int(byte) <= ord("9"):
            return None
        number = number * 10 + Int(byte) - ord("0")
    return number


def _words(name: String) -> String:
    """A constant's `name` as words: `Page Up` for `page_up`."""
    var words = String()
    for word in name.split("_"):
        if words:
            words += " "
        words += String(word[byte=:1]).upper()
        words += String(word[byte=1:]).lower()
    return words
